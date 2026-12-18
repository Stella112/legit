// Legit app: signed actions through the Adena wallet, with human-readable previews.
//
// Every action is built, checked and previewed here from live chain reads and the
// exact parameters that will be signed. A known-invalid transaction is blocked, not
// just flagged. After signing, the page waits for the transaction on chain and only
// then shows the resulting receipt. Nothing is signed without the wallet's own prompt.
// Adena API (docs.adena.app): window.adena.AddEstablish, GetAccount, GetNetwork,
// SwitchNetwork, DoContract, On("changedAccount" | "changedNetwork").
"use strict";

const CHAIN_IDS = { onyx: "onyx-1", mainnet: "gnoland-1" };
const NET_KEY = Object.keys(NETWORKS).find((k) => NETWORKS[k] === net);
const CHAIN_ID = CHAIN_IDS[NET_KEY];
const GAS = 60_000_000, FEE_UGNOT = 60_000; // 0.001 ugnot per gas, the price both networks accept

// ---------- vm/qeval decoding (same grammar as abigen's qeval.go) ----------
function goString(s, i) {
  const bytes = [], enc = new TextEncoder(), simple = { a: 7, b: 8, f: 12, n: 10, r: 13, t: 9, v: 11, "\\": 92, '"': 34, "'": 39 };
  for (i++; i < s.length;) {
    const c = s[i];
    if (c === '"') return [new TextDecoder().decode(new Uint8Array(bytes)), i + 1];
    if (c !== "\\") { const cp = s.codePointAt(i); bytes.push(...enc.encode(String.fromCodePoint(cp))); i += cp > 0xffff ? 2 : 1; continue; }
    const e = s[i + 1];
    if (e in simple) { bytes.push(simple[e]); i += 2; continue; }
    const hex = { x: 2, u: 4, U: 8 }[e];
    if (hex) { const n = parseInt(s.slice(i + 2, i + 2 + hex), 16); if (e === "x") bytes.push(n); else bytes.push(...enc.encode(String.fromCodePoint(n))); i += 2 + hex; continue; }
    if (/[0-7]/.test(e)) { bytes.push(parseInt(s.slice(i + 1, i + 4), 8)); i += 4; continue; }
    throw new Error("qeval: bad escape");
  }
  throw new Error("qeval: unterminated string");
}
function parseQEval(s) {
  let i = 0;
  const skip = () => { while (i < s.length && " \t\r\n,".includes(s[i])) i++; };
  const item = () => {
    if (s[i] !== "(") throw new Error("qeval: expected (");
    i++;
    const v = { type: "", lit: "" };
    const rest = s.slice(i, i + 7);
    if (s[i] === '"') [v.lit, i] = goString(s, i);
    else if (rest.startsWith("struct{") || rest.startsWith("slice[") || rest.startsWith("array[")) {
      const open = s.slice(i).search(/[{[]/); const close = s[i + open] === "{" ? "}" : "]";
      i += open + 1; v.fields = [];
      for (;;) { skip(); if (i >= s.length) throw new Error("qeval: unterminated"); if (s[i] === close) { i++; break; } v.fields.push(item()); }
    } else { const end = s.indexOf(" ", i); if (end < 0) throw new Error("qeval: missing type"); v.lit = s.slice(i, end); v.nil = v.lit === "" || v.lit === "nil"; i = end; }
    if (s[i] !== " ") throw new Error("qeval: expected space");
    const start = ++i;
    for (let d = 0; i < s.length; i++) {
      const c = s[i];
      if ("([{".includes(c)) d++; else if ("]}".includes(c)) d--;
      else if (c === ")") { if (d === 0) { v.type = s.slice(start, i++); return v; } d--; }
    }
    throw new Error("qeval: unterminated value");
  };
  const out = [];
  for (skip(); i < s.length; skip()) out.push(item());
  return out;
}
const lit = (v) => (typeof v === "string" ? JSON.stringify(v) : String(v));
async function call(realm, fn, ...args) { return parseQEval(await abci("vm/qeval", `${pkg(realm)}.${fn}(${args.map(lit).join(",")})`)); }
const S = (v) => v?.lit ?? "";
const N = (v) => (v && !v.nil ? Number(v.lit) : 0);
const B = (v) => v?.lit === "true";
const FIELDS = {
  Invoice: ["ID", "Issuer", "Amount", "Label", "PurposeHash", "Kind", "Ref", "Zone", "Created", "Expires", "Status", "ReceiptID", "Payer"],
  Receipt: ["ID", "Kind", "Settlement", "Issuer", "PayerAddr", "PayerRef", "Amount", "Denom", "Label", "PurposeHash", "Ref", "Zone", "Height", "Status", "Links", "CodeHash", "Time", "Via"],
  Levy: ["Zone", "ID", "Name", "Amount", "Label", "Period", "Office"],
  Batch: ["ID", "Category", "Product", "Maker", "Provider", "Expiry", "Root", "Count", "Recalled", "RecallReason", "Height"],
};
const NUMERIC = new Set(["Amount", "Created", "Expires", "Height", "Time", "Expiry", "Count"]);
function struct(v, name) {
  const o = {};
  FIELDS[name].forEach((f, i) => { const x = v.fields?.[i]; o[f] = NUMERIC.has(f) ? N(x) : f === "Recalled" ? B(x) : S(x); });
  return o;
}
async function getStruct(realm, fn, name, ...args) { const [v, ok] = await call(realm, fn, ...args); return B(ok) ? struct(v, name) : null; }
const str = async (realm, fn, ...args) => S((await call(realm, fn, ...args))[0]);
const bool = async (realm, fn, ...args) => B((await call(realm, fn, ...args))[0]);

async function chainHeight() {
  const r = await fetch(`${net.rpc}/status`, { credentials: "omit", cache: "no-store" });
  return Number((await r.json()).result.sync_info.latest_block_height);
}
async function sha256Hex(s) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function gnot(u) { const s = (Math.abs(u) / 1e6).toFixed(6).replace(/\.?0+$/, ""); return (u < 0 ? "-" : "") + s + " GNOT"; }
function toUgnot(text) {
  const t = String(text).trim();
  if (!/^\d+(\.\d{1,6})?$/.test(t)) return NaN;
  const [w, f = ""] = t.split(".");
  return Number(w) * 1e6 + Number((f + "000000").slice(0, 6));
}
const isAddr = (a) => /^g1[02-9ac-hj-np-z]{38}$/.test(a);
const isHash = (h) => /^[0-9a-f]{64}$/.test(h);
const printable = (s, max) => s.length > 0 && s.length <= max && ![...s].some((c) => c.charCodeAt(0) < 0x20 || c.charCodeAt(0) === 0x7f);
const QR_RE = /^LEGIT:([A-Za-z0-9_-]{1,32}):(\d{1,7}):([0-9a-f]{64}):((?:[0-9a-f]{64})*)$/;
function todayKey(period) {
  const d = new Date();
  const y = d.getUTCFullYear(), m = String(d.getUTCMonth() + 1).padStart(2, "0"), day = String(d.getUTCDate()).padStart(2, "0");
  if (period === "D") return `D:${y}${m}${day}`;
  if (period === "M") return `M:${y}${m}`;
  const t = new Date(Date.UTC(y, d.getUTCMonth(), d.getUTCDate())); const dow = t.getUTCDay() || 7; t.setUTCDate(t.getUTCDate() + 4 - dow);
  const wk = Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / 864e5 + 1) / 7);
  return `W:${t.getUTCFullYear()}${String(wk).padStart(2, "0")}`;
}

