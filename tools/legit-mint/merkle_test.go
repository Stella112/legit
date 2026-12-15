package main

import (
	"fmt"
	"testing"
)

func TestKnownSHA(t *testing.T) {
	// sha256("abc")
	if got := HashCode("abc"); got != "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" {
		t.Fatal(got)
	}
}

func TestAllSizes(t *testing.T) {
	for _, n := range []int{1, 2, 3, 5, 7, 8, 9, 33, 100} {
		leaves := make([][]byte, n)
		hs := make([]string, n)
		for i := range leaves {
			hs[i] = HashCode(fmt.Sprint("c", i))
			leaves[i] = LeafHash("B", i, hs[i])
		}
		tr, _ := BuildTree(leaves)
		root := fmt.Sprintf("%x", tr.Root())
		for i := range leaves {
			p := tr.Proof(i)
			if !VerifyProof(root, "B", i, hs[i], p) {
				t.Fatalf("n=%d i=%d", n, i)
			}
			if VerifyProof(root, "B2", i, hs[i], p) || VerifyProof(root, "B", i+1, hs[i], p) {
				t.Fatalf("accepted wrong batch/index n=%d i=%d", n, i)
			}
		}
	}
}

func TestCodeAlphabet(t *testing.T) {
	c, err := genCode()
	if err != nil || len(c) != 10 {
		t.Fatal(c, err)
	}
}
