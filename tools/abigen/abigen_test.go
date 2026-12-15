package main

import (
	"encoding/json"
	"strings"
	"testing"
)

const src = `package x

// Receipt is a record.
type Receipt struct {
	ID     string
	Issuer address
	Amount int64
	Count  int
	Paid   bool
	Inner  Line
	Note   []string
}

type Line struct{ Name string }
type hidden struct{ A int }

// Pay settles an invoice.
// @auth the payer
// @payable
// @gas 200_000_000 (measured)
func Pay(cur realm, id string, delete int64) {}

// Old style tag.
// @auth anyone; payable
func Tip(cur realm) {}

// Set changes a value.
// @auth admin
func Set(cur realm, v string) {}

// Get reads.
// @public
func Get(a, b string, n int) (string, bool) { return "", false }

// Stats counts.
// @public
func Stats(addr address) (sold, clones int, volume int64) { return 0, 0, 0 }

// Find looks up a receipt.
// @public
func Find(id string) (Receipt, bool) { return Receipt{}, false }

func Mystery(to address) int64 { return 0 }
func Hook(f func()) {}
func hidden2() {}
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

func byName(a *API) map[string]Func {
	by := map[string]Func{}
	for _, f := range a.Funcs {
		by[f.Name] = f
	}
	return by
}

func TestParse(t *testing.T) {
	a := parsed(t)
	by := byName(a)
	if len(by) != 8 || a.Name != "X" {
		t.Fatalf("unexpected functions: %v", by)
	}
	if p := by["Pay"]; !p.Write || p.Auth != "the payer" || !p.Payable || p.GasWanted() != 200_000_000 || p.GasFee() != 200_000 || len(p.Params) != 2 || p.Doc != "Pay settles an invoice." {
		t.Errorf("Pay: %+v", p)
	}
	if !by["Tip"].Payable || by["Set"].Payable || by["Set"].GasWanted() != DefaultGas {
		t.Error("payable and default gas")
	}
	if g := by["Get"]; g.Write || !g.Public || len(g.Params) != 3 || len(g.Results) != 2 {
		t.Errorf("Get: %+v", g)
	}
	if s := by["Stats"].Results; len(s) != 3 || s[0] != (Param{"sold", "int"}) || s[2] != (Param{"volume", "int64"}) {
		t.Errorf("named results: %+v", s)
	}
	if m := by["Mystery"]; !strings.HasPrefix(m.Access(), "undocumented") { // never guessed
		t.Errorf("Mystery access: %s", m.Access())
	}
	if by["Hook"].Skip == "" {
		t.Error("function-typed parameters must be skipped")
	}
	if f := a.Types["Receipt"]; len(f) != 7 || f[2] != (Param{"Amount", "int64"}) {
		t.Errorf("Receipt fields: %+v", f)
	}
	if _, ok := a.Types["hidden"]; ok {
		t.Error("unexported types must be skipped")
	}
	if u := usedTypes(a); strings.Join(u, ",") != "Line,Receipt" {
		t.Errorf("used types: %v", u)
	}
}

// Real vm/qeval output from Onyx (core/v2 GetReceipt("R10") and Stats).
const onyxReceipt = `(struct{("R10" string),("invoice" string),("onchain" string),("g1rk82cpgvzezmxau5tg4ha68rpc63pyh6yna06e" .uverse.address),("g1mpn4t9tj96k9up84r6h7x53e0xxxczw56f0mw5" .uverse.address),("" string),(20000 int64),("gno.land/r/gnoland/wugnot.wugnot" string),("N200" string),("64df" string),("9431" string),("oshodi" string),(1879958 int64),("valid" string),("" string),("" string),(1797346672 int64),("gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/swap/v1" string)} gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2.Receipt)
(true bool)`

// The Legit realms carry the tags the generated SDKs rely on.
func TestLegitSources(t *testing.T) {
	load := func(dir string) map[string]Func {
		files, err := readDir("../../gno/r/" + dir)
		if err != nil {
			t.Fatal(err)
		}
		a, err := Parse("gno.land/r/x/"+dir, files)
		if err != nil {
			t.Fatal(err)
		}
		for _, f := range a.Funcs {
			if f.Access() == "undocumented: read the source before relying on it" {
				t.Errorf("%s.%s has no @auth or @public", dir, f.Name)
			}
		}
		return byName(a)
	}
	for _, dir := range []string{"registry", "social", "bounty"} {
		load(dir)
	}
	core, swap := load("core"), load("swap")
	if swap["PayInvoice"].GasWanted() != 200_000_000 || swap["PayInvoice"].Payable {
		t.Error("swap.PayInvoice: needs @gas 200_000_000 and takes no coins")
	}
	for _, f := range []string{"Pay", "Refund", "Repay", "PayLevy"} {
		if !core[f].Payable {
			t.Errorf("core.%s must be payable", f)
		}
	}
	if core["PayFor"].Payable || core["CreateInvoice"].Payable {
		t.Error("PayFor and CreateInvoice take no coins")
	}
}

func TestParseQEval(t *testing.T) {
	vs, err := ParseQEval(onyxReceipt)
	if err != nil {
		t.Fatal(err)
	}
	if len(vs) != 2 || len(vs[0].Fields) != 18 || !strings.HasSuffix(vs[0].Type, "core/v2.Receipt") {
		t.Fatalf("receipt: %+v", vs)
	}
	if n, _ := vs[0].Fields[6].Int(); n != 20000 || vs[0].Fields[3].Str() != "g1rk82cpgvzezmxau5tg4ha68rpc63pyh6yna06e" || vs[0].Fields[5].Str() != "" {
		t.Errorf("fields: %+v", vs[0].Fields[3:7])
	}
	if ok, _ := vs[1].Bool(); !ok {
		t.Error("ok flag")
	}
	// Escapes, an empty literal as Onyx prints it, nil, nesting and slices.
	vs, err = ParseQEval(`("a\"|b\né\x41" string)` + "\n" + `( string)` + "\n" + `(nil *x.T)` + "\n" +
		`(struct{(struct{("n" string)} x.Line),(slice[("p" string),("q" string)] []string)} x.R)` + "\n" + `(-3 int)`)
	if err != nil {
		t.Fatal(err)
	}
	if vs[0].Str() != "a\"|b\néA" || vs[1].Str() != "" || !vs[1].Nil || !vs[2].Nil || vs[2].Type != "*x.T" {
		t.Errorf("literals: %+v", vs[:3])
	}
	if r := vs[3]; r.Fields[0].Fields[0].Str() != "n" || len(r.Fields[1].Fields) != 2 || r.Fields[1].Type != "[]string" {
		t.Errorf("nested: %+v", r)
	}
	if n, _ := vs[4].Int(); n != -3 {
		t.Error("negative int")
	}
	for _, bad := range []string{`("x string)`, `(12)`, `(struct{("a" string) x.R)`, `x`} {
		if _, err := ParseQEval(bad); err == nil {
			t.Errorf("accepted %q", bad)
		}
	}
}

