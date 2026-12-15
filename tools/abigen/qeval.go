package main

// This file is copied verbatim (minus the package line) into every generated Go SDK,
// so the decoder the SDK ships is the one these tests cover.

import (
	"errors"
	"fmt"
	"strconv"
	"strings"
)

// Value is one decoded vm/qeval value: "(LIT TYPE)" or "(struct{...} TYPE)".
type Value struct {
	Type   string  // Gno type as printed by the chain, e.g. int64, .uverse.address, gno.land/r/x.Receipt
	Lit    string  // the literal, unquoted for strings; empty for composites
	Fields []Value // struct fields or slice elements, in order
	Nil    bool    // printed as nil or with no literal
}

// ParseQEval splits vm/qeval output into its top-level values, one per result.
func ParseQEval(s string) ([]Value, error) {
	p := &qparser{s: s}
	var out []Value
	for {
		p.skip()
		if p.i >= len(p.s) {
			return out, nil
		}
		v, err := p.item()
		if err != nil {
			return nil, err
		}
		out = append(out, v)
	}
}

type qparser struct {
	s string
	i int
}

func (p *qparser) skip() {
	for p.i < len(p.s) && strings.ContainsRune(" \t\r\n,", rune(p.s[p.i])) {
		p.i++
	}
}

func (p *qparser) errf(format string, a ...any) error {
	return fmt.Errorf("qeval: "+format+" at byte %d", append(a, p.i)...)
}

// item reads "(VALUE TYPE)".
func (p *qparser) item() (Value, error) {
	var v Value
	if p.i >= len(p.s) || p.s[p.i] != '(' {
		return v, p.errf("expected (")
	}
	p.i++
	switch rest := p.s[p.i:]; {
	case strings.HasPrefix(rest, `"`):
		q, err := strconv.QuotedPrefix(rest)
		if err != nil {
			return v, p.errf("bad string")
		}
		if v.Lit, err = strconv.Unquote(q); err != nil {
			return v, p.errf("bad string")
		}
		p.i += len(q)
	case strings.HasPrefix(rest, "struct{"), strings.HasPrefix(rest, "slice["), strings.HasPrefix(rest, "array["):
		open := strings.IndexAny(rest, "{[")
		closer := map[byte]byte{'{': '}', '[': ']'}[rest[open]]
		p.i += open + 1
		for {
			p.skip()
			if p.i >= len(p.s) {
				return v, p.errf("unterminated composite")
			}
			if p.s[p.i] == closer {
				p.i++
				break
			}
			f, err := p.item()
			if err != nil {
				return v, err
			}
			v.Fields = append(v.Fields, f)
		}
		if v.Fields == nil {
			v.Fields = []Value{}
		}
	default:
		end := strings.IndexByte(rest, ' ')
		if end < 0 {
			return v, p.errf("missing type")
		}
		v.Lit = rest[:end]
		v.Nil = v.Lit == "" || v.Lit == "nil"
		p.i += end
	}
	if p.i >= len(p.s) || p.s[p.i] != ' ' {
		return v, p.errf("expected space before type")
	}
	p.i++
	depth, start := 0, p.i
	for ; p.i < len(p.s); p.i++ {
		switch p.s[p.i] {
		case '(', '[', '{':
			depth++
		case ']', '}':
			depth--
		case ')':
			if depth == 0 {
				v.Type = p.s[start:p.i]
				p.i++
				return v, nil
			}
			depth--
		}
	}
	return v, p.errf("unterminated value")
}

// Str returns a string or address literal; nil and empty give "".
func (v Value) Str() string { return v.Lit }

// Int parses any integer literal.
func (v Value) Int() (int64, error) {
	if v.Nil {
		return 0, nil
	}
	return strconv.ParseInt(v.Lit, 10, 64)
}

// Uint parses an unsigned integer literal.
func (v Value) Uint() (uint64, error) {
	if v.Nil {
		return 0, nil
	}
	return strconv.ParseUint(v.Lit, 10, 64)
}

// Bool parses true or false.
func (v Value) Bool() (bool, error) {
	switch v.Lit {
	case "true":
		return true, nil
	case "false", "":
		return false, nil
	}
	return false, errors.New("qeval: not a bool: " + v.Lit)
}

// Field returns struct field i, or an error when the chain sent fewer fields than expected.
func (v Value) Field(i int) (Value, error) {
	if i >= len(v.Fields) {
		return Value{}, fmt.Errorf("qeval: %s has %d fields, want more than %d", v.Type, len(v.Fields), i)
	}
	return v.Fields[i], nil
}

// Decoders used by the generated SDK, one per Gno type it can return.

func decValue(v Value) (Value, error)   { return v, nil }
func decString(v Value) (string, error) { return v.Str(), nil }
func decBool(v Value) (bool, error)     { return v.Bool() }
func decInt64(v Value) (int64, error)   { return v.Int() }
func decUint64(v Value) (uint64, error) { return v.Uint() }
func decInt(v Value) (int, error)       { n, err := v.Int(); return int(n), err }
func decInt8(v Value) (int8, error)     { n, err := v.Int(); return int8(n), err }
func decInt16(v Value) (int16, error)   { n, err := v.Int(); return int16(n), err }
func decInt32(v Value) (int32, error)   { n, err := v.Int(); return int32(n), err }
func decUint(v Value) (uint, error)     { n, err := v.Uint(); return uint(n), err }
func decUint8(v Value) (uint8, error)   { n, err := v.Uint(); return uint8(n), err }
func decUint16(v Value) (uint16, error) { n, err := v.Uint(); return uint16(n), err }
func decUint32(v Value) (uint32, error) { n, err := v.Uint(); return uint32(n), err }
