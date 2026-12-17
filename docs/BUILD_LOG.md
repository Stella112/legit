# BUILD_LOG
- 2026-12-15 UTC Phase 0: `git clone --depth 1 https://github.com/gnolang/gno.git ~/gno` OK; commit 62954e819fde5bf7952b30cf63d51e2c3c74b902.
- Tools found: git 2.53.0, node, winget, gh. MISSING: go, make, gno, gnokey, gnodev.
- 2026-12-15 13:19 UTC legit-mint: `go vet ./... && go test ./...` (VPS, go1.25.9) -> `ok legit-mint 0.006s`
- 2026-12-15 13:20 UTC codeproof: `gno test -v .` (VPS, gno master.1+62954e8) -> TestHashCodeKnown, TestSharedVectors (19 vectors from legit-mint), TestSingleLeaf, TestOddTree, TestTamperedProof, TestWrongIndexOrBatch, TestMalformedInput, TestCommit: all PASS, `ok . 3.05s`
- Note: `cur` is a reserved contextual keyword in Gno (first crossing param only); renamed local var.
- 2026-12-15 13:22 UTC registry: `gno test -v .` (VPS) -> TestRolesAndRevocation, TestAdminTransfer, TestIntegratorAllowlist, TestRealmCallerNotAdmin, TestTokens, TestRender: all PASS, `ok . 3.63s`. NOT yet tested: init() admin = unsafe.OriginCaller() (verify at deploy).
- Test note: `testing.SetRealm` applies to the calling frame; helper wrappers do not work, call it inline in each test.
- 2026-12-15 13:31 UTC core: `gno test -v .` (VPS) -> TestA0Setup, TestGoodsFlow, TestLevyFlow, TestPayeeLifecycle, TestIssuerPayeeNeedsAdminApproval, TestInvoicePayRefund, TestCorrectionAndExpiryAndCancel, TestRevokedIssuerCannotInvoiceOrBePaid, TestReadsAndRender: all PASS, `ok . 4.33s`. `gno lint .` clean for codeproof, registry, core. Re-run: codeproof `ok 4.05s`, registry `ok 3.43s`, core `ok 4.33s`.
- Not tested yet: credit, PayFor, social, bounty, swap (not built). Render tested only through gno test (gnodev run pending).
- 2026-12-15 13:33 UTC DEPLOYED to onyx-1 by human (key legit-deployer, VPS ~/legit-keys), via ~/legit-deploy/deploy-onyx.sh:
  - codeproof/v1 tx L5xwnDgNzEgLuUDCVmY/J26F0A2qcA4eFOhnePsEUUY= height 1878586 gas used 5835133
  - registry/v1 tx XfXbplTVMzlSFG0HhWvEVdrDudQY1kCdz1DaNSpj5/E= height 1878589 gas used 17242253
  - core/v1 tx lV/Jwcq9wOc0J6gwNeps5GXhFosFNuinPd+bPU8+Pps= height 1878592 gas used 46388218 (of 50000000 wanted: little headroom for future bigger packages)
