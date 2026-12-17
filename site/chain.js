// Shared by every Legit page: network config and read-only chain queries.
// Plain browser JavaScript, no dependencies. Reads are free vm/qeval and vm/qrender
// queries to a public Gno RPC node; nothing here can sign or send a transaction.
"use strict";

const NS = "g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m";
const NETWORKS = {
  onyx: {
    label: "Onyx testnet", rpc: "https://rpc.onyx.testnets.gno.land", web: "https://onyx.testnets.gno.land",
    core: `gno.land/r/${NS}/legit/core/v2`,
    // Sample data. Both codes are already public on Onyx: pack 0 was revealed by a
    // bounty claim and pack 1 by a review. No other pack's code is published.
    samples: {
      "0": { qr: "LEGIT:AMX-2412:0:c52e4efcd61c8f7a0f34627f7636e76a8a90d1eabe1716837f131692f4ee478f:26313c3d4e72f7649e2b896422b2a8645802a0242c3f5269fc7ac84f367ed125f56162d79acfa83c16e7f4e0af6180341d1b1d11db70aa01927d993f4ec1f94b102e92a2540ea196a1ddadd5b3bde1c6d91bbb8f21905cd1b9aba70b042f6725a354a5ad8322269c1e33abfe4cabf7670447e4f4a1839cc943023efd5575b159", code: "RNESXFRB3T" },
      "1": { qr: "LEGIT:AMX-2412:1:e3a5f03a383d4b878071bcc91116f7779645f050eda747fadc02305f9afaa58f:2005256c7ee86bd70c4cd0a294e22d0f63899b7e51fbeabc5c9d708279dacfbaf56162d79acfa83c16e7f4e0af6180341d1b1d11db70aa01927d993f4ec1f94b102e92a2540ea196a1ddadd5b3bde1c6d91bbb8f21905cd1b9aba70b042f6725a354a5ad8322269c1e33abfe4cabf7670447e4f4a1839cc943023efd5575b159", code: "V79MF9U9ZH" },
    },
    seller: "g1rk82cpgvzezmxau5tg4ha68rpc63pyh6yna06e",
    receipt: "R10", // the invoice paid in GNS through GnoSwap
    demo: { batch: "AMX-2412", invoice: "I2", invoiceNote: "paid in GNS through GnoSwap", line: "L1" },
    zones: ["oshodi", "kano"],
  },
  mainnet: {
    label: "Gno.land mainnet", rpc: "https://rpc.gno.land", web: "https://gno.land",
    core: `gno.land/r/${NS}/legit/core/v1`,
    // Sample data from the mainnet test run. This pack's code is public: a review revealed it.
    samples: { "1": { qr: "LEGIT:LGT-MAIN-01:0:7df4bd23a099a54db8a701a3fd17edde4f5c426ec3fdb0a5f41e4a7899604a37:109974b04609308449ace01195e9308a143042f3189ffc3976616606f88e9a9e9e1fd78d6caea4fea56830182bbbcffc012f3799e568e95e34977a3e70a59e74", code: "6K56VTAJG8" } },
    seller: "g1jjdkc9fr86egd3fvgzenug3ch659z4gjvgcq98",
    receipt: "R1", // an invoice paid through the website, see docs/WALLET_EVIDENCE.md
    demo: { batch: "LGT-MAIN-01", invoice: "I1", invoiceNote: "paid through the website wallet flow", line: "L1" },
    zones: ["oshodi"],
  },
};
// Mainnet by default; ?net=onyx shows the larger testnet demo.
const DEFAULT_NET = "mainnet";

const params = new URLSearchParams(location.search);
const net = NETWORKS[params.get("net")] || NETWORKS[DEFAULT_NET];
const $ = (id) => document.getElementById(id);
/** Package path of a Legit realm on this network, e.g. pkg("social") or pkg("core"). */
const pkg = (name) => name === "core" ? net.core : `gno.land/r/${NS}/legit/${name}/v1`;
const webPath = (p) => `${net.web}/${p.replace(/^gno\.land\//, "")}`;

function b64(s) {
  return btoa(String.fromCharCode(...new TextEncoder().encode(s)));
}

/** One abci_query; returns the decoded response data as text. */
async function abci(path, data) {
  const url = `${net.rpc}/abci_query?path=${encodeURIComponent('"' + path + '"')}&data=${encodeURIComponent(b64(data))}`;
  const res = await fetch(url, { credentials: "omit", referrerPolicy: "no-referrer", cache: "no-store" });
  if (!res.ok) throw new Error("rpc " + res.status);
  const body = (await res.json()).result?.response?.ResponseBase;
  if (!body || body.Error) throw new Error("query refused");
  return new TextDecoder().decode(Uint8Array.from(atob(body.Data || ""), (c) => c.charCodeAt(0)));
}

/** Runs a read-only vm/qeval and returns the string result. */
async function qevalString(expr) {
  const out = await abci("vm/qeval", expr);
  const m = /^\("((?:[^"\\]|\\.)*)" string\)/.exec(out.trim());
  if (!m) throw new Error("unexpected answer");
  return JSON.parse(`"${m[1]}"`);
}

/** Runs a read-only vm/qrender of a realm page (core by default) and returns its markdown. */
const qrender = (path, realm = net.core) => abci("vm/qrender", realm + ":" + path);

/** Markdown inline text to plain text: no bold, code ticks, links or escapes. */
const plain = (s) => s.replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/[*`]/g, "").replace(/\\([\\`*_{}\[\]()#+\-.!|<>~])/g, "$1").trim();
