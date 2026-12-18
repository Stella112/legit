# abigen

**Point it at any deployed Gno realm. Get a typed TypeScript SDK, a typed Go SDK, MCP tools for AI agents and Markdown API docs.**

abigen reads a realm's source, either straight from the chain (`vm/qfile`) or from a local folder, and generates everything another developer or an AI agent needs to use it. It was built for [Legit](../../README.md), and every SDK, tool definition and API page in [`generated/`](../../generated) comes from it, regenerated from the live mainnet deployment. It works on any realm: [`generated/example-wugnot`](../../generated/example-wugnot/API.md) is the same output for `gno.land/r/gnoland/wugnot`.

- [Why](#why)
- [Quick start](#quick-start)
- [What you get](#what-you-get)
- [Tags: how a realm tells abigen what is safe](#tags)
- [The TypeScript SDK](#the-typescript-sdk)
- [The Go SDK](#the-go-sdk)
- [MCP tools for AI agents](#mcp-tools-for-ai-agents)
- [API docs](#api-docs)
- [Types and decoding](#types-and-decoding)
- [Command reference](#command-reference)
- [Security model](#security-model)
- [Testing](#testing)
- [Limits](#limits)
- [Files](#files)

## Why

A Gno realm is readable code, but using it from outside means hand-writing `vm/qeval` expressions, parsing results like `(struct{("R10" string),(20000 int64),…} gno.land/r/…/core/v1.Receipt)`, and guessing which functions need coins, how much gas, and who may call them. abigen does that once, from the source, and keeps four outputs consistent:

| Output | For | Highlights |
| --- | --- | --- |
| `sdk.ts` | web apps, bots | typed reads, struct results as interfaces, writes through a connected wallet |
| `sdk.go` + `qeval.go` | Go services | typed reads, `gnoclient` writes, gas from the source, coins refused on non-payable calls |
| `mcp.json` | AI agents | one tool per function; reads return JSON; writes return a command for a person to sign |
| `API.md` | people | every function with its access rule, a ready `gnokey` command and its result types |

## Quick start

Requires Go 1.25 or newer. Reads are free and need no key.

```sh
cd tools/abigen
go run . -pkg gno.land/r/gnoland/wugnot -remote https://rpc.gno.land:443 -out ./out
```

```
gno.land/r/gnoland/wugnot: 3 reads, 5 writes, 0 skipped -> ./out
```

Generate from a local folder instead of the chain (before deploying, or to review a change):

```sh
go run . -dir ../../gno/r/core -pkg gno.land/r/<namespace>/legit/core/v1 -out ./out
```

Regenerate everything Legit ships, from a network (this also copies the core and registry TypeScript SDKs into `bot/sdk`):

```sh
tools/generate.sh mainnet      # or: onyx
tools/generate.sh mainnet source   # read gno/ instead of the chain
```

Run the agent tools:

```sh
node tools/abigen/mcp-server.mjs generated/core/mcp.json generated/registry/mcp.json
```

## What you get

For `gno.land/r/<namespace>/legit/core/v1` on mainnet abigen reports `29 reads, 25 writes, 0 skipped` and writes:

```
generated/core/
  sdk.ts     typed TypeScript client (CoreClient)
  sdk.go     typed Go client (package core)
  qeval.go   the vm/qeval decoder the Go SDK uses (same code abigen is tested with)
  mcp.json   54 MCP tool definitions plus the realm's struct types
  API.md     reads, writes and types, with gnokey commands
```

How it decides what each function is:

- An exported, top-level function is part of the API. `Render` and methods are not.
- A first parameter of type `realm` (`func Pay(cur realm, …)`) makes it a **write**: it changes state and must be signed. Everything else is a **read**: free, no wallet.
- Exported struct types used in read results (and the structs inside them) become typed records.
- Named results (`func Stats(addr address) (sold, clones int, …)`) become an object with those names.
- A function whose parameters cannot be passed from outside the chain (a `func`, a struct, a slice) is listed under **Not callable from outside** and left out of the SDKs and tools.

## Tags

Signatures cannot say who may call a function, whether it takes coins or how much gas it needs, and abigen never guesses. The realm says so in its doc comment:

```go
// Pay settles an invoice on-chain: exact amount, open, unexpired. Funds are forwarded
// to the issuer's active payee in the same transaction.
// @auth anyone
// @payable
func Pay(cur realm, invoiceID string) {
```

```go
// @auth anyone, called directly
// @gas 200_000_000 (measured 168M through a GnoSwap route on Onyx)
func PayInvoice(cur realm, invoiceID, token string, maxIn int64, route string, deadline int64) {
```

| Tag | Meaning | Effect |
| --- | --- | --- |
| `@auth <who>` | who may call it, in words | shown on every SDK method, tool and doc entry |
| `@public` | anyone may call it | shown as "anyone" |
| `@payable` | the call may carry ugnot | the only writes that accept coins: the Go SDK and MCP tools refuse coins on any other write |
| `@gas N` | gas to request (underscores allowed; text after the number is ignored) | used by the TS and Go SDKs, the MCP commands and the docs; default 50,000,000 |

A function with neither `@auth` nor `@public` is labelled **undocumented: read the source before relying on it**. Every Legit function is tagged: the generated docs list none as undocumented, and `go test` fails if a Legit function loses its tag. The older form `@auth anyone; payable` is still read.

## The TypeScript SDK

Uses `@gnolang/gno-js-client`. Reads need no wallet; writes need one and are never signed silently.

```ts
import { CoreClient } from "./generated/core/sdk.ts";

const core = await CoreClient.create();                 // https://rpc.gno.land:443, core/v1 by default

const [receipt, ok] = await core.getReceipt("R1");      // Promise<[Receipt, boolean]>
receipt.Amount;   // 10000n (int64 -> bigint)
receipt.Kind;     // "invoice"

const s = await core.stats("g1…");                      // named results become an object
s.sold; s.clones; s.onTime;                             // numbers

const page = await core.render("receipt/R1");           // the realm's Render page as Markdown
```

Writes take a connected wallet, an options object, and the gas from `@gas`:

```ts
import { GnoWallet } from "@gnolang/gno-js-client";

const core = await CoreClient.create(undefined, wallet);   // wallet: GnoWallet
await core.pay("I1", { funds: 10000 });                     // @payable: PayOptions { funds?, maxDeposit?, gasWanted?, gasFee? }
await core.acceptLine("L1");                                // not payable: TxOptions { maxDeposit?, gasWanted?, gasFee? }
```

Naming: methods are the Go names in lowerCamelCase. A name that clashes with JavaScript or the client (`delete`, `render`, `create`…) gets a trailing underscore. Exported helpers: `parseQEval`, `parseResults` (kept for older callers), one `decodeX` per struct type, and the `PKG_PATH` and `DEFAULT_REMOTE` constants.

Type mapping for results: `int64`/`uint64` → `bigint`, other integers → `number`, `bool` → `boolean`, `string`/`address` → `string`, a realm struct → its interface, anything else → the decoded `Value` tree.

## The Go SDK

Uses `gnoclient`. The package is named after the realm (`core`), and `qeval.go` must sit next to `sdk.go`.

```go
c := core.New(gnoClient)                 // *gnoclient.Client; c.PkgPath defaults to the generated path

r, ok, err := c.GetReceipt("R1")         // r is core.Receipt, ok is bool
st, err := c.Stats("g1…")                // core.StatsResult{Sold, Clones, Paid, …}

res, err := c.Pay(gnoclient.BaseTxCfg{}, caller, std.MustParseCoins("10000ugnot"), "I1")
_, err = c.AcceptLine(cfg, caller, nil, "L1")   // send must be empty: AcceptLine is not @payable
```

- Struct results are real Go structs (addresses as bech32 strings), decoded field by field with errors on missing fields.
- `GasFor(fn)` returns the `@gas` value (or the default) and a fee of 0.001 ugnot per gas. If `cfg.GasWanted` is zero, writes fill both in.
- Non-payable writes return an error before anything is sent if `send` is not empty.
- `Read(want, fn, args...)` and `RenderPage(path)` are there for anything not wrapped.

All six generated Go SDKs (`core`, `registry`, `social`, `bounty`, `swap`, `example-wugnot`) compile and pass `go vet` inside the gno module.

## MCP tools for AI agents

`mcp.json` holds one tool per callable function, named `<realm>_<Function>` (for example `core_GetReceipt`, `core_Pay`), with a JSON Schema for its inputs, MCP annotations (`readOnlyHint`, `destructiveHint`) and the realm's struct types. `mcp-server.mjs` is a dependency-free stdio MCP server for one or more of these files:

```sh
node tools/abigen/mcp-server.mjs generated/core/mcp.json generated/registry/mcp.json generated/social/mcp.json
```

Add it to any MCP client as a stdio server with that command.

**Reads run against the chain and return JSON with field names.** `core_GetReceipt {"id":"R1"}` returns:

```json
[
  { "ID": "R1", "Kind": "invoice", "Settlement": "onchain", "Issuer": "g1mqtev0…", "PayerAddr": "g1674g3…",
    "Amount": 10000, "Denom": "ugnot", "Label": "N100", "Height": 2350572, "Status": "valid", … },
  true
]
```

Integers beyond 2^53 come back as strings so nothing is rounded.

**Writes are never signed or sent.** `core_Pay {"invoiceID":"I1","send":"10000ugnot"}` returns:

```
Not sent. Review this command, then run it with your own key:

gnokey maketx call -pkgpath gno.land/r/…/legit/core/v1 -func Pay -args 'I1' -send 10000ugnot -gas-fee 50000ugnot -gas-wanted 50000000 -broadcast -chainid gnoland-1 -remote https://rpc.gno.land:443 <key>
```

Every argument is checked against its Gno type before it is used, string arguments are shell-quoted, and `send` is accepted only by `@payable` tools (and only as `<digits>ugnot`).

## API docs

`API.md` lists reads, then writes, then struct types, then anything not callable from outside. Each entry has the signature with result types, the description from the source, the access rule, `Payable` and `Gas` lines when they apply, and a ready command:

````md
### Pay

`Pay(invoiceID string)`

Pay settles an invoice on-chain: exact amount, open, unexpired. …

- Access: anyone
- Payable: send ugnot with the call

```sh
gnokey maketx call -pkgpath gno.land/r/…/legit/core/v1 -func Pay -args '<invoiceID>' -send '<amount>ugnot' \
  -gas-fee 50000ugnot -gas-wanted 50000000 -broadcast -chainid gnoland-1 -remote https://rpc.gno.land:443 <key>
```
````

Legit's: [core](../../generated/core/API.md) · [registry](../../generated/registry/API.md) · [social](../../generated/social/API.md) · [bounty](../../generated/bounty/API.md) · [swap](../../generated/swap/API.md).

## Types and decoding

`vm/qeval` prints each result as `(VALUE TYPE)`, one per line: `("text" string)`, `(12 int64)`, `(true bool)`, `(struct{(…),(…)} pkg.Type)`, `(slice[…] []T)`, `(nil *T)`, and on some chains `( string)` for an empty string. abigen's decoder parses this grammar exactly: Go string escapes (`\x`, `\u`, octal), nested structs, slices, nil and empty literals, and types containing brackets or parentheses inside strings.

The same grammar is implemented in Go ([`qeval.go`](qeval.go), shipped verbatim as each Go SDK's `qeval.go`), in the TypeScript SDK prelude, and in [`qeval.mjs`](qeval.mjs) for the MCP server. All three are tested on real Onyx output (a full `Receipt` and `Batch`) plus edge cases, and malformed input is rejected rather than guessed.

## Command reference

```
abigen -pkg <path> [-remote <rpc>] [-chainid <id>] [-dir <folder>] [-out <folder>] [-name <Name>]
```

| Flag | Default | Meaning |
| --- | --- | --- |
| `-pkg` | (required) | realm path, e.g. `gno.land/r/gnoland/wugnot` |
| `-remote` | `https://rpc.gno.land:443` | RPC to read the source from, and the default remote baked into the SDKs |
| `-chainid` | `gnoland-1` | chain id used in generated commands |
| `-dir` | | read `.gno` files from this folder instead of the chain (test files are ignored) |
| `-out` | `./generated` | output folder |
| `-name` | from the path | SDK name; `…/legit/core/v1` becomes `Core` (`CoreClient`, package `core`) |

It prints `<path>: N reads, N writes, N skipped -> <out>` and exits non-zero on any error (no files, a parse error, an RPC error).

## Security model

- **No guessing.** Access rules come only from tags. Untagged functions are marked as such in every output.
- **Reads are free and keyless.** The SDKs, tools and docs separate reads from writes everywhere.
- **Nothing signs on its own.** The TS SDK needs a connected wallet; the Go SDK needs a caller and a signer in `gnoclient`; the MCP server only returns a command for a person to run.
- **Coins only where the realm accepts them.** `@payable` is enforced in the Go SDK and the MCP server, not just documented.
- **Inputs are typed.** MCP arguments are checked against their Gno types; expressions are built from validated literals, and commands are shell-quoted.

## Testing

```sh
cd tools/abigen && go test ./...              # parser, tags, decoders, generators, and Legit's own sources
node --test tools/abigen/qeval.test.mjs       # TS and MCP decoders, the MCP server end to end
```

What they cover:

- parsing: reads vs writes, named results, struct types (including nested), skipped functions, `@auth`/`@public`/`@payable`/`@gas` (and the old `; payable` form);
- every Legit realm is fully tagged, `swap.PayInvoice` needs 200M gas and takes no coins, core's payment functions are payable;
- the decoder on real chain output and on escapes, nil, nesting, slices and malformed input, in Go, TypeScript and the MCP server's JavaScript;
- generators: the Go SDK must pass `go/format`; the TS SDK, MCP schema and docs are checked for the expected methods, types, gas and `send` rules;
- the MCP server over stdio: a non-payable write with coins is refused; a payable write gets `-send`; gas comes from the tool definition.

Also verified outside the tests: the generated Go SDKs compile and pass `go vet` against `gnoclient`; the TS SDK type-checks and powers the Legit Telegram bot; live reads against Onyx returned typed receipts, stats and batches.

## Limits

- **Arguments must be simple values**: strings, integers, addresses, booleans. Functions taking structs, slices or functions are listed but not wrapped.
- **Gas is not estimated.** It is the `@gas` value or 50M. Tag heavy functions.
- **Results of composite types the realm does not declare** (a slice, a type from another package) come back as the raw decoded `Value` tree.
- **Writes are compiled and type-checked, not yet exercised live through the SDKs.** Legit's website signs through its own wallet code; a live SDK write is the next test to add.
- **The decoder exists in three tested copies** (Go, TS, MCP JS), plus a fourth inside Legit's website. Tests guard the three.
- Not published as a standalone module; it lives in this repository.

## Files

| File | What it is |
| --- | --- |
| [`main.go`](main.go) | flags, reading from the chain (`vm/qfile`) or a folder, writing the five outputs |
| [`parse.go`](parse.go) | finds the API: functions, tags, struct types, named results |
| [`gen.go`](gen.go) | the TypeScript, Go, MCP and Markdown generators |
| [`qeval.go`](qeval.go) | the `vm/qeval` decoder and per-type decoders (also shipped into each Go SDK) |
| [`qeval.mjs`](qeval.mjs) | the same decoder for the MCP server |
| [`mcp-server.mjs`](mcp-server.mjs) | stdio MCP server: reads run, writes return a command |
| [`abigen_test.go`](abigen_test.go), [`qeval.test.mjs`](qeval.test.mjs) | tests |
| [`../generate.sh`](../generate.sh) | regenerates every Legit SDK from Onyx or mainnet |
