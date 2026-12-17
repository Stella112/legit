# Wallet actions: evidence on Gno.land mainnet

Run on **2026-12-17, 15:23–15:40 UTC** (reviews at 20:25–20:40 UTC, after `social` went live), on `gnoland-1`, through the live website
<https://legit-wheat.vercel.app/app.html?net=mainnet>. Every hash below was then read back from
`https://rpc.gno.land` (`/tx`) and confirmed successful; the resulting receipts and the credit line were read
with `GetReceipt` and `Line`. All names are **sample data**, not real companies. Amounts are deliberately tiny.

## How the run was done

- **The website is the real one.** Each action went through its form, the live-chain transaction preview, the
  checks that block known-invalid transactions, the re-check right before signing, the on-chain confirmation
  and the receipt display. Screenshots of the preview and of the confirmation are linked per row.
- **The wallet was a scripted stand-in, not the Adena extension.** It implements the Adena calls the page uses
  (`AddEstablish`, `GetAccount`, `GetNetwork`, `On`, `DoContract`, from docs.adena.app) and signs in Node with
  throwaway test keys, one per role. The keys never entered the page. Adena's own approval pop-up is therefore
  not covered by this run.
- **Setup the website does not offer** (registering an outlet, a collector, a batch and a levy) was signed
  directly with the same test keys. The deployer key (owner, CLI) only funded the test keys and registered three
  sample issuers, which is admin-only.

Test accounts:

| Role | Address |
| --- | --- |
| maker | `g1mqtev0vath3c625zw020clcwx0as9e5kxf5nuy` |
| provider | `g15uz4wytq5vumq2592h9p9km0u2cezutjfcceen` |
| office | `g18u6chcpk0rqxz0r2l642zjakrrz059ay3yz078` |
| outlet | `g1jjdkc9fr86egd3fvgzenug3ch659z4gjvgcq98` |
| collector | `g1pnmf72g4anlmsnpxw5jand7h0x2jqv0tpvd5uy` |
| buyer | `g1674g3at940lj3g8vnder27mjuan3j2l339ay69` |

## Website actions (12 in total: 10 here, 2 reviews below, all confirmed on mainnet)