// ---------- wallet ----------
const W = { adena: null, address: "", chainId: "", ugnot: 0, roles: null };
const el = (tag, attrs = {}, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) { if (v == null) continue; if (k === "class") e.className = v; else if (k.startsWith("on")) e.addEventListener(k.slice(2), v); else e.setAttribute(k, v); }
  for (const k of kids.flat()) if (k != null && k !== false) e.append(k instanceof Node ? k : String(k));
  return e;
};
const isOk = (r) => r && (r.status === "success" || r.code === 0);

async function connect() {
  W.adena = window.adena;
  if (!W.adena) { renderWallet("missing"); return; }
  const r = await W.adena.AddEstablish("Legit");
  if (!isOk(r) && r?.type !== "ALREADY_CONNECTED") { renderWallet("refused", r?.message || r?.type); return; }
  if (!W.listening) {
    W.listening = true;
    W.adena.On?.("changedAccount", () => refreshWallet());
    W.adena.On?.("changedNetwork", () => refreshWallet());
  }
  await refreshWallet();
}
async function refreshWallet() {
  try {
    const [acc, nw] = await Promise.all([W.adena.GetAccount(), W.adena.GetNetwork()]);
    if (!isOk(acc)) { renderWallet(acc?.type === "WALLET_LOCKED" ? "locked" : "refused", acc?.message); return; }
    const before = W.address + "|" + W.chainId;
    W.address = acc.data.address;
    W.chainId = nw?.data?.chainId || acc.data.chainId || "";
    const changed = before !== W.address + "|" + W.chainId;
    W.ugnot = Number((/(\d+)ugnot/.exec(acc.data.coins || "") || [0, 0])[1]);
    W.roles = W.chainId === CHAIN_ID ? await roles(W.address) : null;
    renderWallet("ready");
    // A preview made for another account or network is stale: clear it.
    if (changed) document.querySelectorAll(".preview").forEach((p) => p.replaceChildren());
  } catch (e) { renderWallet("refused", e.message); }
}
async function roles(a) {
  const [name, kind, outlet, zone, payee, actor] = await Promise.all([
    str("registry", "NameOf", a), str("registry", "IssuerKind", a), bool("registry", "IsOutlet", a),
    str("registry", "ZoneOf", a), str("core", "PayeeOf", a), bool("registry", "IsActiveActor", a),
  ]);
  return { name, kind, outlet, zone, payee, actor };
}
function renderWallet(state, msg) {
  const box = $("wallet");
  if (state === "missing") {
    box.replaceChildren(el("p", {}, "Adena is not installed in this browser. ", el("a", { href: "https://www.adena.app", target: "_blank", rel: "noopener" }, "Get Adena from adena.app"), ", then reload this page."));
    return;
  }
  if (state !== "ready") {
    box.replaceChildren(el("p", {}, state === "locked" ? "Adena is locked. Unlock it, then connect again. " : `Not connected${msg ? ` (${msg})` : ""}. `), el("button", { class: "btn btn-dark btn-sm", type: "button", onclick: connect }, "Connect Adena"));
    return;
  }
  const wrongNet = W.chainId !== CHAIN_ID;
  const r = W.roles;
  box.replaceChildren(...[
    el("div", { class: "w-row" },
      el("span", { class: "w-dot " + (wrongNet ? "bad" : "good") }),
      el("b", { class: "mono" }, W.address.slice(0, 10) + "…" + W.address.slice(-6)),
      el("span", { class: "muted" }, gnot(W.ugnot)),
      el("span", { class: "pill " + (wrongNet ? "bad" : "good") }, W.chainId || "unknown network")),
    wrongNet ? el("p", { class: "w-warn" }, `This page acts on ${net.label} (${CHAIN_ID}); Adena is on ${W.chainId || "another network"}. Every action is blocked until they match. `,
      el("button", { class: "btn btn-dark btn-sm", type: "button", onclick: async () => { await W.adena.SwitchNetwork(CHAIN_ID); refreshWallet(); } }, `Switch Adena to ${CHAIN_ID}`)) : null,
    r ? el("p", { class: "w-roles" }, "On Legit you are: ",
      r.name ? el("b", {}, r.name) : el("span", { class: "muted" }, "not registered (you can still pay invoices and levies)"),
      r.kind ? el("span", { class: "pill neutral" }, r.kind) : null, r.outlet ? el("span", { class: "pill neutral" }, "outlet") : null,
      r.zone ? el("span", { class: "pill neutral" }, r.zone) : null,
      r.name ? el("span", { class: "pill " + (r.payee ? "good" : "warn") }, r.payee ? "payee bound" : "no payee") : null) : null,
  ].filter(Boolean));
}

