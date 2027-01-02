#!/usr/bin/env bash
# Make coil-tools-TRIPLE.tar.gz and its checksum in DIR of the two halves there:
# part-coil-TRIPLE.tar (scripts/build_coil_tools.sh) and part-rust-TRIPLE.tar
# (scripts/build_tools.sh). A platform with one half gets no archive, as its other
# tools were not built. The halves go.
#
#   scripts/pack_tools.sh DIR
set -euo pipefail

cd "$1"
shopt -s nullglob
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

for part in part-coil-*.tar part-rust-*.tar; do
  triple="${part#part-*-}"
  triple="${triple%.tar}"
  archive="coil-tools-$triple.tar.gz"
  if [[ -f "$archive" ]]; then continue; fi
  if [[ ! -f "part-coil-$triple.tar" || ! -f "part-rust-$triple.tar" ]]; then
    echo "::warning::no coil-tools for $triple: only $part was built"
    continue
  fi
  mkdir "$stage/$triple"
  tar -C "$stage/$triple" -xf "part-coil-$triple.tar"
  tar -C "$stage/$triple" -xf "part-rust-$triple.tar"
  (cd "$stage/$triple" && tar -czf - -- *) >"$archive"
  sha256sum "$archive" >"$archive.sha256"
  echo "pack_tools: $archive"
done
rm -f part-coil-*.tar part-rust-*.tar
