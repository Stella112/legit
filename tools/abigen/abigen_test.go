package main

import (
	"encoding/json"
	"strings"
	"testing"
)

const src = `package x

// Pay settles an invoice.
// @auth the payer; payable
func Pay(cur realm, id string, delete int64) {}

// Get reads.
// @public
func Get(a, b string, n int) (string, bool) { return "", false }

func Mystery(to address) int64 { return 0 }
func Hook(f func()) {}
func hidden() {}
func Render(p string) string { return "" }
type T struct{}
func (T) Method() {}
`

func parsed(t *testing.T) *API {
	t.Helper()
	a, err := Parse("gno.land/r/a/x/v1", map[string]string{"x.gno": src})
	if err != nil {
		t.Fatal(err)
	}
	a.Name, a.ChainID, a.Remote = sdkName(a.Pkg), "dev", "http://localhost:26657"
	return a
}

func TestParse(t *testing.T) {
	a := parsed(t)
	by := map[string]Func{}
	for _, f := range a.Funcs {
		by[f.Name] = f
	}
	if len(by) != 4 || a.Name != "X" {
		t.Fatalf("unexpected functions: %v", by)
	}
	if p := by["Pay"]; !p.Write || p.Auth != "the payer; payable" || len(p.Params) != 2 || p.Doc != "Pay settles an invoice." {
		t.Errorf("Pay: %+v", p)
	}
	if g := by["Get"]; g.Write || !g.Public || len(g.Params) != 3 || len(g.Results) != 2 {
		t.Errorf("Get: %+v", g)
	}
	if m := by["Mystery"]; !strings.HasPrefix(m.Access(), "undocumented") { // never guessed
		t.Errorf("Mystery access: %s", m.Access())
	}
	if by["Hook"].Skip == "" {
		t.Error("function-typed parameters must be skipped")
	}
}

func TestOutputs(t *testing.T) {
	a := parsed(t)
	if _, err := GenGo(a); err != nil { // format.Source rejects invalid Go
		t.Fatal(err)
	}
	raw, err := GenMCP(a)
	if err != nil {
		t.Fatal(err)
	}
	var m struct {
		Tools []struct {
			Name        string
			Description string
			Annotations map[string]bool
		}
	}
	if err := json.Unmarshal([]byte(raw), &m); err != nil {
		t.Fatal(err)
	}
	if len(m.Tools) != 3 {
		t.Fatalf("want 3 tools, got %d", len(m.Tools))
	}
	for _, tool := range m.Tools {
		write := tool.Name == "x_Pay"
		if tool.Annotations["readOnlyHint"] == write {
			t.Errorf("%s: wrong readOnlyHint", tool.Name)
		}
		if write && !strings.Contains(tool.Description, "must be signed by a person") {
			t.Error("a write tool must say it needs a signer")
		}
	}
	if ts := GenTS(a); strings.Contains(ts, "hook(") || !strings.Contains(ts, "async get(") || !strings.Contains(ts, "delete_: number") {
		t.Error("TS output")
	}
	if d := GenDocs(a); !strings.Contains(d, "-send '<amount>ugnot'") || !strings.Contains(d, "does not infer authorisation") {
		t.Error("docs output")
	}
}
