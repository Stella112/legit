// legit-mint: generates secret pack codes, Merkle trees and test vectors.
package main

import (
	"crypto/rand"
	"encoding/csv"
	"flag"
	"fmt"
	"math/big"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

// genCode returns 10 chars from the base32 alphabet using a CSPRNG.
func genCode() (string, error) {
	out := make([]byte, 10)
	for i := range out {
		n, err := rand.Int(rand.Reader, big.NewInt(int64(len(alphabet))))
		if err != nil {
			return "", err
		}
		out[i] = alphabet[n.Int64()]
	}
	return string(out), nil
}

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "usage: legit-mint batch|vectors ...")
		os.Exit(2)
	}
	switch os.Args[1] {
	case "batch":
		batch(os.Args[2:])
	case "vectors":
		vectors(os.Args[2:])
	default:
		fmt.Fprintln(os.Stderr, "unknown command", os.Args[1])
		os.Exit(2)
	}
}

func batch(args []string) {
	fs := flag.NewFlagSet("batch", flag.ExitOnError)
	id := fs.String("id", "", "batch id")
	category := fs.String("category", "", "free-text category")
	count := fs.Int("count", 0, "number of packs")
	out := fs.String("out", "./out", "output dir (gitignored)")
	fs.Parse(args)
	if *id == "" || *count < 1 || *count > MaxLeaves {
		fmt.Fprintln(os.Stderr, "need --id and 1 <= --count <= 131072")
		os.Exit(2)
	}
	if err := os.MkdirAll(*out, 0o700); err != nil {
		die(err)
	}
	codes := make([]string, *count)
	hs := make([]string, *count)
	leaves := make([][]byte, *count)
	for i := range codes {
		c, err := genCode()
		if err != nil {
			die(err)
		}
		codes[i], hs[i] = c, HashCode(c)
		leaves[i] = LeafHash(*id, i, hs[i])
	}
	t, err := BuildTree(leaves)
	if err != nil {
		die(err)
	}
	cf := create(filepath.Join(*out, "codes.csv")) // SECRET
	qf := create(filepath.Join(*out, "qr.csv"))
	cw, qw := csv.NewWriter(cf), csv.NewWriter(qf)
	cw.Write([]string{"index", "code"})
	qw.Write([]string{"index", "batch", "h", "proof", "payload"})
	for i := range codes {
		cw.Write([]string{strconv.Itoa(i), codes[i]})
		qw.Write([]string{strconv.Itoa(i), *id, hs[i], t.Proof(i), strings.Join([]string{"LEGIT", *id, strconv.Itoa(i), hs[i], t.Proof(i)}, ":")})
	}
	cw.Flush()
	qw.Flush()
	cf.Close()
	qf.Close()
	rootHex := fmt.Sprintf("%x", t.Root())
	os.WriteFile(filepath.Join(*out, "root.txt"), []byte(rootHex+"\n"), 0o644)
	fmt.Printf("batch=%s category=%s count=%d root=%s\n", *id, *category, *count, rootHex)
	fmt.Println("codes.csv is SECRET: keep it out of git.")
}

func create(p string) *os.File {
	f, err := os.OpenFile(p, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o600)
	if err != nil {
		die(err)
	}
	return f
}

func die(err error) { fmt.Fprintln(os.Stderr, "error:", err); os.Exit(1) }
