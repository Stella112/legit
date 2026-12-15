#!/usr/bin/env bash
# Legit demo seed (sample data only). Run by the key owner on the machine with the keybase:
#   bash demo/seed.sh onyx|mainnet
# - Asks once for the deployer keybase password and once for a NEW throwaway demo password.
# - Creates demo keys in ~/legit-demo/<network>/keys. Mnemonics are discarded, so keep
#   only small amounts on these keys.
# - Prints every transaction. Prints no key material and no secret codes.
# - Finished steps are remembered, so it can be stopped and re-run.
set -uo pipefail
export PATH=$HOME/legit-tools/gopath/bin:$HOME/legit-tools/go/bin:$PATH
HERE=$(cd "$(dirname "$0")" && pwd)
NS=${NS:-g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m}
DKEYS=${KEYHOME:-$HOME/legit-keys}
case "${1:-}" in
  onyx)    R=https://rpc.onyx.testnets.gno.land:443 CHAIN=onyx-1 CV=v2 WEB=https://latest.testnets.gno.land ;;
  mainnet) R=https://rpc.gno.land:443 CHAIN=gnoland-1 CV=v1 WEB=https://gno.land ;;
  local)   R=http://127.0.0.1:${PORT:-36657} CHAIN=dev CV=v2 WEB=http://127.0.0.1 ;;
  *) echo "usage: seed.sh onyx|mainnet"; exit 2 ;;
esac
P=gno.land/r/$NS/legit
REG=$P/registry/v1 CORE=$P/core/$CV SOCIAL=$P/social/v1 BOUNTY=$P/bounty/v1 SWAP=$P/swap/v1
OUT=$HOME/legit-demo/$1 KEYS=$HOME/legit-demo/$1/keys
WUGNOT=gno.land/r/gnoland/wugnot GNS=gno.land/r/gnoswap/gns
mkdir -p "$OUT/done" "$KEYS"; chmod 700 "$OUT"

read -r -s -p "Deployer keybase password (legit-deployer): " PW_D; echo
read -r -s -p "Throwaway demo password (the same one on every re-run): " PW_DEMO; echo

sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
addr_of() { gnokey list -home "$KEYS" 2>/dev/null | grep -F " $1 (local)" | sed -E 's/.*addr: (g1[a-z0-9]+).*/\1/'; }
LOG=$OUT/last-call.txt

# step <id> <cmd...>: run once, remember success.
step() {
  local id=$1; shift
  [ -f "$OUT/done/$id" ] && { echo "[skip] $id"; return 0; }
  echo "[run ] $id"
  if "$@"; then touch "$OUT/done/$id"; else echo "FAILED at step $id. Nothing later ran; re-running continues from here."; exit 1; fi
}
# keep <file> <cmd...>: run, and remember the id the call returned.
keep() { local f=$1; shift; "$@" && grep '^("' "$LOG" | grep -oE '"[A-Z]+[0-9]+' | head -1 | tr -d '"' > "$OUT/$f" && [ -s "$OUT/$f" ]; }

# tx <key> <pkgpath> <func> <send or ""> args...
tx() {
  local key=$1 pkg=$2 fn=$3 send=$4 home=$KEYS pw=$PW_DEMO a=(); shift 4
  [ "$key" = legit-deployer ] && { home=$DKEYS; pw=$PW_D; }
  [ -n "$send" ] && a+=(-send "$send")
  local x; for x in "$@"; do a+=(-args "$x"); done
  echo "  $key -> ${pkg#gno.land/r/}.$fn ${send:+(send $send)}"
  printf '%s\n' "$pw" | gnokey maketx call -pkgpath "$pkg" -func "$fn" "${a[@]}" \
    -gas-fee "${FEE:-40000}ugnot" -gas-wanted "${GAS:-40000000}" -chainid $CHAIN -remote $R -home "$home" \
    -insecure-password-stdin "$key" >"$LOG" 2>&1
  if grep -q '^OK!' "$LOG"; then echo "  ok: $(grep -oE '^(GAS USED|STORAGE FEE): +[0-9]+' "$LOG" | tr -s ' ' | tr '\n' ' ')$(grep '^TX HASH' "$LOG" | tr -s ' ')"; else [ -n "${QUIET:-}" ] || grep -vE '^\s*$' "$LOG" | head -20; return 1; fi
}
# refused <code> <tx args...>: passes only if the chain rejects the call with that code.
refused() {
  local code=$1; shift
  if QUIET=1 "$@"; then echo "  expected $code but the call succeeded"; return 1; fi
  if grep -q "$code" "$LOG"; then echo "  refused as expected: $code"; else head -20 "$LOG"; return 1; fi
}
send() {
  printf '%s\n' "$PW_D" | gnokey maketx send -to "$1" -send "${2}ugnot" -gas-fee 2000ugnot -gas-wanted 2000000 \
    -chainid $CHAIN -remote $R -home "$DKEYS" -insecure-password-stdin legit-deployer >"$LOG" 2>&1
  grep -q '^OK!' "$LOG" || { head -20 "$LOG"; return 1; }
}
q() { gnokey query vm/qeval -data "$1" -remote $R 2>&1 | sed -n 's/^data: //p'; }
show() { echo "  $1 => $(q "$2")"; }

