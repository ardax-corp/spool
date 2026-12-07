#!/usr/bin/env bash
# Cross builds: `spool target add|list|remove` and `spool build --target`.
# A local https server plays the coil-lang release (SHA256SUMS and
# coil-target-<triple>.tar.gz kits); a wrapper around coil answers
# `coil targets --build-id` with a fixed id and records `coil package`
# instead of linking, so this runs without real kits or lld. The end to end
# link of every target is coil-lang's CI (kits built by its release matrix).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPOOL="${SPOOL_BIN:-$ROOT/target/spool}"
REAL_COIL="${COIL:-$(command -v coil || true)}"
S="$ROOT/scratch/targets"

fail() {
  echo "smoke_targets: $*" >&2
  exit 1
}

[[ -n "$REAL_COIL" ]] || fail "coil not found (set COIL)"
if ! command -v openssl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  echo "smoke_targets: skipped (no openssl or python3)"
  exit 0
fi
sha_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi
}

rm -rf "$S"
mkdir -p "$S/bin" "$S/home" "$S/kits"
ID=smoke-build-1
WIN=x86_64-pc-windows-gnu
MAC=aarch64-apple-darwin
MUSL=aarch64-unknown-linux-musl

# coil, except `targets --build-id` (fixed) and `package` (args recorded,
# the -o file written).
cat > "$S/bin/coil" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == targets && "\$2" == --build-id ]]; then echo "$ID"; exit 0; fi
if [[ "\$1" == package ]]; then
  printf '%s\n' "\$@" > "$S/package.args"
  out=""; prev=""
  for a in "\$@"; do [[ "\$prev" == -o ]] && out="\$a"; prev="\$a"; done
  [[ -n "\$out" ]] && : > "\$out"
  exit 0
fi
exec "$REAL_COIL" "\$@"
EOF
chmod +x "$S/bin/coil"
export COIL="$S/bin/coil"
export COIL_HOME="$S/home"
unset COIL_TARGETS_DIR COIL_LLD

# Kits as release assets: rooted at <triple>/, like the toolkit archives.
REL="$S/srv/coil/releases/download/edge"
mkdir -p "$REL"
kit() { # triple build-id
  mkdir -p "$S/kits/$1"
  cat > "$S/kits/$1/kit.toml" <<EOF
format = 1
triple = "$1"
coil_build_id = "$2"
lld_flavor = "elf"
pre = []
libs = ["libcoil.a"]
post = []
system = []
EOF
  : > "$S/kits/$1/libcoil.a"
  tar -C "$S/kits" -czf "$REL/coil-target-$1.tar.gz" "$1"
  echo "$(sha_of "$REL/coil-target-$1.tar.gz")  coil-target-$1.tar.gz" >> "$REL/SHA256SUMS"
}
kit "$WIN" "$ID"
kit "$MAC" other-build
# A listed sum that does not match the file.
kit "$MUSL" "$ID"
sed -i.bak "s/^[0-9a-f]*  coil-target-$MUSL/$(printf '0%.0s' $(seq 64))  coil-target-$MUSL/" "$REL/SHA256SUMS"

# A static native served per target: one archive per triple.
mkdir -p "$S/srv/natives/$WIN"
printf 'not really an archive\n' > "$S/srv/natives/$WIN/libpre.a"
PRE_SHA="$(sha_of "$S/srv/natives/$WIN/libpre.a")"

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=spool-smoke-ca \
  -keyout "$S/ca-key.pem" -out "$S/ca.pem" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes -subj /CN=localhost \
  -keyout "$S/key.pem" -out "$S/req.pem" >/dev/null 2>&1
printf 'subjectAltName=DNS:localhost\nbasicConstraints=CA:FALSE\nextendedKeyUsage=serverAuth\n' > "$S/ext.cnf"
openssl x509 -req -in "$S/req.pem" -CA "$S/ca.pem" -CAkey "$S/ca-key.pem" -CAcreateserial \
  -days 1 -extfile "$S/ext.cnf" -out "$S/cert.pem" >/dev/null 2>&1
cat > "$S/serve.py" <<'PY'
import functools, http.server, ssl, sys
srv, cert, key, port_file = sys.argv[1:]
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=srv)
httpd = http.server.HTTPServer(("localhost", 0), handler)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, key)
httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
open(port_file, "w").write(str(httpd.server_address[1]))
httpd.serve_forever()
PY
python3 "$S/serve.py" "$S/srv" "$S/cert.pem" "$S/key.pem" "$S/port" 2>/dev/null &
SRV_PID=$!
trap 'kill "$SRV_PID" 2>/dev/null || true' EXIT
for _ in $(seq 50); do [[ -s "$S/port" ]] && break; sleep 0.1; done
[[ -s "$S/port" ]] || fail "https server did not start"
PORT="$(cat "$S/port")"
export SPOOL_CA_FILE="$S/ca.pem"
export CURL_CA_BUNDLE="$S/ca.pem"
export NO_PROXY="localhost,127.0.0.1${NO_PROXY:+,$NO_PROXY}"
export no_proxy="$NO_PROXY"
export COIL_LANG_URL="https://localhost:$PORT/coil"
export SPOOL_PROGRESS=0

