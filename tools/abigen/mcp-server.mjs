#!/usr/bin/env node
// MCP stdio server for abigen output. Reads run against the chain and come back as JSON
// with named fields. Writes are never signed or sent: the tool returns the gnokey
// command for a person to review and run.
//
//   node mcp-server.mjs generated/core/mcp.json [more/mcp.json ...]
import { readFileSync } from "node:fs";
import { createInterface } from "node:readline";
import { parseQEval } from "./qeval.mjs";

const tools = new Map();
for (const file of process.argv.slice(2)) {
  const spec = JSON.parse(readFileSync(file, "utf8"));
  for (const t of spec.tools) tools.set(t.name, { ...t, spec });
}
if (tools.size === 0) {
  console.error("usage: node mcp-server.mjs <mcp.json> ...");
  process.exit(2);
}

const isInt = (t) => /^u?int/.test(t);

// Turns a decoded value into JSON using the Gno type: structs get their field names,
// integers stay exact (strings when beyond 2^53).
function toJSON(v, type, types) {
  if (type === "bool") return v.lit === "true";
  if (isInt(type)) {
    const n = BigInt(v.nil ? 0 : v.lit);
    return n >= BigInt(Number.MIN_SAFE_INTEGER) && n <= BigInt(Number.MAX_SAFE_INTEGER) ? Number(n) : String(n);
  }
  if (type === "string" || type === "address") return v.lit;
  const fields = types?.[type];
  if (fields && v.fields) return Object.fromEntries(fields.map((f, i) => [f.Name, v.fields[i] ? toJSON(v.fields[i], f.Type, types) : null]));
  if (v.fields) return v.fields.map((f) => toJSON(f, f.type, types));
  return v.nil ? null : v.lit;
}
const shellQuote = (s) => `'${s.replaceAll("'", `'\\''`)}'`;

// Every argument is checked against its Gno type, so input cannot change the expression.
function check(p, v) {
  if (isInt(p.Type)) {
    if (!/^-?\d+$/.test(String(v))) throw new Error(`${p.Name} must be an integer`);
    return String(v);
  }
  if (p.Type === "bool") {
    if (typeof v !== "boolean") throw new Error(`${p.Name} must be true or false`);
    return String(v);
  }
  if (typeof v !== "string") throw new Error(`${p.Name} must be a string`);
  return v;
}

async function call(name, args = {}) {
  const t = tools.get(name);
  if (!t) throw new Error(`unknown tool ${name}`);
  const { pkgPath, remote, chainId } = t.spec;
  const { func, write, params, payable, gas, results = [] } = t._gno;
  const vals = params.map((p) => check(p, args[p.Name]));
  if (write) {
    if (args.send !== undefined && !payable) throw new Error(`${func} is not payable: send no coins`);
    if (args.send !== undefined && !/^\d+ugnot$/.test(args.send)) throw new Error("send must look like 1000ugnot");
    const argv = vals.map((v) => ` -args ${shellQuote(v)}`).join("");
    const send = args.send ? ` -send ${args.send}` : "";
    const wanted = gas ?? 50_000_000;
    return `Not sent. Review this command, then run it with your own key:\n\ngnokey maketx call -pkgpath ${pkgPath} -func ${func}${argv}${send} -gas-fee ${Math.max(1, Math.floor(wanted / 1000))}ugnot -gas-wanted ${wanted} -broadcast -chainid ${chainId} -remote ${remote} <key>`;
  }
  const lits = vals.map((v, i) => (isInt(params[i].Type) || params[i].Type === "bool" ? v : JSON.stringify(v)));
  const data = Buffer.from(`${pkgPath}.${func}(${lits.join(",")})`).toString("base64");
  const res = await fetch(remote, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "abci_query", params: { path: "vm/qeval", data, height: "0", prove: false } }),
    signal: AbortSignal.timeout(30_000),
  });
  const base = (await res.json()).result?.response?.ResponseBase;
  if (!base || base.Error) throw new Error(`query failed: ${(base?.Log ?? "no response").split("\n")[0]}`);
  const raw = Buffer.from(base.Data ?? "", "base64").toString("utf8");
  let decoded;
  try {
    decoded = parseQEval(raw);
  } catch {
    return raw; // unknown format: hand back the chain's text unchanged
  }
  const types = t.spec.types;
  const out = decoded.map((v, i) => toJSON(v, results[i]?.Type ?? v.type, types));
  const named = results.length > 1 && results.every((r) => r.Name && r.Name !== "_");
  const value = named ? Object.fromEntries(results.map((r, i) => [r.Name, out[i]])) : out.length === 1 ? out[0] : out;
  return JSON.stringify(value, null, 2);
}

const reply = (m) => process.stdout.write(JSON.stringify({ jsonrpc: "2.0", ...m }) + "\n");

createInterface({ input: process.stdin }).on("line", async (line) => {
  let m;
  try {
    m = JSON.parse(line);
  } catch {
    return reply({ id: null, error: { code: -32700, message: "parse error" } });
  }
  if (m.id === undefined) return; // notification
  switch (m.method) {
    case "initialize":
      return reply({ id: m.id, result: { protocolVersion: m.params?.protocolVersion ?? "2025-06-18", capabilities: { tools: {} }, serverInfo: { name: "abigen", version: "2.0.0" } } });
    case "ping":
      return reply({ id: m.id, result: {} });
    case "tools/list":
      return reply({ id: m.id, result: { tools: [...tools.values()].map(({ name, description, inputSchema, annotations }) => ({ name, description, inputSchema, annotations })) } });
    case "tools/call":
      try {
        return reply({ id: m.id, result: { content: [{ type: "text", text: await call(m.params?.name, m.params?.arguments) }] } });
      } catch (e) {
        return reply({ id: m.id, result: { isError: true, content: [{ type: "text", text: e.message }] } });
      }
  }
  reply({ id: m.id, error: { code: -32601, message: "method not found" } });
});
