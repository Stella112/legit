# API_NOTES (each line: fact -> proof)

Toolchain source: github.com/gnolang/gno @ 62954e819fde5bf7952b30cf63d51e2c3c74b902 (Tue Dec 15 17:41:19 2026 +0900), shallow clone at ~/gno. Proof: `git log -1`.

- Go required: 1.25.9 -> ~/gno/go.mod
- Install targets: `make install` = install.gnokey, install.gno, install.gnodev -> ~/gno/Makefile:28-44 (make is NOT installed here; use `go install` per gno.land/Makefile and gnovm/Makefile instead)
- Onyx testnet: chain ID `onyx-1`, RPC https://rpc.onyx.testnets.gno.land:443 (alias rpc.latest.testnets.gno.land:443) -> docs/resources/gnoland-networks.md:8,13
- Mainnet: `gnoland-1`, RPC https://rpc.gno.land:443, launched 2026-09-12T15:00:00Z -> same file :7,16
- NOTE: the build mandate said "Onyx chain ID" unspecified; confirmed above.
- Module file: `gnomod.toml` (`module = "gno.land/r/..."`, `gno = "0.9"`), created by `gno mod init <path>` -> docs/builders/getting-started.md:69-72, examples/gno.land/r/gnoland/wugnot/gnomod.toml
- Crossing: `func F(cur realm, ...)`; caller via `cur.Previous()` (a runtime.Realm) -> gnovm/stdlibs/chain/runtime/frame.gno, banker.gno:144
- Realm methods: Address(), PkgPath(), IsCode(), IsUser(), IsUserCall(), IsUserRun() -> frame.gno
- Do not fabricate Realm values with NewRealm for authorization -> frame.gno:16-21
- Runtime natives: AssertOriginCall(), ChainID(), ChainDomain(), ChainHeight() -> gnovm/stdlibs/chain/runtime/native.gno:8-11
- Events: `chain.Emit(typ string, attrs ...string)` -> gnovm/stdlibs/chain/emit_event.gno:18
- Banker: `banker.NewBanker(bt, cur)`; types incl. BankerTypeOriginSend, BankerTypeRealmSend; methods GetCoins, GetCoin, SendCoins(from,to,chain.Coins), ... -> gnovm/stdlibs/chain/banker/banker.gno:50-60,117
- Banker security: minting a banker is an irrevocable spending grant; never store one or pass a realm value to untrusted code -> banker.gno:11-37
- Libs: avl at `gno.land/p/nt/avl/v0`, ufmt at `gno.land/p/nt/ufmt/v0` -> examples/gno.land/p/nt/{avl,ufmt}
- wugnot realm: examples/gno.land/r/gnoland/wugnot (relevant to swap, P2)

