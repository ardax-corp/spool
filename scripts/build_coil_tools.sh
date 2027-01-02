#!/usr/bin/env bash
# Build coil-fmt and coil-doc (tools/fmt and tools/doc, in Coil) for release with
# SPOOL (default target/spool), as OUT/part-coil-TRIPLE.tar. scripts/pack_tools.sh puts
# them beside coil-lsp and coil-verify, which scripts/build_tools.sh builds.
#
# TRIPLE is the machine this runs on. A cross build would need a kit of the same build of
# coil, and the edge release holds platforms from different ones.
#
# They read Coil with coil-lang at the revision scripts/fetch_syntax.sh has.
#
#   scripts/build_coil_tools.sh TRIPLE OUT
set -euo pipefail

triple="$1"
mkdir -p "$2"
out="$(cd "$2" && pwd)"
root="$(cd "$(dirname "$0")/.." && pwd)"
exe=""
case "$triple" in *-windows-*) exe=".exe" ;; esac
spool="${SPOOL:-$root/target/spool$exe}"
spool="$(cd "$(dirname "$spool")" && pwd)/$(basename "$spool")"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/bin"

"$root/scripts/fetch_syntax.sh"
for tool in fmt doc; do
  cd "$root/tools/$tool"
  "$spool" install --locked
  "$spool" build --release -o "$stage/bin/coil-$tool$exe"
  "$stage/bin/coil-$tool$exe" --version
done

# They have to read and write files here.
cd "$stage"
printf 'fn main( ){}\n' >a.coil
"bin/coil-fmt$exe" a.coil
"bin/coil-fmt$exe" --check a.coil
"bin/coil-doc$exe" a.coil -o docs
tar -C "$stage/bin" -cf "$out/part-coil-$triple.tar" "coil-fmt$exe" "coil-doc$exe"
echo "build_coil_tools: $out/part-coil-$triple.tar"
