package main

import (
	_ "embed"
	"encoding/json"
	"fmt"
	"go/format"
	"go/token"
	"sort"
	"strings"
)

//go:embed qeval.go
var qevalSrc string

func lower(s string) string { return strings.ToLower(s[:1]) + s[1:] }
func upper(s string) string { return strings.ToUpper(s[:1]) + s[1:] }

func isInt(t string) bool { return strings.HasPrefix(t, "int") || strings.HasPrefix(t, "uint") }
func is64(t string) bool  { return t == "int64" || t == "uint64" }

func orNone(s string) string {
	if s == "" {
		return "(no description in source)"
	}
	return s
}

// params returns usable parameter names for a target language.
func params(f Func, reserved func(string) bool) []Param {
	out := make([]Param, len(f.Params))
	for i, p := range f.Params {
		n := p.Name
		if n == "" || n == "_" {
			n = fmt.Sprintf("arg%d", i)
		}
		if reserved(n) {
			n += "_"
		}
		out[i] = Param{n, p.Type}
	}
	return out
}

// named reports whether every result has a name, so it can become an object.
func named(rs []Param) bool {
	for _, r := range rs {
		if r.Name == "" || r.Name == "_" {
			return false
		}
	}
	return len(rs) > 1
}

// usedTypes lists the realm's struct types reachable from callable functions' results.
func usedTypes(a *API) []string {
	seen := map[string]bool{}
	var walk func(t string)
	walk = func(t string) {
		fields, ok := a.Struct(t)
		if !ok || seen[t] {
			return
		}
		seen[t] = true
		for _, f := range fields {
			walk(f.Type)
		}
	}
	for _, f := range a.Funcs {
		if f.Skip == "" && !f.Write {
			for _, r := range f.Results {
				walk(r.Type)
			}
		}
	}
	out := make([]string, 0, len(seen))
	for t := range seen {
		out = append(out, t)
	}
	sort.Strings(out)
	return out
}

// ---------- TypeScript ----------

var tsReserved = map[string]bool{"default": true, "delete": true, "function": true, "new": true, "class": true, "var": true,
	"in": true, "this": true, "return": true, "with": true, "enum": true, "export": true, "import": true, "opts": true}

// Method names already used by the generated class.
var tsMethods = map[string]bool{"read": true, "write": true, "render": true, "constructor": true, "create": true, "provider": true, "wallet": true, "pkgPath": true}

func tsIn(t string) string {
	switch {
	case isInt(t):
		return "number | bigint"
	case t == "bool":
		return "boolean"
	}
	return "string"
}

func tsOut(a *API, t string) string {
	switch {
	case is64(t):
		return "bigint"
	case isInt(t):
		return "number"
	case t == "bool":
		return "boolean"
	case t == "string" || t == "address":
		return "string"
	}
	if _, ok := a.Struct(t); ok {
		return t
	}
	return "Value" // anything else comes back as the decoded tree
}

func tsDec(a *API, t, e string) string {
	switch {
	case is64(t):
		return "big(" + e + ")"
	case isInt(t):
		return "num(" + e + ")"
	case t == "bool":
		return "bool(" + e + ")"
	case t == "string" || t == "address":
		return e + ".lit"
	}
	if _, ok := a.Struct(t); ok {
		return "decode" + t + "(" + e + ")"
	}
	return e
}

