#!/usr/bin/env bash
# Fetch coil-tls's native library for TRIPLE from its release (CHANNEL:
# edge, or a tag), check it against that release's SHA256SUMS, and unpack it
# into .bootstrap/tls-native/native/: libtls.a, which spool's coil.toml links
# into spool, and the shared library `spool test` / `spool run` load.
#
#   scripts/fetch_tls.sh TRIPLE [CHANNEL]
set -euo pipefail

triple="$1"
channel="${2:-edge}"
root="$(cd "$(dirname "$0")/.." && pwd)"
base="${COIL_TLS_RELEASE_URL:-https://github.com/ardax-corp/coil-tls/releases/download/$channel}"
asset="coil-tls-native-$triple.tar.gz"
dest="$root/.bootstrap/tls-native"

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 --proto '=https' -o "$tmp/$asset" "$base/$asset"
curl -fsSL --retry 3 --proto '=https' -o "$tmp/SHA256SUMS" "$base/SHA256SUMS"
want="$(awk -v f="$asset" '$2 == f { print $1 }' "$tmp/SHA256SUMS" | tr -d '\r')"
have="$(sha256_of "$tmp/$asset")"
if [[ -z "$want" || "$want" != "$have" ]]; then
  echo "fetch_tls: checksum mismatch for $asset (want ${want:-none}, got $have)" >&2
  exit 1
fi
rm -rf "$dest"
mkdir -p "$dest"
tar -xzf "$tmp/$asset" -C "$dest"
test -f "$dest/native/libtls.a"
printf '%s\n' "$asset" > "$dest/.asset"
echo "fetch_tls: $asset (sha256 $have) -> $dest/native"
