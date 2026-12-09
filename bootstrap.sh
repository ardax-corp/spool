#!/usr/bin/env bash
# bootstrap.sh — build a standalone `spool` executable.
#
#   1. Find a usable coil toolchain: $COIL, `coil` on PATH, ~/.coil/bin/coil,
#      or a previous bootstrap build.
#   2. If none is valid, try the latest GitHub release for this host.
#      `--channel edge` skips step 1 (except $COIL) and takes the rolling
#      edge snapshot of coil-lang main instead.
#   3. If there is no release, build coil-lang from source (default: main).
#   4. Fetch the libraries spool is built from (coil-stdlib, coil-toml,
#      coil-json, coil-cli, coil-tui, coil-http, coil-tls, coil-gzip, coil-deflate) at
#      the revs coil.toml pins, into .bootstrap/ (or use siblings), and
#      coil-tls's static libtls.a (its edge release, or built with cargo).
#   5. `coil package spool.coil` → target/spool, libtls linked in: spool
#      downloads over https itself, with no curl.
#   6. --install: spool → DIR (default ~/.local/bin),
#      and a bootstrap-built coil with its tools (coil-test, coil-fmt, …) and
#      coil-embed → ~/.coil/bin.
#
# Usage: ./bootstrap.sh [--channel NAME] [--from-source] [--coil-only] [--use-siblings] [--install [DIR]]
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
BOOT="${SPOOL_BOOTSTRAP_DIR:-$ROOT/.bootstrap}"
OUT_DIR="$ROOT/target"
# Executables end in .exe on Windows (Git Bash, MSYS2): coil writes -o as
# given, and coil's release archive holds coil.exe and its tools.
EXE=""
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) EXE=".exe" ;; esac
OUT="$OUT_DIR/spool$EXE"

COIL_MIN_VERSION="${COIL_MIN_VERSION:-0.1.0}"
COIL_LANG_REPO="${COIL_LANG_REPO:-https://github.com/ardax-corp/coil-lang.git}"
COIL_LANG_REF="${COIL_LANG_REF:-main}"
# `pinned DEP KEY`: the `git` or `rev` value of DEP in spool's coil.toml.
pinned() {
  sed -n "s/^$1 = .*$2 = \"\\([^\"]*\\)\".*/\\1/p" "$ROOT/coil.toml"
}
# Defaults: the url and rev spool pins in its own coil.toml.
COIL_STDLIB_REPO="${COIL_STDLIB_REPO:-$(pinned stdlib git)}"
COIL_STDLIB_REF="${COIL_STDLIB_REF:-$(pinned stdlib rev)}"
COIL_TOML_REPO="${COIL_TOML_REPO:-$(pinned toml git)}"
COIL_TOML_REF="${COIL_TOML_REF:-$(pinned toml rev)}"
COIL_JSON_REPO="${COIL_JSON_REPO:-$(pinned json git)}"
COIL_JSON_REF="${COIL_JSON_REF:-$(pinned json rev)}"
# The rest of spool's dependencies: DEP:checkout-name, fetched at the rev
# coil.toml pins (COIL_<DEP>_DIR uses a checkout instead, as for the above).
EXTRA_LIBS="cli:coil-cli tui:coil-tui http:coil-http tls:coil-tls gzip:coil-gzip deflate:coil-deflate"
# Where libtls.a comes from when no checkout has one: coil-tls's edge release.
COIL_TLS_RELEASE_URL="${COIL_TLS_RELEASE_URL:-https://github.com/ardax-corp/coil-tls/releases/download/edge}"
# Binaries next to coil that it re-execs, plus the packaging runner.
COIL_TOOLS="coil-embed coil-test coil-fmt coil-lsp coil-debug coil-dissect"
COIL_RELEASES_URL="${COIL_RELEASES_URL:-https://api.github.com/repos/ardax-corp/coil-lang/releases}"
# Where a downloaded coil comes from: `stable` (the latest tagged release),
# `edge` (the rolling pre-release rebuilt from coil-lang main after every green
# CI run) or any release tag. COIL_RELEASES_API overrides the lookup URL.
COIL_CHANNEL="${COIL_CHANNEL:-stable}"

FROM_SOURCE=0
COIL_ONLY=0
USE_SIBLINGS=0
INSTALL_DIR=""

