import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { answer, limiter, plain, QUALITY_NOTE, type Deps } from "./commands.ts";
import { parseResults } from "./sdk/core/sdk.ts";

const CODE = "ABCDEFGHJK";
const H = createHash("sha256").update(CODE).digest("hex");
const QR = `LEGIT:AMX-2412:3:${H}:${"ab".repeat(32)}`;

// Records what would reach the network, to prove the secret code never does.
function fake(status: string) {
  const sent: unknown[] = [];
  const deps = {
    web: "https://web",
    registry: {},
    core: { pkgPath: "gno.land/r/x/core/v1", checkHash: async (...a: unknown[]) => { sent.push(a); return status; } },
  } as unknown as Deps;
  return { deps, sent };
}

test("a check sends the hash, never the code", async () => {
  const { deps, sent } = fake("VERIFIED_SALE|Ade Pharmacy|12");
  const r = await answer(deps, `/check ${QR} ${CODE.toLowerCase()}`);
  assert.match(r.text, /Verified sale at Ade Pharmacy/);
  assert.ok(r.text.includes(QUALITY_NOTE) && r.card?.includes(QUALITY_NOTE));
  assert.equal(sent.length, 1);
  assert.ok(!JSON.stringify(sent).includes(CODE));
  assert.ok(!r.card?.includes(CODE) && !r.card?.includes(H));
});

test("a wrong scratched code is never a pass", async () => {
  const { deps, sent } = fake("VERIFIED_SALE|Ade Pharmacy|12");
  assert.match((await answer(deps, `/check ${QR} WRONGCODE`)).text, /Unknown/);
  assert.equal(sent.length, 0);
});

test("a QR code without its scratched code is refused", async () => {
  const { deps, sent } = fake("VERIFIED_SALE|Ade Pharmacy|12");
  assert.match((await answer(deps, `/check ${QR}`)).text, /can be photocopied/);
  assert.equal(sent.length, 0);
});

test("every status has words and the quality note", async () => {
  for (const s of ["VERIFIED_CODE_UNSOLD", "SUSPECTED_CLONE|1", "RECALLED|X", "EXPIRED", "WRONG_PROVIDER", "BAD_CODE", "UNKNOWN_BATCH"]) {
    const r = await answer(fake(s).deps, `/check ${QR} ${CODE}`);
    assert.doesNotMatch(r.text, /Could not read/);
    assert.ok(r.text.includes(QUALITY_NOTE), s);
  }
});

test("bad input gets usage, not a query", async () => {
  for (const c of ["levy", "collector", "paid", "payee", "invoice", "eligibility"]) {
    assert.match((await answer(fake("").deps, `/${c} "); evil(`)).text, new RegExp(`^Send: /${c}`));
  }
});

test("seller mode only prepares a link", async () => {
  const r = await answer(fake("").deps, "/seller recall AMX-2412 BAD_LOT");
  assert.match(r.text, /https:\/\/web\/r\/x\/core\/v1\$help&func=Recall&batchID=AMX-2412&reasonCode=BAD_LOT/);
});

test("rate limit", () => {
  let t = 0;
  const allow = limiter(2, () => t);
  assert.deepEqual([allow(1), allow(1), allow(1), allow(2)], [true, true, false, true]);
  t = 60_001;
  assert.ok(allow(1));
});

test("parseResults reads vm/qeval output", () => {
  assert.deepEqual(parseResults('("a\\"|b" string)\n(12 int64)\n(true bool)\n(3 int)\n("g1x" .uverse.address)'), ['a"|b', 12n, true, 3, "g1x"]);
});

test("gnoweb pages become plain chat text", () => {
  assert.equal(plain("# Invoice I2\n\n- issuer: **Ade Pharmacy \\(sample\\)**\n- receipt: [R10](/r/x:receipt/R10)\n- note: N500\\."),
    "Invoice I2\n\n- issuer: Ade Pharmacy (sample)\n- receipt: R10\n- note: N500.");
});
