// Legit's Telegram bot, built on the SDK abigen generated from the deployed realms.
//
//   TELEGRAM_BOT_TOKEN=... node bot.ts
//
// It logs error types only: never messages, codes, references or addresses. The only thing
// it stores is the list of chats that asked for recall alerts (subscribers.json).
import { readFileSync, writeFileSync } from "node:fs";
import { CoreClient } from "./sdk/core/sdk.ts";
import { RegistryClient } from "./sdk/registry/sdk.ts";
import { answer, formatAlert, limiter, type Deps } from "./commands.ts";

const token = process.env.TELEGRAM_BOT_TOKEN;
if (!token) {
  console.error("Set TELEGRAM_BOT_TOKEN (from @BotFather) in the environment.");
  process.exit(1);
}
const deps: Deps = { core: await CoreClient.create(), registry: await RegistryClient.create(), web: process.env.GNOWEB ?? "https://latest.testnets.gno.land" };
const allow = limiter(20);

const STORE = new URL("subscribers.json", import.meta.url);
const subscribers = new Set<number>((() => { try { return JSON.parse(readFileSync(STORE, "utf8")); } catch { return []; } })());
const save = () => writeFileSync(STORE, JSON.stringify([...subscribers]), { mode: 0o600 });

// Errors can carry the request URL, which contains the token, so only a type is logged.
const note = (where: string, e: unknown) => console.error(new Date().toISOString(), where, e instanceof Error ? e.name : "error");

async function telegram(method: string, body: object, timeout = 15_000): Promise<any> {
  const res = await fetch(`https://api.telegram.org/bot${token}/${method}`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body), signal: AbortSignal.timeout(timeout) });
  const json: any = await res.json();
  if (!json.ok) throw Object.assign(new Error("telegram"), { name: `Telegram${json.error_code}` });
  return json.result;
}
const say = (chat: number, text: string) => telegram("sendMessage", { chat_id: chat, text: text.slice(0, 4000), link_preview_options: { is_disabled: true } });

async function handle(chat: number, text: string): Promise<void> {
  if (!allow(chat)) return void (await say(chat, "Too many requests. Wait a minute and try again."));
  const sub = /^\/alerts(?:@\w+)?\s+(on|off)\s*$/i.exec(text);
  if (sub) {
    const on = sub[1].toLowerCase() === "on";
    if (on) subscribers.add(chat); else subscribers.delete(chat);
    save();
    return void (await say(chat, on ? "You will get new recalls and clone alerts here. /alerts off stops them." : "Alerts are off and this chat is forgotten."));
  }
  const wantsCard = /^\/check/i.test(text) && /\scard\s*$/i.test(text);
  const reply = await answer(deps, wantsCard ? text.replace(/\scard\s*$/i, "") : text);
  await say(chat, reply.text);
  if (wantsCard && reply.card) await say(chat, reply.card);
}

// Pushes alerts that are new since the bot started. Each line ends in its block height.
let lastAlerts: string[] | undefined;
async function pushAlerts(): Promise<void> {
  const lines = (await deps.core.alerts(0)).split("\n").filter(Boolean);
  const known = lastAlerts;
  lastAlerts = lines;
  if (!known) return;
  const at = known.length ? lines.findIndex((l) => l === known[0]) : lines.length;
  for (const line of lines.slice(0, at < 0 ? lines.length : at).reverse()) {
    for (const chat of subscribers) {
      try { await say(chat, formatAlert(line)); } catch (e) {
        if (e instanceof Error && e.name === "Telegram403") { subscribers.delete(chat); save(); } else note("alert", e);
      }
    }
  }
}
setInterval(() => pushAlerts().catch((e) => note("alerts", e)), 20_000);
await pushAlerts().catch((e) => note("alerts", e));

console.log("Legit bot running");
for (let offset = 0; ;) {
  try {
    for (const u of await telegram("getUpdates", { offset, timeout: 30, allowed_updates: ["message"] }, 45_000)) {
      offset = u.update_id + 1;
      const { chat, text } = u.message ?? {};
      if (!chat || typeof text !== "string") continue;
      handle(chat.id, text).catch(async (e) => {
        note("message", e);
        await say(chat.id, "The network did not answer. Try again in a minute.").catch(() => {});
      });
    }
  } catch (e) {
    note("poll", e);
    await new Promise((r) => setTimeout(r, 3000));
  }
}
