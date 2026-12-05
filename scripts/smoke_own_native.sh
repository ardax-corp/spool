#!/usr/bin/env bash
# A project's own `[[ffi.native]]` shared library (no dependency):
#   spool#76  `spool test` loads it with no --dload-* flag (spool hashes the
#             file at run time and passes --dload-pin);
#   spool#77  `spool build` leaves it where target/<name> finds it, whether
#             coil pins it into the natives cache (runner) or links it by
#             name (AOT: copied to target/lib).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPOOL="${SPOOL_BIN:-$ROOT/target/spool}"
COIL_BIN="${COIL:-coil}"
S="$ROOT/scratch/own_native"
fail() {
  echo "smoke_own_native: $*" >&2
  exit 1
}
CC="${CC:-cc}"
if ! command -v "$CC" >/dev/null 2>&1; then
  echo "smoke_own_native: skipped (no C compiler)"
  exit 0
fi
case "$(uname -s)" in
  Darwin) LIB=libsum.dylib ;;
  *) LIB=libsum.so ;;
esac
. "$ROOT/scripts/smoke_stdlib.sh.inc"

rm -rf "$S"
APP="$S/app"
mkdir -p "$APP/src" "$APP/native" "$APP/tests" "$S/home"
cat > "$APP/native/sum.c" <<'EOT'
long add(long a, long b) { return a + b; }
EOT
"$CC" -shared -fPIC -o "$APP/native/$LIB" "$APP/native/sum.c"
cat > "$APP/coil.toml" <<EOF2
[package]
name = "app"
version = "0.0.1"

[module]
roots = ["./src"]

[entry]
file = "src/main.coil"

[ffi]
search_paths = ["./native"]
allow = ["sum"]

[[ffi.native]]
name = "sum"
version = "0.1.0"
path = "./native"

[dependencies]
$SMOKE_STDLIB_DEP
EOF2
cat > "$APP/src/main.coil" <<'EOT'
use io::sync::{print};
use string::{format};

extern "sum" {
    fn add(int a, int b) -> int;
}

fn main() {
    match print(format("sum %i", add(40, 2))) {
        Result::Ok(_) => 0,
        Result::Err(_) => 0,
    };
}
EOT
cat > "$APP/tests/sum.coil" <<'EOT'
use tests::assert;

extern "sum" {
    fn add(int a, int b) -> int;
}

test("add") {
    assert!(add(40, 2) == 42);
}
EOT

export COIL="$COIL_BIN"
export XDG_CACHE_HOME="$S/cache"
export HOME="$S/home"
export SPOOL_PROJECT="$APP"
(cd "$APP" && "$SPOOL" install) >/dev/null

# spool#76: no `--dload-trusted`, no pin in a lock.
out="$(cd "$APP" && "$SPOOL" test 2>&1)" || fail "spool test: $out"
grep -q "1 test passed" <<<"$out" || fail "spool test output: $out"

# spool#77: target/app runs from another directory.
(cd "$APP" && "$SPOOL" build) >/dev/null 2>&1 || fail "spool build"
GOT="$(cd / && "$APP/target/app")" || fail "target/app does not run"
[[ "$GOT" == "sum 42" ]] || fail "target/app printed '$GOT'"
# Same when only target/ is copied elsewhere.
rm -rf "$S/moved" && mkdir "$S/moved" && cp -R "$APP/target/." "$S/moved/"
GOT="$(cd / && HOME="$S/nohome" "$S/moved/app")" || fail "copied target/ does not run"
[[ "$GOT" == "sum 42" ]] || fail "copied target/app printed '$GOT'"
echo "smoke_own_native: ok"