// ---------- confirmation ----------
function hashHex(h) {
  if (/^[0-9a-fA-F]{64}$/.test(h)) return h.toUpperCase();
  const bin = atob(h); return [...bin].map((c) => c.charCodeAt(0).toString(16).padStart(2, "0")).join("").toUpperCase();
}
function hashB64(h) { return /^[0-9a-fA-F]{64}$/.test(h) ? btoa(String.fromCharCode(...h.match(/../g).map((x) => parseInt(x, 16)))) : h; }
/** Waits until the transaction is in a block; returns its result or throws with the chain's error. */
async function confirmTx(hash, onTick) {
  const hex = hashHex(hash);
  for (let i = 0; i < 40; i++) {
    onTick?.(i);
    const r = await fetch(`${net.rpc}/tx?hash=0x${hex}`, { credentials: "omit", cache: "no-store" }).then((x) => x.json()).catch(() => null);
    const res = r?.result;
    if (res?.tx_result) {
      const base = res.tx_result.ResponseBase || {};
      if (base.Error) throw new Error("Rejected on chain: " + (base.Log || "").split("\n")[0].slice(0, 200));
      const data = base.Data ? new TextDecoder().decode(Uint8Array.from(atob(base.Data), (c) => c.charCodeAt(0))) : "";
      return { height: Number(res.height), data, gasUsed: res.tx_result.GasUsed };
    }
    await new Promise((ok) => setTimeout(ok, 2500));
  }
  throw new Error("Not found on chain after 100 seconds. Check the explorer before trying again.");
}
const explorerTx = (h) => `https://gnoscan.io/transactions/details?txhash=${encodeURIComponent(hashB64(h))}${NET_KEY === "mainnet" ? "" : "&chainId=" + CHAIN_ID}`;
const webPage = (realm, path) => `${net.web}/${pkg(realm).replace(/^gno\.land\//, "")}:${path}`;

