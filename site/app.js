// Legit pack checker. Plain browser JavaScript, no dependencies.
// The scratched code is hashed here with SHA-256 and never leaves this page. The only
// network call is a free vm/qeval read of core.CheckHash on a public Gno RPC node.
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
  },
  mainnet: {
    label: "Gno.land mainnet", rpc: "https://rpc.gno.land", web: "https://gno.land",
    core: `gno.land/r/${NS}/legit/core/v1`, samples: null, seller: null, receipt: null,
  },
};
// Onyx until the mainnet deploy; ?net=mainnet switches.
const DEFAULT_NET = "onyx";

const params = new URLSearchParams(location.search);
const net = NETWORKS[params.get("net")] || NETWORKS[DEFAULT_NET];
const $ = (id) => document.getElementById(id);
const QR_RE = /^LEGIT:([A-Za-z0-9_-]{1,32}):(\d{1,7}):([0-9a-f]{64}):((?:[0-9a-f]{64})*)$/;

async function sha256Hex(s) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function b64(s) {
  return btoa(String.fromCharCode(...new TextEncoder().encode(s)));
}

/** Runs a read-only vm/qeval and returns the string result. */
async function qevalString(expr) {
  const url = `${net.rpc}/abci_query?path=${encodeURIComponent('"vm/qeval"')}&data=${encodeURIComponent(b64(expr))}`;
  const res = await fetch(url, { credentials: "omit", referrerPolicy: "no-referrer", cache: "no-store" });
  if (!res.ok) throw new Error("rpc " + res.status);
  const body = (await res.json()).result?.response?.ResponseBase;
  if (!body || body.Error) throw new Error("query refused");
  const out = new TextDecoder().decode(Uint8Array.from(atob(body.Data || ""), (c) => c.charCodeAt(0)));
  const m = /^\("((?:[^"\\]|\\.)*)" string\)/.exec(out.trim());
  if (!m) throw new Error("unexpected answer");
  return JSON.parse(`"${m[1]}"`);
}

/** Runs a read-only vm/qrender and returns the page's markdown. */
async function qrender(path) {
  const url = `${net.rpc}/abci_query?path=${encodeURIComponent('"vm/qrender"')}&data=${encodeURIComponent(b64(net.core + ":" + path))}`;
  const res = await fetch(url, { credentials: "omit", referrerPolicy: "no-referrer", cache: "no-store" });
  if (!res.ok) throw new Error("rpc " + res.status);
  const body = (await res.json()).result?.response?.ResponseBase;
  if (!body || body.Error) throw new Error("query refused");
  return new TextDecoder().decode(Uint8Array.from(atob(body.Data || ""), (c) => c.charCodeAt(0)));
}

