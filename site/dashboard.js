// Legit dashboard: every figure is a free read from the chain (see chain.js).
// It renders with textContent only, so nothing read from the chain becomes markup.
"use strict";

/** Builds an element: el("td", { class: "x" }, "text", child). */
function el(tag, attrs = {}, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === null || v === undefined || v === false) continue;
    if (k === "class") e.className = v; else e.setAttribute(k, v);
  }
  for (const k of kids) e.append(k instanceof Node ? k : String(k));
  return e;
}
const link = (href, text) => el("a", { href, target: "_blank", rel: "noopener" }, text);
const chip = (text, kind) => el("span", { class: "pill " + kind }, text);
const page = (realm, path) => `${webPath(pkg(realm))}${path ? ":" + path : ""}`;
const gnot = (u) => (Number(u) / 1e6).toLocaleString(undefined, { maximumFractionDigits: 6 });
const kv = (s) => Object.fromEntries(s.split("|").map((p) => p.split("=")));
const lines = (md) => md.split("\n").map((l) => l.trim()).filter((l) => l.startsWith("- ")).map((l) => plain(l.slice(2)));
const setText = (id, t) => { $(id).textContent = t; };
const fail = (node, cols) => node.replaceChildren(cols ? el("tr", {}, el("td", { colspan: cols, class: "muted" }, "Could not load. Try Refresh.")) : el("li", { class: "muted" }, "Could not load. Try Refresh."));

/** Registry actors in the configured markets, plus all issuers. */
async function actors() {
  const issuers = lines(await qrender("issuers", pkg("registry"))).map((l) => {
    const m = /^(.*) \((\w+), zone ([^,]*), (active|revoked)\) (g1[0-9a-z]+)$/.exec(l);
    return m && { name: m[1], kind: m[2], zone: m[3], active: m[4] === "active", addr: m[5] };
  }).filter(Boolean);
  const outlets = [];
  for (const z of net.zones) {
    const md = await qrender("zone/" + z, pkg("registry"));
    const part = md.split("## Outlets and collectors")[1] || "";
    for (const l of lines(part)) {
      const m = /^(.*) \((outlet|collector), active=(true|false)\) (g1[0-9a-z]+)$/.exec(l);
      if (m) outlets.push({ name: m[1], kind: m[2], zone: z, active: m[3] === "true", addr: m[4] });
    }
  }
  return { issuers, outlets };
}

async function loadHome() {
  const md = await qrender("");
  const m = /\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|/.exec(md);
  const counts = m ? { receipts: +m[1], invoices: +m[2], batches: +m[3], lines: +m[4] } : null;
  if (counts) {
    setText("k-receipts", counts.receipts.toLocaleString());
    setText("k-batches", counts.batches.toLocaleString());
    setText("k-lines", counts.lines.toLocaleString());
  }

  // latest receipts: rows of the home table, then each receipt page for amount and block
  const rows = [...md.matchAll(/^\| \[(R\d+)\]\([^)]*\) \| (\w+) \| (.*?) \| (\w+) \| (\w+) \|$/gm)];
  const body = $("t-receipts");
  if (!rows.length) body.replaceChildren(el("tr", {}, el("td", { colspan: 6, class: "muted" }, "No receipts yet.")));
  else {
    const details = await Promise.all(rows.map(async (r) => {
      try {
        const f = {};
        for (const l of lines(await qrender("receipt/" + r[1]))) { const x = /^([a-z ]+): (.*)$/.exec(l); if (x) f[x[1]] = x[2]; }
        return f;
      } catch { return {}; }
    }));
    body.replaceChildren(...rows.map((r, i) => {
      const amt = (details[i].amount || "").replace(/\s*\((?:the naira|[0-9]+ ugnot|NGN).*\)$/, "").replace(/^none recorded.*$/, "sale record").replace(/^\s*\(?,?\s*entered by the issuer\)?\s*$/, "sale record"); // Onyx core/v2 prints an empty amount this way
      return el("tr", {},
        el("td", {}, link(page("core", "receipt/" + r[1]), r[1])),
        el("td", {}, r[2]),
        el("td", {}, plain(r[3])),
        el("td", {}, amt || "–"),
        el("td", {}, chip(r[4] === "onchain" ? "on-chain" : "attested", r[4] === "onchain" ? "good" : "warn")),
        el("td", {}, chip(r[5], r[5] === "valid" ? "good" : "bad")));
    }));
  }

  // batches from the home page list
  const batches = lines(md.split("## Batches")[1] || "").map((l) => {
    const x = /^(\S+) \(([^)]*)\)\s*(RECALLED|EXPIRED)?$/.exec(l);
    return x && { id: x[1], category: x[2], flag: x[3] || "" };
  }).filter(Boolean);
  setText("k-batches-sub", `${batches.filter((b) => b.flag === "RECALLED").length} recalled · ${batches.filter((b) => b.flag === "EXPIRED").length} expired`);
  $("f-batches").replaceChildren(...(batches.length ? batches.map((b) => el("li", {},
    link(page("core", "batch/" + b.id), b.id), " ", el("span", { class: "muted" }, b.category), " ",
    b.flag ? chip(b.flag.toLowerCase(), "bad") : chip("active", "good"))) : [el("li", { class: "muted" }, "No batches yet.")]));
  return counts;
}