// ---------- actions ----------
// Each action reads its form, then build() returns { title, rows, checks, call }.
// checks: [{ ok, text }]; any failed check blocks signing. call: { realm, func, args, send }.
const check = (ok, text) => ({ ok: !!ok, text });
function walletChecks(sendUgnot) {
  return [
    check(W.address, "Wallet connected"),
    check(W.chainId === CHAIN_ID, `Wallet network is ${CHAIN_ID} (${net.label})`),
    check(W.ugnot >= sendUgnot + FEE_UGNOT, `Balance covers ${gnot(sendUgnot)} plus up to ${gnot(FEE_UGNOT)} in fees (you have ${gnot(W.ugnot)})`),
  ];
}
const ACTIONS = {
  async payInvoice(f) {
    const raw = f.invoice.trim().toUpperCase(), id = /^\d+$/.test(raw) ? "I" + raw : raw;
    if (!/^I\d+$/.test(id)) return { error: "An invoice id is the letter I and a number, e.g. I1. You can also type just the number." };
    const [inv, height] = await Promise.all([getStruct("core", "GetInvoice", "Invoice", id), chainHeight()]);
    if (!inv) return { error: `There is no invoice ${id} on ${net.label}.` };
    const [payee, active, name] = await Promise.all([str("core", "PayeeOf", inv.Issuer), bool("registry", "IsActiveActor", inv.Issuer), str("registry", "NameOf", inv.Issuer)]);
    return {
      title: `Pay invoice ${id}`,
      rows: [["Seller", `${name || "unregistered"} (${inv.Issuer})`], ["Pays to", payee ? `${payee}, the seller's registered payee` : "no payee"],
        ["Amount", `${gnot(inv.Amount)} (${inv.Amount} ugnot)`], ["Seller's label", inv.Label], ["Market", inv.Zone || "–"],
        ["Expires", `block ${inv.Expires} (now ${height})`], ["You receive", "an on-chain invoice receipt"]],
      checks: [...walletChecks(inv.Amount), check(inv.Status === "open", `Invoice is open (status: ${inv.Status})`), check(height <= inv.Expires, "Invoice has not expired"),
        check(active, "Seller is an active registered issuer"), check(payee, "Seller has a registered payee"),
        check(inv.Issuer !== W.address, "You are not paying your own invoice (that would count as self-dealing)")],
      call: { realm: "core", func: "Pay", args: [id], send: inv.Amount },
      after: async () => { const i = await getStruct("core", "GetInvoice", "Invoice", id); return i?.ReceiptID; },
    };
  },
  async payLevy(f) {
    const zone = f.zone, levyID = f.levy.trim(), stall = f.stall.trim(), collector = f.collector.trim();
    if (!stall) return { error: "Enter your stall or trader ID. Only its hash goes on chain." };
    if (!isAddr(collector)) return { error: "The collector's address starts with g1 and has 40 characters." };
    const lv = await getStruct("core", "LevyInfo", "Levy", zone, levyID);
    if (!lv) return { error: `${zone} has no approved levy "${levyID}". Do not pay it.` };
    const ref = await sha256Hex(`legit/payer|${zone}|${stall.toLowerCase()}`);
    const period = f.period.trim() || todayKey(lv.Period);
    const [isColl, payee, collName, office, paid] = await Promise.all([bool("registry", "IsCollector", collector, zone), str("core", "PayeeOf", collector),
      str("registry", "NameOf", collector), str("registry", "NameOf", lv.Office), str("core", "Paid", zone, levyID, ref, period)]);
    const periodOk = new RegExp(`^${lv.Period}:\\d{${lv.Period === "D" ? 8 : 6}}$`).test(period);
    return {
      title: `Pay ${lv.Name} in ${zone}`,
      rows: [["Levy", `${lv.Name} · ${lv.Label} · ${{ D: "daily", W: "weekly", M: "monthly" }[lv.Period] || lv.Period}`], ["Published by", office || lv.Office],
        ["Collector", `${collName || "unknown"} (${collector})`], ["Pays to", payee ? `${payee}, the collector's registered payee` : "no payee"],
        ["Amount", `${gnot(lv.Amount)} (${lv.Amount} ugnot)`], ["Period", period], ["Your trader reference", `${ref.slice(0, 16)}… (hash of your stall ID; the ID itself is not sent)`]],
      checks: [...walletChecks(lv.Amount), check(isColl, `Collector is authorised for ${zone}`), check(payee, "Collector has a registered payee"),
        check(periodOk, `Period key matches the levy (${lv.Period}:…)`), check(!paid, paid ? `Already paid for this period: receipt ${paid}` : "Not yet paid for this period")],
      call: { realm: "core", func: "PayLevy", args: [zone, levyID, ref, period, collector], send: lv.Amount },
      after: () => str("core", "Paid", zone, levyID, ref, period),
    };
  },
  async bindPayee(f) {
    const payee = (f.payee.trim() || W.address), bank = f.bank.trim();
    if (!isAddr(payee)) return { error: "The payee address starts with g1 and has 40 characters." };
    if (!bank) return { error: "Enter the bank account the payee stands for. Only its hash is sent." };
    const commit = await sha256Hex("legit/bank|" + bank);
    const r = W.roles || {};
    return {
      title: "Bind your payee",
      rows: [["Account", `${r.name || "you"} (${W.address})`], ["Payee", payee === W.address ? `${payee} (this wallet)` : payee], ["Bank commitment", `${commit.slice(0, 16)}… (hash of the account details; they are not sent)`],
        ["Later changes", "need a proposal, the issuer's approval and a 24-hour cooling period"]],
      checks: [...walletChecks(0), check(r.actor, "You are an active registered issuer, outlet or collector"), check(!r.payee, r.payee ? `A payee is already bound (${r.payee}); changes go through the cooling period` : "No payee bound yet")],
      call: { realm: "core", func: "BindPayee", args: [payee, commit], send: 0 },
      after: () => str("core", "PayeeOf", W.address), afterLabel: "payee",
    };
  },
  async createInvoice(f) {
    const amount = toUgnot(f.amount), label = f.label.trim(), hours = Number(f.hours), kind = f.kind;
    if (!(amount > 0)) return { error: "Enter an amount in GNOT, e.g. 0.1" };
    const purpose = f.purpose.trim() ? await sha256Hex("legit/purpose|" + f.purpose.trim()) : "";
    const blocks = Math.round((hours * 3600) / 3.5);
    const r = W.roles || {};
    return {
      title: "Create an invoice",
      rows: [["Issued by", `${r.name || "you"} (${W.address})`], ["Paid to", r.payee || "no payee bound"], ["Amount", `${gnot(amount)} (${amount} ugnot)`],
        ["Label shown to the payer", label], ["Kind", kind], ["Valid for", `${blocks} blocks (about ${hours} h)`], ["Purpose", purpose ? `hash ${purpose.slice(0, 16)}… (the text is not sent)` : "none"]],
      checks: [...walletChecks(0), check(r.actor, "You are an active registered issuer, outlet or collector"), check(r.payee, "You have a registered payee"),
        check(printable(label, 64), "Label is 1 to 64 printable characters"), check(blocks >= 1 && blocks <= 700000, "Validity is between 1 block and about 30 days")],
      call: { realm: "core", func: "CreateInvoice", args: [amount, label, purpose, blocks, kind, ""], send: 0 },
      after: async (res) => S(parseQEval(res.data)[0]),
      afterLabel: "invoice",
    };
  },
  async recordSale(f) {
    const m = QR_RE.exec(f.qr.trim());
    if (!m) return { error: "Paste the pack's QR text. It starts with LEGIT:" };
    const [, batch, idx, h, proof] = m; const index = Number(idx);
    const [b, status] = await Promise.all([getStruct("core", "BatchInfo", "Batch", batch), str("core", "CheckHash", batch, index, h, proof, "")]);
    const code = status.split("|")[0];
    const sold = code === "VERIFIED_SALE" || code === "SUSPECTED_CLONE";
    const r = W.roles || {};
    return {
      title: `Record the sale of ${batch} #${index}`,
      rows: [["Outlet", `${r.name || "you"} (${W.address})`], ["Product", b ? `${b.Product} (${b.Category})` : "unknown batch"], ["Batch", batch], ["Pack", `#${index}`],
        ["Code check", code.replace(/_/g, " ").toLowerCase()], ["Creates", sold ? "clone evidence against this code" : "a purchase receipt and marks the code sold"]],
      checks: [...walletChecks(0), check(r.outlet, "You are a registered outlet"), check(r.actor, "Your outlet is active"), check(b, "The batch is registered"),
        check(!["BAD_CODE", "UNKNOWN_BATCH"].includes(code), "The pack's code belongs to this batch"), check(code !== "RECALLED", "The batch is not recalled"),
        check(code !== "EXPIRED", "The batch has not expired"), check(!sold || f.confirmClone, sold ? "This code was already sold. Tick the box to record it as clone evidence" : "The code has not been sold before")],
      call: { realm: "core", func: "Sell", args: [batch, index, h, proof], send: 0 },
      after: async (res) => S(parseQEval(res.data)[0]),
      afterLabel: "result",
    };
  },
  async openLine(f) {
    const borrower = f.borrower.trim(), limit = toUgnot(f.limit), days = Number(f.days);
    if (!isAddr(borrower)) return { error: "The borrower's address starts with g1 and has 40 characters." };
    const [outlet, name] = await Promise.all([bool("registry", "IsOutlet", borrower), str("registry", "NameOf", borrower)]);
    const r = W.roles || {};
    return {
      title: "Offer a credit line",
      rows: [["Lender", `${r.name || "you"} (${W.address})`], ["Borrower", `${name || "unknown"} (${borrower})`], ["Limit", gnot(limit)], ["Term per advance", `${days} days`],
        ["Status after", "pending until the borrower accepts it"]],
      checks: [...walletChecks(0), check(["supplier", "maker"].includes(r.kind) && r.actor, "You are an active supplier or maker"), check(outlet, "Borrower is a registered outlet"),
        check(limit > 0, "Limit is above zero"), check(days >= 1 && days <= 366, "Term is 1 to 366 days")],
      call: { realm: "core", func: "OpenLine", args: [borrower, limit, Math.round(days * 86400)], send: 0 },
      after: async (res) => S(parseQEval(res.data)[0]), afterLabel: "line",
    };
  },
  async acceptLine(f) { return lineAction(f, "accept"); },
  async advance(f) { return lineAction(f, "advance"); },
  async repay(f) { return lineAction(f, "repay"); },
  async reviewReceipt(f) {
    const raw = f.receipt.trim().toUpperCase(), id = /^\d+$/.test(raw) ? "R" + raw : raw, stars = Number(f.stars), text = f.text.trim();
    if (!/^R\d+$/.test(id)) return { error: "A receipt id is the letter R and a number, e.g. R1. You can also type just the number." };
    const rc = await getStruct("core", "GetReceipt", "Receipt", id);
    if (!rc) return { error: `There is no receipt ${id} on ${net.label}.` };
    const [name, selfDeal] = await Promise.all([str("registry", "NameOf", rc.Issuer), bool("core", "SelfDealing", W.address || rc.Issuer, rc.Issuer)]);
    return {
      title: `Review ${name || rc.Issuer}`,
      rows: [["Receipt", `${id} · ${rc.Kind} · ${gnot(rc.Amount)}`], ["Reviewing", `${name || "unknown"} (${rc.Issuer})`], ["Rating", "★".repeat(stars) + "☆".repeat(5 - stars)], ["Text", text],
        ["Public", "your rating and text, linked to this receipt"]],
      checks: [...walletChecks(0), check(rc.PayerAddr === W.address, "You are this receipt's on-chain payer"), check(rc.Status === "valid", `Receipt is valid (status: ${rc.Status})`),
        check(["invoice", "levy", "correction"].includes(rc.Kind), `This kind of receipt can be reviewed (${rc.Kind})`),
        check(!selfDeal, "You are not reviewing yourself or a seller under the same issuer (self-dealing is refused)"),
        check(stars >= 1 && stars <= 5, "Rating is 1 to 5 stars"), check(printable(text, 280), "Text is 1 to 280 printable characters")],
      call: { realm: "social", func: "ReviewReceipt", args: [id, stars, text], send: 0 },
      after: async () => id, afterLabel: "reviewed",
    };
  },
  async reviewPack(f) {
    const m = QR_RE.exec(f.qr.trim()); const code = f.code.replace(/[\s-]/g, "").toUpperCase(), stars = Number(f.stars), text = f.text.trim();
    if (!m) return { error: "Paste the pack's QR text. It starts with LEGIT:" };
    const [, batch, idx, h] = m; const index = Number(idx);
    const [soldHash, seller] = await Promise.all([str("core", "SoldCodeHash", batch, index), str("core", "SoldBy", batch, index)]);
    const [sellerName, selfDeal] = seller ? await Promise.all([str("registry", "NameOf", seller), bool("core", "SelfDealing", W.address || seller, seller)]) : ["", false];
    return {
      title: `Review the outlet that sold ${batch} #${index}`,
      rows: [["Outlet", `${sellerName || "unknown"} (${seller || "not sold"})`], ["Rating", "★".repeat(stars) + "☆".repeat(5 - stars)], ["Text", text],
        ["Public page shows", "the outlet and your rating, never the medicine or batch"], ["Note", "this transaction contains the pack's code, and spends it: each pack can be reviewed once"]],
      checks: [...walletChecks(0), check(code && (await sha256Hex(code)) === h, "The scratched code matches the QR"), check(soldHash, "An outlet recorded the sale of this pack"),
        check(soldHash === h, "The code is the one that was sold"),
        check(!selfDeal, "You are not reviewing your own outlet or one under the same issuer (self-dealing is refused)"), check(stars >= 1 && stars <= 5, "Rating is 1 to 5 stars"), check(printable(text, 280), "Text is 1 to 280 printable characters")],
      call: { realm: "social", func: "ReviewPack", args: [batch, index, code, stars, text], send: 0 },
      after: async () => "", afterLabel: "reviewed",
    };
  },
};
async function lineAction(f, kind) {
  const typed = f.line.trim().toUpperCase(), id = /^\d+$/.test(typed) ? "L" + typed : typed;
  if (!/^L\d+$/.test(id)) return { error: "A credit line id is the letter L and a number, e.g. L1. You can also type just the number." };
  const raw = await str("core", "Line", id);
  if (!raw) return { error: `There is no credit line ${id} on ${net.label}.` };
  const [lender, borrower, limit, outstanding, term, status] = raw.split("|");
  const L = { lender, borrower, limit: Number(limit), outstanding: Number(outstanding), term: Number(term), status };
  const [lenderName, borrowerName, lenderPayee] = await Promise.all([str("registry", "NameOf", lender), str("registry", "NameOf", borrower), str("core", "PayeeOf", lender)]);
  const base = [["Line", `${id} · ${L.status}`], ["Lender", `${lenderName || "unknown"} (${lender})`], ["Borrower", `${borrowerName || "unknown"} (${borrower})`],
    ["Limit", gnot(L.limit)], ["Outstanding", gnot(L.outstanding)]];
  if (kind === "accept") return {
    title: `Accept credit line ${id}`, rows: [...base, ["Term per advance", `${Math.round(L.term / 86400)} days`]],
    checks: [...walletChecks(0), check(W.address === borrower, "You are this line's borrower"), check(L.status === "pending", `Line is waiting for acceptance (status: ${L.status})`)],
    call: { realm: "core", func: "AcceptLine", args: [id], send: 0 }, after: async () => id, afterLabel: "accepted",
  };
  if (kind === "advance") {
    const amount = toUgnot(f.amount); const purpose = await sha256Hex("legit/purpose|" + (f.purpose.trim() || "goods on credit"));
    return {
      title: `Advance goods on line ${id}`, rows: [...base, ["Advance", gnot(amount)], ["Due", `${Math.round(L.term / 86400)} days after this advance`], ["Creates", "an attested advance receipt; no coins move"]],
      checks: [...walletChecks(0), check(W.address === lender, "You are this line's lender"), check(L.status === "active", `Line is active (status: ${L.status})`),
        check(amount > 0, "Amount is above zero"), check(amount <= L.limit - L.outstanding, `Fits the remaining limit (${gnot(L.limit - L.outstanding)})`)],
      call: { realm: "core", func: "Advance", args: [id, amount, purpose], send: 0 }, after: async (res) => S(parseQEval(res.data)[0]), afterLabel: "receipt",
    };
  }
  const amount = f.amount.trim() ? toUgnot(f.amount) : L.outstanding;
  return {
    title: `Repay ${gnot(amount)} on line ${id}`, rows: [...base, ["Repay", `${gnot(amount)} (${amount} ugnot)`], ["Pays to", lenderPayee ? `${lenderPayee}, the lender's registered payee` : "no payee"],
      ["Creates", "a repayment receipt, marked on time or late"]],
    checks: [...walletChecks(amount), check(W.address === borrower, "You are this line's borrower"), check(amount > 0, "Amount is above zero"),
      check(amount <= L.outstanding, `Not more than the outstanding ${gnot(L.outstanding)}`), check(lenderPayee, "Lender has a registered payee")],
    call: { realm: "core", func: "Repay", args: [id], send: amount }, after: async (res) => S(parseQEval(res.data)[0]), afterLabel: "receipt",
  };
}

