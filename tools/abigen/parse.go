package main

import (
	"errors"
	"go/ast"
	"go/parser"
	"go/token"
	"go/types"
	"sort"
	"strings"
)

type Param struct{ Name, Type string }

type Func struct {
	Name    string
	Doc     string // prose, tags removed
	Auth    string // from "@auth", empty when undocumented
	Public  bool   // from "@public"
	Write   bool   // first parameter is a realm: needs a signed transaction
	Params  []Param
	Results []string
	Skip    string // why it cannot be called from outside, if so
}

type API struct {
	Pkg, Name, Remote, ChainID string
	Funcs                      []Func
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
	api := &API{Pkg: pkg}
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
		case t == "@public":
			fn.Public = true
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
			for i := 0; i < max(1, len(r.Names)); i++ {
				fn.Results = append(fn.Results, types.ExprString(r.Type))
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