# 1. add: downloaded, sha256 checked, unpacked into $COIL_HOME/targets.
out="$("$SPOOL" target add "$WIN" --channel edge 2>&1)" || fail "target add: $out"
[[ -f "$COIL_HOME/targets/$WIN/kit.toml" ]] || fail "kit not installed: $out"
[[ -f "$COIL_HOME/targets/$WIN/libcoil.a" ]] || fail "kit files missing: $out"
out="$("$SPOOL" target add "$WIN" --channel edge 2>&1)" || fail "second add: $out"
grep -q "up to date" <<<"$out" || fail "second add downloaded again: $out"
# Without --channel (no install.toml, no stable release): edge.
out="$("$SPOOL" target add "$WIN" 2>&1)" || fail "add without --channel: $out"

# 2. A kit from another coil build, a checksum mismatch, an unknown triple.
if out="$("$SPOOL" target add "$MAC" --channel edge 2>&1)"; then fail "added a kit from another coil build"; fi
grep -q "other-build" <<<"$out" || fail "mismatch message: $out"
[[ ! -e "$COIL_HOME/targets/$MAC" ]] || fail "a mismatched kit was installed"
if out="$("$SPOOL" target add "$MUSL" --channel edge 2>&1)"; then fail "added a kit whose sha256 does not match"; fi
[[ ! -e "$COIL_HOME/targets/$MUSL" ]] || fail "a kit with a bad sha256 was installed"
if out="$("$SPOOL" target add riscv64gc-unknown-linux-gnu --channel edge 2>&1)"; then fail "added a kit the release lacks"; fi
grep -q "has no kit for" <<<"$out" || fail "missing-kit message: $out"
if "$SPOOL" target add ../evil --channel edge >/dev/null 2>&1; then fail "took a path as a triple"; fi

# 3. list and doctor.
out="$("$SPOOL" target list --available --channel edge 2>&1)" || fail "target list: $out"
grep -q "$WIN  ok" <<<"$out" || fail "list does not show the kit: $out"
grep -q "available (edge): .*$MAC" <<<"$out" || fail "list --available: $out"
out="$("$SPOOL" doctor --plain 2>&1 || true)"
grep -q "Targets" <<<"$out" || fail "doctor has no Targets panel: $out"
grep -q "$WIN" <<<"$out" || fail "doctor does not show the kit: $out"
# A kit for another coil build shows as unusable.
"$SPOOL" target add "$MAC" --channel edge --force >/dev/null 2>&1 || fail "add --force"
out="$("$SPOOL" target list 2>&1)"
grep -q "$MAC  unusable" <<<"$out" || fail "stale kit not flagged: $out"

# 4. build --target: coil package gets --target, output in target/<triple>/.
APP="$S/app"
mkdir -p "$APP/src"
cat > "$APP/coil.toml" <<EOF
[package]
name = "app"
version = "0.0.1"

[module]
roots = ["./src"]

[entry]
file = "src/main.coil"
EOF
printf 'fn main() {}\n' > "$APP/src/main.coil"
out="$(cd "$APP" && "$SPOOL" build --target "$WIN" 2>&1)" || fail "build --target: $out"
grep -qx -- "--target" "$S/package.args" || fail "coil package got no --target: $(cat "$S/package.args")"
grep -qx -- "$WIN" "$S/package.args" || fail "coil package got the wrong target"
[[ -f "$APP/target/$WIN/app.exe" ]] || fail "no target/$WIN/app.exe: $out"
if out="$(cd "$APP" && "$SPOOL" build --target "$MAC" 2>&1)"; then fail "built with a kit from another coil build"; fi
grep -q "cannot be used" <<<"$out" || fail "stale kit build message: $out"
if out="$(cd "$APP" && "$SPOOL" build --target x86_64-unknown-linux-musl 2>&1)"; then
  [[ "$("$SPOOL" target list | sed -n 's/^host  //p')" == x86_64-unknown-linux-musl ]] || fail "built for a target with no kit"
else
  grep -q "spool target add x86_64-unknown-linux-musl" <<<"$out" || fail "no-kit message: $out"
fi

# 5. Natives: a static_url archive is fetched for the target's triple; a
#    shared native cannot go into a cross build.
cat >> "$APP/coil.toml" <<EOF

[ffi]
allow = ["pre"]

[[ffi.native]]
name = "pre"
version = "0.1.0"
static_url = "https://localhost:$PORT/natives/{target}/libpre.a"
static_sha256 = { $WIN = "$PRE_SHA" }
EOF
out="$(cd "$APP" && "$SPOOL" build --target "$WIN" 2>&1)" || fail "build --target with a static native: $out"
grep -q -- "pre=.*/natives/static/pre/0.1.0/${PRE_SHA:0:16}/libpre.a" "$S/package.args" || fail "static archive for $WIN not linked: $(cat "$S/package.args")"
mkdir -p "$APP/native"
cat >> "$APP/coil.toml" <<'EOF'

[[ffi.native]]
name = "shared"
version = "0.1.0"
path = "./native"
EOF
if out="$(cd "$APP" && "$SPOOL" build --target "$WIN" 2>&1)"; then fail "cross build took a shared native"; fi
grep -q "links natives statically" <<<"$out" || fail "shared-native message: $out"

# 6. remove.
"$SPOOL" target remove "$WIN" "$MAC" >/dev/null 2>&1 || fail "target remove"
[[ ! -e "$COIL_HOME/targets/$WIN" ]] || fail "remove left the kit"

echo "smoke_targets: ok"
