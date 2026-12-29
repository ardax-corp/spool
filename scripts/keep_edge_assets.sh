#!/usr/bin/env bash
# For the edge release: what this run did not build (a macOS runner that never
# came, a failed platform) stays as the release has it. Adds the checksums of
# those assets to DIST/SHA256SUMS and prints their names. An asset of a triple
# that is not listed is not kept, so that a dropped platform goes away.
#
#   scripts/keep_edge_assets.sh DIST OLD_SHA256SUMS TRIPLE...
set -euo pipefail

dist="$1"
old="$2"
shift 2
for triple in "$@"; do
  exe=""
  case "$triple" in *-windows-*) exe=".exe" ;; esac
  for name in "spool-$triple$exe" "spool-$triple.tar.gz" "coil-tools-$triple.tar.gz"; do
    [[ -e "$dist/$name" ]] && continue
    line="$(awk -v f="$name" '$2 == f { print; exit }' "$old")"
    [[ -n "$line" ]] || continue
    printf '%s\n' "$line" >> "$dist/SHA256SUMS"
    printf '%s\n' "$name"
  done
done
