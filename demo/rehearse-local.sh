#!/usr/bin/env bash
# Rehearses deploy.sh and seed.sh on a private gnodev chain with throwaway keys.
set -uo pipefail
export PATH=$HOME/legit-tools/gopath/bin:$HOME/legit-tools/go/bin:$PATH PORT=${PORT:-36657}
HERE=$(cd "$(dirname "$0")" && pwd)
T=$HOME/legit-local; rm -rf "$T" "$HOME/legit-demo/local"; mkdir -p "$T/keys" "$T/ws"; printf '' > "$T/ws/gnowork.toml"
printf 'localpassword-1\nlocalpassword-1\n' | gnokey add -home "$T/keys" -insecure-password-stdin legit-deployer >/dev/null 2>&1
export KEYHOME=$T/keys
export NS=$(gnokey list -home "$T/keys" | sed -E 's/.*addr: (g1[a-z0-9]+).*/\1/')
echo "local deployer $NS"
(cd "$T/ws" && exec gnodev local -no-watch -no-web -chain-id dev -node-rpc-listener 127.0.0.1:$PORT -add-account "$NS=900000000000ugnot" -remote gno.land=https://rpc.gno.land:443 -paths gno.land/r/gnoland/wugnot,gno.land/r/gnoswap/router >"$T/node.log" 2>&1) &
NODE=$!; trap 'kill $NODE 2>/dev/null' EXIT
for i in $(seq 60); do gnokey query bank/balances/$NS -remote http://127.0.0.1:$PORT 2>/dev/null | grep -q ugnot && break; sleep 2; done
bal() { gnokey query bank/balances/$NS -remote http://127.0.0.1:$PORT | grep -oE '[0-9]+ugnot'; }
echo "start $(bal)"
# 15 characters + newline = 16 bytes, so each gnokey's buffered read ends on a line boundary.
yes localpassword-1 | GNOKEY_EXTRA=-insecure-password-stdin bash "$HERE/../deploy/deploy.sh" local 2>&1 | grep -E '^(===|OK|GAS USED|STORAGE FEE|Data|.skip)|rror'
echo "after deploy $(bal)"
printf 'localpassword-1\ndemopw12\n' | bash "$HERE/seed.sh" local
echo "seed exit $?; after seed $(bal)"
