// node --test tools/abigen/qeval.test.mjs   (after tools/generate.sh, which also copies the core SDK into bot/sdk)
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import * as mjs from "./qeval.mjs";
import * as sdk from "../../bot/sdk/core/sdk.ts"; // same file as generated/core, next to its dependencies

const here = (p) => fileURLToPath(new URL(p, import.meta.url));

// Real output from Onyx core/v2 BatchInfo("AMX-2412"): note the "( string)" empty literal.
const BATCH = `(struct{("AMX-2412" string),("medicine" string),("Amoxicillin 500mg (sample)" string),("g1zygcxf2vc0nn0t7wgjdus6c7hl97g8kf3vuwpt" .uverse.address),("g1v2xdhfsjt8my5nk3d084spztxslyj48v546c0h" .uverse.address),(20281231 int),("255f" string),(16 int),(false bool),( string),(1879834 int64)} gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2.Batch)
(true bool)`;

for (const [name, parse] of [["mcp qeval.mjs", mjs.parseQEval], ["generated sdk.ts", sdk.parseQEval]]) {
  test(`${name} decodes structs, escapes and nesting`, () => {
    const [b, ok] = parse(BATCH);
    assert.equal(b.fields.length, 11);
    assert.equal(b.fields[2].lit, "Amoxicillin 500mg (sample)"); // parentheses inside a string
    assert.equal(b.fields[9].lit, "");
    assert.equal(ok.lit, "true");
    const [s, n, r] = parse('("a\\"|b\\n\\u00e9\\x41" string)\n(nil *x.T)\n(struct{(struct{("n" string)} x.L),(slice[("p" string)] []string)} x.R)');
    assert.equal(s.lit, 'a"|b\néA');
    assert.ok(n.nil);
    assert.equal(r.fields[0].fields[0].lit, "n");
    assert.equal(r.fields[1].type, "[]string");
    for (const bad of ['("x string)', "(12)", '(struct{("a" string) x.R)']) assert.throws(() => parse(bad));
  });
}

test("generated decoders give named, typed fields", () => {
  const [b] = sdk.parseQEval(BATCH);
  const batch = sdk.decodeBatch(b);
  assert.equal(batch.Product, "Amoxicillin 500mg (sample)");
  assert.equal(batch.Count, 16);
  assert.equal(batch.Height, 1879834n);
  assert.equal(batch.Recalled, false);
  assert.throws(() => sdk.decodeBatch({ type: "x", lit: "", fields: [] }), /missing value/);
});

// Drives the MCP server over stdio; only write tools are called, so nothing reaches the network.
test("mcp server prepares writes with the right gas and refuses coins on non-payable calls", async () => {
  const srv = spawn(process.execPath, [here("./mcp-server.mjs"), here("../../generated/core/mcp.json"), here("../../generated/swap/mcp.json")]);
  const replies = new Map();
  let buf = "";
  srv.stdout.on("data", (d) => {
    buf += d;
    for (let n; (n = buf.indexOf("\n")) >= 0; buf = buf.slice(n + 1)) {
      const m = JSON.parse(buf.slice(0, n));
      replies.get(m.id)?.(m);
    }
  });
  let died;
  const exited = new Promise((_, rej) => (died = rej));
  let stderr = "";
  srv.stderr.on("data", (d) => (stderr += d));
  srv.on("exit", (code) => died(new Error(`mcp server exited ${code}: ${stderr}`)));
  let id = 0;
  const call = (name, args) =>
    Promise.race([exited, new Promise((res) => {
      replies.set(++id, res);
      srv.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method: "tools/call", params: { name, arguments: args } }) + "\n");
    })]);
  try {
    const args = { invoiceID: "I1", token: "gno.land/r/gnoswap/gns", maxIn: 1, route: "r", deadline: 1 };
    const refused = (await call("swap_PayInvoice", { ...args, send: "5ugnot" })).result;
    assert.ok(refused.isError && /not payable/.test(refused.content[0].text), JSON.stringify(refused));
    const swapGas = JSON.parse(readFileSync(here("../../generated/swap/mcp.json"), "utf8")).tools.find((t) => t.name === "swap_PayInvoice")._gno.gas;
    const ok = (await call("swap_PayInvoice", args)).result;
    assert.match(ok.content[0].text, /^Not sent\./);
    assert.ok(ok.content[0].text.includes(`-gas-fee ${swapGas / 1000}ugnot -gas-wanted ${swapGas} `));
    const pay = (await call("core_Pay", { invoiceID: "I1", send: "1000ugnot" })).result;
    assert.match(pay.content[0].text, /-func Pay -args 'I1' -send 1000ugnot/);
  } finally {
    srv.removeAllListeners("exit");
    srv.kill();
  }
});