usage() {
  cat <<EOF
usage: ./bootstrap.sh [options]

  --channel NAME     take coil from a release channel: stable (default, the latest
                     tagged release), edge (rolling snapshot of coil-lang main) or a
                     release tag. A channel other than stable ignores installed coils
                     (except \$COIL) and always downloads the release again.
  --from-source      skip installed/released coil; build coil-lang from source
  --coil-only        stop after a valid coil is found or built
  --use-siblings     compile against sibling checkouts (../coil-stdlib, ../coil-toml,
                     ../coil-json, ../coil-cli, ../coil-http, ../coil-tls, ../coil-gzip,
                     ../coil-deflate)
  --install [DIR]    copy target/spool to DIR (default: ~/.local/bin)
  -h, --help         show this help

Environment:
  COIL                 coil binary to try first
  COIL_CHANNEL         same as --channel (default: $COIL_CHANNEL)
  GITHUB_TOKEN         sent with the release lookup, if set (avoids API rate limits in CI)
  COIL_MIN_VERSION     minimum coil version (default: $COIL_MIN_VERSION)
  COIL_LANG_REPO/REF   source for the fallback build (default: main)
  COIL_STDLIB_REPO/REF, COIL_TOML_REPO/REF, COIL_JSON_REPO/REF
                       (empty REF = default branch)
  COIL_STDLIB_DIR, COIL_TOML_DIR, COIL_JSON_DIR, COIL_CLI_DIR, COIL_HTTP_DIR,
  COIL_TLS_DIR, COIL_GZIP_DIR, COIL_DEFLATE_DIR
                       use these checkouts instead of fetching
  COIL_TLS_STATIC      libtls.a to link (default: the coil-tls checkout's
                       native/libtls.a, else coil-tls's edge release, else cargo)
  SPOOL_BOOTSTRAP_DIR  work dir (default: .bootstrap)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --channel)
      [[ -n "${2:-}" ]] || { echo "bootstrap: --channel needs a name" >&2; exit 2; }
      COIL_CHANNEL="$2"; shift 2
      ;;
    --from-source) FROM_SOURCE=1; shift ;;
    --coil-only) COIL_ONLY=1; shift ;;
    --use-siblings) USE_SIBLINGS=1; shift ;;
    --install)
      if [[ -n "${2:-}" && "${2:0:1}" != "-" ]]; then
        INSTALL_DIR="$2"; shift 2
      else
        INSTALL_DIR="$HOME/.local/bin"; shift
      fi
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "bootstrap: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

say() { printf 'bootstrap: %s\n' "$*" >&2; }
die() { printf 'bootstrap: error: %s\n' "$*" >&2; exit 1; }

# The channel names a release tag in the URL; keep it to tag-safe characters.
[[ "$COIL_CHANNEL" =~ ^[A-Za-z0-9._-]+$ ]] \
  || die "invalid channel '$COIL_CHANNEL' (use stable, edge or a release tag)"

# Release metadata URL for the channel.
releases_api() {
  if [[ -n "${COIL_RELEASES_API:-}" ]]; then
    printf '%s\n' "$COIL_RELEASES_API"
  elif [[ "$COIL_CHANNEL" == stable ]]; then
    printf '%s/latest\n' "$COIL_RELEASES_URL"
  else
    printf '%s/tags/%s\n' "$COIL_RELEASES_URL" "$COIL_CHANNEL"
  fi
}

# sha256 of a file, with whichever tool the host has.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# --- version helpers --------------------------------------------------------

