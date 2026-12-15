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
    zones: ["oshodi", "kano"],
  },
  mainnet: {
    label: "Gno.land mainnet", rpc: "https://rpc.gno.land", web: "https://gno.land",
    core: `gno.land/r/${NS}/legit/core/v1`, samples: null, seller: null, receipt: null, zones: ["oshodi", "kano"],
  },
};
// Onyx until the mainnet deploy; ?net=mainnet switches.
const DEFAULT_NET = "onyx";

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