echo; echo "== 1. Demo keys and funding"
NAMES="maker agro sproxil regulator office ade bola kano coll1 payer finder fresh adepayee collpayee agropayee newpayee"
mkkey() { printf '%s\n%s\n' "$PW_DEMO" "$PW_DEMO" | gnokey add -home "$KEYS" -insecure-password-stdin "$1" >/dev/null 2>&1; }
declare -A A
for k in $NAMES; do [ -n "$(addr_of $k)" ] || mkkey $k; A[$k]=$(addr_of $k); [ -n "${A[$k]}" ] || { echo "could not create key $k"; exit 1; }; done
# Enough for each key's storage deposits and fees, with some headroom.
for f in maker:4000000 agro:2500000 kano:2800000 ade:3500000 bola:1500000 office:1500000 coll1:1500000 \
         regulator:700000 finder:1500000 fresh:800000 payer:5500000; do
  step fund-${f%:*} send "${A[${f%:*}]}" "${f#*:}"
done

echo; echo "== 2. Registry: sample issuers, outlets and a collector"
step iss-maker   tx legit-deployer $REG AddIssuer "" "${A[maker]}"     "Sample Pharma Ltd"     maker ""
step iss-agro    tx legit-deployer $REG AddIssuer "" "${A[agro]}"      "Sample Agro Inputs"    maker ""
step iss-sproxil tx legit-deployer $REG AddIssuer "" "${A[sproxil]}"   "Sample Code Provider"  provider ""
step iss-regu    tx legit-deployer $REG AddIssuer "" "${A[regulator]}" "Sample Regulator"      regulator ""
step iss-office  tx legit-deployer $REG AddIssuer "" "${A[office]}"    "Sample Oshodi Market Office" office oshodi
step out-ade     tx maker  $REG AddOutlet "" "${A[ade]}"   "Ade Pharmacy (sample)"     oshodi outlet
step out-bola    tx maker  $REG AddOutlet "" "${A[bola]}"  "Bola Chemists (sample)"    oshodi outlet
step out-kano    tx agro   $REG AddOutlet "" "${A[kano]}"  "Kano Agro Dealer (sample)" kano   outlet
step out-coll1   tx office $REG AddOutlet "" "${A[coll1]}" "Collector 1 (sample)"      oshodi collector

echo; echo "== 3. Batches of medicine and seed"
MINT=$OUT/legit-mint
[ -x "$MINT" ] || (cd "$HERE/../tools/legit-mint" && go build -o "$MINT" .) || exit 1
mint() { [ -f "$OUT/$1/root.txt" ] || "$MINT" batch --id "$1" --category "$2" --count 16 --out "$OUT/$1" >/dev/null || exit 1; }
mint AMX-2412 medicine; mint AMX-2307 medicine; mint AMX-2409 medicine; mint SEED-H6-01 seed
root() { tr -d '\n' < "$OUT/$1/root.txt"; }
h() { awk -F, -v i="$2" '$1==i{print $3}' "$OUT/$1/qr.csv"; }
proof() { awk -F, -v i="$2" '$1==i{print $4}' "$OUT/$1/qr.csv"; }
code() { awk -F, -v i="$2" '$1==i{print $2}' "$OUT/$1/codes.csv" | tr -d '\r\n'; }
step b-2412 tx maker $CORE RegisterBatch "" AMX-2412   medicine "Amoxicillin 500mg (sample)" "${A[sproxil]}" 20281231 "$(root AMX-2412)" 16
step b-2307 tx maker $CORE RegisterBatch "" AMX-2307   medicine "Amoxicillin 250mg (sample)" "${A[sproxil]}" 20250101 "$(root AMX-2307)" 16
step b-2409 tx maker $CORE RegisterBatch "" AMX-2409   medicine "Paracetamol 500mg (sample)" "${A[sproxil]}" 20281231 "$(root AMX-2409)" 16
step b-seed tx agro  $CORE RegisterBatch "" SEED-H6-01 seed     "Maize seed H6 (sample)"     "${A[sproxil]}" 20281231 "$(root SEED-H6-01)" 16