# `coil --version` prints `coil X.Y.Z[...]`; echo X.Y.Z or nothing.
coil_version_of() {
  local out
  out="$("$1" --version 2>/dev/null || true)"
  out="${out#coil }"
  out="${out%% *}"
  out="${out%%-*}"
  if [[ "$out" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf '%s\n' "$out"
  fi
}

# version_ge A B → true when A >= B (MAJOR.MINOR.PATCH).
version_ge() {
  local a b i
  IFS=. read -r -a a <<< "$1"
  IFS=. read -r -a b <<< "$2"
  for i in 0 1 2; do
    if (( ${a[i]:-0} > ${b[i]:-0} )); then return 0; fi
    if (( ${a[i]:-0} < ${b[i]:-0} )); then return 1; fi
  done
  return 0
}

# The capability grants spool's own code needs (files, environment), for a
# coil that checks them (`--allow-read` and friends); older ones take none.
cap_flags() {
  if "$1" --help 2>&1 | grep -q -- '--allow-read'; then
    echo "--allow-read --allow-write --allow-env"
  fi
}

# A valid coil: runs, meets the minimum version, has `package`, and compiles
# a probe that uses the host APIs spool needs (args/exit/set_cwd and the
# built-in `process` module, coil-lang#2141).
coil_is_valid() {
  local bin="$1"
  [[ -n "$bin" && -x "$bin" ]] || return 1
  local ver
  ver="$(coil_version_of "$bin")"
  if [[ -z "$ver" ]]; then
    say "  $bin: unrecognised --version output"
    return 1
  fi
  if ! version_ge "$ver" "$COIL_MIN_VERSION"; then
    say "  $bin: coil $ver < required $COIL_MIN_VERSION"
    return 1
  fi
  if ! "$bin" package --help >/dev/null 2>&1; then
    say "  $bin: coil $ver has no \`package\` command"
    return 1
  fi
  local probe_dir
  probe_dir="$(mktemp -d)"
  # spool's modules are `.coil` files: a coil from before the `.hy` rename
  # cannot find src/probe_mod.coil and is not usable.
  mkdir -p "$probe_dir/src"
  printf 'fn probe_rc() -> int {\n    return 0;\n}\n' > "$probe_dir/src/probe_mod.coil"
  cat > "$probe_dir/probe.coil" <<'EOF'
use env::{args, exit, set_cwd};
use process::{exec};
use probe_mod::{probe_rc};
fn main() {
    let a = match args() {
        Result::Ok(v) => v.len(),
        Result::Err(_) => 0,
    };
    let rc = exec("sh", ["-c", "exit 0"]).unwrap_or(1);
    if a < 0 {
        match set_cwd(".") {
            Result::Ok(_) => 0,
            Result::Err(_) => 0,
        };
    }
    exit(rc + probe_rc());
}
EOF
  local ok=0
  # shellcheck disable=SC2046
  if ( cd "$probe_dir" && "$bin" --allow-exec --allow-exit $(cap_flags "$bin") probe.coil ) >/dev/null 2>"$probe_dir/err"; then
    ok=1
  else
    say "  $bin: coil $ver failed the host-API / .coil module probe:"
    sed 's/^/    /' "$probe_dir/err" | head -n 8 >&2
  fi
  rm -rf "$probe_dir"
  [[ "$ok" -eq 1 ]] || return 1
  say "  $bin: coil $ver ok"
  return 0
}

# --- coil discovery ---------------------------------------------------------

# Whether this host's own programs use musl: /bin/sh's ELF interpreter says
# so (a glibc system with the musl package installed has an ld-musl in /lib
# too). Without a dynamic /bin/sh, Alpine's loader is the tell (its ldd
# prints no "musl" for --version).
host_is_musl() {
  local interp
  interp="$(head -c 4096 /bin/sh 2>/dev/null | tr -c '[:print:]' ' ')"
  case "$interp" in
    *ld-musl-*) return 0 ;;
    *ld-linux*) return 1 ;;
  esac
  ls /lib/ld-musl-* >/dev/null 2>&1 || ldd --version 2>&1 | grep -qi musl
}

host_triple() {
  local os arch
  os="$(uname -s)"
  arch="$(uname -m)"
  case "$arch" in
    x86_64|amd64) arch=x86_64 ;;
    aarch64|arm64) arch=aarch64 ;;
  esac
  case "$os" in
    Linux)
      if host_is_musl; then
        printf '%s-unknown-linux-musl\n' "$arch"
      else
        printf '%s-unknown-linux-gnu\n' "$arch"
      fi
      ;;
    Darwin) printf '%s-apple-darwin\n' "$arch" ;;
    MINGW*|MSYS*|CYGWIN*) printf '%s-pc-windows-gnu\n' "$arch" ;;
    *) printf 'unknown\n' ;;
  esac
}

