#!/usr/bin/env bash
# Build coil-lsp and coil-verify (tools/, in Rust) for release, as
# OUT/part-rust-TRIPLE.tar. scripts/pack_tools.sh puts them beside coil-fmt and
# coil-doc, which scripts/build_coil_tools.sh builds.
#
# Their compiler is coil-lang's main, so that they know its newest syntax. One
# that does not build with that (a change it was not updated for) is built
# with the revision tools/Cargo.lock has, with a warning. --locked always takes
# that revision.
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
bin="target/$target/release"
stage="$(mktemp -d)"
cp Cargo.lock "$stage/pinned"
trap 'cp "$stage/pinned" "$root/tools/Cargo.lock"; rm -rf "$stage"' EXIT
mkdir "$stage/bin"

# build PACKAGE: with the Cargo.lock in place, into $stage/bin.
build() {
  cargo build --release --locked --target "$target" -p "$1" || return 1
  cp "$bin/$1$exe" "$stage/bin/"
}

if [[ "$locked" == 0 ]]; then
  cargo update -p parser
  cp Cargo.lock "$stage/newest"
fi
for package in coil-lsp coil-verify; do
  if [[ "$locked" == 0 ]]; then
    cp "$stage/newest" Cargo.lock
    if build "$package"; then continue; fi
    echo "::warning::$package: no build with coil-lang's main; using the revision in tools/Cargo.lock"
  fi
  cp "$stage/pinned" Cargo.lock
  build "$package"
done

"$stage/bin/coil-lsp$exe" --version
"$stage/bin/coil-verify$exe" --version
tar -C "$stage/bin" -cf "$out/part-rust-$triple.tar" "coil-lsp$exe" "coil-verify$exe"
echo "build_tools: $out/part-rust-$triple.tar"
