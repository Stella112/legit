# STATUS (2026-12-17 UTC)
The component table is in [README.md](../README.md#status).

Mainnet (gnoland-1), 2026-12-17: all seven packages deployed (13:20 UTC) and enabled by the mainnet package checker
(codeproof, legitscore, registry by 14:29; core 15:23; social, bounty, swap by 20:23). Every website wallet action ran on
mainnet and was verified on chain: [WALLET_EVIDENCE.md](WALLET_EVIDENCE.md). SDKs and API docs regenerated from mainnet.

Open:
- The GnoSwap payment route is live on mainnet but has only been exercised on Onyx (receipt R10).
- The wallet run used a scripted stand-in implementing Adena's documented API; a payment signed in the Adena extension
  itself by the owner would close that gap.
- Owner: final DoraHacks submission (video link, mainnet link) before 2026-12-18 01:00 UTC. Telegram bot needs a token.

History:
Description match (2026-12-15 14:41 UTC): every claim in the DoraHacks description is implemented and tested. Claims that still depend on deployment: the mainnet path, the testnet link, a live GnoSwap payment (seed section 10), and the demo video.

Next, in order:
1. Done 14:45 UTC: full build on Onyx, all packages passed GPAS.
2. Done 14:58 UTC: Onyx seeded, including the first live GnoSwap payment (receipt R10).
3. Done: SDKs regenerated from Onyx; README links filled in.
4. Owner: submit the testnet link on DoraHacks before 2026-12-16 01:00 UTC.
5. Done 2026-12-17: mainnet funded (50 GNOT) and deployed by the owner.
6. Owner: public repo, bot token, demo video, final submission before 2026-12-18 01:00 UTC.