## Still UNCONFIRMED (do not use until proven)
gnokey addpkg/call flags; vm/qeval|qrender|qfile formats; sha256/hex import paths; block time; origin-caller API; GPAS status (#6527); security-guide and interrealm rules list; gno test invocation.

## Confirmed 2026-12-15 (Phase 1 start)
- Namespace: address-based, permissionless; no registration. `<NS>` = deployer g1 address. -> docs/resources/users-and-teams.md
- sha256: `crypto/sha256`, `sha256.Sum256([]byte) [32]byte` -> gnovm/stdlibs/crypto/sha256/sha256.gno:6
- hex: `encoding/hex` EncodeToString/DecodeString -> gnovm/stdlibs/encoding/hex/hex.gno
- Test: `gno test .` / `-v` in package dir -> docs/resources/gno-testing.md
- Test helpers (`testing` pkg): SetRealm(NewUserRealm(addr)/NewCodeRealm(path)), SetOriginCaller, SetOriginSend, SetHeight, SkipHeights, IssueCoins -> gnovm/tests/stdlibs/testing/context_testing.gno
- Example for testing realm context: examples/gno.land/p/nt/ownable/v0/ownable_test.gno
- Imports: "chain" (Emit, Coins), "chain/banker", "chain/runtime", "chain/runtime/unsafe" (OriginSend(), OriginCaller()) -> examples/gno.land/r/gnoland/wugnot/wugnot.gno:3-11
- Forward coins: `banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(cur.Address(), to, chain.Coins{{"ugnot", amt}})` -> wugnot.gno Withdraw
- Payable guard (security guide 5.5): `cur.Previous().IsUserCall()` AND `unsafe.OriginSend().AmountOf("ugnot") == price` together -> docs/resources/effective-gno.md:875-890, gno-security-guide.md:368
- No transferFrom for native coins: payment is push-only via -send -> effective-gno.md
- Auth identity: `cur.Previous().Address()`, not OriginCaller (guide 5.9); realm values must not be stored, store Address()/PkgPath() (5.7)
- `cur` is reserved: only as first param of crossing func.
- Getters must not return pointers to realm state (guide 5.1): return values/copies.
- Render: sanitize user text with gno.land/p/nt/markdown/sanitize/v0 InlineText/Block (guide 5.10) -> examples/gno.land/p/nt/markdown/sanitize/v0/sanitize.gno:347
- address.IsValid() exists -> gnovm/stdlibs/chain/address_test.gno:36
- Workspace: put empty `gnowork.toml` at workspace root so local packages resolve in `gno test` -> docs/resources/configuring-gno-projects.md
- avl: Tree.Get/Set/Has/Remove/Size/Iterate/IterateByOffset/GetByIndex -> examples/gno.land/p/nt/avl/v0/tree.gno
- gnokey maketx addpkg flags: -pkgpath -pkgdir -gas-fee -gas-wanted -max-deposit -chainid -remote -home -simulate(test|skip|only) -send -> `gnokey maketx addpkg --help` (VPS, 2026-12-15); `call` adds -func -args -pkgpath
- Read queries (no key): `gnokey query vm/qrender -data "<pkgpath>:<path>" -remote <rpc>` -> markdown; `vm/qeval -data "<pkgpath>.Func(args)"` -> `(3022200411 int64)` style; `vm/qfile -data "<pkgpath>"` -> file list, with `<pkgpath>/<file>` for content. Proven against gno.land/r/gnoland/wugnot on onyx-1, 2026-12-15 13:3x UTC.
- Balance: `gnokey query bank/balances/<addr> -remote <rpc>` -> data "100000000ugnot" (proven).
- GPAS: https://gpas.latest.testnets.gno.land responds HTTP 302 (docs/builders/getting-started.md:375). Per-package status check is manual, after deploy.
- Deposit: 100ugnot per stored byte -> getting-started.md:370. addpkg may need CLA signing if enabled (off on all networks per docs).

## Confirmed 2026-12-15 (full description build)
- gnoclient: `Client{Signer, RPCClient}`, `QEval(pkgPath, expr)`, `Render(pkgPath, args)`, `Call(BaseTxCfg, ...vm.MsgCall)`, `vm.NewMsgCall(caller, send, pkgPath, fn, args)` -> gno.land/pkg/gnoclient, gno.land/pkg/sdk/vm/msgs.go
- npm `@gnolang/gno-js-client` 4.1.0: `await GnoJSONRPCProvider.create(url)` (the constructor is protected), `evaluateExpression`, `getRenderOutput`, `GnoWallet.callMethod(path, fn, args, endpoint, funds?, maxDeposit?, fee?)`; `TransactionEndpoint` is in `@gnolang/tm2-js-client` 4.0.0 -> package type files
- bptree: `gno.land/p/nt/bptree/v0`, same methods as avl, `NewBPTreeN(fanout)`; present on both networks (`vm/qfile`)
- GnoSwap: `gno.land/r/gnoswap/router`, `ExactOutSwapRoute`, `ExactInSwapRoute`, read-only `DrySwapRoute`; route `IN:OUT:FEE`, quote "100", amounts as strings; the router address is the spender to approve
- GRC20 by key: `gno.land/r/nt/grc20reg/v0`, key `<realm path>.<symbol>`
- gnoweb prefilled call: `<realm url>$help&func=F&arg=value` -> docs/resources/gnoconnect.md
- `vm/qstorage -data <pkgpath>` -> `storage: N, deposit: N`; storage price 100 ugnot per byte on both networks (`params/vm:p:storage_price`)
- `gno test` resets bank balances between tests but keeps realm state.
