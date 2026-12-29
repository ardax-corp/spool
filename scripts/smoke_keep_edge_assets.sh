#!/usr/bin/env bash
# scripts/keep_edge_assets.sh: a platform this run did not build stays as the
# release has it, a built one is replaced, a dropped one goes away.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/scratch/keep_edge"
rm -rf "$S"
mkdir -p "$S/dist"
fail() { echo "smoke_keep_edge_assets: $*" >&2; exit 1; }

printf '%s\n' "old1  spool-a-linux" "old2  spool-a-linux.tar.gz" "old3  spool-b-mac" "old4  spool-b-mac.tar.gz" \
  "old5  coil-tools-b-mac.tar.gz" "old6  spool-c-windows-gnu.exe" "old7  spool-gone.tar.gz" > "$S/old"
touch "$S/dist/spool-a-linux" "$S/dist/spool-a-linux.tar.gz" "$S/dist/coil-tools-a-linux.tar.gz"
printf '%s\n' "new1  spool-a-linux" "new2  spool-a-linux.tar.gz" "new3  coil-tools-a-linux.tar.gz" > "$S/dist/SHA256SUMS"
kept="$("$ROOT/scripts/keep_edge_assets.sh" "$S/dist" "$S/old" a-linux b-mac c-windows-gnu | tr '\n' ' ')"
[[ "$kept" == "spool-b-mac spool-b-mac.tar.gz coil-tools-b-mac.tar.gz spool-c-windows-gnu.exe " ]] || fail "kept: $kept"
sums="$(cut -d' ' -f1 "$S/dist/SHA256SUMS" | tr '\n' ' ')"
[[ "$sums" == "new1 new2 new3 old3 old4 old5 old6 " ]] || fail "sums: $sums"
echo "smoke_keep_edge_assets: ok"
