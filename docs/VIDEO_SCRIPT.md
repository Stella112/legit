# Legit demo video script

About 3 minutes. Record your screen in one browser window, zoomed to 110–125% so text is readable. Read the **Say** lines; do the **Show** steps as you speak. It is fine to pause the recording between scenes.

Before you start, open these tabs in order:

1. https://legit-wheat.vercel.app
2. https://legit-wheat.vercel.app/dashboard.html
3. https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2:receipt/R10
4. https://github.com/Stella112/legit
5. https://github.com/Stella112/legit/blob/main/generated/core/API.md

---

## 1. The problem (0:00–0:25)

**Show:** tab 1, the top of the home page.

**Say:**
> This is Legit, a commercial trust protocol on Gno.land.
> In Nigeria, drug packs carry scratch codes, but the codes sit in separate private databases, and fake packs still get through. Farm seed is faked the same way. Traders pay market levies to touts with no receipt, payments go to the wrong account, and small sellers can't prove they're good for credit.
> In every case, nobody can check the record. Legit puts that record on one shared, public chain.

## 2. Check a pack (0:25–1:05)

**Show:** scroll to "Check a pack". Click **Sold pack**, then **Check**.

**Say:**
> Anyone can check a pack for free, with no wallet. The code never leaves the phone: only its hash is sent to the chain.
> This one is a verified sale, and it names the outlet that sold it.

**Show:** click **Cloned pack**, then **Check**.

**Say:**
> This code was sold twice, so Legit flags a suspected clone.

**Show:** click **Forged label**, then **Check**.

**Say:**
> This label names a different code provider than the maker registered, so the label may be forged.
> Every answer repeats the same limit: a valid code proves the code, not the product's physical quality.

## 3. The live dashboard (1:05–1:50)

**Show:** tab 2. Point at the totals, then scroll slowly.

**Say:**
> Everything here is read live from the Onyx testnet. All the names are sample data.
> Every action writes the same record: a verifiable receipt. Here are ten of them: sales, invoices, a market levy, credit advances and repayments.
> Recalls and clone alerts are public. Each seller has a score built from sales, clones and reviews.
> A supplier advanced stock on credit, the dealer repaid on time, and the eligibility score went up. Any lender can read it, but the score never approves credit on its own.
> And here are the market levies, with the one authorised collector for Oshodi market.

## 4. A payment through GnoSwap (1:50–2:15)

**Show:** tab 3, receipt R10.

**Say:**
> This receipt is an invoice paid with a different token through GnoSwap. The swap and the payment happen in one transaction, and the seller receives wrapped GNOT straight to their registered payee. If the swap falls short, everything reverts. Legit never holds the money.

## 5. Built to be reused (2:15–2:45)

**Show:** tab 4, scroll past the "What it does" table. Then tab 5.

**Say:**
> Legit is seven Gno packages, all tested and live on Onyx.
> We also built abigen. It reads any deployed realm and generates typed Go and TypeScript SDKs, docs, and tools for AI agents. Reads are free. Writes are never signed automatically: an agent can only prepare a command for a person to sign.
> Our Telegram bot and these API docs were generated this way.

## 6. Close (2:45–3:00)

**Show:** tab 1, top of the page.

**Say:**
> Legit: check it's real, pay the right person, and turn honest trade into credit. Thanks for watching.

---

Upload to YouTube as **Unlisted** (or to Loom) and paste the link into the DoraHacks **+ Video** field.
