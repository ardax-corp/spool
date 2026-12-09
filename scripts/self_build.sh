#!/usr/bin/env bash
# Build spool with the newest published spool and coil of CHANNEL (edge now;
# stable once there are tagged releases): download spool-TRIPLE from spool's
# CHANNEL release (checked against its SHA256SUMS), let it install coil from
# coil-lang's CHANNEL release (`spool setup --coil-only`), fetch coil-tls's
# library (scripts/fetch_tls.sh) and `spool build` this checkout into OUT.
#
# A host that has no spool in that release yet (a new platform) builds a
# first spool with ./bootstrap.sh and uses that instead.
#
#   scripts/self_build.sh TRIPLE OUT [CHANNEL]
set -euo pipefail

triple="$1"
out="$2"
channel="${3:-edge}"
root="$(cd "$(dirname "$0")/.." && pwd)"
base="${SPOOL_RELEASE_URL:-https://github.com/ardax-corp/spool/releases/download/$channel}"
exe=""
case "$triple" in *-windows-*) exe=".exe" ;; esac

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

work="$root/.bootstrap/self-build"
rm -rf "$work"
mkdir -p "$work"
spool="$work/spool$exe"
asset="spool-$triple$exe"
if curl -fsSL --retry 3 --proto '=https' -o "$work/SHA256SUMS" "$base/SHA256SUMS" \
  && want="$(awk -v f="$asset" '$2 == f { print $1 }' "$work/SHA256SUMS" | tr -d '\r')" \
  && [[ -n "$want" ]]; then
  curl -fsSL --retry 3 --proto '=https' -o "$spool" "$base/$asset"
  have="$(sha256_of "$spool")"
  if [[ "$want" != "$have" ]]; then
    echo "self_build: checksum mismatch for $asset (want $want, got $have)" >&2
    exit 1
  fi
  chmod +x "$spool"
  echo "self_build: spool $channel for $triple: $("$spool" --version)"
else
  echo "self_build: the $channel spool release has no $asset: building a first spool with bootstrap.sh"
  (cd "$root" && ./bootstrap.sh --channel "$channel")
  cp "$root/target/spool$exe" "$spool"
fi

# coil from the same channel, into $COIL_HOME/bin (spool looks there).
"$spool" setup --channel "$channel" --coil-only
"$root/scripts/fetch_tls.sh" "$triple" "$channel"

mkdir -p "$(dirname "$out")"
(cd "$root" && "$spool" build -o "$out")
"$out" --version