# A coil that bootstrap built earlier is reused only while its checkout is
# still the newest COIL_LANG_REF; otherwise it would never pick up new coil
# features. Offline (or a ref ls-remote cannot resolve): keep it.
boot_coil_is_current() {
  local src="$BOOT/coil-lang" have want tool
  # Older bootstraps built only coil + coil-embed.
  for tool in $COIL_TOOLS; do
    if [[ ! -x "$src/target/release/$tool$EXE" ]]; then
      say "  bootstrap coil has no $tool: rebuilding"
      return 1
    fi
  done
  have="$(git -C "$src" rev-parse HEAD 2>/dev/null)" || return 0
  want="$(git ls-remote "$COIL_LANG_REPO" "$COIL_LANG_REF" 2>/dev/null | awk 'NR == 1 { print $1 }')"
  [[ -z "$want" || "$have" == "$want" ]] && return 0
  say "  bootstrap coil is at ${have:0:9}, $COIL_LANG_REF is at ${want:0:9}: rebuilding"
  return 1
}

same_file() {
  [[ "$(cd "$(dirname "$1")" 2>/dev/null && pwd -P)/$(basename "$1")" \
    == "$(cd "$(dirname "$2")" 2>/dev/null && pwd -P)/$(basename "$2")" ]]
}

# Features spool's commands use; a coil without them still works, with less.
warn_missing_features() {
  local bin="$1"
  if [[ ! -x "$(dirname "$bin")/coil-test" ]]; then
    say "warning: no coil-test next to $bin: \`spool test\` / \`spool infect\` will not work"
  fi
  if ! "$bin" --help 2>/dev/null | grep -q '^  mutate '; then
    say "warning: $bin has no \`coil mutate\`: \`spool infect\` will not work"
  fi
  if ! "$bin" test --help 2>&1 | grep -q 'NDJSON events'; then
    say "warning: $bin has no \`coil test --json\`: \`spool test\` shows coil's plain report"
    say "  (needs ardax-corp/coil-lang#584; until it is merged: COIL_LANG_REF=feat/coil-test-json ./bootstrap.sh --from-source)"
  fi
}

# A release download in $BOOT is reused only for the channel it came from;
# downloads that predate channels were stable.
boot_release_is_channel() {
  local have=stable
  [[ -f "$BOOT/release/.channel" ]] && have="$(cat "$BOOT/release/.channel")"
  [[ "$have" == "$COIL_CHANNEL" ]]
}

find_installed_coil() {
  local c
  local candidates=()
  [[ -n "${COIL:-}" ]] && candidates+=("$COIL")
  # A snapshot channel was asked for on purpose: only an explicit $COIL
  # overrides it. Anything else installed would be older than the snapshot.
  if [[ "$COIL_CHANNEL" == stable ]]; then
    c="$(command -v coil 2>/dev/null || true)"
    [[ -n "$c" ]] && candidates+=("$c")
    candidates+=("$HOME/.coil/bin/coil$EXE")
    boot_release_is_channel && candidates+=("$BOOT/release/bin/coil$EXE")
    candidates+=("$BOOT/coil-lang/target/release/coil$EXE")
  fi
  # Nothing to try (snapshot channel, no $COIL): `"${candidates[@]}"` of an
  # empty array is an unbound variable on bash < 4.4.
  [[ "${#candidates[@]}" -gt 0 ]] || return 1
  for c in "${candidates[@]}"; do
    [[ -x "$c" ]] || continue
    say "checking $c"
    if same_file "$c" "$BOOT/coil-lang/target/release/coil$EXE" && ! boot_coil_is_current; then
      continue
    fi
    if coil_is_valid "$c"; then
      printf '%s\n' "$c"
      return 0
    fi
  done
  return 1
}

