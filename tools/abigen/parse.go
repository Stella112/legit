package main

import (
	"errors"
	"go/ast"
	"go/parser"
	"go/token"
	"go/types"
	"sort"
	"strconv"
	"strings"
)

type Param struct{ Name, Type string }

type Func struct {
	Name    string
	Doc     string // prose, tags removed
	Auth    string // from "@auth", empty when undocumented
	Public  bool   // from "@public"
	Payable bool   // from "@payable" (or "payable" in @auth): the call may carry coins
	Gas     int64  // from "@gas N": gas to request for a write; 0 means the default
	Write   bool   // first parameter is a realm: needs a signed transaction
	Params  []Param
	Results []Param // Name is empty for unnamed results
	Skip    string  // why it cannot be called from outside, if so
}

// DefaultGas is requested for writes without an @gas tag.
const DefaultGas = 50_000_000

// GasWanted is the gas to request for a write.
func (f Func) GasWanted() int64 {
	if f.Gas > 0 {
		return f.Gas
	}
	return DefaultGas
}

// GasFee pays 0.001 ugnot per unit of gas, the price both networks accept.
func (f Func) GasFee() int64 { return max(1, f.GasWanted()/1000) }

type API struct {
	Pkg, Name, Remote, ChainID string
	Funcs                      []Func
	Types                      map[string][]Param // exported struct types: fields in order
}

// Struct returns the fields of a result type declared by this realm, if it is one.
func (a *API) Struct(t string) ([]Param, bool) {
	f, ok := a.Types[t]
	return f, ok
}

var primitives = map[string]bool{
	"string": true, "address": true, "bool": true,
	"int": true, "int8": true, "int16": true, "int32": true, "int64": true,
	"uint": true, "uint8": true, "uint16": true, "uint32": true, "uint64": true,
}

// Parse lists the exported functions. A first parameter of type realm means write;
// anything else is a read. Signatures say nothing about who may call a function, so
// authorisation comes only from @auth and @public tags.
func Parse(pkg string, files map[string]string) (*API, error) {
	if len(files) == 0 {
		return nil, errors.New("no source files")
	}
	api := &API{Pkg: pkg, Types: map[string][]Param{}}
	names := make([]string, 0, len(files))
	for n := range files {
		names = append(names, n)
	}
	sort.Strings(names)
	fset := token.NewFileSet()
	for _, n := range names {
		f, err := parser.ParseFile(fset, n, files[n], parser.ParseComments|parser.SkipObjectResolution)
		if err != nil {
			return nil, err
		}
		for _, d := range f.Decls {
			if gd, ok := d.(*ast.GenDecl); ok && gd.Tok == token.TYPE {
				for _, sp := range gd.Specs {
					ts := sp.(*ast.TypeSpec)
					st, ok := ts.Type.(*ast.StructType)
					if !ok || !ts.Name.IsExported() || ts.TypeParams != nil {
						continue
					}
					var fields []Param
					for _, fl := range st.Fields.List {
						ty := types.ExprString(fl.Type)
						if len(fl.Names) == 0 { // embedded: field named after its type
							fields = append(fields, Param{ty, ty})
						}
						for _, n := range fl.Names {
							fields = append(fields, Param{n.Name, ty})
						}
					}
					api.Types[ts.Name.Name] = fields
				}
				continue
			}
			fd, ok := d.(*ast.FuncDecl)
			if !ok || fd.Recv != nil || !fd.Name.IsExported() || fd.Name.Name == "Render" {
				continue
			}
			api.Funcs = append(api.Funcs, toFunc(fd))
		}
	}
	sort.Slice(api.Funcs, func(i, j int) bool { return api.Funcs[i].Name < api.Funcs[j].Name })
	return api, nil
}

func toFunc(fd *ast.FuncDecl) Func {
	fn := Func{Name: fd.Name.Name}
	var prose []string
	for _, l := range strings.Split(fd.Doc.Text(), "\n") {
		t := strings.TrimSpace(l)
		switch {
		case strings.HasPrefix(t, "@auth "):
			fn.Auth = strings.TrimSpace(t[6:])
			// Older sources wrote "@auth x; payable"; keep reading that form.
			for _, part := range strings.Split(fn.Auth, ";") {
				if strings.TrimSpace(part) == "payable" {
					fn.Payable = true
				}
			}
		case t == "@public":
			fn.Public = true
		case t == "@payable":
			fn.Payable = true
		case strings.HasPrefix(t, "@gas "):
			if w := strings.Fields(t[5:]); len(w) > 0 { // "@gas 200_000_000 (why)"
				fn.Gas, _ = strconv.ParseInt(strings.ReplaceAll(w[0], "_", ""), 10, 64)
			}
		case t != "":
			prose = append(prose, t)
		}
	}
	fn.Doc = strings.Join(prose, " ")
	for _, p := range fd.Type.Params.List {
		ty := types.ExprString(p.Type)
		if len(p.Names) == 0 {
			fn.Params = append(fn.Params, Param{"", ty})
		}
		for _, n := range p.Names {
			fn.Params = append(fn.Params, Param{n.Name, ty})
		}
	}
	if len(fn.Params) > 0 && fn.Params[0].Type == "realm" {
		fn.Write = true
		fn.Params = fn.Params[1:]
	}
	if fd.Type.Results != nil {
		for _, r := range fd.Type.Results.List {
			ty := types.ExprString(r.Type)
			if len(r.Names) == 0 {
				fn.Results = append(fn.Results, Param{"", ty})
			}
			for _, n := range r.Names {
				fn.Results = append(fn.Results, Param{n.Name, ty})
			}
		}
	}
	for _, p := range fn.Params {
		if !primitives[p.Type] {
			fn.Skip = "parameter type " + p.Type + " cannot be passed from outside the chain"
		}
	}
	if fd.Type.TypeParams != nil {
		fn.Skip = "generic function"
	}
	if fn.Payable && !fn.Write {
		fn.Payable = false // a query cannot carry coins
	}
	return fn
}

// Access is the one-line authorisation statement used in every output.
func (f Func) Access() string {
	switch {
	case f.Auth != "":
		return f.Auth
	case f.Public:
		return "anyone"
	}
	return "undocumented: read the source before relying on it"
}