- 2026-12-15 13:36 UTC GPAS (https://gpas.latest.testnets.gno.land): codeproof passed 13:33:39Z, registry passed 13:33:51Z, core passed 13:34:22Z (after a short "in review queue").
- 2026-12-15 13:36 UTC vm/qrender on registry and core return the Render home pages; `vm/qeval registry/v1.Admin()` returns g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m (constant-admin decision verified on-chain). Deployer balance after: 98842000ugnot.

## 2026-12-15, full description build (VPS toolchain unless noted)
- 13:46-13:51 UTC legitscore 2/2, core 14/14, social 5/5 pass (`./sync-test.sh`).
- 13:54 UTC bounty 5/5 pass: self-claim, outlet/provider/regulator/admin claims, front-run, replay, no-clone, double payout, caps, withdraw timing, stale commit, solvency. 13:53 UTC swap 1/1 pass (guards and the wugnot path; `gno test` type-checked it against the GnoSwap router source it downloaded).
- 14:01 UTC abigen `go vet`, `go test` pass; run on gno.land/r/gnoland/wugnot from mainnet: 3 reads, 5 writes.
- Finding: registry/v1 and core/v1 on Onyx locked 3.60 and 9.31 GNOT of storage deposit (`vm/qstorage`), so the 0.3 GNOT estimate in the first DEPLOY.md was wrong.
- Finding: one sale locked 0.82 GNOT. Receipts are now stored as one string and trees use p/nt/bptree/v0 (fanout 8): 0.22 GNOT for a repeat sale, 1.54 for the very first one.
- 14:12 UTC after that change: core 15/15, social, bounty, swap all pass.
- Local end-to-end (`demo/rehearse-local.sh`, gnodev, chain id dev, throwaway keys): 7 packages deployed for 26.32 GNOT including 1.05 GNOT of fees; every seed step passes and every refusal returns its expected code (ALREADY_PAID, BAD_COLLECTOR, NOT_APPROVED, COOLING, ALREADY_USED, NO_RECEIPT). Not covered locally: the GnoSwap leg.
- GnoSwap quotes (`router.DrySwapRoute`, read-only, GNS/wugnot 0.3% pool): Onyx 0.3 wugnot -> 1.170222 GNS, 0.02 wugnot <- 0.078724 GNS; mainnet 1.220352 and 0.082094. No live swap has been sent yet.
- Generated Go SDKs compile against gnoclient (`go vet`). Generated TS SDKs type-check (`tsc`, local Windows). Bot tests 8/8 pass (`node --test`).
- Live reads from Onyx through the generated TS SDK and the MCP server: registry Admin, core/v1 ReceiptCount = 0, bot replies for check, levy, collector, invoice and payee. MCP writes return an unsigned command; a malformed integer argument is refused.
- Not done: live Telegram run (needs a bot token), Onyx v2 deploy and seed, any mainnet step.
- 14:35-14:37 UTC re-run after the 14:24 UTC edits to core goods.gno and receipts.gno (`./sync-test.sh`, VPS): `gno lint` clean for all 7 packages; codeproof 8/8, legitscore 2/2, registry 6/6, core 15/15, social 5/5, bounty 5/5, swap 1/1 PASS. Bot `tsc --noEmit` clean, `node --test` 8/8 (local).
- 14:34 UTC on-chain check (abci_query vm/qfile): Onyx has codeproof/v1, registry/v1, core/v1 only; legitscore, core/v2, social, bounty, swap absent. Onyx deployer balance 85.9342 GNOT. Mainnet: nothing deployed, deployer address unfunded.

## 2026-12-15, matching the DoraHacks description
- Audit of every description claim against the code: all covered except three, fixed below. Bot verdicts already cover all seven shopper states; demo/seed.sh and docs/DEMO.md already cover all ten video steps.
- core `Eligibility` now reports `overdueUgnot`, the amount still owed on overdue advances ("overdue amounts" in the description). core invoice and receipt pages show the naira label next to the GNOT amount (`gnot()`, `amountText()`). social market board links to the registry's authorised collectors for that market.
- 14:40-14:41 UTC (`./sync-test.sh r/core r/social r/bounty r/swap`, VPS): lint clean; core 15/15 (new asserts in TestCreditLifecycle and TestReadsAndRender), social 5/5 (new board-link assert), bounty 5/5, swap 1/1 PASS.
- Not re-run after this change: `demo/rehearse-local.sh` (the changes are read and Render only). generated/ still shows the old Eligibility comment until `tools/generate.sh onyx` runs after deploy.

## 2026-12-15, Onyx deploy of the full build
- ~14:45 UTC DEPLOYED to onyx-1 by the owner with `bash ~/legit-work/deploy/deploy.sh onyx` (codeproof/v1 and registry/v1 skipped as already deployed):
  - legitscore/v1 tx QgEzglg+jtzo0IIvvXnq3/vy3DGk+w5Fun9N4moUzQw= height 1879755 gas used 5593641
  - core/v2 tx a31yJk6SMGlFGHxCPr+vate3TkwkrU3FvQoZlnURaMw= height 1879758 gas used 72729403
  - social/v1 tx jxg04TIzQZ/IG3fGbM8vDq1BTrToGB7HMi8RPRtGUGg= height 1879761 gas used 17286806
  - bounty/v1 tx v8GduNOANZcatavALr+Xi9BavSuZ9Eqclg2xS+hvpdM= height 1879763 gas used 13154434
  - swap/v1 tx m21KInf0f0OAahosaK05Cala7UCHywhY3dGA65HeEpw= height 1879767 gas used 6951883
- 14:46 UTC verification (abci_query vm/qfile): every deployed .gno file is byte-identical to the tested source after deploy.sh's core/v1 -> core/v2 rewrite (legitscore, 7 core files, social, bounty, swap).
- 14:47 UTC vm/qrender: core/v2 home, recalls; social home, alerts, zone/oshodi (links core/v2 levies and registry/v1 collectors); bounty, swap, registry homes all render. core/v2 levies/oshodi returns 404 until a levy exists. vm/qeval core/v2.ReceiptCount() = 0; Eligibility returns the new overdueUgnot field.
- 14:47 UTC GPAS (https://gpas.onyx.testnets.gno.land): legitscore/v1 passed 14:45:18Z, core/v2 14:45:49Z, social/v1 14:46:13Z, bounty/v1 14:46:11Z, swap/v1 14:46:14Z.
- Deployer balance on Onyx: 64.8349 GNOT (21.1 GNOT spent on these five, fees and storage deposits included).

## 2026-12-15, Onyx seed
- ~14:48-14:52 UTC owner ran `bash ~/legit-work/demo/seed.sh onyx`. Sections 1-9 and section 10 up to `gns-ok` succeeded (65 steps). Every expected refusal returned its code: ALREADY_PAID, BAD_COLLECTOR, NOT_APPROVED, COOLING, USED, NO_RECEIPT. CheckHash on chain: VERIFIED_SALE|Ade Pharmacy (sample)|1879839, SUSPECTED_CLONE|1, VERIFIED_CODE_UNSOLD, BAD_CODE, WRONG_PROVIDER, EXPIRED, RECALLED|SAMPLE_RECALL. Eligibility of Kano Agro Dealer: score 80 before repayment, 92 after two repayments. Bounty claim C1 paid 100000 ugnot by the regulator.
- `pay-gns` (swap/v1.PayInvoice with GNS for invoice I2) failed in gnokey's pre-broadcast simulation: out of gas, 167883513 used > 150000000 wanted. Nothing was broadcast (HEIGHT 0). The simulated events show the whole path working: GNS pulled 1170222, router ExactOutSwap 78720 GNS -> 20000 wugnot (route fee 30 wugnot), core/v2 ReceiptIssued R10 kind invoice onchain, 20000 wugnot to Ade's payee, 1091502 GNS returned to the payer, SwapPaid.
- Fix: `pay-gns` now runs with GAS=200000000 FEE=200000 (Onyx consensus MaxGas is 3000000000, from /consensus_params). Payer balance 1.7993 GNOT, enough. Synced to the VPS (md5 c0920e1e...).
- 14:53 UTC vm/qrender after the seed: core/v2 home (9 receipts, 2 invoices, 4 batches, 1 line), batch/AMX-2412, invoice/I1 (paid, "N1000 · 0.1 GNOT"), invoice/I2 (open), line/L1, recalls (RECALL AMX-2409, CLONE AMX-2412), levies/oshodi; social zone/oshodi (post and collector report), alerts; bounty home (claim C1 paid); registry zone/oshodi (office, two outlets, collector).
- Bug found on chain: core/v2 renders a purchase receipt's amount as `**** (, entered by the issuer)` because purchase receipts carry no amount, denom or label (from the amountText change earlier today). Fixed in source: such receipts render "none recorded (this receipt records a sale, not a payment)". 14:56 UTC core 15/15 PASS, lint clean, new assert in TestReadsAndRender.
- Seed re-run by the owner: `pay-gns` OK, tx lgiBIPj0ZwD6TJLToyujwSEAr58BY+W+agtlV/PHgiY= height 1879958, gas used 167883513, storage fee 353100. Seller payee's wugnot balance 20000. FIRST LIVE GNOSWAP PAYMENT.
- 15:00 UTC vm/qrender: invoice/I2 status paid, receipt R10; receipt/R10 kind invoice, onchain, "N200 · 0.02 wrapped GNOT", paid through swap/v1; social seller page for Ade: score 52, 1 review, risk flags CLONES.
- 15:00 UTC `tools/generate.sh onyx` (VPS): registry/v1 13 reads 9 writes; core/v2 29 reads 25 writes; social/v1 2/6; bounty/v1 2/6; swap/v1 0/1; wugnot 3/5. Copied generated/ and bot/sdk back; core docs show the overdueUgnot comment and core/v2 paths.
- Bot with the regenerated SDK: `tsc --noEmit` clean, `node --test` 9/9 (new test: gnoweb markdown escapes stripped from chat replies, e.g. `Ade Pharmacy \(sample\)`). Live reads against Onyx through the bot: /invoice I2, /levy, /collector, /eligibility all answer correctly.

## 2026-12-15, website
- Local test (python http.server on 127.0.0.1, browser pane) against live Onyx core/v2: sold-pack sample -> "Verified sale, Sold by Ade Pharmacy (sample), recorded at block 1879839"; cloned-pack sample -> "Suspected clone (1 extra sale)"; wrong code -> "Unknown code" with no network request; forged label -> "Wrong provider"; malformed QR -> "That is not a Legit QR code". Resource timing shows only site files and three abci_query reads carrying the code hash, never the code. No console errors under the CSP. Checked at 375x812 (light) and desktop (dark).
- Website v2: adds every description section (problem figures, the seven check results, full module details, Why Gno.land, architecture table, design rules, privacy, demo steps, honest limits, links). Hero shows receipt R10 rendered live from Onyx (vm/qrender) and live counters from core/v2's home page (10 receipts, 2 invoices, 4 batches, 1 credit line at test time). Local test: all four samples correct, no console errors, no horizontal overflow at 375px, single-row header on phones.
- Website dashboard (site/dashboard.html): read-only, live from Onyx. Totals (10 receipts: 5 on-chain, 5 attested; 0.37 GNOT settled on-chain; 4 batches, 1 recalled, 1 expired; 2 alerts; 1 credit line; 0.2 GNOT in bounty pools, 1 claim paid), latest receipts with amounts, alerts, batches, sellers and collectors (sales, clones, score, reviews, risk flags), credit lines with eligibility, markets (levies and authorised collectors), bounty pools and claims, issuers. Refreshes every 60 s. Local test: every panel loads, no console errors, no horizontal overflow at 375px. Shared chain reads moved to site/chain.js; home page re-tested (live receipt, counters, sample check).

## 2026-12-15 15:55 UTC: abigen v2

- Decoder: new vm/qeval parser (Go `qeval.go`, shipped verbatim into each Go SDK; same grammar in the TS prelude and `qeval.mjs` for the MCP server). It handles structs, nested structs, slices, Go string escapes, nil, and the `( string)` empty literal Onyx prints.
- Typed results: exported struct types become TS interfaces and Go structs with decoders. Named results become objects (TS) or `<Func>Result` structs (Go). `GetReceipt`, `BatchInfo`, `GetInvoice` and `LevyInfo` no longer return raw text.
- Tags: `@payable` (old "`@auth x; payable`" still read) and `@gas N`. Non-payable writes refuse coins in the Go SDK and the MCP server. Gas and fee (0.001 ugnot per gas) follow `@gas`. Legit sources: `@payable` on bounty.Fund, core.Pay/Refund/Repay/PayLevy; `@gas 200_000_000` on swap.PayInvoice (measured 167,883,513 on Onyx).
- MCP server: reads return JSON with field names; integers past 2^53 come back as strings; `send` is offered only on payable tools.
- Tests: `go test` (VPS) ok, including every Legit function tagged in source; gofmt and go vet clean. All six generated Go SDKs compiled and vetted inside the gno module (vet exit 0). `node --test tools/abigen/qeval.test.mjs` 4/4. Bot: tsc clean, 9/9. Gno: core, bounty, swap tests ok and lint clean after the comment changes.
- Live (Onyx): MCP `core_GetReceipt R10` returns the named receipt (Amount 20000, Via swap/v1); `core_Stats` returns {sold 2, clones 1, paid 2, ...}; TS `batchInfo("AMX-2412")` returns Product "Amoxicillin 500mg (sample)", Count 16.
- Regenerated `generated/` and `bot/sdk` from Onyx. Known: Onyx's registry build predates its tags, and Onyx swap lacks `@gas`; both are fixed by the mainnet deploy, then `tools/generate.sh mainnet`.

## 2026-12-15 22:45 UTC: new landing page

- site/index.html rebuilt with its own stylesheet (site/landing.css); the dashboard keeps style.css. Layout: floating pill nav, large hero with selection-box words, a QR box that hands off to the checker, a live ticker, a dark showcase holding the live R10 receipt, problem cards, the checker, a module list with one panel at a time (keyboard arrows), Why Gno.land, architecture, live links, demo steps, limits, dark footer.
- Fonts self-hosted (Inter Tight variable, IBM Plex Mono; SIL OFL, licences in site/fonts/), so the page still loads nothing from third parties.
- Tested locally: R10 card and counters load live, sample checks (sold, clone) correct, hero box runs a sample, tabs switch, no console errors, no horizontal overflow at 375px, light and dark.

## 2026-12-17 mainnet deploy (gnoland-1)

- Pre-checks 13:10-13:20 UTC: chain gnoland-1, deployer 50 GNOT, all 7 paths free, gas price 1ugnot/1000gas (same as Onyx), every outside import present on mainnet, GnoSwap router ExactOutSwapRoute and grc20reg signatures identical to Onyx, gno 0.9 and chain stdlibs identical. All 7 packages: gno test ok and lint clean (13:15-13:17 UTC). VPS copy byte-identical (md5 deploy.sh a6cd76f7, render.gno eb2ef09e). Largest package core 55 KB (MaxTxBytes 1 MB, MaxGas 3e9).
- Owner ran `bash deploy/deploy.sh mainnet` (typed "deploy mainnet"); every addpkg OK:
  - codeproof/v1 xB8hQQ6qvEMt866qC18fPBkmjitgSPcCDBz9UWIsELY= height 2348576 gas 5895174
  - legitscore/v1 zsSg15ymwvbzfMHqk9bDoILSQyJcDs8OZ3S+34yG8iw= height 2348579 gas 5648885
  - registry/v1 qn6r6mPmCalwGvyBcZdR7ULYpUNPY4YH+TMsnKCjb5M= height 2348596 gas 17818354
  - core/v1 D5+KgvuJ3H4B3sAAoHM95NXWEkCPF4zsmJnYE7GwnV8= height 2348601 gas 74018250
  - social/v1 YU/q9lkrMEx/NKju1Ya7Xd0aj9NvyK8VT6LN2yqlB6c= height 2348605 gas 17286930
  - bounty/v1 ow0+AHXWmB4W/eKw32oZGkzsYbQJ+dZXmTr/NBgEoRY= height 2348615 gas 13158389
  - swap/v1 XWWA0GBXUlwlOp17nEWkh3h7FdrO3p+e99GC1egLVxE= height 2348617 gas 7038843
- Mainnet uses an inert code-submission policy: vm/qpkgmeta_json shows all 7 "inert, waiting for a package approver"; storage deposits are charged at enable time (balance 48.35 GNOT after fees). gpas.gno.land 13:28 UTC: codeproof, legitscore, registry passed (enabling 14:21-14:22 UTC); core, social, bounty, swap in review queue.
- Website wallet actions (site/app.html, wallet.js): Adena API checked against docs.adena.app (AddEstablish, GetAccount, GetNetwork, SwitchNetwork, DoContract, On). Local test on Onyx: live previews for invoice, levy, review and repay; known-invalid calls blocked (paid invoice, unauthorised collector, zero repayment, wrong payer); full sign/confirm/receipt path checked with a mock wallet returning the real tx lgiBIPj0… (confirmed at 1879958, receipt R10 shown). No console errors, no overflow at 375px.

## 2026-12-17 mainnet enablement, wallet evidence, mainnet SDKs

- Enablement (vm/qpkgmeta_json): codeproof, legitscore, registry live by 14:29 UTC (deposit 5.27 GNOT); core live 15:23 UTC (deposit about 14.9 GNOT); social, bounty, swap live by 20:23 UTC.
- Owner ran demo/mainnet-test-setup.sh (6 GNOT to five test keys, three sample issuers) and demo/mainnet-test-topup.sh (5 GNOT). Hashes in docs/WALLET_EVIDENCE.md.
- Mainnet wallet run through https://legit-wheat.vercel.app/app.html?net=mainnet with a scripted stand-in for Adena's documented API (throwaway role keys; keys never in the page): 12 actions confirmed (bind payee x2, create invoice I1, pay invoice R1, pay levy R2, record sale SOLD/R3, open line L1, accept, advance R4, repay R5, review receipt, review pack), 6 invalid cases blocked before signing, 4 direct setup calls, 2 test-key transfers. All 31 hashes read back from rpc.gno.land /tx: success.
- Storage deposits on fresh realms: first levy approval and first sale failed with `lockStorageDeposit failed … insufficient coins` until top-up; first review locked about 0.9 GNOT.
- Fixed during the Onyx run: preview now blocks self-dealing reviews (core.SelfDealing), found when the chain refused one (commit a80bd6f).
- Website reads mainnet by default (chain.js DEFAULT_NET), sample pack LGT-MAIN-01 #0 (code public via the review), live receipt R1. Local test: home and dashboard load mainnet data, no console errors.
- tools/generate.sh mainnet: SDKs and API docs from the mainnet deployment; no undocumented functions; swap PayInvoice gas 200000000. Go SDKs go vet exit 0 inside the gno module; bot tsc clean, 9/9; abigen node tests 4/4.