fetch_release_coil() {
  command -v curl >/dev/null 2>&1 || return 1
  local triple
  triple="$(host_triple)"
  [[ "$triple" != unknown ]] || return 1
  say "looking for a coil $COIL_CHANNEL release for $triple"
  local auth=() token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
  [[ -n "$token" ]] && auth=(-H "Authorization: Bearer $token")
  local meta
  if ! meta="$(curl -fsSL -H 'Accept: application/vnd.github+json' \
      ${auth[@]+"${auth[@]}"} "$(releases_api)" 2>/dev/null)"; then
    say "  no published $COIL_CHANNEL release"
    return 1
  fi
  local asset="coil-$triple.tar.gz" url
  url="$(printf '%s\n' "$meta" \
    | grep -o '"browser_download_url": *"[^"]*coil-'"$triple"'\.tar\.gz"' \
    | sed 's/.*"\(https[^"]*\)"/\1/' | head -n 1)"
  if [[ -z "$url" ]]; then
    say "  the $COIL_CHANNEL release has no $asset"
    return 1
  fi
  # Releases publish SHA256SUMS next to the archives (edge always does).
  local sums_url
  sums_url="$(printf '%s\n' "$meta" \
    | grep -o '"browser_download_url": *"[^"]*/SHA256SUMS"' \
    | sed 's/.*"\(https[^"]*\)"/\1/' | head -n 1)"
  if [[ -z "$sums_url" && "$COIL_CHANNEL" == edge ]]; then
    say "  the edge release has no SHA256SUMS: not trusting it"
    return 1
  fi
  local tmp
  tmp="$(mktemp -d)"
  say "  downloading $url"
  if ! curl -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/$asset" "$url"; then
    say "  download failed"
    rm -rf "$tmp"
    return 1
  fi
  if [[ -n "$sums_url" ]]; then
    local want have
    if ! curl -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/SHA256SUMS" "$sums_url"; then
      say "  could not download SHA256SUMS"
      rm -rf "$tmp"
      return 1
    fi
    want="$(awk -v f="$asset" '$2 == f { print $1 }' "$tmp/SHA256SUMS")"
    have="$(sha256_of "$tmp/$asset")"
    if [[ -z "$want" ]]; then
      say "  SHA256SUMS does not list $asset"
      rm -rf "$tmp"
      return 1
    fi
    if [[ "$want" != "$have" ]]; then
      say "  checksum mismatch for $asset (want $want, got $have): not using it"
      rm -rf "$tmp"
      return 1
    fi
    say "  checksum ok"
  fi
  local dest="$BOOT/release"
  rm -rf "$dest"
  mkdir -p "$dest/bin"
  if ! tar -xzf "$tmp/$asset" -C "$dest/bin" --strip-components=1; then
    say "  could not unpack $asset"
    rm -rf "$tmp" "$dest"
    return 1
  fi
  rm -rf "$tmp"
  printf '%s\n' "$COIL_CHANNEL" > "$dest/.channel"
  if coil_is_valid "$dest/bin/coil$EXE"; then
    printf '%s\n' "$dest/bin/coil$EXE"
    return 0
  fi
  return 1
}

# Fetch $1 (url) at ref $2 (branch, tag or commit; empty = default branch)
# into $3 as a shallow detached checkout.
sync_checkout() {
  local url="$1" ref="$2" dir="$3"
  say "fetching $url (${ref:-default branch})"
  if [[ ! -d "$dir/.git" ]]; then
    rm -rf "$dir"
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
  fi
  git -C "$dir" fetch -q --depth 1 origin "${ref:-HEAD}" >&2 \
    || die "cannot fetch ${ref:-HEAD} from $url"
  git -C "$dir" checkout -q --detach FETCH_HEAD
}

build_coil_from_source() {
  command -v git >/dev/null 2>&1 || die "git is required to build coil from source"
  command -v cargo >/dev/null 2>&1 \
    || die "cargo is required to build coil from source (https://rustup.rs)"
  if command -v pkg-config >/dev/null 2>&1; then
    pkg-config --exists libffi \
      || say "warning: libffi dev files not found (apt: libffi-dev, pacman: libffi)"
    pkg-config --exists libpcre2-8 \
      || say "warning: pcre2 dev files not found (apt: libpcre2-dev, pacman: pcre2)"
  fi
  local src="$BOOT/coil-lang"
  mkdir -p "$BOOT"
  sync_checkout "$COIL_LANG_REPO" "$COIL_LANG_REF" "$src"
  say "building coil ($(git -C "$src" rev-parse --short HEAD)); this takes a few minutes"
  # Default members: coil plus the tools it re-execs (coil-test, coil-fmt,
  # coil-lsp, coil-debug, coil-dissect) and the coil-embed packaging runner.
  ( cd "$src" && cargo build --release ) >&2 \
    || die "cargo build failed in $src"
  # libcoil.a, the runtime an AOT `coil package` links (the small build
  # needs rust-src; without it fall back to the plain one).
  if [[ -f "$src/scripts/build_runtime.sh" ]]; then
    ( cd "$src" && sh scripts/build_runtime.sh || COIL_RT_PLAIN=1 sh scripts/build_runtime.sh ) >&2 \
      || say "warning: could not build libcoil.a; spool packages the JIT runner (--no-aot)"
  fi
  local bin="$src/target/release/coil$EXE"
  coil_is_valid "$bin" || die "freshly built coil at $bin is not usable"
  printf '%s\n' "$bin"
}

