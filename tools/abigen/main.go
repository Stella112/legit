// abigen reads a deployed Gno realm's source and generates a TypeScript SDK, a Go SDK,
// MCP tool definitions and Markdown API docs.
//
//	abigen -pkg gno.land/r/... -remote https://rpc... -chainid onyx-1 -out ./generated/core
//	abigen -dir ./gno/r/core -pkg gno.land/r/... -out ./generated/core
package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"strings"
	"time"
)

func main() {
	pkg := flag.String("pkg", "", "realm path, e.g. gno.land/r/gnoland/wugnot")
	remote := flag.String("remote", "https://rpc.gno.land:443", "RPC endpoint")
	chain := flag.String("chainid", "gnoland-1", "chain id used in the generated examples")
	dir := flag.String("dir", "", "read source from this directory instead of the chain")
	out := flag.String("out", "./generated", "output directory")
	name := flag.String("name", "", "SDK name (default: derived from the path)")
	flag.Parse()
	if *pkg == "" {
		flag.Usage()
		os.Exit(2)
	}
	if err := run(*pkg, *remote, *chain, *dir, *out, *name); err != nil {
		fmt.Fprintln(os.Stderr, "abigen:", err)
		os.Exit(1)
	}
}

func run(pkg, remote, chain, dir, out, name string) error {
	var files map[string]string
	var err error
	if dir != "" {
		files, err = readDir(dir)
	} else {
		files, err = fetch(remote, pkg)
	}
	if err != nil {
		return err
	}
	api, err := Parse(pkg, files)
	if err != nil {
		return err
	}
	api.Remote, api.ChainID, api.Name = remote, chain, name
	if name == "" {
		api.Name = sdkName(pkg)
	}
	if err := os.MkdirAll(out, 0o755); err != nil {
		return err
	}
	goSrc, qevalSrc, err := GenGo(api)
	if err != nil {
		return err
	}
	mcp, err := GenMCP(api)
	if err != nil {
		return err
	}
	for f, body := range map[string]string{"sdk.ts": GenTS(api), "sdk.go": goSrc, "qeval.go": qevalSrc, "mcp.json": mcp, "API.md": GenDocs(api)} {
		if err := os.WriteFile(filepath.Join(out, f), []byte(body), 0o644); err != nil {
			return err
		}
	}
	reads, writes, skipped := 0, 0, 0
	for _, f := range api.Funcs {
		switch {
		case f.Skip != "":
			skipped++
		case f.Write:
			writes++
		default:
			reads++
		}
	}
	fmt.Printf("%s: %d reads, %d writes, %d skipped -> %s\n", pkg, reads, writes, skipped, out)
	return nil
}

// sdkName turns gno.land/r/ns/legit/core/v1 into "Core".
func sdkName(pkg string) string {
	b := path.Base(pkg)
	if len(b) > 1 && b[0] == 'v' && strings.Trim(b[1:], "0123456789") == "" {
		b = path.Base(path.Dir(pkg))
	}
	b = strings.ReplaceAll(b, "_", "")
	return strings.ToUpper(b[:1]) + b[1:]
}

func isSource(f string) bool {
	return strings.HasSuffix(f, ".gno") && !strings.HasSuffix(f, "_test.gno") && !strings.HasSuffix(f, "_filetest.gno")
}

func readDir(dir string) (map[string]string, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	files := map[string]string{}
	for _, e := range entries {
		if isSource(e.Name()) {
			b, err := os.ReadFile(filepath.Join(dir, e.Name()))
			if err != nil {
				return nil, err
			}
			files[e.Name()] = string(b)
		}
	}
	return files, nil
}

// fetch uses vm/qfile: a package path lists its files, path/file returns one.
func fetch(remote, pkg string) (map[string]string, error) {
	list, err := qfile(remote, pkg)
	if err != nil {
		return nil, err
	}
	files := map[string]string{}
	for _, f := range strings.Fields(list) {
		if isSource(f) {
			if files[f], err = qfile(remote, pkg+"/"+f); err != nil {
				return nil, err
			}
		}
	}
	return files, nil
}

var client = &http.Client{Timeout: 30 * time.Second}

func qfile(remote, data string) (string, error) {
	body, err := json.Marshal(map[string]any{"jsonrpc": "2.0", "id": 1, "method": "abci_query", "params": map[string]any{
		"path": "vm/qfile", "data": base64.StdEncoding.EncodeToString([]byte(data)), "height": "0", "prove": false}})
	if err != nil {
		return "", err
	}
	res, err := client.Post(remote, "application/json", bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	defer res.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(res.Body, 16<<20))
	if err != nil {
		return "", err
	}
	var r struct {
		Error  json.RawMessage `json:"error"`
		Result struct {
			Response struct {
				ResponseBase struct {
					Error json.RawMessage
					Data  string
					Log   string
				}
			} `json:"response"`
		} `json:"result"`
	}
	if err := json.Unmarshal(raw, &r); err != nil {
		return "", fmt.Errorf("bad RPC response: %w", err)
	}
	b := r.Result.Response.ResponseBase
	if len(r.Error) > 0 && string(r.Error) != "null" {
		return "", fmt.Errorf("rpc: %s", r.Error)
	}
	if len(b.Error) > 0 && string(b.Error) != "null" {
		return "", fmt.Errorf("query %s: %s %s", data, b.Error, strings.SplitN(b.Log, "\n", 2)[0])
	}
	if b.Data == "" {
		return "", errors.New("empty response for " + data)
	}
	out, err := base64.StdEncoding.DecodeString(b.Data)
	return string(out), err
}