const tsPrelude = `
/** Options for writes. gasWanted and gasFee default to the values abigen read from @gas. */
export interface TxOptions { maxDeposit?: number; gasWanted?: number | bigint; gasFee?: number }
/** Options for payable writes: funds is the ugnot amount sent with the call. */
export interface PayOptions extends TxOptions { funds?: number }

/** One decoded vm/qeval value. Struct fields and slice elements are in fields, in order. */
export interface Value { type: string; lit: string; fields?: Value[]; nil?: boolean }

type Arg = string | number | bigint | boolean;

const lit = (v: Arg): string => (typeof v === "string" ? JSON.stringify(v) : String(v));

const utf8 = new TextEncoder();

/** Reads a Go-quoted string starting at s[i]; returns the text and the index after the closing quote. */
function goString(s: string, i: number): [string, number] {
  const bytes: number[] = [];
  const simple: Record<string, number> = { a: 7, b: 8, f: 12, n: 10, r: 13, t: 9, v: 11, "\\": 92, '"': 34, "'": 39 };
  for (i++; i < s.length; ) {
    const c = s[i];
    if (c === '"') return [new TextDecoder().decode(new Uint8Array(bytes)), i + 1];
    if (c !== "\\") {
      const cp = s.codePointAt(i)!;
      bytes.push(...utf8.encode(String.fromCodePoint(cp)));
      i += cp > 0xffff ? 2 : 1;
      continue;
    }
    const e = s[i + 1];
    if (e in simple) { bytes.push(simple[e]); i += 2; continue; }
    const hex = { x: 2, u: 4, U: 8 }[e as "x" | "u" | "U"];
    if (hex) {
      const n = parseInt(s.slice(i + 2, i + 2 + hex), 16);
      if (Number.isNaN(n)) throw new Error("qeval: bad escape");
      if (e === "x") bytes.push(n); else bytes.push(...utf8.encode(String.fromCodePoint(n)));
      i += 2 + hex;
      continue;
    }
    if (/[0-7]/.test(e)) { bytes.push(parseInt(s.slice(i + 1, i + 4), 8)); i += 4; continue; }
    throw new Error("qeval: bad escape");
  }
  throw new Error("qeval: unterminated string");
}

/** Parses vm/qeval output such as ("text" string), (12 int64) or (struct{...} pkg.T), one value per result. */
export function parseQEval(s: string): Value[] {
  let i = 0;
  const skip = () => { while (i < s.length && " \t\r\n,".includes(s[i])) i++; };
  const item = (): Value => {
    if (s[i] !== "(") throw new Error("qeval: expected ( at " + i);
    i++;
    const v: Value = { type: "", lit: "" };
    const rest = s.slice(i, i + 7);
    if (s[i] === '"') {
      [v.lit, i] = goString(s, i);
    } else if (rest.startsWith("struct{") || rest.startsWith("slice[") || rest.startsWith("array[")) {
      const open = s.slice(i).search(/[{[]/);
      const close = s[i + open] === "{" ? "}" : "]";
      i += open + 1;
      v.fields = [];
      for (;;) {
        skip();
        if (i >= s.length) throw new Error("qeval: unterminated composite");
        if (s[i] === close) { i++; break; }
        v.fields.push(item());
      }
    } else {
      const end = s.indexOf(" ", i);
      if (end < 0) throw new Error("qeval: missing type");
      v.lit = s.slice(i, end);
      v.nil = v.lit === "" || v.lit === "nil";
      i = end;
    }
    if (s[i] !== " ") throw new Error("qeval: expected space at " + i);
    const start = ++i;
    for (let depth = 0; i < s.length; i++) {
      const c = s[i];
      if ("([{".includes(c)) depth++;
      else if ("]}".includes(c)) depth--;
      else if (c === ")") {
        if (depth === 0) { v.type = s.slice(start, i++); return v; }
        depth--;
      }
    }
    throw new Error("qeval: unterminated value");
  };
  const out: Value[] = [];
  for (skip(); i < s.length; skip()) out.push(item());
  return out;
}

const num = (v: Value): number => (v.nil ? 0 : Number(v.lit));
const big = (v: Value): bigint => (v.nil ? 0n : BigInt(v.lit));
const bool = (v: Value): boolean => v.lit === "true";
function at(vs: Value[] | undefined, i: number, what: string): Value {
  const v = vs?.[i];
  if (!v) throw new Error("qeval: " + what + " is missing value " + i);
  return v;
}

/** Primitive values as JS values, anything else as its Value tree. Kept for callers of earlier versions. */
export function parseResults(raw: string): unknown[] {
  return parseQEval(raw).map((v) => {
    if (v.fields) return v;
    if (v.type === "bool") return bool(v);
    if (v.type === "int64" || v.type === "uint64") return big(v);
    if (/^u?int/.test(v.type)) return num(v);
    return v.lit;
  });
}
`

