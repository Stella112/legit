# DECISIONS
- 2026-12-15 Namespace = deployer address g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m (address-based, per docs/resources/users-and-teams.md). The build mandate assumed a namespace needed registering; docs win.
- Onyx chain id is `onyx-1`, RPC https://rpc.onyx.testnets.gno.land:443 (the build mandate left it unspecified).
- registry.init sets admin = unsafe.OriginCaller() (deployer EOA): explicit EOA-origin policy (security guide 5.9).
- registry.AddOutlet: caller must be an active issuer; collectors only by an `office` (zone inherited); outlets by any non-provider issuer. SetOutletActive: outlet's issuer or admin. Revoked issuer disables its outlets.
- Test helpers: tests run on the VPS toolchain (gno master.1+62954e8), tools under ~/legit-tools.
- SUPERSEDES the init/OriginCaller decision: registry admin is the constant deployer address (the namespace address) set at package level. Reason: OriginCaller is empty in `gno test` so admin could not be exercised; constant is deterministic and equal to the deployer on both networks (same key).

## 2026-12-15, full description build
- core changed after its Onyx v1 deploy, so Onyx gets `core/v2`. Mainnet deploys everything once at `v1`. `deploy/deploy.sh` does the rewrite.
- Bugs found in core/v1 and fixed for v2, each with a regression test: a refunded levy still counted as paid; a corrected receipt could not be refunded; "24-hour" cooling was 17,280 blocks, which is about 18 hours at the measured 3.7-3.9 s. Time windows now use block time. Invoice expiry is still a block count chosen by the issuer.
- Credit: the borrower must accept a line, and again if the limit is raised. Otherwise a supplier could record debts against a dealer who never agreed.
- core.Eligibility does not include reviews, because core cannot import social. social.Score does.
- PayFor pulls wugnot itself from the allowlisted realm, so a realm cannot claim a payment it did not make. Sellers receive wugnot: `wugnot.Withdraw` accepts only direct user calls, so no realm can unwrap.
- Selling from a recalled or expired batch is refused.
- A duplicate sale counts against the first seller and the second one. It is evidence, not a verdict.
- Bounty: no registered actor may claim at all, which is stricter than excluding the involved parties. Approval is by a regulator. A pack can be claimed once ever, because a claim publishes its code. Makers can withdraw 7 days after their last funding, and clear an unreviewed claim after 30 days.
- Social: a cash-receipt code unlocks one action, a review or a report. Self-dealing reviews are refused.
- Bot seller mode prepares gnoweb links instead of holding a signer. A bot without keys cannot sign by mistake or leak one.
- The bot pushes recall and clone alerts to chats that ask for them. It stores only those chat ids.
- `registry` stays on `avl`, identical in behaviour to the deployed v1. Only comments changed.
- The build mandate is not in the repo, because it is private working notes.

## 2026-12-15, matching the DoraHacks description
- `Eligibility` gains `overdueUgnot=<n>` right after `overdue=<n>`. The description promises overdue amounts; the count stays for compatibility. Consumers should parse key=value pairs, not positions.
- "Revenue offices and market associations" both use the registry kind `office`. registry/v1 is already live on Onyx and unchanged, so no new kind was added.
- Onyx core/v2 keeps the cosmetic purchase-receipt amount bug (Render only; no data or logic affected). The fix ships in the mainnet core/v1. Redeploying Onyx as core/v3 would mean re-seeding everything for a display fix.

## 2026-12-15, website
- The owner approved a one-page website (the mandate had listed a frontend as out of scope). `site/` is static HTML, CSS and JS with no dependencies, served by GitHub Pages. Its pack checker hashes the code in the browser and calls core.CheckHash with a vm/qeval read; nothing is written and the code never leaves the device. CSP allows only the two Gno RPC hosts.
- Sample buttons use only AMX-2412 packs 0 and 1 on Onyx, whose codes are already public on chain (bounty RevealClaim and ReviewPack). No other code is published.
- The site reads Onyx by default until mainnet is deployed; `?net=mainnet` switches.