echo; echo "== 4. Sales, a clone, a recall"
sell() { tx "$1" $CORE Sell "" "$2" "$3" "$(h $2 $3)" "$(proof $2 $3)"; }
step sell-0     sell ade AMX-2412 0
step sell-1     sell ade AMX-2412 1
step sell-clone sell bola AMX-2412 0
step sell-kano  sell kano SEED-H6-01 0
step recall     tx regulator $CORE Recall "" AMX-2409 SAMPLE_RECALL
chk() { show "$1" "$CORE.CheckHash(\"$2\",$3,\"$4\",\"$5\",\"$6\")"; }
chk "sold pack          " AMX-2412 1 "$(h AMX-2412 1)" "$(proof AMX-2412 1)" ""
chk "cloned pack        " AMX-2412 0 "$(h AMX-2412 0)" "$(proof AMX-2412 0)" ""
chk "unsold pack        " AMX-2412 5 "$(h AMX-2412 5)" "$(proof AMX-2412 5)" ""
chk "forged code        " AMX-2412 5 "$(sha forged)"   "$(proof AMX-2412 5)" ""
chk "wrong provider     " AMX-2412 5 "$(h AMX-2412 5)" "$(proof AMX-2412 5)" "Another Provider"
chk "expired batch      " AMX-2307 0 "$(h AMX-2307 0)" "$(proof AMX-2307 0)" ""
chk "recalled batch     " AMX-2409 0 "$(h AMX-2409 0)" "$(proof AMX-2409 0)" ""

echo; echo "== 5. Market levy"
# The period and the cash-receipt code are fixed on the first run so re-runs stay consistent.
[ -f "$OUT/day" ] || date -u +%Y%m%d > "$OUT/day"
[ -f "$OUT/cash-code" ] || head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$OUT/cash-code"   # SECRET until used
DAY=D:$(cat "$OUT/day"); CASH=$(cat "$OUT/cash-code")
S17=$(sha "legit/payer|sample-salt|stall-17"); S18=$(sha "legit/payer|sample-salt|stall-18")
step levy        tx office $CORE ApproveLevy "" oshodi daily-stall "Daily stall levy" 50000 N500 D
step bind-coll   tx coll1  $CORE BindPayee "" "${A[collpayee]}" "$(sha sample-bank-1)"
step cash        tx coll1 $CORE RecordCash "" oshodi daily-stall "$S17" "$DAY" "$(sha "$CASH")"
CASH_R=$(q "$CORE.Paid(\"oshodi\",\"daily-stall\",\"$S17\",\"$DAY\")" | grep -oE 'R[0-9]+' | head -1)
step paylevy     tx payer  $CORE PayLevy 50000ugnot oshodi daily-stall "$S18" "$DAY" "${A[coll1]}"
step levy-twice  refused ALREADY_PAID  tx payer $CORE PayLevy 50000ugnot oshodi daily-stall "$S18" "$DAY" "${A[coll1]}"
step levy-fake   refused BAD_COLLECTOR tx payer $CORE PayLevy 50000ugnot oshodi daily-stall "$S18" "$DAY" "${A[fresh]}"

echo; echo "== 6. Legit Pay: invoice, payment, and a payee change held by cooling"
step bind-ade    tx ade   $CORE BindPayee "" "${A[adepayee]}" "$(sha sample-bank-2)"
step invoice     keep invoice tx ade $CORE CreateInvoice "" 100000 N1000 "$(sha sample-purpose-1)" 100000 goods "$(sha sample-ref-1)"
INV=$(cat "$OUT/invoice")
step pay         tx payer $CORE Pay 100000ugnot "$INV"
step propose     tx ade   $CORE ProposePayee "" "${A[newpayee]}" "$(sha sample-bank-3)"
step unapproved  refused NOT_APPROVED tx ade $CORE FinalizePayee ""
step approve     tx maker $CORE ApprovePayee "" "${A[ade]}"
step cooling     refused COOLING tx ade $CORE FinalizePayee ""

