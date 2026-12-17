#!/usr/bin/env bash
# Sets up an Adena wallet to try every signed action on the website (Onyx testnet, sample data).
# Run by the key owner on the machine with the keybase, after demo/seed.sh onyx:
#   bash demo/wallet-test.sh <g1 address>   # fund 1 GNOT, register as outlet, offer a line, open an invoice,
#                                           # then wait for the line to be accepted and advance 0.05 GNOT on it
# Asks for the deployer password and the throwaway demo password used by seed.sh.
# Prints every transaction. Prints no key material. It prints ONE sample pack's code, which
# the website's pack-review test reveals on chain anyway.
set -uo pipefail
export PATH=$HOME/legit-tools/gopath/bin:$HOME/legit-tools/go/bin:$PATH
NS=${NS:-g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m}
DKEYS=${KEYHOME:-$HOME/legit-keys}
R=https://rpc.onyx.testnets.gno.land:443 CHAIN=onyx-1
P=gno.land/r/$NS/legit REG=$P/registry/v1 CORE=$P/core/v2
OUT=$HOME/legit-demo/onyx KEYS=$OUT/keys
USER_ADDR=${1:-}
[[ "$USER_ADDR" =~ ^g1[02-9ac-hj-np-z]{38}$ ]] || { echo "usage: wallet-test.sh <adena g1 address> [advance]"; exit 2; }
[ -d "$KEYS" ] || { echo "run demo/seed.sh onyx first"; exit 1; }
WT=$OUT/wallet-test/$USER_ADDR; mkdir -p "$WT/done"

read -r -s -p "Deployer keybase password (legit-deployer): " PW_D; echo
read -r -s -p "Throwaway demo password (from seed.sh): " PW_DEMO; echo

sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
addr_of() { gnokey list -home "$KEYS" 2>/dev/null | grep -F " $1 (local)" | sed -E 's/.*addr: (g1[a-z0-9]+).*/\1/'; }
LOG=$WT/last-call.txt
step() { local id=$1; shift; [ -f "$WT/done/$id" ] && { echo "[skip] $id"; return 0; }; echo "[run ] $id"; if "$@"; then touch "$WT/done/$id"; else echo "FAILED at $id; re-run continues from here."; exit 1; fi; }
keep() { local f=$1; shift; "$@" && grep '^("' "$LOG" | grep -oE '"[A-Z]+[0-9]+' | head -1 | tr -d '"' > "$WT/$f" && [ -s "$WT/$f" ]; }
tx() {
  local key=$1 pkg=$2 fn=$3 send=$4 home=$KEYS pw=$PW_DEMO a=(); shift 4
  [ "$key" = legit-deployer ] && { home=$DKEYS; pw=$PW_D; }
  [ -n "$send" ] && a+=(-send "$send")
  local x; for x in "$@"; do a+=(-args "$x"); done
  echo "  $key -> ${pkg#gno.land/r/}.$fn ${send:+(send $send)}"
  printf '%s\n' "$pw" | gnokey maketx call -pkgpath "$pkg" -func "$fn" "${a[@]}" -gas-fee 40000ugnot -gas-wanted 40000000 \
    -chainid $CHAIN -remote $R -home "$home" -insecure-password-stdin "$key" >"$LOG" 2>&1
  if grep -q '^OK!' "$LOG"; then echo "  ok: $(grep '^TX HASH' "$LOG" | tr -s ' ')"; else grep -vE '^\s*$' "$LOG" | head -20; return 1; fi
}
fund() {
  echo "  legit-deployer -> send 1 GNOT to $USER_ADDR"
  printf '%s\n' "$PW_D" | gnokey maketx send -to "$USER_ADDR" -send 1000000ugnot -gas-fee 10000ugnot -gas-wanted 10000000 \
    -chainid $CHAIN -remote $R -home "$DKEYS" -insecure-password-stdin legit-deployer >"$LOG" 2>&1
  if grep -q '^OK!' "$LOG"; then echo "  ok: $(grep '^TX HASH' "$LOG" | tr -s ' ')"; else head -20 "$LOG"; return 1; fi
}
q() { gnokey query vm/qeval -data "$1" -remote $R 2>/dev/null | sed -n 's/^data: //p'; }


step fund     fund
step outlet   tx maker $REG AddOutlet "" "$USER_ADDR" "Adena tester (sample)" oshodi outlet
step line     keep line    tx agro $CORE OpenLine "" "$USER_ADDR" 300000 604800
step invoice  keep invoice tx ade  $CORE CreateInvoice "" 30000 N300 "$(sha "legit/purpose|wallet test invoice")" 100000 goods ""

# an unsold pack of AMX-2412 for the record-sale and pack-review tests
PACK=""; for i in $(seq 2 15); do
  h=$(awk -F, -v i="$i" '$1==i{print $3}' "$OUT/AMX-2412/qr.csv"); pr=$(awk -F, -v i="$i" '$1==i{print $4}' "$OUT/AMX-2412/qr.csv")
  if q "$CORE.CheckHash(\"AMX-2412\", $i, \"$h\", \"$pr\", \"\")" | grep -q VERIFIED_CODE_UNSOLD; then PACK=$i; break; fi
done
echo
echo "== Ready. In the website (?net=onyx), with Adena on onyx-1 and this address:"
echo "   1 Pay an invoice:      $(cat "$WT/invoice")"
echo "   2 Pay a levy:          market oshodi, levy daily-stall, any stall ID, collector $(addr_of coll1)"
echo "   3 Reviews > seller:    the receipt id that step 1 or 2 shows"
echo "   4 Seller > bind payee: blank payee, any bank text"
echo "   5 Seller > invoice:    e.g. 0.01 GNOT, label N100"
if [ -n "$PACK" ]; then
  echo "   6 Seller > sale:       QR text below"
  echo "   7 Reviews > pack:      same QR, code $(awk -F, -v i="$PACK" '$1==i{print $2}' "$OUT/AMX-2412/codes.csv" | tr -d '\r')"
  echo "      QR: $(awk -F, -v i="$PACK" '$1==i{print $5}' "$OUT/AMX-2412/qr.csv" | tr -d '\r')"
fi
echo "   8 Supplier credit > accept: $(cat "$WT/line")"
echo "   9 Supplier credit > repay:  $(cat "$WT/line") (after the advance below)"
echo
LINE=$(cat "$WT/line")
if [ ! -f "$WT/done/advance" ]; then
  echo "Waiting up to 30 minutes for $LINE to be accepted, then advancing 0.05 GNOT (Ctrl+C to stop; re-run resumes)..."
  for i in $(seq 1 180); do
    q "$CORE.Line(\"$LINE\")" | grep -q '|active"' && break
    sleep 10
  done
  q "$CORE.Line(\"$LINE\")" | grep -q '|active"' || { echo "Not accepted yet. Re-run this script after accepting $LINE."; exit 0; }
fi
step advance tx agro $CORE Advance "" "$LINE" 50000 "$(sha "legit/purpose|wallet test: 2 bags of fertiliser")"
echo "Advanced 0.05 GNOT on $LINE. Repay it from the website (Supplier credit > Repay)."