async function loadAlerts() {
  const items = lines(await qrender("recalls")).map((l) => {
    const x = /^(RECALL_LIFTED|RECALL|CLONE) batch (\S+)\s*(.*?)\s*\(block (\d+)\)$/.exec(l);
    return x && { kind: x[1], batch: x[2], detail: x[3], block: x[4] };
  }).filter(Boolean);
  setText("k-alerts", items.length.toLocaleString());
  setText("k-alerts-sub", `${items.filter((a) => a.kind === "RECALL").length} recalls · ${items.filter((a) => a.kind === "CLONE").length} clones`);
  const label = { RECALL: ["recall", "bad"], CLONE: ["clone", "bad"], RECALL_LIFTED: ["recall lifted", "good"] };
  $("f-alerts").replaceChildren(...(items.length ? items.map((a) => el("li", {},
    chip(...label[a.kind]), " ", link(page("core", "batch/" + a.batch), a.batch), " ",
    el("span", { class: "muted" }, [a.detail, "block " + a.block].filter(Boolean).join(" · ")))) : [el("li", { class: "muted" }, "No alerts.")]));
}

async function loadPeople(who) {
  const people = [...who.outlets];
  const rows = await Promise.all(people.map(async (p) => {
    const a = JSON.stringify(p.addr);
    const [stats, summary, flags] = await Promise.all([
      qevalString(`${pkg("core")}.OutletStats(${a})`).catch(() => ""),
      qevalString(`${pkg("social")}.Summary(${a})`).catch(() => ""),
      qevalString(`${pkg("core")}.RiskFlags(${a})`).catch(() => ""),
    ]);
    return { p, s: kv(stats || "sold=0|clones=0"), m: kv(summary || "score=0|reviews=0|average=0"), flags };
  }));
  $("t-sellers").replaceChildren(...(rows.length ? rows.map(({ p, s, m, flags }) => el("tr", {},
    el("td", {}, p.kind === "outlet" ? link(page("social", "seller/" + p.addr), p.name) : p.name, p.active ? "" : " (revoked)"),
    el("td", {}, p.kind), el("td", {}, p.zone),
    el("td", { class: "num" }, p.kind === "outlet" ? s.sold : "–"),
    el("td", { class: "num" }, p.kind === "outlet" ? s.clones : "–"),
    el("td", { class: "num" }, el("b", {}, m.score)),
    el("td", { class: "num" }, m.reviews === "0" ? "0" : `${m.reviews} · ${m.average}★`),
    el("td", {}, ...(!flags || flags === "NONE" ? [chip("none", "good")] : flags.split(/[|,]/).map((f) => chip(f.toLowerCase().replace(/_/g, " "), "bad")))))) :
    [el("tr", {}, el("td", { colspan: 8, class: "muted" }, "No outlets yet."))]));

  // receipts settled on-chain, summed over every registered actor
  const totals = await Promise.all([...who.issuers, ...who.outlets].map((p) =>
    qevalString(`${pkg("core")}.IssuerTotals(${JSON.stringify(p.addr)})`).then(kv).catch(() => ({}))));
  const sum = (k) => totals.reduce((t, x) => t + Number(x[k] || 0), 0);
  setText("k-volume", gnot(sum("ugnot")) + " GNOT");
  setText("k-volume-sub", `${sum("onchain")} receipts settled on-chain`);
  setText("k-split", `${sum("onchain")} on-chain · ${sum("attested")} attested`);
}