/** Markdown inline text to plain text: no bold, code ticks, links or escapes. */
const plain = (s) => s.replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/[*`]/g, "").replace(/\\([\\`*_{}\[\]()#+\-.!|<>~])/g, "$1").trim();

/** Fills the hero receipt card from a real receipt page. Keeps the static copy if offline. */
async function liveReceipt() {
  const live = $("rc-live");
  if (!net.receipt) { live.textContent = "example"; live.classList.add("off"); return; }
  $("rc-link").href = `${webPath(net.core)}:receipt/${net.receipt}`;
  try {
    const md = await qrender("receipt/" + net.receipt);
    const f = {};
    for (const line of md.split("\n")) {
      const m = /^- ([a-z ]+): (.*)$/.exec(line);
      if (m) f[m[1]] = plain(m[2]);
    }
    if (!f.kind) throw new Error("no receipt");
    const rows = [
      ["kind", f.kind],
      ["settlement", f.settlement === "onchain" ? "on-chain" : f.settlement],
      ["issuer", (f.issuer || "").replace(/\s*\(g1[0-9a-z]+\)$/, "")],
      ["amount", (f.amount || "").replace(/\s*\((?:the naira|[0-9]+ ugnot).*\)$/, "")],
      ["paid through", f["paid through"] ? "GnoSwap adapter (" + f["paid through"].split("/legit/")[1] + ")" : null],
      ["block", f.height],
      ["status", f.status],
    ].filter((r) => r[1]);
    const dl = $("rc-fields");
    dl.replaceChildren(...rows.map(([k, v]) => {
      const d = document.createElement("div"), dt = document.createElement("dt"), dd = document.createElement("dd");
      dt.textContent = k; dd.textContent = v; d.append(dt, dd); return d;
    }));
    $("rc-title").textContent = "Receipt " + net.receipt;
    live.textContent = "live";
  } catch {
    live.textContent = "example"; live.classList.add("off");
  }
}

/** Live counters from the core home page's table. */
async function liveStats() {
  try {
    const md = await qrender("");
    const m = /\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|/.exec(md);
    if (!m) return;
    [["st-r", 1], ["st-i", 2], ["st-b", 3], ["st-l", 4]].forEach(([id, i]) => { $(id).textContent = Number(m[i]).toLocaleString(); });
    $("st-net").textContent = net.label;
    $("stats").hidden = false;
  } catch { /* stays hidden */ }
}

const webPath = (pkg) => `${net.web}/${pkg.replace(/^gno\.land\//, "")}`;

// Same wording as the Telegram bot.
function explain(status) {
  const [code, a, b] = status.split("|");
  switch (code) {
    case "VERIFIED_SALE": return ["good", "Verified sale", `Sold by ${a}, recorded at block ${b}. If you did not buy it there, do not trust this pack.`];
    case "VERIFIED_CODE_UNSOLD": return ["warn", "Verified code, no sale recorded", "The code matches the maker's batch, but no outlet recorded a sale. Ask the seller to record it now."];
    case "SUSPECTED_CLONE": return ["bad", "Suspected clone", `This code was sold more than once (${a} extra sale${a === "1" ? "" : "s"}). Do not use the pack.`];
    case "RECALLED": return ["bad", "Recalled", `Reason: ${a}. Do not use the pack. Return it to the seller.`];
    case "EXPIRED": return ["bad", "Expired", "This batch is past its expiry date. Do not use the pack."];
    case "WRONG_PROVIDER": return ["bad", "Wrong provider", "The label names a different code provider than the maker registered. The label may be forged."];
    case "BAD_CODE": return ["bad", "Unknown code", "This code is not in the maker's batch."];
    case "UNKNOWN_BATCH": return ["bad", "Unknown batch", "No maker registered this batch."];
  }
  return ["bad", "Could not read the answer", "Try again in a moment."];
}

let lastCard = "";

function show(kind, title, detail, batch) {
  const r = $("result");
  r.className = "result " + kind;
  $("verdict").textContent = title;
  $("detail").textContent = detail;
  const link = $("batch-link");
  if (batch) {
    link.href = `${net.web}/${net.core.replace(/^gno\.land\//, "")}:batch/${encodeURIComponent(batch)}`;
    link.hidden = false;
  } else {
    link.hidden = true;
  }
  $("share").hidden = !batch;
  document.querySelector(".result .note").hidden = !batch;
  $("share-note").hidden = true;
  lastCard = batch ? `Legit check for batch ${batch}: ${title}. ${detail}\nA valid code proves the code, not the product's physical quality.` : "";
  r.hidden = false;
  r.scrollIntoView({ behavior: "smooth", block: "nearest" });
}

async function check(ev) {
  ev?.preventDefault();
  const qr = $("qr").value.trim();
  const code = $("code").value.replace(/[\s-]/g, "").toUpperCase();
  const provider = $("provider").value.trim().slice(0, 64);
  const m = QR_RE.exec(qr);
  if (!m) return show("bad", "That is not a Legit QR code", "It should start with LEGIT: followed by the batch, the pack number and two hashes.");
  if (!code) return show("warn", "Add the scratched code", "The QR code alone can be photocopied. Scratch the label and type the hidden code.");
  const [, batch, index, h, proof] = m;
  // The code is checked against the label here; only its hash is ever sent.
  if ((await sha256Hex(code)) !== h) {
    const [k, t, d] = explain("BAD_CODE");
    return show(k, t, d, batch);
  }
  const go = $("go");
  go.disabled = true; go.textContent = "Checking…";
  try {
    const expr = `${net.core}.CheckHash(${JSON.stringify(batch)}, ${Number(index)}, ${JSON.stringify(h)}, ${JSON.stringify(proof)}, ${JSON.stringify(provider)})`;
    const [k, t, d] = explain(await qevalString(expr));
    show(k, t, d, batch);
  } catch {
    show("warn", "Could not reach the network", "Nothing was checked. Try again in a moment.");
  } finally {
    go.disabled = false; go.textContent = "Check";
  }
}

function fillSample(which) {
  const s = net.samples;
  if (!s) return;
  const base = which === "bad" || which === "forged" ? s["1"] : s[which];
  $("qr").value = base.qr;
  $("code").value = which === "bad" ? "AAAAAAAAAA" : base.code;
  $("provider").value = which === "forged" ? "Some Other Provider" : "";
  check();
}

async function scan() {
  const video = $("cam");
  let stream;
  try {
    stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } });
  } catch {
    return show("warn", "Camera not available", "Type or paste the QR text instead.");
  }
  video.srcObject = stream; video.hidden = false; await video.play();
  const detector = new BarcodeDetector({ formats: ["qr_code"] });
  const stop = () => { stream.getTracks().forEach((t) => t.stop()); video.hidden = true; };
  const t0 = Date.now();
  const tick = async () => {
    if (Date.now() - t0 > 30000) return stop();
    try {
      const codes = await detector.detect(video);
      const hit = codes.map((c) => c.rawValue).find((v) => QR_RE.test(v.replace(/^.*#q=/, "")));
      if (hit) { $("qr").value = decodeURIComponent(hit.replace(/^.*#q=/, "")); stop(); $("code").focus(); return; }
    } catch { /* keep trying */ }
    requestAnimationFrame(tick);
  };
  tick();
}

function init() {
  $("net-line").innerHTML = "";
  const line = $("net-line");
  line.append("Reading live from ");
  const b = document.createElement("b"); b.textContent = net.label; line.append(b);
  line.append(" · ");
  const a = document.createElement("a"); a.href = `${net.web}/${net.core.replace(/^gno\.land\//, "")}`; a.textContent = "legit/" + net.core.split("/legit/")[1]; a.title = net.core; line.append(a);

  const page = (path, title, sub) => {
    const li = document.createElement("li"); const l = document.createElement("a");
    l.href = `${net.web}/r/${NS}/legit/${path}`; l.target = "_blank"; l.rel = "noopener";
    l.textContent = title; const s = document.createElement("span"); s.textContent = sub; l.append(s); li.append(l); return li;
  };
  const core = net.core.split("/legit/")[1];
  const links = [
    page(core, "Home", "receipts, batches and credit lines"),
    page(`${core}:batch/AMX-2412`, "A medicine batch", "maker, provider, expiry, recall status"),
    page(`${core}:recalls`, "Recalls and clone alerts", "public alerts"),
    page(`${core}:invoice/I2`, "An invoice paid through GnoSwap", "naira label next to the GNOT amount"),
    page(`${core}:line/L1`, "A supplier credit line", "repayments and eligibility"),
    page(`${core}:levies/oshodi`, "Approved market levies", "Oshodi market"),
    page("social/v1:zone/oshodi", "Market board", "receipt-gated posts and collector reports"),
    page("registry/v1:zone/oshodi", "Authorised collectors", "who may collect in Oshodi"),
    page("bounty/v1", "Clone bounties", "the only realm that holds funds"),
  ];
  if (net.seller) links.push(page(`social/v1:seller/${net.seller}`, "A seller's page", "score, risk flags, verified reviews"));
  $("live-links").append(...links);

  if (!net.samples) document.querySelector(".samples").hidden = true;
  document.querySelectorAll("[data-sample]").forEach((btn) => btn.addEventListener("click", () => fillSample(btn.dataset.sample)));
  $("check-form").addEventListener("submit", check);
  $("share").addEventListener("click", async () => {
    try { await navigator.clipboard.writeText(lastCard); $("share-note").hidden = false; } catch { /* clipboard blocked */ }
  });
  if ("BarcodeDetector" in window && navigator.mediaDevices?.getUserMedia) {
    $("scan").hidden = false;
    $("scan").addEventListener("click", scan);
  }
  // A QR code may link here as …/#q=LEGIT:… ; the fragment never reaches any server.
  const frag = new URLSearchParams(location.hash.slice(1)).get("q");
  if (frag && QR_RE.test(frag)) { $("qr").value = frag; $("code").focus(); }
}

init();
$("foot-testnet").href = webPath(`gno.land/r/${NS}/legit/core/v2`);
liveReceipt();
liveStats();
