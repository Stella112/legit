#!/usr/bin/env bash
# Deploys Legit. Run by the key owner; gnokey prompts for the keybase password.
#   bash deploy.sh onyx      core goes to core/v2, because core/v1 is already live there
#   bash deploy.sh mainnet   everything goes to v1; asks for a typed confirmation
# Packages that are already on chain are skipped, so it is safe to re-run.
set -euo pipefail
export PATH=$HOME/legit-tools/gopath/bin:$PATH
NS=${NS:-g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m}
KEYHOME=${KEYHOME:-$HOME/legit-keys}
SRC=$(cd "$(dirname "$0")/../gno" && pwd)
CORE=v1
case "${1:-}" in
  onyx)    R=https://rpc.onyx.testnets.gno.land:443 CHAIN=onyx-1 CORE=v2 ;;
  mainnet) R=https://rpc.gno.land:443 CHAIN=gnoland-1
           read -r -p 'Mainnet paths are permanent. Type "deploy mainnet" to continue: ' ok
           [ "$ok" = "deploy mainnet" ] || { echo "stopped"; exit 1; } ;;
  local)   R=http://127.0.0.1:${PORT:-36657} CHAIN=dev CORE=v2 ;;
  *) echo "usage: deploy.sh onyx|mainnet"; exit 2 ;;
esac

STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
for p in p/codeproof/v1 p/legitscore/v1 r/registry/v1 r/core/$CORE r/social/v1 r/bounty/v1 r/swap/v1; do
  kind=${p%%/*} rest=${p#*/} name=${p#*/}; name=${name%%/*}
  path=gno.land/$kind/$NS/legit/$rest
  if gnokey query vm/qfile -data "$path" -remote $R 2>/dev/null | grep -q gnomod.toml; then echo "[skip] $path is already deployed"; continue; fi
  dir=$STAGE/$name; mkdir -p "$dir"
  for f in "$SRC/$kind/$name"/*; do
    case "$f" in *_test.gno) ;; *) sed "s|legit/core/v1|legit/core/$CORE|g; s|g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m|$NS|g" "$f" > "$dir/$(basename "$f")" ;; esac
  done
  echo "=== addpkg $path"
  gnokey maketx addpkg -pkgpath "$path" -pkgdir "$dir" -gas-fee ${GASFEE:-150000ugnot} -gas-wanted ${GAS:-150000000} \
    -max-deposit 30000000ugnot -chainid $CHAIN -remote $R -home "$KEYHOME" ${GNOKEY_EXTRA:-} legit-deployer
done
echo "=== done"