echo; echo "== 7. Supplier credit: advance, two repayments, eligibility"
step bind-agro   tx agro $CORE BindPayee "" "${A[agropayee]}" "$(sha sample-bank-4)"
step line        keep line tx agro $CORE OpenLine "" "${A[kano]}" 500000 604800
LINE=$(cat "$OUT/line")
step accept      tx kano $CORE AcceptLine "" "$LINE"
step advance     tx agro $CORE Advance "" "$LINE" 200000 "$(sha sample-stock-1)"
show "eligibility before" "$CORE.Eligibility(\"${A[kano]}\")"
step repay-1     tx kano $CORE Repay 80000ugnot "$LINE"
step repay-2     tx kano $CORE Repay 120000ugnot "$LINE"
show "eligibility after " "$CORE.Eligibility(\"${A[kano]}\")"

echo; echo "== 8. Reviews, market board and a collector report"
step review        tx payer  $SOCIAL ReviewPack "" AMX-2412 1 "$(code AMX-2412 1)" 5 "Sealed pack, helpful staff."
step review-replay refused USED tx finder $SOCIAL ReviewPack "" AMX-2412 1 "$(code AMX-2412 1)" 1 "Replayed code."
step post          tx payer  $SOCIAL Post "" oshodi "Daily stall levy is N500. Ask for the receipt code."
step post-none     refused NO_RECEIPT tx finder $SOCIAL Post "" oshodi "No receipt, no post."
step report        tx fresh  $SOCIAL ReportCollector "" oshodi "${A[coll1]}" "$CASH_R" "$CASH" "Sample report: asked for extra cash."

echo; echo "== 9. Clone bounty"
step bounty-fund   tx maker  $BOUNTY Fund 300000ugnot 100000 300000
commit() { [ -f "$OUT/nonce" ] || head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$OUT/nonce"; tx finder $BOUNTY CommitClaim "" "$(sha "legit/commit|$(code AMX-2412 0)|${A[finder]}|$(cat "$OUT/nonce")")"; }
step bounty-commit commit
reveal() { sleep 5; keep claim tx finder $BOUNTY RevealClaim "" AMX-2412 0 "$(code AMX-2412 0)" "$(cat "$OUT/nonce")"; }
step bounty-reveal reveal
step bounty-pay    tx regulator $BOUNTY ApproveClaim "" "$(cat "$OUT/claim")"
show "bounty pool" "$BOUNTY.Pool(\"${A[maker]}\")"

echo; echo "== 10. Pay an invoice with GNS through GnoSwap"
step allow-swap   tx legit-deployer $REG AllowIntegrator "" $SWAP PayFor
step allow-wugnot tx legit-deployer $REG AllowToken "" $WUGNOT.wugnot wugnot
if [ "$1" != local ]; then
  ROUTER=$(sed -n 's/^router=//p' "$HERE/addresses.txt"); SWAPADDR=$(sed -n "s/^swap=//p" "$HERE/addresses.txt")
  DL=$(( $(date +%s) + 1800 )); export GAS=150000000 FEE=150000
  step allow-gns    tx legit-deployer $REG AllowToken "" $GNS.GNS GNS
  step wrap         tx payer $WUGNOT Deposit 300000ugnot
  step wrap-ok      tx payer $WUGNOT Approve "" "$ROUTER" 300000
  step buy-gns      tx payer gno.land/r/gnoswap/router ExactInSwapRoute "" $WUGNOT.wugnot $GNS.GNS 300000 $WUGNOT.wugnot:$GNS.GNS:3000 100 1 $DL ""
  step invoice-gns  keep invoice-gns tx ade $CORE CreateInvoice "" 20000 N200 "$(sha sample-purpose-2)" 100000 goods "$(sha sample-ref-2)"
  MAXIN=$(q "$GNS.BalanceOf(\"${A[payer]}\")" | grep -oE '[0-9]+' | head -1)
  step gns-ok       tx payer $GNS Approve "" "$SWAPADDR" "$MAXIN"
  # the swap payment measured 167.9M gas on Onyx (2026-12-15); block limit is 3B
  GAS=200000000 FEE=200000 step pay-gns tx payer $SWAP PayInvoice "" "$(cat "$OUT/invoice-gns")" $GNS.GNS "$MAXIN" $GNS.GNS:$WUGNOT.wugnot:3000 $DL
  show "seller's wugnot" "$WUGNOT.BalanceOf(\"${A[adepayee]}\")"
fi

echo; echo "== Done. Pages"
W=$WEB/r/$NS/legit
printf '  %s\n' "$W/core/$CV" "$W/core/$CV:batch/AMX-2412" "$W/core/$CV:invoice/$INV" "$W/core/$CV:line/$LINE" "$W/core/$CV:recalls" "$W/social/v1:seller/${A[ade]}" "$W/social/v1:zone/oshodi" "$W/bounty/v1"
echo "Secret codes stay in $OUT/*/codes.csv. Never commit or share them."