# --- main -------------------------------------------------------------------

COIL_BIN=""
if [[ "$FROM_SOURCE" -eq 0 ]]; then
  COIL_BIN="$(find_installed_coil || true)"
  if [[ -z "$COIL_BIN" ]]; then
    COIL_BIN="$(fetch_release_coil || true)"
  fi
fi
if [[ -z "$COIL_BIN" ]]; then
  if [[ "$FROM_SOURCE" -eq 0 && "$COIL_CHANNEL" != stable ]]; then
    say "no usable $COIL_CHANNEL coil release; building coil-lang $COIL_LANG_REF from source"
  else
    say "no usable coil found; building coil-lang $COIL_LANG_REF from source"
  fi
  COIL_BIN="$(build_coil_from_source)"
fi
say "using coil: $COIL_BIN ($(coil_version_of "$COIL_BIN"))"
warn_missing_features "$COIL_BIN"

if [[ "$COIL_ONLY" -eq 1 ]]; then
  printf '%s\n' "$COIL_BIN"
  exit 0
fi

# Library roots spool itself compiles against.
resolve_lib() {
  local override="$1" sibling="$2" url="$3" ref="$4" name="$5"
  if [[ -n "$override" ]]; then
    [[ -d "$override/src" ]] || die "$name: $override/src not found"
    printf '%s\n' "$override"
    return
  fi
  if [[ "$USE_SIBLINGS" -eq 1 ]]; then
    [[ -d "$sibling/src" ]] || die "$name: $sibling/src not found (--use-siblings)"
    printf '%s\n' "$sibling"
    return
  fi
  sync_checkout "$url" "$ref" "$BOOT/$name"
  printf '%s\n' "$BOOT/$name"
}

STDLIB_DIR="$(resolve_lib "${COIL_STDLIB_DIR:-}" "$ROOT/../coil-stdlib" \
  "$COIL_STDLIB_REPO" "$COIL_STDLIB_REF" coil-stdlib)"
TOML_DIR="$(resolve_lib "${COIL_TOML_DIR:-}" "$ROOT/../coil-toml" \
  "$COIL_TOML_REPO" "$COIL_TOML_REF" coil-toml)"
JSON_DIR="$(resolve_lib "${COIL_JSON_DIR:-}" "$ROOT/../coil-json" \
  "$COIL_JSON_REPO" "$COIL_JSON_REF" coil-json)"
say "coil-stdlib: $STDLIB_DIR ($(git -C "$STDLIB_DIR" rev-parse --short HEAD 2>/dev/null || echo local))"
say "coil-toml:   $TOML_DIR ($(git -C "$TOML_DIR" rev-parse --short HEAD 2>/dev/null || echo local))"
say "coil-json:   $JSON_DIR ($(git -C "$JSON_DIR" rev-parse --short HEAD 2>/dev/null || echo local))"
EXTRA_ROOTS=()
TLS_DIR=""
for lib in $EXTRA_LIBS; do
  dep="${lib%%:*}"
  name="${lib#*:}"
  upper="$(printf '%s' "$dep" | tr '[:lower:]' '[:upper:]')"
  override_var="COIL_${upper}_DIR"
  dir="$(resolve_lib "${!override_var:-}" "$ROOT/../$name" \
    "$(pinned "$dep" git)" "$(pinned "$dep" rev)" "$name")"
  say "$(printf '%-12s' "$name:") $dir ($(git -C "$dir" rev-parse --short HEAD 2>/dev/null || echo local))"
  EXTRA_ROOTS+=(--root "$dir/src")
  [[ "$dep" == tls ]] && TLS_DIR="$dir"
done

