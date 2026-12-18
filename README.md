# Legit

**Check it's real, pay the right person, turn honest trade into credit.**

Fake medicine, fake seed and fake levy collectors all thrive for one reason: nobody can check the record. Legit is a commercial trust protocol on [Gno.land](https://gno.land) built on one shared, public record, the **verifiable receipt**: who issued what, for what, how it was settled, and with what proof. Product checks, market levies, payments, supplier credit and reviews all write or read that receipt.

**Live on Gno.land mainnet** · all 7 packages · [31 transactions verified on chain](docs/WALLET_EVIDENCE.md) · [website](https://legit-wheat.vercel.app) · [demo video and submission](https://dorahacks.io/build/54776)

![Legit home page: Check it's real. Pay the right person. Turn honest trade into credit.](docs/images/home.jpg)

## Try it in 2 minutes

**1. Check a pack: free, no wallet.** Open the [pack checker](https://legit-wheat.vercel.app/#check) and press **Sold pack**. The code is hashed in your browser; only the hash goes to the chain, and the answer names the outlet that sold it.

![A pack check on mainnet: Verified sale, sold by Mainnet Test Outlet (sample)](docs/images/check.jpg)

**2. Watch it live.** The [dashboard](https://legit-wheat.vercel.app/dashboard.html) reads receipts, batches, alerts, seller scores, credit lines and markets straight from mainnet. No backend.

![The live dashboard on mainnet](docs/images/dashboard.jpg)

**3. Act with a wallet.** [Use Legit](https://legit-wheat.vercel.app/app.html) pays invoices and levies, records sales, runs supplier credit and leaves verified reviews through the Adena wallet. Every action first shows a **human-readable transaction preview** built from live chain data and the exact parameters you will sign. Known-invalid transactions are blocked before you can sign: on the right, a payment to a collector who is not authorised.

![Transaction previews: a valid levy payment, and the same payment to an unauthorised collector, blocked](docs/images/wallet.jpg)

**4. Verify it yourself.** Every receipt is public. This is a real mainnet payment made through the website ([on Gnoscan](https://gnoscan.io/transactions/details?txhash=3fSUQlKNxNY1Tep3u2mXsVULsxkDUqyJww5u6%2FYgKR4%3D)), and the receipt it wrote, read live on the home page:

![Receipt R1, read live from mainnet](docs/images/receipt.jpg)

![The payment on Gnoscan: Success, function Pay, 10,000 ugnot](docs/images/explorer.jpg)

**5. Build on it.** [abigen](https://legit-wheat.vercel.app/abigen.html) turns any deployed realm, Legit's or anyone's, into typed TypeScript and Go SDKs, MCP tools for AI agents and API docs. Agents can read and prepare transactions; they can never sign. Full reference: [tools/abigen/README.md](tools/abigen/README.md).

![The abigen documentation page](docs/images/abigen.jpg)

## Links

| | |
| --- | --- |
| Mainnet (gnoland-1) | [gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1](https://gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1) |
| Mainnet evidence | [docs/WALLET_EVIDENCE.md](docs/WALLET_EVIDENCE.md): 12 wallet actions, 6 blocked cases, 31 verified hashes, screenshots |
| Testnet (Onyx) demo | [core/v2](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2), with the GnoSwap payment ([on Gnoscan](https://gnoscan.io/transactions/details?txhash=lgiBIPj0ZwD6TJLToyujwSEAr58BY%2BW%2BagtlV%2FPHgiY%3D&chainId=onyx-1)) |
| Website | [legit-wheat.vercel.app](https://legit-wheat.vercel.app) (reads mainnet; add `?net=onyx` for the testnet demo) |
| Use Legit (wallet) | [legit-wheat.vercel.app/app.html](https://legit-wheat.vercel.app/app.html) |
| Dashboard | [legit-wheat.vercel.app/dashboard.html](https://legit-wheat.vercel.app/dashboard.html) |
| abigen | [website page](https://legit-wheat.vercel.app/abigen.html) · [reference](tools/abigen/README.md) · [generated API docs](generated/core/API.md) |
| Demo video and submission | [DoraHacks](https://dorahacks.io/build/54776) |

All issuers, outlets and batches are **sample data**, not real companies.

## The problem

- **Fake medicine slips past today's checks.** Nigeria has used scratch codes on drug packs since 2010, but the codes sit in five separate private provider databases. In 2026 NAFDAC warned of falsified Tavanic 500mg tablets on the open market ([Public Alert No. 01/2026](https://nafdac.gov.ng/public-alert-no-01-2026-sale-of-falsified-tavanic-500mg-tablet-in-nigeria/)).
- **Farm inputs are faked the same way.** Kenya's plant health agency warns that counterfeit seed can cost farmers up to half their harvest ([The Standard](https://www.standardmedia.co.ke/business/article/2001547918/farmers-risk-losing-half-their-harvest-agency-warns)). One raid seized 34,780 fake packaging stickers.
- **Market levies have no proof.** Commercial bus drivers in Lagos pay an estimated N82 billion a year to agberos, informal levy collectors, with no record of the money reaching state accounts ([ICIR, 2021](https://www.icirnigeria.org/money-for-the-boys-how-agberos-pocket-billions-of-lagos-transport-revenue/)). Traders pay two or three groups for the same levy, often with no receipt, and fake revenue agents issue fake demand notices.
- **Payments go to the wrong person.** Touts give out their own account numbers, and supplier payment details get swapped at the last minute.
- **Small sellers can't prove they're good for credit.** Pharmacies and agro-dealers run on supplier credit, but their sales and repayment records are paper or private.
- **Reviews can't be trusted.** Trustpilot removed 7.8 million fake reviews in 2025, 11% of everything submitted ([Trust Report 2026](https://business.trustpilot.com/blog/build-trusted-brand/trust-report-2026)).

In each case nobody can check the record, because it is private, scattered or missing.

## What it does

| Area | What happens |
| --- | --- |
| Goods | A maker registers a batch with its category, product, code provider, expiry and a Merkle root of secret pack codes. An authorised outlet records each sale. A second sale of the same code is kept as clone evidence. Makers and regulators can recall, and an alert goes out. A shopper checks a pack free through the bot, with no wallet, and gets one of: verified sale at a named outlet, verified code not yet sold, suspected clone, recalled, expired, wrong provider (a forged label), or unknown. |
| Levies | A revenue office or market association (registry kind `office`) publishes levies and authorised collectors for its market. Traders pay on-chain, or the collector records cash as an *attested* receipt. A second payment for the same period is refused. Anyone can check whether a levy and a collector are real. |
| Legit Pay | Registered sellers invoice. Money goes to their registered payee in the same transaction. Changing a payee needs the issuer's approval and 24 hours. Legit Pay never holds funds. Refunds, disputes and corrections are new linked receipts, so history is never overwritten. Invoice and receipt pages show the issuer's naira figure next to the GNOT amount. |
| Credit | A supplier offers a line and the dealer accepts it. Stock is advanced and repaid in parts, each marked on time or late. Any lending app can read a dealer's eligibility: score, overdue advances and the amount still owed on them, clones, disputes, refund ratio and self-dealing. The score informs lenders and never approves credit. |
| Swap | Pay an invoice with an allowlisted token through GnoSwap, using wrapped GNOT, token approvals, a maximum input, a minimum output check and a deadline. The seller receives wrapped GNOT. A shortfall reverts everything. |
| Bounty | Makers fund an isolated pool, the only part of Legit that holds money. A claim needs clone evidence, a commit-reveal of the pack code, and an independent regulator's approval. Makers, the outlets involved and their issuers can't claim, and payouts are capped. |
| Social | One review per sale or receipt; pack reviews show only the outlet and rating. Market boards accept posts only from recent receipt holders, with a rate limit. Collector reports are unlocked by a cash-receipt code and are pseudonymous. Recalls and clones produce public alerts. |
| abigen | Turns any deployed realm into typed Go and TypeScript SDKs, MCP tools for AI agents and API docs. Struct results come back with named fields. Reads are free; writes always need a signer and are never auto-signed. Legit's bot, seller tools and API docs are generated this way. |

Every check repeats the same limit: **a valid code proves the code, not the product's physical quality.**

## Why Gno.land

- **One neutral record.** A forged provider label fails against the maker's own registration.
- **Free reads.** Checking needs no wallet and no GNOT.
- **Atomic settlement.** Payment, receipt and levy status change together or not at all.
- **Composable by design.** Pure packages for proofs and scoring, read functions any app can use, and an allowlist that lets approved realms integrate writes.
- **Readable code.** Anyone can audit the deployed source, and every batch, market, seller, invoice and alert has a page on gnoweb.

## Demo

The video follows [docs/DEMO.md](docs/DEMO.md), which maps each step to a section of `demo/seed.sh` and the page to show:

1. A maker registers medicine and seed batches.
2. A pharmacy sells a pack, and the shopper sees "verified sale".
3. A cloned pack is flagged.
4. A forged label and an expired batch are caught.
5. A regulator recalls a batch.
6. A trader pays the daily levy on-chain. A second payment and an unauthorised collector are both refused.
7. A payee-change attempt is held by the cooling period.
8. A supplier advances stock on credit, the dealer repays in two parts, and the eligibility check updates.
9. A verified review and a board post are made, and a replayed code is rejected.
10. abigen generates SDKs and agent tools from Legit's deployed path.

The seed also funds and pays a clone bounty and pays an invoice in GNS through GnoSwap.

## Architecture

```
p/codeproof   Merkle proofs, code hashing, commit-reveal
p/legitscore  score and risk flags
r/registry    issuers, outlets, collectors, revocation, integrator and token allowlists
r/core        receipts, goods, levies, payees, Legit Pay, credit
r/social      reviews, boards, reports, alerts
r/bounty      the only realm that holds money
r/swap        GnoSwap adapter that settles through core.PayFor
```

Imports go one way: `codeproof, legitscore <- registry <- core <- social, bounty, swap`.

Security rules, each covered by a test against the real Gno runtime:

- Writes check the caller's role with `cur.Previous()`.
- Payable functions accept direct user calls only, with the exact amount.
- State is saved before coins move.
- Other realms can write only through functions the admin has allowlisted for them.
- Getters return copies, never pointers into realm state.
- User text is sanitised before it is rendered.

## Status

Last updated 2026-12-15 UTC. Commands and outputs are in [docs/BUILD_LOG.md](docs/BUILD_LOG.md).

| Component | Implemented | Tested | Onyx testnet | Mainnet (gnoland-1) |
| --- | --- | --- | --- | --- |
| codeproof | yes | yes | `v1` | `v1`, live |
| legitscore | yes | yes | `v1` | `v1`, live |
| registry | yes | yes | `v1` | `v1`, live |
| core: receipts, goods, levies, payees, Legit Pay | yes | yes | `v2` (`v1` is an older build) | `v1`, live |
| core: credit | yes | yes | `v2` | `v1`, live |
| social | yes | yes | `v1` | `v1`, live |
| bounty | yes | yes | `v1` | `v1`, live |
| swap, paying with wrapped GNOT | yes | yes | `v1` | `v1`, live |
| swap, GnoSwap route | yes | yes, one live payment on Onyx (GNS -> wrapped GNOT, receipt R10) | `v1` | `v1`, live (not yet exercised on mainnet) |
| abigen and its MCP server | yes | yes; SDKs and docs regenerated from the mainnet deployment | n/a | n/a |
| website wallet actions (Adena) | yes | yes, 12 actions and 6 blocked cases on mainnet ([evidence](docs/WALLET_EVIDENCE.md)) | n/a | live |
| Telegram bot | yes | commands tested live; not run against Telegram yet | n/a | n/a |

The whole demo flow ran on Onyx with `demo/seed.sh onyx` on 2026-12-15, including the GnoSwap payment. Sample pages:
[home](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2) ·
[batch](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2:batch/AMX-2412) ·
[invoice paid through GnoSwap](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2:invoice/I2) ·
[credit line](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v2:line/L1) ·
[alerts](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/social/v1:alerts) ·
[market board](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/social/v1:zone/oshodi) ·
[seller](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/social/v1:seller/g1rk82cpgvzezmxau5tg4ha68rpc63pyh6yna06e) ·
[bounty](https://onyx.testnets.gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/bounty/v1).
The same flow also passes on a local chain with [demo/rehearse-local.sh](demo/rehearse-local.sh).

## API

abigen's full documentation: [tools/abigen/README.md](tools/abigen/README.md) and the [abigen page on the website](https://legit-wheat.vercel.app/abigen.html).


Generated by abigen: [core](generated/core/API.md), [registry](generated/registry/API.md), [social](generated/social/API.md), [bounty](generated/bounty/API.md), [swap](generated/swap/API.md). Each folder also holds `sdk.ts`, `sdk.go` with its decoder `qeval.go`, and `mcp.json`. [example-wugnot](generated/example-wugnot/API.md) is the same output for a realm Legit does not own.

```sh
# any deployed realm
cd tools/abigen && go run . -pkg gno.land/r/gnoland/wugnot -remote https://rpc.gno.land:443 -out ./out

# agent tools: reads run, writes return a command for a person to sign
node tools/abigen/mcp-server.mjs generated/core/mcp.json generated/registry/mcp.json
```

What abigen reads from the source:

| From | Becomes |
| --- | --- |
| a first parameter of type `realm` | a write: needs a signer, never auto-signed |
| exported struct types | TS interfaces and Go structs; `GetReceipt("R10")` returns `[Receipt, boolean]` with named fields, not raw text |
| named results | an object: `Stats(addr)` returns `{ sold, clones, paid, ... }` |
| `@auth` / `@public` | the access line in every SDK, tool and doc. abigen never infers who may call a function; untagged ones are marked undocumented |
| `@payable` | the only writes that accept coins. The SDKs and MCP tools refuse coins on any other write |
| `@gas N` | the gas and fee in the SDKs, MCP commands and docs (default 50M; swap's `PayInvoice` needs 200M) |

The vm/qeval decoder is written three times (Go, TS, the MCP server's JS) and all three are tested on real Onyx output. The generated Go SDKs are compiled and vetted against the gno client library.

```sh
cd tools/abigen && go test ./...                 # parser, decoders, generators, Legit's tags
node --test tools/abigen/qeval.test.mjs          # TS and MCP decoders, MCP server end to end
```

The SDKs in `generated/` are generated from the mainnet deployment (`tools/generate.sh mainnet`): every Legit function carries its access tag, and swap's `PayInvoice` requests 200M gas.

## Run it

```sh
# realm tests, in any folder under gno/ (needs the gno toolchain)
gno test -v .

# mint a batch: codes.csv is secret, qr.csv goes on the labels
cd tools/legit-mint && go run . batch --id AMX-2412 --category medicine --count 16 --out ./out

# deploy and seed sample data (asks for your keybase password)
bash deploy/deploy.sh onyx
bash demo/seed.sh onyx

# bot (Node 24 or later)
cd bot && npm install && npm test && TELEGRAM_BOT_TOKEN=... npm start
```

The bot hashes codes itself, keeps no message logs, and holds no key. Its seller tools prepare a link that you sign in your own wallet.

## Privacy

- A purchase receipt holds hashes, not the medicine or batch. The sale transaction itself does name the batch and pack number, because the realm has to check them.
- A shopper's check is a read, so nothing is written on-chain. The RPC node sees the code's hash, never the code.
- Share cards are opt-in and contain no addresses.
- Hashes of guessable values can be reversed by trying them. Collector reports are pseudonymous, not more than that.
- Reviewing a pack or reporting a collector reveals its code publicly. Each code works once.

## Honest limits

- A valid code does not prove physical quality.
- A QR code can be photocopied, so it only counts together with its scratched code.
- Pack codes have about 50 bits. The hash on the label could be brute-forced by someone with serious hardware.
- A dishonest outlet can record a sale twice to make another seller look bad. Clone flags are evidence to investigate, not a verdict.
- The credit score can be gamed, so it only informs lenders.
- Reviews and board posts are gated by receipts, which reduces fake participation but does not end it.
- Each record locks a storage deposit, about 0.22 GNOT for a typical sale. Someone has to fund it.
- GNOT is volatile and Gno.land has no naira price feed. The naira figure is typed in by the issuer.
- Swaps depend on GnoSwap liquidity.
- If a supplier is revoked, its dealers cannot repay on-chain until it is restored.
- The registry admin is a single key.
- All issuers in the demo are samples, not real organisations.

## What's next

Legit already runs end to end on mainnet. What would take it from a working protocol to a working service:

1. **A real pilot.** One market office and one pharmacy group as registered issuers instead of samples: their levies, their batches, their outlets. The protocol needs no change for this; the work is onboarding and labels.
2. **Reach people without smartphones.** Put the Telegram bot live, and add an SMS or USSD check so a shopper with a feature phone can verify a pack. The check is already a free read, so this is a gateway, not a protocol change.
3. **Naira settlement.** Swap GNOT for a naira stablecoin or a price feed as soon as one exists on Gno.land; until then the naira figure stays an issuer-entered label, clearly marked.
4. **Close the two open tests.** A payment signed in the Adena extension itself, and the GnoSwap route exercised on mainnet (it is live there; so far it has only run on Onyx).
5. **On-chain clear signing (planned).** Move the transaction-preview rules from the website into a realm, so any wallet can show the same human-readable preview before signing.
6. **abigen as a standalone tool.** Publish it as its own Go module and npm package, estimate gas by simulation, support struct and list arguments, and add live SDK write tests.
7. **Before real money: an external security review**, and a multi-signature registry admin in place of the single key.

## Credits

Built with the Gno standard packages `avl`, `bptree`, `ufmt`, `sanitize`, `grc20reg` and `wugnot` from [gnolang/gno](https://github.com/gnolang/gno). The payable-call guard follows the official Gno security guide. Swaps use [GnoSwap](https://github.com/gnoswap-labs/gnoswap).