const tsClient = `
/** Reads are free and need no wallet. Writes need a connected wallet and are never signed automatically. */
export class %[1]sClient {
  readonly provider: GnoJSONRPCProvider;
  readonly wallet?: GnoWallet;
  readonly pkgPath: string;
  private constructor(provider: GnoJSONRPCProvider, wallet: GnoWallet | undefined, pkgPath: string) {
    this.provider = provider;
    this.wallet = wallet;
    this.pkgPath = pkgPath;
    wallet?.connect(provider);
  }

  static async create(remote: string = DEFAULT_REMOTE, wallet?: GnoWallet, pkgPath: string = PKG_PATH): Promise<%[1]sClient> {
    return new %[1]sClient(await GnoJSONRPCProvider.create(remote), wallet, pkgPath);
  }

  private async read(fn: string, args: Arg[]): Promise<Value[]> {
    return parseQEval(await this.provider.evaluateExpression(this.pkgPath, fn + "(" + args.map(lit).join(",") + ")"));
  }

  private async write(fn: string, args: Arg[], opts: PayOptions, gas: number) {
    if (!this.wallet) throw new Error(fn + " is a write: connect a wallet to sign it");
    const coins = (n?: number) => (n ? new Map([["ugnot", n]]) : undefined);
    const wanted = BigInt(opts.gasWanted ?? gas);
    const fee = { gas_wanted: wanted, gas_fee: (opts.gasFee ?? Math.max(1, Number(wanted / 1000n))) + "ugnot" };
    return this.wallet.callMethod(this.pkgPath, fn, args.map(String), TransactionEndpoint.BROADCAST_TX_COMMIT, coins(opts.funds), coins(opts.maxDeposit), fee);
  }

  /** The realm's Render page as Markdown. */
  render(path = ""): Promise<string> {
    return this.provider.getRenderOutput(this.pkgPath, path);
  }
`

func GenTS(a *API) string {
	var b strings.Builder
	fmt.Fprintf(&b, "// Code generated by abigen from %s. DO NOT EDIT.\n", a.Pkg)
	b.WriteString("import { GnoJSONRPCProvider, type GnoWallet } from \"@gnolang/gno-js-client\";\n" +
		"import { TransactionEndpoint } from \"@gnolang/tm2-js-client\";\n\n")
	fmt.Fprintf(&b, "export const PKG_PATH = %q;\nexport const DEFAULT_REMOTE = %q;\n", a.Pkg, a.Remote)
	b.WriteString(tsPrelude)
	clean := func(s string) string { return strings.ReplaceAll(s, "*/", "* /") }
	for _, t := range usedTypes(a) {
		fields, _ := a.Struct(t)
		fmt.Fprintf(&b, "\n/** %s as declared in the realm. */\nexport interface %s {\n", t, t)
		for _, f := range fields {
			fmt.Fprintf(&b, "  %s: %s;\n", f.Name, tsOut(a, f.Type))
		}
		fmt.Fprintf(&b, "}\n\nexport function decode%s(v: Value): %s {\n  const f = (i: number) => at(v.fields, i, %q);\n  return {\n", t, t, t)
		for i, f := range fields {
			fmt.Fprintf(&b, "    %s: %s,\n", f.Name, tsDec(a, f.Type, fmt.Sprintf("f(%d)", i)))
		}
		b.WriteString("  };\n}\n")
	}
	fmt.Fprintf(&b, tsClient, a.Name)
	for _, f := range a.Funcs {
		if f.Skip != "" {
			continue
		}
		name := lower(f.Name)
		if tsMethods[name] {
			name += "_"
		}
		var sig, args []string
		for _, p := range params(f, func(s string) bool { return tsReserved[s] }) {
			sig = append(sig, p.Name+": "+tsIn(p.Type))
			args = append(args, p.Name)
		}
		access := f.Access()
		if f.Payable {
			access += ". Payable: pass funds in ugnot"
		}
		fmt.Fprintf(&b, "\n  /**\n   * %s\n   * Access: %s\n   */\n", clean(orNone(f.Doc)), clean(access))
		list := "[" + strings.Join(args, ", ") + "]"
		if f.Write {
			opt := "TxOptions"
			if f.Payable {
				opt = "PayOptions"
			}
			sig = append(sig, "opts: "+opt+" = {}")
			fmt.Fprintf(&b, "  %s(%s) {\n    return this.write(%q, %s, opts, %d);\n  }\n", name, strings.Join(sig, ", "), f.Name, list, f.GasWanted())
			continue
		}
		var ret, body string
		dec := func(i int) string { return tsDec(a, f.Results[i].Type, fmt.Sprintf("at(r, %d, %q)", i, f.Name)) }
		switch n := len(f.Results); {
		case n == 0:
			ret, body = "void", "await this.read(%q, %s);"
		case n == 1:
			ret, body = tsOut(a, f.Results[0].Type), "const r = await this.read(%q, %s);\n    return "+dec(0)+";"
		case named(f.Results):
			var ts, vs []string
			for i, r := range f.Results {
				ts = append(ts, r.Name+": "+tsOut(a, r.Type))
				vs = append(vs, r.Name+": "+dec(i))
			}
			ret = "{ " + strings.Join(ts, "; ") + " }"
			body = "const r = await this.read(%q, %s);\n    return { " + strings.Join(vs, ", ") + " };"
		default:
			var ts, vs []string
			for i, r := range f.Results {
				ts = append(ts, tsOut(a, r.Type))
				vs = append(vs, dec(i))
			}
			ret = "[" + strings.Join(ts, ", ") + "]"
			body = "const r = await this.read(%q, %s);\n    return [" + strings.Join(vs, ", ") + "];"
		}
		fmt.Fprintf(&b, "  async %s(%s): Promise<%s> {\n    "+body+"\n  }\n", name, strings.Join(sig, ", "), ret, f.Name, list)
	}
	b.WriteString("}\n")
	return b.String()
}