// ---------- preview, sign, confirm ----------
function formData(form) {
  const o = {};
  for (const e of form.elements) if (e.name) o[e.name] = e.type === "checkbox" ? e.checked : e.value;
  return o;
}
function callText(c) {
  return [`network   ${CHAIN_ID} (${net.label})`, `caller    ${W.address || "(connect a wallet)"}`, `realm     ${pkg(c.realm)}`, `function  ${c.func}`,
    `args      ${JSON.stringify(c.args.map(String))}`, `send      ${c.send ? c.send + "ugnot" : "nothing"}`, `max fee   ${FEE_UGNOT}ugnot for up to ${GAS.toLocaleString()} gas`].join("\n");
}
async function preview(form) {
  const out = form.parentElement.querySelector(".preview");
  out.replaceChildren(el("p", { class: "muted" }, "Reading the chain…"));
  let p;
  try { p = await ACTIONS[form.dataset.action](formData(form)); } catch (e) { p = { error: "Could not read the chain: " + e.message }; }
  if (p.error) { out.replaceChildren(el("p", { class: "pv-error" }, p.error)); return; }
  const blocked = p.checks.filter((c) => !c.ok);
  const btn = el("button", { class: "btn btn-lime", type: "button", disabled: blocked.length ? "" : null }, blocked.length ? "Blocked: fix the items marked ✕" : "Sign in Adena");
  const status = el("div", { class: "pv-status" });
  btn.addEventListener("click", () => sign(form, p, btn, status));
  out.replaceChildren(el("div", { class: "pv" },
    el("p", { class: "label" }, "Transaction preview · read live from the chain"),
    el("h3", {}, p.title),
    el("dl", {}, ...p.rows.map(([k, v]) => el("div", {}, el("dt", {}, k), el("dd", {}, v)))),
    el("ul", { class: "pv-checks" }, ...p.checks.map((c) => el("li", { class: c.ok ? "ok" : "no" }, c.text))),
    el("details", {}, el("summary", {}, "Exact transaction"), el("pre", {}, callText(p.call))),
    btn, status));
}
async function sign(form, p, btn, status) {
  btn.disabled = true;
  // Re-check right before signing: the chain or the wallet may have changed since the preview.
  let fresh;
  try { await refreshWallet(); fresh = await ACTIONS[form.dataset.action](formData(form)); } catch (e) { fresh = { error: e.message }; }
  if (fresh.error || fresh.checks.some((c) => !c.ok) || JSON.stringify(fresh.call) !== JSON.stringify(p.call)) {
    status.replaceChildren(el("p", { class: "pv-error" }, "Something changed since the preview. Preview again before signing."));
    return;
  }
  const c = p.call;
  status.replaceChildren(el("p", { class: "muted" }, "Waiting for your approval in Adena…"));
  const tx = {
    messages: [{ type: "/vm.m_call", value: { caller: W.address, send: c.send ? `${c.send}ugnot` : "", pkg_path: pkg(c.realm), func: c.func, args: c.args.map(String) } }],
    gasFee: FEE_UGNOT, gasWanted: GAS, memo: "",
  };
  let r = await W.adena.DoContract(tx);
  if (r?.type === "INVALID_FORMAT") { const { gasFee, gasWanted, ...plain } = tx; r = await W.adena.DoContract(plain); } // older/newer API without fee fields
  if (!isOk(r)) {
    status.replaceChildren(el("p", { class: "pv-error" }, r?.type === "TRANSACTION_REJECTED" ? "You rejected the transaction in Adena. Nothing was sent." : `Adena: ${r?.type || "error"} ${r?.message || ""}`));
    btn.disabled = false; return;
  }
  const hash = r.data.hash;
  const link = el("a", { href: explorerTx(hash), target: "_blank", rel: "noopener" }, "View on Gnoscan");
  status.replaceChildren(el("p", { class: "muted" }, "Sent. Confirming on chain… ", link));
  try {
    const res = await confirmTx(hash, (i) => { status.firstChild.firstChild.textContent = `Sent. Confirming on chain${".".repeat((i % 3) + 1)} `; });
    const out = await p.after(res);
    const shown = [];
    if (out && /^R\d+$/.test(out)) {
      const rc = await getStruct("core", "GetReceipt", "Receipt", out);
      if (rc) shown.push(el("div", { class: "pv-receipt" }, el("p", { class: "label" }, `Receipt ${rc.ID} · confirmed`),
        el("dl", {}, ...[["kind", rc.Kind], ["settlement", rc.Settlement], ["amount", rc.Amount ? gnot(rc.Amount) : rc.Label], ["label", rc.Label], ["block", rc.Height], ["status", rc.Status]]
          .filter((x) => x[1] !== "").map(([k, v]) => el("div", {}, el("dt", {}, k), el("dd", {}, String(v))))),
        el("a", { href: webPage("core", "receipt/" + rc.ID), target: "_blank", rel: "noopener" }, "Open the receipt on gnoweb")));
    } else if (out) shown.push(el("p", {}, `${p.afterLabel || "Result"}: `, el("b", {}, out)));
    status.replaceChildren(el("div", { class: "pv-done" }, el("p", {}, el("b", {}, "Confirmed on chain"), ` in block ${res.height}. `, link),
      el("p", { class: "mono small" }, `tx ${hashB64(hash)}`), ...shown));
    log({ action: form.dataset.action, hash: hashB64(hash), height: res.height, result: out });
    refreshWallet();
  } catch (e) {
    status.replaceChildren(el("p", { class: "pv-error" }, e.message, " ", link)); btn.disabled = false;
  }
}
/** Keeps a list of this browser's confirmed transactions, for the session only. */
function log(entry) { try { const l = JSON.parse(sessionStorage.getItem("legit-tx") || "[]"); l.unshift({ ...entry, at: new Date().toISOString(), net: CHAIN_ID }); sessionStorage.setItem("legit-tx", JSON.stringify(l.slice(0, 20))); } catch { /* storage off */ } }