func TestOutputs(t *testing.T) {
	a := parsed(t)
	goSrc, qeval, err := GenGo(a) // format.Source rejects invalid Go
	if err != nil {
		t.Fatal(err, goSrc)
	}
	for _, want := range []string{"type Receipt struct", "Amount int64", "Inner  Line", "Note   Value", "func (c *Client) Find(id string) (r0 Receipt, r1 bool, err error)",
		"type StatsResult struct", "Volume int64", `"Pay": 200000000`, "Set is not payable"} {
		if !strings.Contains(goSrc, want) {
			t.Errorf("Go SDK lacks %q", want)
		}
	}
	if strings.Contains(goSrc, "Pay is not payable") || !strings.HasPrefix(qeval, "// Code generated") || !strings.Contains(qeval, "package x\n") || !strings.Contains(qeval, "func ParseQEval") {
		t.Error("Go payable check or qeval file")
	}
	raw, err := GenMCP(a)
	if err != nil {
		t.Fatal(err)
	}
	var m struct {
		Types map[string][]Param
		Tools []struct {
			Name        string
			Description string
			Annotations map[string]bool
			InputSchema struct{ Properties map[string]any }
			Gno         map[string]any `json:"_gno"`
		}
	}
	if err := json.Unmarshal([]byte(raw), &m); err != nil {
		t.Fatal(err)
	}
	if len(m.Tools) != 7 || len(m.Types["Receipt"]) != 7 {
		t.Fatalf("want 7 tools and the Receipt type, got %d tools", len(m.Tools))
	}
	for _, tool := range m.Tools {
		write := tool.Gno["write"] == true
		if tool.Annotations["readOnlyHint"] == write {
			t.Errorf("%s: wrong readOnlyHint", tool.Name)
		}
		if write && !strings.Contains(tool.Description, "must be signed by a person") {
			t.Error("a write tool must say it needs a signer")
		}
		_, send := tool.InputSchema.Properties["send"]
		if send != (tool.Gno["payable"] == true) {
			t.Errorf("%s: send offered only to payable writes", tool.Name)
		}
		if tool.Name == "x_Pay" && tool.Gno["gas"] != float64(200_000_000) {
			t.Error("gas in MCP")
		}
	}
	ts := GenTS(a)
	for _, want := range []string{"async get(", "delete_: number", "export interface Receipt", "Amount: bigint", "Inner: Line", "Note: Value",
		"Promise<[Receipt, boolean]>", "Promise<{ sold: number; clones: number; volume: bigint }>", "opts: PayOptions = {}", "opts, 200000000)", "set(v: string, opts: TxOptions = {})"} {
		if !strings.Contains(ts, want) {
			t.Errorf("TS SDK lacks %q", want)
		}
	}
	if strings.Contains(ts, "hook(") {
		t.Error("skipped function in TS")
	}
	d := GenDocs(a)
	for _, want := range []string{"-send '<amount>ugnot'", "does not infer authorisation", "-gas-fee 200000ugnot -gas-wanted 200000000", "→ sold int, clones int, volume int64", "### Receipt", "| Amount | int64 |"} {
		if !strings.Contains(d, want) {
			t.Errorf("docs lack %q", want)
		}
	}
	if strings.Count(d, "-send ") != 2 {
		t.Error("only payable writes get -send")
	}
}