// ---------- Go ----------

const goPrelude = `
import (
	"fmt"
	"strings"

	"github.com/gnolang/gno/gno.land/pkg/gnoclient"
	"github.com/gnolang/gno/gno.land/pkg/sdk/vm"
	ctypes "github.com/gnolang/gno/tm2/pkg/bft/rpc/core/types"
	"github.com/gnolang/gno/tm2/pkg/crypto"
	"github.com/gnolang/gno/tm2/pkg/std"
)

const defaultPkgPath = %q

// Client wraps a gnoclient.Client. Reads need no signer; writes fail without one.
type Client struct {
	Gno     *gnoclient.Client
	PkgPath string
}

func New(c *gnoclient.Client) *Client { return &Client{Gno: c, PkgPath: defaultPkgPath} }

// Read evaluates fn(args...) and returns the decoded values, at least want of them.
func (c *Client) Read(want int, fn string, args ...any) ([]Value, error) {
	lits := make([]string, len(args))
	for i, a := range args {
		if s, ok := a.(string); ok {
			lits[i] = fmt.Sprintf("%%q", s)
		} else {
			lits[i] = fmt.Sprint(a)
		}
	}
	out, _, err := c.Gno.QEval(c.PkgPath, fn+"("+strings.Join(lits, ",")+")")
	if err != nil {
		return nil, err
	}
	vals, err := ParseQEval(out)
	if err == nil && len(vals) < want {
		err = fmt.Errorf("%%s returned %%d values, want %%d", fn, len(vals), want)
	}
	return vals, err
}

// GasFor returns the gas abigen read from the function's @gas tag, or the default.
func GasFor(fn string) (wanted, fee int64) {
	if g, ok := gas[fn]; ok {
		return g, max(1, g/1000)
	}
	return %d, %d
}

func (c *Client) write(cfg gnoclient.BaseTxCfg, caller crypto.Address, send std.Coins, fn string, args ...any) (*ctypes.ResultBroadcastTxCommit, error) {
	strs := make([]string, len(args))
	for i, a := range args {
		strs[i] = fmt.Sprint(a)
	}
	if cfg.GasWanted == 0 {
		w, f := GasFor(fn)
		cfg.GasWanted, cfg.GasFee = w, fmt.Sprintf("%%dugnot", f)
	}
	return c.Gno.Call(cfg, vm.NewMsgCall(caller, send, c.PkgPath, fn, strs))
}

// RenderPage returns the realm's Render output for a path.
func (c *Client) RenderPage(path string) (string, error) {
	out, _, err := c.Gno.Render(c.PkgPath, path)
	return out, err
}
`

