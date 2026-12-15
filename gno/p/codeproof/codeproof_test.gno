package codeproof

import "testing"

func TestHashCodeKnown(t *testing.T) {
	// sha256("abc")
	if got := HashCode("abc"); got != "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" {
		t.Fatalf("got %s", got)
	}
}

func TestSharedVectors(t *testing.T) {
	if len(vectors) != 1+2+3+7+8 {
		t.Fatalf("vectors count %d", len(vectors))
	}
	for _, v := range vectors {
		if HashCode(v.code) != v.h {
			t.Fatalf("hash mismatch %s/%d", v.batch, v.index)
		}
		if !Verify(v.root, v.batch, v.index, v.h, v.proof) {
			t.Fatalf("valid vector rejected %s/%d", v.batch, v.index)
		}
	}
}

func findVec(batch string, index int) vec {
	for _, v := range vectors {
		if v.batch == batch && v.index == index {
			return v
		}
	}
	panic("vector missing")
}

func TestSingleLeaf(t *testing.T) {
	v := findVec("VEC-1", 0)
	if v.proof != "" || !Verify(v.root, v.batch, 0, v.h, "") {
		t.Fatal("single-leaf tree must verify with empty proof")
	}
	if string(LeafHash("VEC-1", 0, v.h)) == "" {
		t.Fatal("leaf empty")
	}
}

func TestOddTree(t *testing.T) {
	// 7 leaves: leaf 6 is promoted at level 0, proof shorter than others.
	v6 := findVec("VEC-7", 6)
	v0 := findVec("VEC-7", 0)
	if len(v6.proof) >= len(v0.proof) {
		t.Fatalf("expected promoted proof shorter: %d vs %d", len(v6.proof), len(v0.proof))
	}
	if !Verify(v6.root, v6.batch, 6, v6.h, v6.proof) {
		t.Fatal("odd-level leaf rejected")
	}
}

func TestTamperedProof(t *testing.T) {
	v := findVec("VEC-7", 2)
	b := []byte(v.proof)
	if b[0] == 'a' {
		b[0] = 'b'
	} else {
		b[0] = 'a'
	}
	if Verify(v.root, v.batch, v.index, v.h, string(b)) {
		t.Fatal("tampered proof accepted")
	}
	// truncated and extended proofs
	if Verify(v.root, v.batch, v.index, v.h, v.proof[:len(v.proof)-64]) {
		t.Fatal("truncated proof accepted")
	}
	if Verify(v.root, v.batch, v.index, v.h, v.proof+v.proof[:64]) {
		t.Fatal("extended proof accepted")
	}
}

func TestWrongIndexOrBatch(t *testing.T) {
	v := findVec("VEC-8", 3)
	if Verify(v.root, v.batch, 4, v.h, v.proof) {
		t.Fatal("wrong index accepted")
	}
	if Verify(v.root, "VEC-9", v.index, v.h, v.proof) {
		t.Fatal("wrong batch accepted")
	}
	other := findVec("VEC-8", 4)
	if Verify(v.root, v.batch, v.index, other.h, v.proof) {
		t.Fatal("wrong code hash accepted")
	}
	if Verify(findVec("VEC-7", 0).root, v.batch, v.index, v.h, v.proof) {
		t.Fatal("wrong root accepted")
	}
}

func TestMalformedInput(t *testing.T) {
	v := findVec("VEC-8", 1)
	cases := []struct {
		name                       string
		root, batch, h, proof      string
		index                      int
	}{
		{"short root", "abcd", v.batch, v.h, v.proof, 1},
		{"uppercase root", "C224D4148A9CCCAEA495C7ED753CE565ECBEAB5513BD101F664FDCAD111A5CD4", v.batch, v.h, v.proof, 1},
		{"non-hex h", v.root, v.batch, "zz" + v.h[2:], v.proof, 1},
		{"short h", v.root, v.batch, v.h[:62], v.proof, 1},
		{"odd length proof", v.root, v.batch, v.h, v.proof + "a", 1},
		{"non-hex proof", v.root, v.batch, v.h, "zz" + v.proof[2:], 1},
		{"negative index", v.root, v.batch, v.h, v.proof, -1},
		{"index too big", v.root, v.batch, v.h, v.proof, MaxLeaves},
		{"proof too deep", v.root, v.batch, v.h, repeat("ab", 64*18), 1},
		{"empty everything", "", "", "", "", 0},
	}
	for _, c := range cases {
		if Verify(c.root, c.batch, c.index, c.h, c.proof) {
			t.Fatalf("%s: accepted", c.name)
		}
	}
}

func repeat(s string, n int) string {
	out := ""
	for i := 0; i < n; i++ {
		out += s
	}
	return out
}

func TestCommit(t *testing.T) {
	a := Commit("CODE123456", "g1alice", "n1")
	if len(a) != 64 || !IsHashHex(a) {
		t.Fatalf("bad commit %s", a)
	}
	if a != Commit("CODE123456", "g1alice", "n1") {
		t.Fatal("not deterministic")
	}
	if a == Commit("CODE123456", "g1bob", "n1") {
		t.Fatal("caller not bound")
	}
	if a == Commit("CODE123457", "g1alice", "n1") || a == Commit("CODE123456", "g1alice", "n2") {
		t.Fatal("code/nonce not bound")
	}
}
