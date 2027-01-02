#!/usr/bin/env bash
# Fetch the packages of coil-lang that the tools written in Coil (tools/fmt, tools/doc,
# tools/lsp and tools/verify) read Coil with, into tools/.coil-lang, where their coil.toml
# has module roots. They are in coil-lang's self-hosted/, at the revision below. The last
# two also take the docs of the compiler's own modules into the program.
#
#   scripts/fetch_syntax.sh [--sources]
#
# --sources gets all Coil sources of coil-lang, for tools/fmt's round trip.
# COIL_LANG_DIR=DIR takes a checkout of coil-lang instead, as it is.
set -euo pipefail

# coil-lang, branch feature/self-hosted.
revision="4cb376b9066123fa55e92574f8b5c0061aae3a4c"
url="https://github.com/ardax-corp/coil-lang.git"

wanted=(self-hosted/syntax self-hosted/compiler self-hosted/mir compiler/src/builtin_docs)
if [[ "${1:-}" == --sources ]]; then
  wanted=(self-hosted tests examples compiler/src/prelude compiler/src/builtin_docs)
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
there="$root/tools/.coil-lang"

if [[ -n "${COIL_LANG_DIR:-}" ]]; then
  from="$(cd "$COIL_LANG_DIR" && pwd)"
  rm -rf "$there"
  ln -s "$from" "$there"
  echo "fetch_syntax: $there is $from"
  exit 0
fi

if [[ -L "$there" ]]; then rm "$there"; fi
if [[ "$(git -C "$there" rev-parse --show-toplevel 2>/dev/null || true)" != "$there" ]]; then
  rm -rf "$there"
  git init -q "$there"
  git -C "$there" remote add origin "$url"
fi
git -C "$there" sparse-checkout set "${wanted[@]}"
if [[ "$(git -C "$there" rev-parse -q --verify HEAD || true)" != "$revision" ]]; then
  git -C "$there" fetch -q --depth 1 --filter=blob:none origin "$revision"
  git -C "$there" -c advice.detachedHead=false checkout -q FETCH_HEAD
fi
echo "fetch_syntax: coil-lang ${revision:0:7} in $there"