var goTypes = map[string]string{"string": "string", "address": "string", "bool": "bool",
	"int": "int", "int8": "int8", "int16": "int16", "int32": "int32", "int64": "int64",
	"uint": "uint", "uint8": "uint8", "uint16": "uint16", "uint32": "uint32", "uint64": "uint64"}

// goType maps a Gno result type to its Go type and decoder function.
func goType(a *API, t string) (ty, dec string) {
	if g, ok := goTypes[t]; ok {
		d := "dec" + upper(g)
		if g == "string" {
			d = "decString"
		}
		return g, d
	}
	if _, ok := a.Struct(t); ok {
		return t, "decode" + t
	}
	return "Value", "decValue"
}

// goExported makes a result name usable as an exported Go field.
func goExported(n string) string { return upper(n) }

func GenGo(a *API) (sdk, qeval string, err error) {
	var b strings.Builder
	pkgName := strings.ToLower(a.Name)
	fmt.Fprintf(&b, "// Code generated by abigen from %s. DO NOT EDIT.\n\n// Package %s calls %s through gnoclient.\npackage %s\n", a.Pkg, pkgName, a.Pkg, pkgName)
	fmt.Fprintf(&b, goPrelude, a.Pkg, int64(DefaultGas), int64(DefaultGas/1000))
	b.WriteString("\n// gas holds @gas tags from the source.\nvar gas = map[string]int64{")
	for _, f := range a.Funcs {
		if f.Write && f.Gas > 0 && f.Skip == "" {
			fmt.Fprintf(&b, "%q: %d,", f.Name, f.Gas)
		}
	}
	b.WriteString("}\n")
	for _, t := range usedTypes(a) {
		fields, _ := a.Struct(t)
		fmt.Fprintf(&b, "\n// %s as declared in the realm. Addresses are bech32 strings.\ntype %s struct {\n", t, t)
		for _, f := range fields {
			ty, _ := goType(a, f.Type)
			fmt.Fprintf(&b, "\t%s %s\n", f.Name, ty)
		}
		fmt.Fprintf(&b, "}\n\nfunc decode%s(v Value) (out %s, err error) {\n\tif len(v.Fields) < %d {\n\t\treturn out, fmt.Errorf(\"%s: got %%d fields, want %d\", len(v.Fields))\n\t}\n", t, t, len(fields), t, len(fields))
		for i, f := range fields {
			_, dec := goType(a, f.Type)
			fmt.Fprintf(&b, "\tif out.%s, err = %s(v.Fields[%d]); err != nil {\n\t\treturn\n\t}\n", f.Name, dec, i)
		}
		b.WriteString("\treturn\n}\n")
	}
	used := map[string]bool{"c": true, "cfg": true, "caller": true, "send": true, "string": true, "error": true,
		"gnoclient": true, "crypto": true, "std": true, "ctypes": true, "vals": true, "err": true, "out": true}
	for _, f := range a.Funcs {
		if f.Skip != "" {
			continue
		}
		sig, args := "", ""
		for _, p := range params(f, func(s string) bool { return used[s] || token.IsKeyword(s) || primitives[s] }) {
			ty := p.Type
			if ty == "address" {
				ty = "string"
			}
			sig += ", " + p.Name + " " + ty
			args += ", " + p.Name
		}
		access := f.Access()
		if f.Payable {
			access += ". Payable: attach coins in send"
		}
		fmt.Fprintf(&b, "\n// %s: %s\n// Access: %s\n", f.Name, orNone(f.Doc), access)
		if f.Write {
			fmt.Fprintf(&b, "func (c *Client) %s(cfg gnoclient.BaseTxCfg, caller crypto.Address, send std.Coins%s) (*ctypes.ResultBroadcastTxCommit, error) {\n", f.Name, sig)
			if !f.Payable {
				fmt.Fprintf(&b, "\tif !send.IsZero() {\n\t\treturn nil, fmt.Errorf(\"%s is not payable: send no coins\")\n\t}\n", f.Name)
			}
			fmt.Fprintf(&b, "\treturn c.write(cfg, caller, send, %q%s)\n}\n", f.Name, args)
			continue
		}
		n := len(f.Results)
		call := fmt.Sprintf("\tvals, err := c.Read(%d, %q%s)\n\tif err != nil {\n\t\treturn\n\t}\n", n, f.Name, args)
		switch {
		case n == 0:
			fmt.Fprintf(&b, "func (c *Client) %s(%s) error {\n\t_, err := c.Read(0, %q%s)\n\treturn err\n}\n", f.Name, strings.TrimPrefix(sig, ", "), f.Name, args)
		case named(f.Results):
			rt := f.Name + "Result"
			fmt.Fprintf(&b, "type %s struct {\n", rt)
			for _, r := range f.Results {
				ty, _ := goType(a, r.Type)
				fmt.Fprintf(&b, "\t%s %s\n", goExported(r.Name), ty)
			}
			fmt.Fprintf(&b, "}\n\nfunc (c *Client) %s(%s) (out %s, err error) {\n%s", f.Name, strings.TrimPrefix(sig, ", "), rt, call)
			for i, r := range f.Results {
				_, dec := goType(a, r.Type)
				fmt.Fprintf(&b, "\tif out.%s, err = %s(vals[%d]); err != nil {\n\t\treturn\n\t}\n", goExported(r.Name), dec, i)
			}
			b.WriteString("\treturn\n}\n")
		default:
			var outs []string
			for i, r := range f.Results {
				ty, _ := goType(a, r.Type)
				outs = append(outs, fmt.Sprintf("r%d %s", i, ty))
			}
			fmt.Fprintf(&b, "func (c *Client) %s(%s) (%s, err error) {\n%s", f.Name, strings.TrimPrefix(sig, ", "), strings.Join(outs, ", "), call)
			for i, r := range f.Results {
				_, dec := goType(a, r.Type)
				fmt.Fprintf(&b, "\tif r%d, err = %s(vals[%d]); err != nil {\n\t\treturn\n\t}\n", i, dec, i)
			}
			b.WriteString("\treturn\n}\n")
		}
	}
	src, err := format.Source([]byte(b.String()))
	if err != nil {
		return b.String(), "", err
	}
	q := qevalSrc[strings.Index(qevalSrc, "\nimport"):]
	qeval = fmt.Sprintf("// Code generated by abigen. DO NOT EDIT.\n\npackage %s\n%s", pkgName, q)
	return string(src), qeval, nil
}