async function loadLines(count, names) {
  const box = $("f-lines");
  if (!count) { box.replaceChildren(el("p", { class: "muted" }, "No credit lines yet.")); setText("k-lines-sub", " "); return; }
  const ids = Array.from({ length: Math.min(count, 20) }, (_, i) => "L" + (i + 1));
  const data = await Promise.all(ids.map(async (id) => {
    const [lender, borrower, limit, outstanding, , status] = (await qevalString(`${pkg("core")}.Line(${JSON.stringify(id)})`)).split("|");
    const elig = kv(await qevalString(`${pkg("core")}.Eligibility(${JSON.stringify(borrower)})`).catch(() => ""));
    return { id, lender, borrower, limit: +limit, outstanding: +outstanding, status, elig };
  }));
  const owed = data.reduce((t, l) => t + l.outstanding, 0);
  setText("k-lines-sub", `${gnot(owed)} GNOT outstanding`);
  box.replaceChildren(...data.map((l) => {
    const pct = l.limit ? Math.round((l.outstanding / l.limit) * 100) : 0;
    return el("div", { class: "line-card" },
      el("div", { class: "line-top" }, link(page("core", "line/" + l.id), l.id), " ", chip(l.status, l.status === "active" ? "good" : "warn"),
        el("span", { class: "score" }, "score ", el("b", {}, l.elig.score || "–"))),
      el("p", { class: "small" }, `${names[l.lender] || l.lender} → ${names[l.borrower] || l.borrower}`),
      el("div", { class: "bar-track", role: "img", "aria-label": `${pct}% of the limit outstanding` }, el("div", { class: "bar-fill", style: null, "data-pct": pct })),
      el("p", { class: "muted small" }, `${gnot(l.outstanding)} of ${gnot(l.limit)} GNOT outstanding · overdue ${l.elig.overdue || 0} (${gnot(l.elig.overdueUgnot || 0)} GNOT) · disputes ${l.elig.disputes || 0}`));
  }));
  // widths are set from code so the CSP needs no inline styles
  box.querySelectorAll(".bar-fill").forEach((b) => { b.style.width = b.dataset.pct + "%"; });
}

async function loadMarkets(who) {
  const box = $("f-markets");
  const parts = await Promise.all(net.zones.map(async (z) => {
    const md = await qrender("levies/" + z).catch(() => "404");
    const levies = md.trim() === "404" ? [] : lines(md).map((l) => {
      const x = /^(.*) (\S+): (\d+) ugnot, (.*), period (\w+)$/.exec(l);
      return x && { name: x[1], id: x[2], amount: +x[3], label: x[4], period: { D: "daily", W: "weekly", M: "monthly" }[x[5]] || x[5] };
    }).filter(Boolean);
    const collectors = who.outlets.filter((o) => o.zone === z && o.kind === "collector");
    const office = who.issuers.find((i) => i.kind === "office" && i.zone === z);
    if (!levies.length && !collectors.length && !office) return null;
    return el("div", { class: "market" },
      el("h3", {}, z.charAt(0).toUpperCase() + z.slice(1), " ", el("span", { class: "muted small" }, office ? "· " + office.name : "")),
      el("ul", { class: "feed" },
        ...levies.map((v) => el("li", {}, el("b", {}, v.name), " ", el("span", { class: "muted" }, `${v.label} · ${gnot(v.amount)} GNOT · ${v.period}`))),
        ...collectors.map((c) => el("li", {}, chip("authorised collector", "good"), " ", c.name))),
      el("p", { class: "small" }, link(page("social", "zone/" + z), "Market board →"), " ", link(page("core", "levies/" + z), "Levies on gnoweb →")));
  }));
  const shown = parts.filter(Boolean);
  box.replaceChildren(...(shown.length ? shown : [el("p", { class: "muted" }, "No markets yet.")]));
}