// ---------- page wiring ----------
function initApp() {
  $("net-line").replaceChildren("Acting on ", el("b", {}, net.label), ` (${CHAIN_ID}) · `, el("a", { href: webPath(net.core), target: "_blank", rel: "noopener" }, "legit/" + net.core.split("/legit/")[1]),
    " · ", el("a", { href: `?net=${NET_KEY === "onyx" ? "mainnet" : "onyx"}` }, `switch to ${NET_KEY === "onyx" ? "mainnet" : "Onyx testnet"}`));
  document.querySelectorAll("select[name=zone]").forEach((s) => s.replaceChildren(...net.zones.map((z) => el("option", { value: z }, z))));
  document.querySelectorAll("form[data-action]").forEach((f) => f.addEventListener("submit", (e) => { e.preventDefault(); preview(f); }));
  const tabs = [...document.querySelectorAll('[role="tab"]')];
  const select = (t) => { tabs.forEach((x) => { const on = x === t; x.setAttribute("aria-selected", on); x.tabIndex = on ? 0 : -1; $(x.getAttribute("aria-controls")).hidden = !on; }); };
  tabs.forEach((t, i) => { t.addEventListener("click", () => select(t)); t.addEventListener("keydown", (e) => { const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { const n = tabs[(i + d + tabs.length) % tabs.length]; select(n); n.focus(); } }); });
  // Deep links: app.html?pay=I3 opens the invoice tab with the id filled in.
  const q = new URLSearchParams(location.search);
  if (q.get("pay")) { document.querySelector('[name=invoice]').value = q.get("pay"); select($("t-pay")); }
  select(tabs.find((t) => t.getAttribute("aria-selected") === "true") || tabs[0]);
  if (q.get("pay")) select($("t-pay"));
  renderWallet("refused");
  // Adena injects window.adena after load; connect only when the user asks.
}
initApp();
