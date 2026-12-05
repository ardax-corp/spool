#!/usr/bin/env bash
# `[package] kind` for embedding Coil in a host application:
#   lib     `spool build` writes target/libapp.a and target/app.h, which a C
#           host links and calls (the runtime is inside the archive);
#   module  `spool build` writes target/app.ccoil for a host to load;
#   either has no program for `spool run`.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPOOL="${SPOOL_BIN:-$ROOT/target/spool}"
COIL_BIN="${COIL:-coil}"
S="$ROOT/scratch/embed"
fail() {
  echo "smoke_embed: $*" >&2
  exit 1
}
CC="${CC:-cc}"
if ! command -v "$CC" >/dev/null 2>&1; then
  echo "smoke_embed: skipped (no C compiler)"
  exit 0
fi

rm -rf "$S"
APP="$S/app"
mkdir -p "$APP/src" "$S/home"
write_toml() {
  cat > "$APP/coil.toml" <<EOF2
[package]
name = "app"
version = "0.0.1"
kind = "$1"

[module]
roots = ["./src"]

[entry]
file = "src/lib.coil"
EOF2
}
cat > "$APP/src/lib.coil" <<'EOT'
static let total = 0;

extern fn add(int n) -> int {
    total = total + n;
    return total;
}
EOT
cat > "$S/host.c" <<'EOT'
#include <stdio.h>
#include "app.h"
int main(void) {
    coil_runtime *rt = coil_runtime_new();
    if (!rt) return 1;
    add(40);
    printf("total %lld\n", (long long)add(2));
    coil_runtime_free(rt);
    return 0;
}
EOT

export COIL="$COIL_BIN"
export XDG_CACHE_HOME="$S/cache"
export HOME="$S/home"
export SPOOL_PROJECT="$APP"

write_toml lib
(cd "$APP" && "$SPOOL" install) >/dev/null
out="$(cd "$APP" && "$SPOOL" build 2>&1)" || fail "spool build (lib): $out"
[[ -f "$APP/target/libapp.a" ]] || fail "no target/libapp.a: $out"
[[ -f "$APP/target/app.h" ]] || fail "no target/app.h: $out"
# coil prints the host's link line: the archive, then the system libraries.
line="$(grep -m1 'link it with:' <<<"$out")" || fail "no link line: $out"
libs="${line#*-o app}"
# shellcheck disable=SC2086
"$CC" -I "$APP/target" "$S/host.c" "$APP/target/libapp.a" $libs -o "$S/host" || fail "host link: $line"
GOT="$("$S/host")" || fail "host does not run"
[[ "$GOT" == "total 42" ]] || fail "host printed '$GOT'"
if out="$(cd "$APP" && "$SPOOL" run 2>&1)"; then
  fail "spool run of a lib succeeded: $out"
fi
grep -q 'no program to run' <<<"$out" || fail "spool run (lib): $out"
if out="$(cd "$APP" && "$SPOOL" build --jit 2>&1)"; then
  fail "spool build --jit of a lib succeeded: $out"
fi

write_toml module
out="$(cd "$APP" && "$SPOOL" build 2>&1)" || fail "spool build (module): $out"
[[ -f "$APP/target/app.ccoil" ]] || fail "no target/app.ccoil: $out"

write_toml plugin
if out="$(cd "$APP" && "$SPOOL" build 2>&1)"; then
  fail "kind = \"plugin\" was accepted: $out"
fi
grep -q 'kind must be' <<<"$out" || fail "bad kind: $out"
echo "smoke_embed: ok"