async function loadBounty() {
  const md = await qrender("", pkg("bounty"));
  const pools = lines(md.split("## Claims")[0].split("## Pools")[1] || "").map((l) => {
    const x = /^(.*): (\d+) ugnot per pack, (\d+) available, (\d+) reserved$/.exec(l);
    return x && { maker: x[1], reward: +x[2], available: +x[3], reserved: +x[4] };
  }).filter(Boolean);
  const claims = lines(md.split("## Claims")[1] || "").map((l) => {
    const x = /^(C\d+): batch (\S+), (\d+) ugnot, (\w+)$/.exec(l);
    return x && { id: x[1], batch: x[2], amount: +x[3], status: x[4] };
  }).filter(Boolean);
  const avail = pools.reduce((t, p) => t + p.available, 0);
  setText("k-bounty", gnot(avail) + " GNOT");
  setText("k-bounty-sub", `${claims.filter((c) => c.status === "paid").length} claim(s) paid`);
  $("f-bounty").replaceChildren(
    el("ul", { class: "feed" },
      ...pools.map((p) => el("li", {}, el("b", {}, p.maker), " ", el("span", { class: "muted" }, `${gnot(p.reward)} GNOT per pack · ${gnot(p.available)} available`))),
      ...claims.map((c) => el("li", {}, chip(c.status, c.status === "paid" ? "good" : "warn"), ` ${c.id} · batch ${c.batch} · ${gnot(c.amount)} GNOT`)),
      ...(pools.length || claims.length ? [] : [el("li", { class: "muted" }, "No pools yet.")])));
}

function showIssuers(who) {
  $("f-issuers").replaceChildren(...(who.issuers.length ? who.issuers.map((i) => el("li", {},
    chip(i.kind, "neutral"), " ", i.name, i.zone ? el("span", { class: "muted" }, " · " + i.zone) : "", i.active ? "" : chip("revoked", "bad"))) :
    [el("li", { class: "muted" }, "No issuers yet.")]));
}

let busy = false;
async function load() {
  if (busy) return;
  busy = true;
  $("refresh").disabled = true;
  setText("updated", "Updating…");
  const guard = (p, node, cols) => p.catch(() => node && fail(node, cols));
  const homeP = loadHome();
  const whoP = actors();
  await Promise.all([
    guard(homeP, $("t-receipts"), 6),
    guard(loadAlerts(), $("f-alerts")),
    guard(loadBounty(), $("f-bounty")),
    guard(whoP.then((who) => { showIssuers(who); return Promise.all([loadPeople(who), loadMarkets(who)]); }), $("t-sellers"), 8),
    guard(Promise.all([homeP, whoP]).then(([counts, who]) => {
      const names = Object.fromEntries([...who.issuers, ...who.outlets].map((p) => [p.addr, p.name]));
      return loadLines(counts ? counts.lines : 0, names);
    }), $("f-lines")),
  ]);
  setText("updated", "Updated " + new Date().toLocaleTimeString());
  $("refresh").disabled = false;
  busy = false;
}

function init() {
  const line = $("net-line");
  line.replaceChildren("Reading live from ", el("b", {}, net.label), " · ", link(webPath(net.core), "legit/" + net.core.split("/legit/")[1]));
  $("l-receipts").href = webPath(net.core);
  $("l-alerts").href = page("core", "recalls");
  $("l-bounty").href = page("bounty", "");
  $("l-issuers").href = page("registry", "issuers");
  $("refresh").addEventListener("click", load);
  load();
  setInterval(() => { if (!document.hidden) load(); }, 60000);
}

init();
