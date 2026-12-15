# Demo run-sheet
`demo/seed.sh` performs steps 1 to 9 in this order, so its output can be recorded section by section.

| Video step | Seed section | Page to show |
| --- | --- | --- |
| 1. Maker registers medicine and seed batches | 3 | `core:batch/AMX-2412` |
| 2. Pharmacy sells, shopper sees "verified sale" | 4, then bot `/check` with pack 1 | `core` home |
| 3. Cloned pack flagged | 4, then bot `/check` with pack 0 | `core:recalls` |
| 4. Forged label and expired batch caught | 4, or bot `/check` with another provider name | |
| 5. Regulator recalls a batch | 4, with bot `/alerts on` beforehand | `core:recalls` |
| 6. Levy paid; second payment and unauthorised collector refused | 5 | `core:levies/oshodi` |
| 7. Payee change held by cooling | 6 | `core:invoice/I1` |
| 8. Stock on credit, two repayments, eligibility updates | 7 | `core:line/L1` |
| 9. Review, board post, replayed code rejected | 8 | `social:zone/oshodi` |
| 10. abigen from the mainnet path | `tools/generate.sh mainnet` | `generated/core/API.md` |

The seed's remaining sections add the clone bounty (9) and an invoice paid in GNS through GnoSwap (10).

QR text and codes for the bot are in `~/legit-demo/<network>/<batch>/qr.csv` and `codes.csv`. Show only the pack you are checking.
