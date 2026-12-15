package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"strconv"
)

const MaxLeaves = 131072

func sum(b []byte) []byte { s := sha256.Sum256(b); return s[:] }

// HashCode = hex(sha256(code)).
func HashCode(code string) string { return hex.EncodeToString(sum([]byte(code))) }

// LeafHash = sha256("legit/v1|" + batchID + "|" + decimal(index) + "|" + h).
func LeafHash(batchID string, index int, hHex string) []byte {
	return sum([]byte("legit/v1|" + batchID + "|" + strconv.Itoa(index) + "|" + hHex))
}

func parent(a, b []byte) []byte {
	if bytes.Compare(a, b) > 0 {
		a, b = b, a
	}
	return sum(append(append([]byte{}, a...), b...))
}

// Tree holds all levels, leaves first.
type Tree struct{ Levels [][][]byte }

func BuildTree(leaves [][]byte) (*Tree, error) {
	if len(leaves) == 0 || len(leaves) > MaxLeaves {
		return nil, errors.New("leaf count out of range")
	}
	levels := [][][]byte{leaves}
	for cur := leaves; len(cur) > 1; {
		var next [][]byte
		for i := 0; i < len(cur); i += 2 {
			if i+1 < len(cur) {
				next = append(next, parent(cur[i], cur[i+1]))
			} else {
				next = append(next, cur[i]) // odd node promoted unchanged
			}
		}
		levels = append(levels, next)
		cur = next
	}
	return &Tree{Levels: levels}, nil
}

func (t *Tree) Root() []byte { return t.Levels[len(t.Levels)-1][0] }

// Proof returns sibling hashes (leaf level first) as concatenated hex.
func (t *Tree) Proof(index int) string {
	out := ""
	for l := 0; l < len(t.Levels)-1; l++ {
		sib := index ^ 1
		if sib < len(t.Levels[l]) {
			out += hex.EncodeToString(t.Levels[l][sib])
		}
		index /= 2
	}
	return out
}

// VerifyProof is an independent reference verifier.
func VerifyProof(rootHex, batchID string, index int, hHex, proofHex string) bool {
	if index < 0 || index >= MaxLeaves || len(proofHex)%64 != 0 || len(proofHex) > 17*64 {
		return false
	}
	root, err := hex.DecodeString(rootHex)
	if err != nil || len(root) != 32 {
		return false
	}
	if len(hHex) != 64 || hHex != lower(hHex) {
		return false
	}
	if _, err := hex.DecodeString(hHex); err != nil {
		return false
	}
	proof, err := hex.DecodeString(proofHex)
	if err != nil {
		return false
	}
	cur := LeafHash(batchID, index, hHex)
	for i := 0; i < len(proof); i += 32 {
		cur = parent(cur, proof[i:i+32])
	}
	return bytes.Equal(cur, root)
}

func lower(s string) string {
	b := []byte(s)
	for i, c := range b {
		if c >= 'A' && c <= 'Z' {
			b[i] = c + 32
		}
	}
	return string(b)
}
