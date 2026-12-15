#!/usr/bin/env bash
# Regenerates every SDK, MCP file and API doc from the deployed realms.
#   tools/generate.sh onyx|mainnet [source]    "source" reads gno/ instead of the chain
set -euo pipefail
cd "$(dirname "$0")/.."
NS=g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m CORE=v1
case "${1:-}" in
  onyx) R=https://rpc.onyx.testnets.gno.land:443 CHAIN=onyx-1 CORE=v2 ;;
  mainnet) R=https://rpc.gno.land:443 CHAIN=gnoland-1 ;;
  *) echo "usage: generate.sh onyx|mainnet [source]"; exit 2 ;;
esac
BIN=$(mktemp -d); trap 'rm -rf "$BIN"' EXIT
(cd tools/abigen && go build -o "$BIN/abigen" .)
for r in registry core social bounty swap; do
  v=v1; [ $r = core ] && v=$CORE
  a=(-pkg gno.land/r/$NS/legit/$r/$v -remote $R -chainid $CHAIN -out generated/$r)
  [ "${2:-}" = source ] && a+=(-dir gno/r/$r)
  "$BIN/abigen" "${a[@]}"
done
"$BIN/abigen" -pkg gno.land/r/gnoland/wugnot -remote $R -chainid $CHAIN -out generated/example-wugnot
mkdir -p bot/sdk/core bot/sdk/registry
cp generated/core/sdk.ts bot/sdk/core/; cp generated/registry/sdk.ts bot/sdk/registry/