# libtls.a, coil-tls's Rust TLS library pre-linked for static linking: from
# $COIL_TLS_STATIC, the checkout, coil-tls's edge release (checked against its
# SHA256SUMS) or, failing those, built with cargo in the checkout.
tls_static_lib() {
  if [[ -n "${COIL_TLS_STATIC:-}" ]]; then
    [[ -f "$COIL_TLS_STATIC" ]] || die "COIL_TLS_STATIC: $COIL_TLS_STATIC not found"
    printf '%s\n' "$COIL_TLS_STATIC"
    return
  fi
  if [[ -f "$TLS_DIR/native/libtls.a" ]]; then
    printf '%s\n' "$TLS_DIR/native/libtls.a"
    return
  fi
  local triple asset dest="$BOOT/tls-native"
  triple="$(host_triple)"
  asset="coil-tls-native-$triple.tar.gz"
  if [[ -f "$dest/native/libtls.a" && -f "$dest/.asset" && "$(cat "$dest/.asset")" == "$asset" ]]; then
    printf '%s\n' "$dest/native/libtls.a"
    return
  fi
  if command -v curl >/dev/null 2>&1; then
    local tmp want have
    tmp="$(mktemp -d)"
    say "fetching $COIL_TLS_RELEASE_URL/$asset"
    if curl -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/$asset" "$COIL_TLS_RELEASE_URL/$asset" \
      && curl -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/SHA256SUMS" "$COIL_TLS_RELEASE_URL/SHA256SUMS"; then
      want="$(awk -v f="$asset" '$2 == f { print $1 }' "$tmp/SHA256SUMS")"
      have="$(sha256_of "$tmp/$asset")"
      if [[ -n "$want" && "$want" == "$have" ]]; then
        rm -rf "$dest"
        mkdir -p "$dest"
        if tar -xzf "$tmp/$asset" -C "$dest" && [[ -f "$dest/native/libtls.a" ]]; then
          printf '%s\n' "$asset" > "$dest/.asset"
          rm -rf "$tmp"
          printf '%s\n' "$dest/native/libtls.a"
          return
        fi
        say "  $asset has no native/libtls.a"
      else
        say "  checksum mismatch for $asset (want ${want:-none}, got $have): not using it"
      fi
    else
      say "  no $asset in the coil-tls edge release"
    fi
    rm -rf "$tmp"
  fi
  command -v cargo >/dev/null 2>&1 \
    || die "no libtls.a for $triple: install Rust (https://rustup.rs) to build it, or set COIL_TLS_STATIC"
  say "building libtls.a in $TLS_DIR/native (cargo; takes a minute)"
  make -C "$TLS_DIR/native" artifact >&2 || die "building libtls.a failed"
  printf '%s\n' "$TLS_DIR/native/libtls.a"
}
TLS_STATIC="$(tls_static_lib)"
say "libtls.a:    $TLS_STATIC"
# The shared library beside it, where coil.toml's [ffi] search_paths look,
# for `spool test` / `spool run` of spool itself (JIT loads it at start).
TLS_SHARED_DIR="$ROOT/.bootstrap/tls-native/native"
for lib in libtls.so libtls.dylib tls.dll; do
  src="$(dirname "$TLS_STATIC")/$lib"
  if [[ -f "$src" ]] && ! same_file "$src" "$TLS_SHARED_DIR/$lib"; then
    mkdir -p "$TLS_SHARED_DIR"
    cp -f "$src" "$TLS_SHARED_DIR/$lib"
  fi
done

# The native runtime an AOT `coil package` links for coil $1, as coil finds
# it: COIL_RT_LIB, libcoil.a beside it, the copy embedded at the end of coil
# (a release), else libcoil_rt.a (its name before coil-lang renamed it).
# Prints the path, or "embedded"; fails when there is none.
coil_runtime() {
  local bin="$1" dir
  if [[ -n "${COIL_RT_LIB:-}" && -f "$COIL_RT_LIB" ]]; then
    printf '%s\n' "$COIL_RT_LIB"; return 0
  fi
  dir="$(dirname "$(readlink -f "$bin")")"
  [[ -f "$dir/libcoil.a" ]] && { printf '%s\n' "$dir/libcoil.a"; return 0; }
  if [[ "$(tail -c 8 "$bin" 2>/dev/null | head -c 6)" == COILRT ]]; then
    printf '%s\n' embedded; return 0
  fi
  [[ -f "$dir/libcoil_rt.a" ]] && { printf '%s\n' "$dir/libcoil_rt.a"; return 0; }
  return 1
}

