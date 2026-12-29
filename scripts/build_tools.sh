#!/usr/bin/env bash
# Build coil-fmt and coil-doc (tools/) for release and pack them as
# OUT/coil-tools-TRIPLE.tar.gz.
#
# The parser they read Coil with is coil-lang's main, so that they know its
# newest syntax. When they do not build with that (a change of the syntax
# tree they were not updated for), they are built with the revision
# tools/Cargo.lock has, with a warning. --locked always takes that one.
#
#   scripts/build_tools.sh [--locked] TRIPLE OUT
set -euo pipefail

locked=0
if [[ "$1" == --locked ]]; then
  locked=1
  shift
fi
triple="$1"
mkdir -p "$2"
out="$(cd "$2" && pwd)"
root="$(cd "$(dirname "$0")/.." && pwd)"
exe=""
case "$triple" in *-windows-*) exe=".exe" ;; esac
# One static build serves every Linux, whatever its libc.
target="${triple/-unknown-linux-gnu/-unknown-linux-musl}"

cd "$root/tools"
build() { cargo build --release --locked --target "$target"; }
if [[ "$locked" == 0 ]]; then
  cp Cargo.lock "$out/Cargo.lock.pinned"
  if ! { cargo update -p parser && build; }; then
    echo "::warning::coil-fmt and coil-doc do not build with coil-lang's main; using the revision in tools/Cargo.lock"
    cp "$out/Cargo.lock.pinned" Cargo.lock
    build
  fi
  cp "$out/Cargo.lock.pinned" Cargo.lock
  rm "$out/Cargo.lock.pinned"
else
  build
fi

bin="target/$target/release"
"$bin/coil-fmt$exe" --version
"$bin/coil-doc$exe" --version
tar -C "$bin" -czf "$out/coil-tools-$triple.tar.gz" "coil-fmt$exe" "coil-doc$exe"
echo "build_tools: $out/coil-tools-$triple.tar.gz"