// ---------- MCP ----------

type mcpTool struct {
	Name        string         `json:"name"`
	Description string         `json:"description"`
	InputSchema map[string]any `json:"inputSchema"`
	Annotations map[string]any `json:"annotations"`
	Gno         map[string]any `json:"_gno"`
}

func GenMCP(a *API) (string, error) {
	tools := []mcpTool{}
	for _, f := range a.Funcs {
		if f.Skip != "" {
			continue
		}
		props, req := map[string]any{}, []string{}
		ps := params(f, func(s string) bool { return s == "send" })
		for _, p := range ps {
			ty := "string"
			if isInt(p.Type) {
				ty = "integer"
			} else if p.Type == "bool" {
				ty = "boolean"
			}
			props[p.Name] = map[string]any{"type": ty, "description": "Gno " + p.Type}
			req = append(req, p.Name)
		}
		desc := orNone(f.Doc) + " Access: " + f.Access() + "."
		gno := map[string]any{"func": f.Name, "write": f.Write, "params": ps}
		if f.Write {
			desc += " WRITE: changes chain state and must be signed by a person. This tool only prepares the transaction."
			gno["payable"], gno["gas"] = f.Payable, f.GasWanted()
			if f.Payable {
				props["send"] = map[string]any{"type": "string", "pattern": "^[0-9]+ugnot$", "description": "coins to attach, e.g. 1000ugnot"}
			}
		} else {
			gno["results"] = f.Results
		}
		tools = append(tools, mcpTool{
			Name: strings.ToLower(a.Name) + "_" + f.Name, Description: desc,
			InputSchema: map[string]any{"type": "object", "properties": props, "required": req, "additionalProperties": false},
			Annotations: map[string]any{"readOnlyHint": !f.Write, "destructiveHint": f.Write, "openWorldHint": true},
			Gno:         gno,
		})
	}
	types := map[string][]Param{}
	for _, t := range usedTypes(a) {
		types[t] = a.Types[t]
	}
	out, err := json.MarshalIndent(map[string]any{"pkgPath": a.Pkg, "remote": a.Remote, "chainId": a.ChainID, "types": types, "tools": tools}, "", "  ")
	return string(out) + "\n", err
}