# `--no-aot` when this coil has no native runtime to link, so bootstrap
# still packages the JIT runner (slower: it compiles when it starts).
aot_flags() {
  local bin="$1"
  coil_runtime "$bin" >/dev/null && return 0
  if "$bin" package --help 2>&1 | grep -q -- '--no-aot'; then
    say "no native runtime (libcoil.a) for $bin: packaging the JIT runner (--no-aot)"
    printf '%s\n' --no-aot
  fi
}

# libtls linked into an AOT spool; a JIT-runner spool (--no-aot) carries the
# shared library in its native lock instead.
tls_flags() {
  if [[ -n "$(aot_flags "$1" 2>/dev/null)" ]]; then
    # The runner looks for it in lib/ beside the executable.
    mkdir -p "$OUT_DIR/lib"
    cp -f "$TLS_SHARED_DIR"/*tls* "$OUT_DIR/lib/"
    printf '%s\n' --ffi-native "name=tls,version=0.1.0,path=$TLS_SHARED_DIR"
  else
    printf '%s\n' --link-static "tls=$TLS_STATIC"
  fi
}

# On Windows, name the runtime for coil as a plain Windows path: the
# path coil works out for itself does not reach GNU ld or lld through gcc
# (ardax-corp/coil-lang#3250).
if [[ -n "$EXE" && -z "${COIL_RT_LIB:-}" ]] && rt="$(coil_runtime "$COIL_BIN")" \
    && [[ "$rt" != embedded ]] && command -v cygpath >/dev/null 2>&1; then
  COIL_RT_LIB="$(cygpath -m "$rt")"
  export COIL_RT_LIB
  say "runtime: $COIL_RT_LIB"
fi

mkdir -p "$OUT_DIR"
say "packaging $OUT"
( cd "$ROOT" && "$COIL_BIN" package \
    --root "$ROOT/src" \
    --root "$STDLIB_DIR/src" \
    --root "$TOML_DIR/src" \
    --root "$JSON_DIR/src" \
    "${EXTRA_ROOTS[@]}" \
    $(tls_flags "$COIL_BIN") --allow-dload tls --dload-trusted tls --allow-net \
    --allow-exec --allow-exit $(cap_flags "$COIL_BIN") $(aot_flags "$COIL_BIN") \
    -o "$OUT" spool.coil ) \
  || die "coil package failed"

"$OUT" --version >/dev/null || die "packaged spool does not run"
say "built $("$OUT" --version)"

if [[ -n "$INSTALL_DIR" ]]; then
  mkdir -p "$INSTALL_DIR"
  install -m 0755 "$OUT" "$INSTALL_DIR/spool$EXE"
  say "installed $INSTALL_DIR/spool$EXE"

  # Toolchain pieces spool looks for by default.
  COIL_HOME="${COIL_HOME:-$HOME/.coil}"
  case "$COIL_BIN" in
    "$BOOT"/*)
      mkdir -p "$COIL_HOME/bin"
      install -m 0755 "$COIL_BIN" "$COIL_HOME/bin/coil$EXE"
      # `coil test/fmt/lsp/debug/dissect` re-exec these from coil's directory.
      for tool in $COIL_TOOLS; do
        bin="$(dirname "$COIL_BIN")/$tool$EXE"
        [[ -x "$bin" ]] && install -m 0755 "$bin" "$COIL_HOME/bin/$tool$EXE"
      done
      # The native runtime an AOT `coil package` links, beside coil. A
      # libcoil_rt.a (the old name) left there by an earlier install would
      # not match this coil.
      rm -f "$COIL_HOME/bin/libcoil_rt.a"
      for rt in libcoil.a libcoil_rt.a; do
        if [[ -f "$(dirname "$COIL_BIN")/$rt" ]]; then
          install -m 0644 "$(dirname "$COIL_BIN")/$rt" "$COIL_HOME/bin/$rt"
          break
        fi
      done
      say "installed $COIL_HOME/bin/coil$EXE"
      ;;
  esac

  case ":$PATH:" in
    *":$INSTALL_DIR:"*) ;;
    *) say "note: $INSTALL_DIR is not on PATH" ;;
  esac
fi
printf '%s\n' "$OUT"