| # | Action | Signer | Tx | Block | Gas used |
| --- | --- | --- | --- | --- | --- |
| 01 | Seller > Bind your payee (maker) ([preview](evidence/mainnet/01-maker-bind-payee-preview.jpg), [confirmed](evidence/mainnet/01-maker-bind-payee-done.jpg)) | maker | [`CfgWyMjiaNj4…`](https://gnoscan.io/transactions/details?txhash=CfgWyMjiaNj421hbz%2Fr7TzqFWfcQbJnaU%2BP9EK0YBX0%3D) | 2350491 | 9,264,173 |
| 02 | Seller > Bind your payee (collector) ([preview](evidence/mainnet/02-collector-bind-payee-preview.jpg), [confirmed](evidence/mainnet/02-collector-bind-payee-done.jpg)) | collector | [`xoxoFdiS2Qeh…`](https://gnoscan.io/transactions/details?txhash=xoxoFdiS2Qeh7ryuSWjvKjG21udkU0xNeT11jwASqA0%3D) | 2350502 | 10,416,303 |
| 03 | Seller > Create an invoice: 0.01 GNOT, N100 → **I1** ([preview](evidence/mainnet/03-create-invoice-preview.jpg), [confirmed](evidence/mainnet/03-create-invoice-done.jpg)) | maker | [`joIZD0MaY+xW…`](https://gnoscan.io/transactions/details?txhash=joIZD0MaY%2BxWrbwJA1WuzXwJc8QUrRtVTWLvGBgVzoA%3D) | 2350513 | 11,666,340 |
| 04 | Pay an invoice I1 → receipt **R1**, 0.01 GNOT to the maker's payee ([preview](evidence/mainnet/04-pay-invoice-preview.jpg), [confirmed](evidence/mainnet/04-pay-invoice-done.jpg)) | buyer | [`3fSUQlKNxNY1…`](https://gnoscan.io/transactions/details?txhash=3fSUQlKNxNY1Tep3u2mXsVULsxkDUqyJww5u6%2FYgKR4%3D) | 2350572 | 15,967,263 |
| 05 | Pay a levy (Oshodi daily stall) → receipt **R2**, 0.01 GNOT to the collector's payee ([preview](evidence/mainnet/05-pay-levy-preview.jpg), [confirmed](evidence/mainnet/05-pay-levy-done.jpg)) | buyer | [`Gx2HCdteZcIE…`](https://gnoscan.io/transactions/details?txhash=Gx2HCdteZcIE7ut5qZM7C3ZoWI6PhNYIgOmqD6REXBE%3D) | 2350583 | 18,970,858 |
| 06 | Seller > Record a sale, LGT-MAIN-01 #0 → **SOLD**, purchase receipt R3 ([preview](evidence/mainnet/06-record-sale-preview.jpg), [confirmed](evidence/mainnet/06-record-sale-done.jpg)) | outlet | [`Bl53HLxR8h6Q…`](https://gnoscan.io/transactions/details?txhash=Bl53HLxR8h6Q6G4skqtOSc8iw1oM0kg31l2m%2BAkOJlI%3D) | 2350594 | 19,145,974 |
| 07 | Supplier credit > Offer a line: 0.05 GNOT, 30 days → **L1** ([preview](evidence/mainnet/07-open-line-preview.jpg), [confirmed](evidence/mainnet/07-open-line-done.jpg)) | maker | [`M90gPtd9sLUk…`](https://gnoscan.io/transactions/details?txhash=M90gPtd9sLUkZjLHKgeD4zYw7dlGTW81LU5HCjaDogY%3D) | 2350604 | 9,720,384 |
| 08 | Supplier credit > Accept L1 ([preview](evidence/mainnet/08-accept-line-preview.jpg), [confirmed](evidence/mainnet/08-accept-line-done.jpg)) | outlet | [`whTfm5vXm8L3…`](https://gnoscan.io/transactions/details?txhash=whTfm5vXm8L3LKGnC64IQl%2BQt19uapZy88uJClTF1ao%3D) | 2350615 | 10,658,427 |
| 09 | Supplier credit > Advance 0.02 GNOT → receipt **R4** ([preview](evidence/mainnet/09-advance-preview.jpg), [confirmed](evidence/mainnet/09-advance-done.jpg)) | maker | [`QaAGnSAU38Jm…`](https://gnoscan.io/transactions/details?txhash=QaAGnSAU38JmiD6oGcJ3hdfYymoSSJc6pvd7Zfydg4k%3D) | 2350626 | 16,168,511 |
| 10 | Supplier credit > Repay 0.02 GNOT → receipt **R5**, on time ([preview](evidence/mainnet/10-repay-preview.jpg), [confirmed](evidence/mainnet/10-repay-done.jpg)) | outlet | [`bTBisUrKKKuG…`](https://gnoscan.io/transactions/details?txhash=bTBisUrKKKuG0h3tCHaODk8kgu9nxE67RXVyUWbFTI8%3D) | 2350637 | 18,783,215 |

Resulting state, read from the chain: R1 invoice 0.01 GNOT (buyer → maker), R2 levy 0.01 GNOT (buyer → collector),
R3 purchase (the recorded sale), R4 advance 0.02 GNOT, R5 repayment 0.02 GNOT on time; line L1 active with nothing
outstanding.

## Reviews (2, confirmed on mainnet after the social realm went live)

| # | Action | Signer | Tx | Block | Gas used |
| --- | --- | --- | --- | --- | --- |
| 11 | Reviews > Review a seller you paid: receipt R1, 5 stars ([preview](evidence/mainnet/11-review-receipt-preview.jpg), [confirmed](evidence/mainnet/11-review-receipt-done.jpg)) | buyer | [`i5oCWJPsrSs9…`](https://gnoscan.io/transactions/details?txhash=i5oCWJPsrSs9ptJcz1xz9HT1%2BxjubCg9v2ZxvFo%2FoQ0%3D) | 2355072 | 14,906,292 |
| 12 | Reviews > Review the outlet that sold your pack: LGT-MAIN-01 #0, 5 stars ([preview](evidence/mainnet/12-review-pack-preview.jpg), [confirmed](evidence/mainnet/12-review-pack-done.jpg)) | buyer | [`KCyPfX78DtaL…`](https://gnoscan.io/transactions/details?txhash=KCyPfX78DtaLSduNiRFidySELqX7xQiWHH2rFbnbvmc%3D) | 2355983 | 14,000,473 |

Read back from `social/v1.Summary`: the maker shows `reviews=1|average=5.0`, the outlet `reviews=1|average=5.0`. The pack
review's transaction contains that pack's code, which is now spent; the public page shows only the outlet and the rating.

## Known-invalid transactions blocked before signing (6)

Nothing was signed for these: the preview marked the failing check and kept the sign button off.

| Case | What was tried | Failed check (shown with ✕) | Screenshot |
| --- | --- | --- | --- |
| N1 | wrong network | Wallet network is gnoland-1 (Gno.land mainnet) | [preview](evidence/mainnet/N1-wrong-network-preview.jpg) |
| N2 | pay twice | Invoice is open (status: paid) | [preview](evidence/mainnet/N2-pay-twice-preview.jpg) |
| N3 | levy twice | Already paid for this period: receipt R2 | [preview](evidence/mainnet/N3-levy-twice-preview.jpg) |
| N4 | fake collector | Collector is authorised for oshodi; Collector has a registered payee | [preview](evidence/mainnet/N4-fake-collector-preview.jpg) |
| N5 | advance over limit | Fits the remaining limit (0.05 GNOT) | [preview](evidence/mainnet/N5-advance-over-limit-preview.jpg) |
| N6 | forged pack | The pack's code belongs to this batch | [preview](evidence/mainnet/N6-forged-pack-preview.jpg) |

## Setup signed directly with the test keys (4)

| # | Action | Signer | Tx | Block | Gas used |
| --- | --- | --- | --- | --- | --- |
| S1 | registry.AddOutlet (Mainnet Test Outlet) | maker | [`Y/w1Fzj6BpfC…`](https://gnoscan.io/transactions/details?txhash=Y%2Fw1Fzj6BpfCo%2FYHW6XUH3lmBxjm5srG1vKP5OcQrFA%3D) | 2349750 | 4,979,349 |
| S2 | registry.AddOutlet, collector (Mainnet Test Collector) | office | [`hqLnN0zRhA3I…`](https://gnoscan.io/transactions/details?txhash=hqLnN0zRhA3IowXGdwiQwhnFlJ%2Fq22rmwnKxwYGjdrw%3D) | 2349751 | 5,120,547 |
| S3 | core.RegisterBatch LGT-MAIN-01, 4 packs | maker | [`cphc6+mfpSk0…`](https://gnoscan.io/transactions/details?txhash=cphc6%2BmfpSk0PZApgK7hXBgGBVWv0xGKiHEwoCdmi%2FU%3D) | 2350455 | 10,229,824 |
| S4 | core.ApproveLevy oshodi daily-stall, 0.01 GNOT, daily | office | [`tw27lBgxYLrx…`](https://gnoscan.io/transactions/details?txhash=tw27lBgxYLrx1RlcLKohaI5XLYBfHOOUgLxCarae1P0%3D) | 2350559 | 9,681,658 |

Two transfers between test keys moved funds to the buyer for the reviews' storage deposits:

| # | Action | Signer | Tx | Block | Gas used |
| --- | --- | --- | --- | --- | --- |
| M | bank send 0.7 GNOT, office → buyer | office | [`4Lig93t2qEfz…`](https://gnoscan.io/transactions/details?txhash=4Lig93t2qEfzOxerZQp6f9Wq7QCyGdtxlAt%2BnizcPUk%3D) | 2355235 | 934,652 |
| M | bank send 0.7 GNOT, collector → buyer | collector | [`/+WGFlUGV2zd…`](https://gnoscan.io/transactions/details?txhash=%2F%2BWGFlUGV2zdzjhAgh81rM8fjmRIsd7%2BIJC9dQKa3og%3D) | 2355240 | 934,666 |

## Owner transactions (deployer, CLI): funding and issuer registration (13)

| # | Action | Signer | Tx | Block | Gas used |
| --- | --- | --- | --- | --- | --- |
| T1 | top-up 1 GNOT to office | deployer (owner, CLI) | [`LiHXMmDU1WDJ…`](https://gnoscan.io/transactions/details?txhash=LiHXMmDU1WDJBANqdPIV1cXU0oD4SHh7qBx9SqJnWqo%3D) | 2350545 | 934,738 |
| T2 | top-up 1.5 GNOT to buyer | deployer (owner, CLI) | [`9qsEVvan6pNk…`](https://gnoscan.io/transactions/details?txhash=9qsEVvan6pNkeG7aFar134plur8j4ljV0Wj6gRBMh70%3D) | 2350546 | 932,833 |
| T3 | top-up 1 GNOT to outlet | deployer (owner, CLI) | [`UuYBVUS9um2o…`](https://gnoscan.io/transactions/details?txhash=UuYBVUS9um2og4yGI7af5hmbHcTm0iRQ6OtYcFUxf0k%3D) | 2350547 | 934,738 |
| T4 | top-up 0.5 GNOT to collector | deployer (owner, CLI) | [`ktkaTmmuUOwl…`](https://gnoscan.io/transactions/details?txhash=ktkaTmmuUOwlvtAFcpXdh4NlbjcWbNYgJFI%2B7duR2uA%3D) | 2350548 | 934,714 |
| T5 | top-up 1 GNOT to maker | deployer (owner, CLI) | [`z5mSLwANfz8S…`](https://gnoscan.io/transactions/details?txhash=z5mSLwANfz8SzTTtdtbeT%2Buo8nrJ%2BAsNeee290yE8yM%3D) | 2350549 | 934,738 |
| U1 | send 2 GNOT to test maker | deployer (owner, CLI) | [`dvMcEPQuUHtL…`](https://gnoscan.io/transactions/details?txhash=dvMcEPQuUHtLUdeq5Xe6xF7PFxdOviq1P3Hwk0NH86I%3D) | 2349722 | 1,238,245 |
| U2 | send 1 GNOT to test office | deployer (owner, CLI) | [`joiGleXgWj9d…`](https://gnoscan.io/transactions/details?txhash=joiGleXgWj9d%2FFb9e3P4rKnKVvQicdnvy%2BIdBFqgNRg%3D) | 2349723 | 1,238,245 |
| U3 | send 1 GNOT to test outlet | deployer (owner, CLI) | [`2VkOZMGcKUi9…`](https://gnoscan.io/transactions/details?txhash=2VkOZMGcKUi9MLTsnnt%2BoEI3cv5f2SjrEbnk4uar2n0%3D) | 2349724 | 1,238,245 |
| U4 | send 0.5 GNOT to test collector | deployer (owner, CLI) | [`eu+PaYZbo0lh…`](https://gnoscan.io/transactions/details?txhash=eu%2BPaYZbo0lh3YrN19LDY8Ziaq9Q8J6IYlTvqbVixlo%3D) | 2349725 | 1,238,221 |
| U5 | send 1.5 GNOT to test buyer | deployer (owner, CLI) | [`MJJGfIuMTB7c…`](https://gnoscan.io/transactions/details?txhash=MJJGfIuMTB7cjNWSW2%2BqnkcIKmXKODgeDOXqGEuNC5U%3D) | 2349727 | 1,238,245 |
| U6 | registry.AddIssuer maker | deployer (owner, CLI) | [`tDSlPV1JgtHL…`](https://gnoscan.io/transactions/details?txhash=tDSlPV1JgtHLeb5FFxspcT3Q0wuesxgw9bmKxwNfHQo%3D) | 2349728 | 4,181,206 |
| U7 | registry.AddIssuer code provider | deployer (owner, CLI) | [`aMvsIC5d4c6S…`](https://gnoscan.io/transactions/details?txhash=aMvsIC5d4c6ScmT9sQlniZ6EYzmCKpzdpyspGQur0pc%3D) | 2349729 | 4,474,824 |
| U8 | registry.AddIssuer market office (oshodi) | deployer (owner, CLI) | [`GDV4OL9XduTV…`](https://gnoscan.io/transactions/details?txhash=GDV4OL9XduTV6gmNwNyIpyNX1%2BfXDkNtjlKoXQQDERY%3D) | 2349730 | 5,137,027 |

## What this run taught us

- **Storage deposits dominate the cost on a fresh realm.** The first review (the first write into `social`) locked about 0.9 GNOT. The first write into each of core's tables locked a
  storage deposit of roughly 0.3 to 0.6 GNOT on top of the fee. The first levy approval and the first sale were
  refused for `insufficient coins` until the keys were topped up (error captured: `lockStorageDeposit failed …
  insufficient coins`). Enabling core itself charged about 14.9 GNOT of deposit to the deployer.
- **A gap found and fixed during testing (Onyx run, before mainnet).** A receipt review signed from a wallet whose
  outlet shares an issuer with the seller was refused on chain as `SELF_DEALING`, but the preview had not blocked it.
  The preview now runs the same public `SelfDealing` read and blocks it (commit a80bd6f). That earlier Onyx run also
  confirmed: invoice payment (receipt R11, block 1926101), levy payment (R12, 1926105), payee binding (1926127) and
  invoice creation (I4, 1926129) on `onyx-1`.
