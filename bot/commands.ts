// What the bot answers. Pure request -> reply: no logging, and the only state is the rate
// limiter. Secret codes are hashed here and never leave this process.
import { createHash } from "node:crypto";
import type { CoreClient } from "./sdk/core/sdk.ts";
import type { RegistryClient } from "./sdk/registry/sdk.ts";

export const QUALITY_NOTE = "A valid code proves the code, not the product's physical quality.";
export const CHECK_HINT = "Send: /check <QR text> <scratched code> [provider named on the label]";

export interface Deps { core: CoreClient; registry: RegistryClient; web: string }
export interface Reply { text: string; card?: string }

const sha = (s: string) => createHash("sha256").update(s, "utf8").digest("hex");
const isHash = (s: string) => /^[0-9a-f]{64}$/.test(s);
const isAddr = (s: string) => /^g1[0-9a-z]{38}$/.test(s);
const isId = (s: string) => /^[A-Za-z0-9_-]{1,32}$/.test(s);

/** Turns a gnoweb markdown page into plain text for a chat: no markup, links or escapes. */
export function plain(md: string): string {
  return md.replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/[#*`]/g, "").replace(/\\([\\`*_{}\[\]()#+\-.!|<>~])/g, "$1").trim();
}

/** Turns CheckHash's answer into words for a shopper. */
export function explain(status: string): string {
  const [code, a] = status.split("|");
  switch (code) {
    case "VERIFIED_SALE": return `✅ Verified sale at ${a}. If you did not buy it there, do not trust this pack.`;
    case "VERIFIED_CODE_UNSOLD": return "🟡 Verified code, but no sale is recorded. Ask the seller to record the sale now.";
    case "SUSPECTED_CLONE": return "🔴 Suspected clone: this code was sold more than once. Do not use the pack.";
    case "RECALLED": return `🔴 Recalled (${a}). Do not use the pack. Return it to the seller.`;
    case "EXPIRED": return "🔴 Expired. Do not use the pack.";
    case "WRONG_PROVIDER": return "🔴 Wrong provider: the label names a different code provider than the maker registered.";
    case "BAD_CODE": return "🔴 Unknown: this code is not in the maker's batch.";
    case "UNKNOWN_BATCH": return "🔴 Unknown: no maker registered this batch.";
  }
  return "Could not read the answer. Try again.";
}

async function check(d: Deps, [qr = "", code = "", ...provider]: string[]): Promise<Reply> {
  const m = /^LEGIT:([A-Za-z0-9_-]{1,32}):(\d{1,7}):([0-9a-f]{64}):([0-9a-f]*)$/.exec(qr);
  if (!m) return { text: `That is not a Legit QR code. ${CHECK_HINT}` };
  if (!code) return { text: `The QR code alone can be photocopied. Scratch the label and add the hidden code.\n${CHECK_HINT}` };
  const [, batch, index, h, proof] = m;
  const status = sha(code.toUpperCase()) === h
    ? await d.core.checkHash(batch, Number(index), h, proof, provider.join(" "))
    : "BAD_CODE";
  const verdict = explain(status);
  // The card names no person, pack number or code. It is sent only when asked for.
  return { text: `${verdict}\n\n${QUALITY_NOTE}`, card: `Legit check for batch ${batch}\n${verdict}\n\n${QUALITY_NOTE}` };
}

const usage: Record<string, string> = {
  levy: "/levy <market> <levy name>",
  collector: "/collector <market> <address>",
  paid: "/paid <market> <levy id> <payer ref> <period, e.g. D:20261215>",
  payee: "/payee <seller address> [bank commitment]",
  invoice: "/invoice <id, e.g. I1>",
  eligibility: "/eligibility <dealer address>",
};

export const HELP = `Legit checks goods, levies, sellers and invoices on Gno.land. Checks are free and need no wallet.

/check <QR text> <scratched code> [provider named on the label]
${Object.values(usage).join("\n")}
/recalls - latest recalls and clone alerts
/alerts on|off - get new recalls here
/seller - prepare a transaction to sign in your own wallet

Add the word card at the end of /check to get a message you can share.`;

/** Seller mode prepares links. The bot holds no key, so it can never sign or send. */
function seller(d: Deps, args: string[]): string {
  const core = d.core.pkgPath.replace("gno.land", d.web);
  const link = (fn: string, q: Record<string, string>) =>
    `${core}$help&func=${fn}${Object.entries(q).map(([k, v]) => `&${k}=${encodeURIComponent(v)}`).join("")}`;
  const [what = "", ...a] = args;
  if (what === "sell") {
    const m = /^LEGIT:([A-Za-z0-9_-]{1,32}):(\d{1,7}):([0-9a-f]{64}):([0-9a-f]*)$/.exec(a[0] ?? "");
    if (m) return `Review and sign in your own wallet:\n${link("Sell", { batchID: m[1], index: m[2], hHex: m[3], proofHex: m[4] })}`;
  }
  if (what === "invoice" && /^[1-9]\d{0,15}$/.test(a[0] ?? "") && a[1]) {
    return `Review and sign in your own wallet:\n${link("CreateInvoice", {
      amountUgnot: a[0], label: a[1], purposeHashHex: sha(a.slice(2).join(" ") || "goods"), ttlBlocks: "17280", kind: "goods", refHashed: "" })}`;
  }
  if (what === "recall" && isId(a[0] ?? "") && /^[A-Z0-9_]{1,32}$/.test(a[1] ?? "")) {
    return `Review and sign in your own wallet:\n${link("Recall", { batchID: a[0], reasonCode: a[1] })}`;
  }
  return "Seller tools prepare a link. You sign it in your own wallet; this bot holds no keys.\n\n/seller sell <QR text>\n/seller invoice <ugnot> <naira label> [purpose]\n/seller recall <batch> <REASON_CODE>";
}

/** Formats the realm's "kind|batch|detail|height" alert lines. */
export function formatAlert(line: string): string {
  const [kind, batch, detail] = line.split("|");
  if (kind === "RECALL") return `🔴 Recall: batch ${batch} (${detail}). Do not use it.`;
  if (kind === "RECALL_LIFTED") return `🟢 Recall lifted: batch ${batch}.`;
  return `🟠 Suspected clone in batch ${batch}. Check before you buy.`;
}

export async function answer(d: Deps, text: string): Promise<Reply> {
  const [cmd = "", ...args] = text.trim().split(/\s+/);
  const name = cmd.replace(/^\//, "").replace(/@\w+$/, "").toLowerCase();
  const { core, registry } = d;
  const page = (path: string) => `${core.pkgPath.replace("gno.land", d.web)}:${path}`;
  const bad = { text: `Send: ${usage[name]}` };
  switch (name) {
    case "start": case "help": return { text: HELP };
    case "check": return check(d, args);
    case "levy": {
      const [zone = "", ...rest] = args;
      if (!isId(zone) || rest.length === 0) return bad;
      const ok = await core.isApproved(zone, rest.join(" "));
      return { text: ok ? `✅ Approved levy in ${zone}. Amounts: ${page("levies/" + zone)}` : `🔴 No approved levy with that name in ${zone}. Do not pay it. Approved levies: ${page("levies/" + zone)}` };
    }
    case "collector": {
      const [zone = "", addr = ""] = args;
      if (!isId(zone) || !isAddr(addr)) return bad;
      return (await registry.isCollector(addr, zone))
        ? { text: `✅ ${await registry.nameOf(addr)} is an authorised collector in ${zone}.` }
        : { text: `🔴 Not an authorised collector in ${zone}. Do not pay.` };
    }
    case "paid": {
      const [zone = "", levy = "", ref = "", period = ""] = args;
      if (!isId(zone) || !isId(levy) || !isHash(ref) || !/^[DWM]:\d{6,8}$/.test(period)) return bad;
      const id = await core.paid(zone, levy, ref, period);
      return { text: id ? `✅ Already paid for ${period}. Receipt ${page("receipt/" + id)}` : `Not paid for ${period}.` };
    }
    case "payee": {
      const [addr = "", bank = ""] = args;
      if (!isAddr(addr) || (bank !== "" && !isHash(bank))) return bad;
      const payee = await core.payeeOf(addr);
      if (!payee) return { text: "🔴 No active payee for this seller. Do not pay." };
      const words: Record<string, string> = {
        MATCH: "✅ The bank details match the registered payee.",
        NO_MATCH: "🔴 The bank details do not match the registered payee. Do not pay.",
        CHANGED_PENDING: "🟠 A payee change is waiting (24-hour hold). Confirm with the seller in person.",
        REVOKED: "🔴 This seller is no longer active. Do not pay.",
      };
      const match = bank ? `\n${words[await core.verifyPayee(addr, bank)] ?? "Unknown seller."}` : "";
      return { text: `${await registry.nameOf(addr)} is paid at ${payee}${match}` };
    }
    case "invoice": {
      if (!/^I\d{1,12}$/.test(args[0] ?? "")) return bad;
      const md = await core.render("invoice/" + args[0]);
      return { text: md === "404" ? "🔴 Unknown invoice. Do not pay." : `${plain(md)}\n\n${page("invoice/" + args[0])}` };
    }
    case "eligibility": {
      if (!isAddr(args[0] ?? "")) return bad;
      const facts = (await core.eligibility(args[0])).split("|").join("\n");
      return { text: `${facts}\n\nThis informs a lender. It never approves credit.` };
    }
    case "recalls": {
      const lines = (await core.alerts(0)).split("\n").filter(Boolean).slice(0, 10);
      return { text: lines.length ? lines.map(formatAlert).join("\n") : "No recalls or clone alerts." };
    }
    case "seller": return { text: seller(d, args) };
  }
  return { text: HELP };
}

/** Allows n messages per chat per minute. */
export function limiter(n: number, now: () => number = Date.now) {
  const seen = new Map<number, number[]>();
  return (chat: number): boolean => {
    const t = now();
    if (seen.size > 10_000) seen.clear();
    const recent = (seen.get(chat) ?? []).filter((x) => t - x < 60_000);
    if (recent.length >= n) return false;
    seen.set(chat, [...recent, t]);
    return true;
  };
}
