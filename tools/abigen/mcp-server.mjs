#!/usr/bin/env node
// MCP stdio server for abigen output. Reads run against the chain. Writes are never
// signed or sent: the tool returns the gnokey command for a person to review and run.
//
//   node mcp-server.mjs generated/core/mcp.json [more/mcp.json ...]
import { readFileSync } from "node:fs";
import { createInterface } from "node:readline";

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
  const { func, write, params } = t._gno;
  const vals = params.map((p) => check(p, args[p.Name]));
  if (write) {
    if (args.send !== undefined && !/^\d+ugnot$/.test(args.send)) throw new Error("send must look like 1000ugnot");
    const argv = vals.map((v) => ` -args ${shellQuote(v)}`).join("");
    const send = args.send ? ` -send ${args.send}` : "";
    return `Not sent. Review this command, then run it with your own key:\n\ngnokey maketx call -pkgpath ${pkgPath} -func ${func}${argv}${send} -gas-fee 50000ugnot -gas-wanted 50000000 -broadcast -chainid ${chainId} -remote ${remote} <key>`;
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
  return Buffer.from(base.Data ?? "", "base64").toString("utf8");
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
      return reply({ id: m.id, result: { protocolVersion: m.params?.protocolVersion ?? "2025-06-18", capabilities: { tools: {} }, serverInfo: { name: "abigen", version: "1.0.0" } } });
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
