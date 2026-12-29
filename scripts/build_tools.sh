#!/usr/bin/env bash
# Build coil-fmt, coil-doc, coil-lsp and coil-verify (tools/) for release and pack them as
# OUT/coil-tools-TRIPLE.tar.gz.
#
# The parser and compiler they read Coil with are coil-lang's main, so that
# they know its newest syntax. What does not build with that (a change they
# were not updated for) is built with the revision tools/Cargo.lock has, with
# a warning; coil-lsp and coil-verify, which use much more of the compiler,
# each apart from the others. --locked always takes that revision.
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

# build PACKAGE...: with the Cargo.lock in place, into $stage/bin.
build() {
  local p args=()
  for p in "$@"; do args+=(-p "$p"); done
  cargo build --release --locked --target "$target" "${args[@]}" || return 1
  for p in "$@"; do cp "$bin/$p$exe" "$stage/bin/"; done
}

groups=("coil-fmt coil-doc" "coil-lsp" "coil-verify")
if [[ "$locked" == 0 ]]; then
  cargo update -p parser
  cp Cargo.lock "$stage/newest"
fi
for group in "${groups[@]}"; do
  read -ra packages <<<"$group"
  if [[ "$locked" == 0 ]]; then
    cp "$stage/newest" Cargo.lock
    if build "${packages[@]}"; then continue; fi
    echo "::warning::$group: no build with coil-lang's main; using the revision in tools/Cargo.lock"
  fi
  cp "$stage/pinned" Cargo.lock
  build "${packages[@]}"
done

names=()
for p in coil-fmt coil-doc coil-lsp coil-verify; do
  "$stage/bin/$p$exe" --version
  names+=("$p$exe")
done
tar -C "$stage/bin" -czf "$out/coil-tools-$triple.tar.gz" "${names[@]}"
echo "build_tools: $out/coil-tools-$triple.tar.gz"
