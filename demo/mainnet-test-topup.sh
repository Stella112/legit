#!/usr/bin/env bash
# Top-up for the mainnet wallet test keys: first writes into core pay a storage deposit.
# Sends 5 GNOT in total: office 1, buyer 1.5, outlet 1, collector 0.5, maker 1.
# Run by the deployer key owner: bash demo/mainnet-test-topup.sh   (asks once for the password)
set -uo pipefail
export PATH=$HOME/legit-tools/gopath/bin:$PATH
R=https://rpc.gno.land:443 CHAIN=gnoland-1 HOME_KEYS=${KEYHOME:-$HOME/legit-keys}
OUT=$HOME/legit-demo/mainnet-wtest; mkdir -p "$OUT/done"; LOG=$OUT/last-call.txt
read -r -s -p "Deployer keybase password (legit-deployer): " PW; echo
for pair in g18u6chcpk0rqxz0r2l642zjakrrz059ay3yz078:1000000 g1674g3at940lj3g8vnder27mjuan3j2l339ay69:1500000 \
            g1jjdkc9fr86egd3fvgzenug3ch659z4gjvgcq98:1000000 g1pnmf72g4anlmsnpxw5jand7h0x2jqv0tpvd5uy:500000 \
            g1mqtev0vath3c625zw020clcwx0as9e5kxf5nuy:1000000; do
  to=${pair%%:*} amt=${pair##*:}
  [ -f "$OUT/done/topup-$to" ] && { echo "[skip] $to"; continue; }
  echo "  send ${amt}ugnot to $to"
  printf '%s\n' "$PW" | gnokey maketx send -to "$to" -send "${amt}ugnot" -gas-fee 10000ugnot -gas-wanted 10000000 \
    -chainid $CHAIN -remote $R -home "$HOME_KEYS" -insecure-password-stdin legit-deployer >"$LOG" 2>&1
  if grep -q '^OK!' "$LOG"; then echo "  ok: $(grep '^TX HASH' "$LOG" | tr -s ' ')"; touch "$OUT/done/topup-$to"; else head -15 "$LOG"; exit 1; fi
done
echo "== Done. Top-up complete."