// ---------- Docs ----------

func resultSig(rs []Param) string {
	var out []string
	for _, r := range rs {
		if r.Name != "" {
			out = append(out, r.Name+" "+r.Type)
		} else {
			out = append(out, r.Type)
		}
	}
	return strings.Join(out, ", ")
}

func GenDocs(a *API) string {
	var b strings.Builder
	fmt.Fprintf(&b, "# %s API\n\n_Generated by abigen from `%s`. Do not edit._\n\n", a.Name, a.Pkg)
	b.WriteString("Access notes come from `@auth` and `@public` comments in the source, coins from `@payable` and gas from `@gas`. abigen does not infer authorisation from signatures, so read the source of undocumented functions before relying on them.\n")
	section := func(title string, write bool) {
		fmt.Fprintf(&b, "\n## %s\n", title)
		for _, f := range a.Funcs {
			if f.Write != write || f.Skip != "" {
				continue
			}
			var sig, eval []string
			call := ""
			for _, p := range params(f, func(string) bool { return false }) {
				sig = append(sig, p.Name+" "+p.Type)
				call += fmt.Sprintf(" -args '<%s>'", p.Name)
				if isInt(p.Type) || p.Type == "bool" {
					eval = append(eval, "<"+p.Name+">")
				} else {
					eval = append(eval, `"<`+p.Name+`>"`)
				}
			}
			fmt.Fprintf(&b, "\n### %s\n\n`%s(%s)", f.Name, f.Name, strings.Join(sig, ", "))
			if len(f.Results) > 0 {
				b.WriteString(" → " + resultSig(f.Results))
			}
			fmt.Fprintf(&b, "`\n\n%s\n\n- Access: %s\n", orNone(f.Doc), f.Access())
			if write {
				if f.Payable {
					b.WriteString("- Payable: send ugnot with the call\n")
					call += " -send '<amount>ugnot'"
				}
				if f.Gas > 0 {
					fmt.Fprintf(&b, "- Gas: %d (from `@gas`)\n", f.Gas)
				}
				fmt.Fprintf(&b, "\n```sh\ngnokey maketx call -pkgpath %s -func %s%s \\\n  -gas-fee %dugnot -gas-wanted %d -broadcast -chainid %s -remote %s <key>\n```\n", a.Pkg, f.Name, call, f.GasFee(), f.GasWanted(), a.ChainID, a.Remote)
			} else {
				fmt.Fprintf(&b, "\n```sh\ngnokey query vm/qeval -data '%s.%s(%s)' -remote %s\n```\n", a.Pkg, f.Name, strings.Join(eval, ","), a.Remote)
			}
		}
	}
	section("Reads (free, no wallet)", false)
	section("Writes (need a signer)", true)
	if ts := usedTypes(a); len(ts) > 0 {
		b.WriteString("\n## Types\n\nStruct results come back in this field order. The SDKs decode them into these shapes.\n")
		for _, t := range ts {
			fmt.Fprintf(&b, "\n### %s\n\n| Field | Type |\n| --- | --- |\n", t)
			for _, f := range a.Types[t] {
				fmt.Fprintf(&b, "| %s | %s |\n", f.Name, f.Type)
			}
		}
	}
	skipped := ""
	for _, f := range a.Funcs {
		if f.Skip != "" {
			skipped += fmt.Sprintf("- `%s`: %s\n", f.Name, f.Skip)
		}
	}
	if skipped != "" {
		b.WriteString("\n## Not callable from outside\n\n" + skipped)
	}
	return b.String()
}
