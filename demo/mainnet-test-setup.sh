#!/usr/bin/env bash
# One-time mainnet setup for the website wallet test run (sample data, small amounts).
# Run by the deployer key owner:  bash demo/mainnet-test-setup.sh
# - Sends 6 GNOT in total to five throwaway test keys (maker 2, office 1, outlet 1, collector 0.5, buyer 1.5).
# - Registers three sample issuers (registry admin only): maker, code provider, market office (oshodi).
# Asks once for the deployer password. Prints every transaction, no key material. Safe to re-run.
set -uo pipefail
export PATH=$HOME/legit-tools/gopath/bin:$PATH
NS=g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m
R=https://rpc.gno.land:443 CHAIN=gnoland-1 HOME_KEYS=${KEYHOME:-$HOME/legit-keys}
REG=gno.land/r/$NS/legit/registry/v1
OUT=$HOME/legit-demo/mainnet-wtest; mkdir -p "$OUT/done"; LOG=$OUT/last-call.txt
MAKER=g1mqtev0vath3c625zw020clcwx0as9e5kxf5nuy PROVIDER=g15uz4wytq5vumq2592h9p9km0u2cezutjfcceen
OFFICE=g18u6chcpk0rqxz0r2l642zjakrrz059ay3yz078 OUTLET=g1jjdkc9fr86egd3fvgzenug3ch659z4gjvgcq98
COLLECTOR=g1pnmf72g4anlmsnpxw5jand7h0x2jqv0tpvd5uy BUYER=g1674g3at940lj3g8vnder27mjuan3j2l339ay69

read -r -s -p "Deployer keybase password (legit-deployer): " PW; echo
step() { local id=$1; shift; [ -f "$OUT/done/$id" ] && { echo "[skip] $id"; return 0; }; echo "[run ] $id"; if "$@"; then touch "$OUT/done/$id"; else echo "FAILED at $id; re-run continues from here."; exit 1; fi; }
ok() { if grep -q '^OK!' "$LOG"; then echo "  ok: $(grep '^TX HASH' "$LOG" | tr -s ' ')"; else grep -vE '^\s*$' "$LOG" | head -15; return 1; fi; }
send() { echo "  send $2 to $1"; printf '%s\n' "$PW" | gnokey maketx send -to "$1" -send "$2" -gas-fee 10000ugnot -gas-wanted 10000000 \
  -chainid $CHAIN -remote $R -home "$HOME_KEYS" -insecure-password-stdin legit-deployer >"$LOG" 2>&1; ok; }
issuer() { echo "  AddIssuer $2 ($3)"; printf '%s\n' "$PW" | gnokey maketx call -pkgpath $REG -func AddIssuer -args "$1" -args "$2" -args "$3" -args "$4" \
  -gas-fee 40000ugnot -gas-wanted 40000000 -chainid $CHAIN -remote $R -home "$HOME_KEYS" -insecure-password-stdin legit-deployer >"$LOG" 2>&1; ok; }

step fund-maker     send $MAKER     2000000ugnot
step fund-office    send $OFFICE    1000000ugnot
step fund-outlet    send $OUTLET    1000000ugnot
step fund-collector send $COLLECTOR 500000ugnot
step fund-buyer     send $BUYER     1500000ugnot
step iss-maker    issuer $MAKER    "Mainnet Test Maker (sample)"         maker    ""
step iss-provider issuer $PROVIDER "Mainnet Test Code Provider (sample)" provider ""
step iss-office   issuer $OFFICE   "Mainnet Test Market Office (sample)" office   oshodi
echo "== Done. Setup complete."
