// Legit pack checker. Plain browser JavaScript, no dependencies.
// The scratched code is hashed here with SHA-256 and never leaves this page. The only
// network call is a free vm/qeval read of core.CheckHash on a public Gno RPC node.
"use strict";
// Shared network config and chain reads are in chain.js.

const QR_RE = /^LEGIT:([A-Za-z0-9_-]{1,32}):(\d{1,7}):([0-9a-f]{64}):((?:[0-9a-f]{64})*)$/;

async function sha256Hex(s) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}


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
    const who = (f.issuer || "").replace(/\s*\(g1[0-9a-z]+\)$/, ""); if (who && $("rc-who")) $("rc-who").textContent = who;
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
    if (!m) throw new Error("no counts");
    [["st-r", 1], ["st-i", 2], ["st-b", 3], ["st-l", 4]].forEach(([id, i]) => { $(id).textContent = Number(m[i]).toLocaleString(); });
    $("st-net").textContent = net.label;
  } catch { /* the ticker keeps its placeholders */ }
  loopTicker();
}

/** The ticker scrolls by half its width, so it needs a second, hidden copy of its items. */
function loopTicker() {
  const t = $("ticker");
  if (!t || t.dataset.looped) return;
  t.dataset.looped = "1";
  for (const item of [...t.children]) {
    const c = item.cloneNode(true);
    c.querySelectorAll("[id]").forEach((e) => e.removeAttribute("id"));
    c.setAttribute("aria-hidden", "true");
    t.append(c);
  }
}

/** Module list: one panel at a time, arrow keys move between tabs. */
function initTabs() {
  const list = $("mod-tabs");
  if (!list) return;
  const tabs = [...list.querySelectorAll('[role="tab"]')];
  list.nextElementSibling.classList.add("tabs");
  const select = (tab, focus) => {
    for (const t of tabs) {
      const on = t === tab;
      t.setAttribute("aria-selected", String(on));
      t.tabIndex = on ? 0 : -1;
      $(t.getAttribute("aria-controls")).hidden = !on;
    }
    if (focus) tab.focus();
  };
  tabs.forEach((t, i) => {
    t.addEventListener("click", () => select(t));
    t.addEventListener("keydown", (e) => {
      const d = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key];
      if (d) { e.preventDefault(); select(tabs[(i + d + tabs.length) % tabs.length], true); }
    });
  });
  select(tabs[0]);
}

/** The hero box hands its text to the checker below; empty, it runs a sample. */
function initHero() {
  const f = $("hero-form");
  if (!f) return;
  f.addEventListener("submit", (e) => {
    e.preventDefault();
    const v = $("hero-qr").value.trim().replace(/^.*#q=/, "");
    $("check").scrollIntoView({ behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
    if (!v && net.samples) return fillSample("1");
    $("qr").value = decodeURIComponent(v);
    $("code").focus({ preventScroll: true });
  });
}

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
    page(`${core}:batch/${net.demo.batch}`, "A medicine batch", "maker, provider, expiry, recall status"),
    page(`${core}:recalls`, "Recalls and clone alerts", "public alerts"),
    page(`${core}:invoice/${net.demo.invoice}`, "A paid invoice", net.demo.invoiceNote),
    page(`${core}:line/${net.demo.line}`, "A supplier credit line", "repayments and eligibility"),
    page(`${core}:levies/oshodi`, "Approved market levies", "Oshodi market"),
    page("social/v1:zone/oshodi", "Market board", "receipt-gated posts and collector reports"),
    page("registry/v1:zone/oshodi", "Authorised collectors", "who may collect in Oshodi"),
    page("bounty/v1", "Clone bounties", "the only realm that holds funds"),
  ];
  if (net.seller) links.push(page(`social/v1:seller/${net.seller}`, "A seller's page", "score, risk flags, verified reviews"));
  $("live-links").append(...links);

  if (!net.samples) document.querySelector(".samples").hidden = true;
  // A sample needs its pack on this network; "bad" and "forged" reuse pack 1.
  document.querySelectorAll("[data-sample]").forEach((b) => { const k = b.dataset.sample; if (net.samples && !net.samples[k === "bad" || k === "forged" ? "1" : k]) b.hidden = true; });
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
initTabs();
initHero();
$("foot-testnet").href = webPath(`gno.land/r/${NS}/legit/core/v2`);
liveReceipt();
liveStats();
