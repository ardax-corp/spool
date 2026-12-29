#!/usr/bin/env bash
# `spool setup` / `self-update` / `doctor` and what they put beside coil: wire,
# the build tool, and coil-fmt, coil-doc, coil-lsp and coil-verify. A local https server plays the
# coil-lang, wire and spool releases (SHA256SUMS and
# archives holding stand-in executables), so this runs offline.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPOOL="${SPOOL_BIN:-$ROOT/target/spool}"
S="$ROOT/scratch/setup_extras"

fail() {
  echo "smoke_setup_extras: $*" >&2
  exit 1
}

if ! command -v openssl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  echo "smoke_setup_extras: skipped (no openssl or python3)"
  exit 0
fi
sha_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi
}

rm -rf "$S"
mkdir -p "$S/home" "$S/pkg"
export COIL_HOME="$S/home"
export HOME="$S"
export SHELL=/bin/bash
unset COIL_CHANNEL WIRE

# One release per (repo, channel); archives for both Linux libcs so the
# host's triple is among them.
release() { # repo channel
  mkdir -p "$S/srv/$1/releases/download/$2"
  echo "$S/srv/$1/releases/download/$2"
}
COIL_REL="$(release coil edge)"
WIRE_REL="$(release wire edge)"
SPOOL_REL="$(release spool edge)"
for t in x86_64-unknown-linux-gnu x86_64-unknown-linux-musl aarch64-unknown-linux-gnu aarch64-unknown-linux-musl; do
  mkdir -p "$S/pkg/coil/coil-$t"
  printf '#!/bin/sh\necho "coil 0.0.0-smoke"\n' > "$S/pkg/coil/coil-$t/coil"
  chmod +x "$S/pkg/coil/coil-$t/coil"
  tar -C "$S/pkg/coil" -czf "$COIL_REL/coil-$t.tar.gz" "coil-$t"
  echo "$(sha_of "$COIL_REL/coil-$t.tar.gz")  coil-$t.tar.gz" >> "$COIL_REL/SHA256SUMS"
  mkdir -p "$S/pkg/tools"
  for tool in coil-fmt coil-doc coil-lsp coil-verify; do
    printf '#!/bin/sh\necho "%s 0.0.0-smoke"\n' "$tool" > "$S/pkg/tools/$tool"
    chmod +x "$S/pkg/tools/$tool"
  done
  tar -C "$S/pkg/tools" -czf "$SPOOL_REL/coil-tools-$t.tar.gz" coil-fmt coil-doc coil-lsp coil-verify
  echo "$(sha_of "$SPOOL_REL/coil-tools-$t.tar.gz")  coil-tools-$t.tar.gz" >> "$SPOOL_REL/SHA256SUMS"
  mkdir -p "$S/pkg/wire"
  cat > "$S/pkg/wire/wire" <<'EOF'
#!/bin/sh
case "$1" in
  --version) echo "wire 0.1.0-smoke" ;;
  --completions) echo "# wire $2 completions" ;;
  *) echo "wire ran: $*" ;;
esac
EOF
  chmod +x "$S/pkg/wire/wire"
  tar -C "$S/pkg/wire" -czf "$WIRE_REL/wire-$t.tar.gz" wire
  echo "$(sha_of "$WIRE_REL/wire-$t.tar.gz")  wire-$t.tar.gz" >> "$WIRE_REL/SHA256SUMS"
done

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
export NO_PROXY="localhost,127.0.0.1${NO_PROXY:+,$NO_PROXY}"
export no_proxy="$NO_PROXY"
export COIL_LANG_URL="https://localhost:$PORT/coil"
export WIRE_URL="https://localhost:$PORT/wire"
export SPOOL_URL="https://localhost:$PORT/spool"
export SPOOL_PROGRESS=0
BIN="$COIL_HOME/bin"

# 1. setup installs coil, spool and wire (checked against SHA256SUMS) and
#    records wire's channel and sha256; wire's completions are written too.
out="$("$SPOOL" setup --channel edge 2>&1)" || fail "setup: $out"
[[ -x "$BIN/coil" && -x "$BIN/spool" && -x "$BIN/wire" ]] || fail "setup did not install all three: $out"
grep -q "installed wire 0.1.0-smoke" <<<"$out" || fail "setup output: $out"
grep -q 'wire_channel = "edge"' "$COIL_HOME/install.toml" || fail "no wire_channel in install.toml"
grep -q 'wire_sha256 = "[0-9a-f]\{64\}"' "$COIL_HOME/install.toml" || fail "no wire_sha256 in install.toml"
[[ "$(cat "$COIL_HOME/completions/wire.bash")" == "# wire bash completions" ]] || fail "wire completions not written"

# 2. Again: up to date, nothing downloaded; a coil reinstall keeps wire.
out="$("$SPOOL" setup --channel edge --wire-only 2>&1)" || fail "setup --wire-only: $out"
grep -q "wire is up to date" <<<"$out" || fail "second --wire-only downloaded: $out"
out="$("$SPOOL" setup --channel edge --force --no-wire 2>&1)" || fail "setup --force --no-wire: $out"
[[ -x "$BIN/wire" ]] || fail "a coil reinstall dropped wire"
if grep -q "downloading wire\|wire is up to date" <<<"$out"; then fail "--no-wire touched wire: $out"; fi

# 3. A channel wire has no release for (a coil tag): its edge one, with a note.
rm "$BIN/wire"
out="$("$SPOOL" self-update --channel v9.9.9 --wire-only 2>&1)" || fail "self-update --wire-only: $out"
grep -q "wire has no \`v9.9.9\` release; using its edge one" <<<"$out" || fail "fallback note: $out"
[[ -x "$BIN/wire" ]] || fail "self-update --wire-only did not install wire"

# 4. doctor names wire.
out="$("$SPOOL" doctor --plain 2>&1 || true)"
grep -q "wire.*0.1.0-smoke" <<<"$out" || fail "doctor has no wire row: $out"

# 5. A checksum mismatch is refused; with the rest of setup it only warns.
cp "$WIRE_REL/SHA256SUMS" "$S/sums.ok"
sed -i.bak "s/^[0-9a-f]*  wire-/$(printf '0%.0s' $(seq 64))  wire-/" "$WIRE_REL/SHA256SUMS"
rm "$BIN/wire"
if out="$("$SPOOL" setup --channel edge --wire-only 2>&1)"; then fail "installed a wire whose sha256 does not match: $out"; fi
[[ ! -e "$BIN/wire" ]] || fail "a wire with a bad sha256 was installed"
out="$("$SPOOL" setup --channel edge 2>&1)" || fail "setup failed over wire: $out"
grep -q "warning: wire not installed" <<<"$out" || fail "no warning: $out"
cp "$S/sums.ok" "$WIRE_REL/SHA256SUMS"

# 6. coil-fmt, coil-doc, coil-lsp and coil-verify came with coil, and doctor names them.
[[ -x "$BIN/coil-fmt" && -x "$BIN/coil-doc" && -x "$BIN/coil-lsp" && -x "$BIN/coil-verify" ]] || fail "setup did not install coil-fmt, coil-doc, coil-lsp and coil-verify"
grep -q 'tools_sha256 = "[0-9a-f]\{64\}"' "$COIL_HOME/install.toml" || fail "no tools_sha256 in install.toml"
out="$("$SPOOL" doctor --plain 2>&1 || true)"
grep -q "coil-fmt 0.0.0-smoke" <<<"$out" || fail "doctor has no coil-fmt row: $out"
out="$("$SPOOL" setup --channel edge --tools-only 2>&1)" || fail "setup --tools-only: $out"
grep -q "are up to date" <<<"$out" || fail "second --tools-only downloaded: $out"
#    A coil archive that still holds its own coil-fmt does not replace ours.
for t in x86_64-unknown-linux-gnu x86_64-unknown-linux-musl aarch64-unknown-linux-gnu aarch64-unknown-linux-musl; do
  printf '#!/bin/sh\necho "coil-fmt old"\n' > "$S/pkg/coil/coil-$t/coil-fmt"
  chmod +x "$S/pkg/coil/coil-$t/coil-fmt"
  tar -C "$S/pkg/coil" -czf "$COIL_REL/coil-$t.tar.gz" "coil-$t"
done
(cd "$COIL_REL" && for f in coil-*.tar.gz; do echo "$(sha_of "$f")  $f"; done > SHA256SUMS)
out="$("$SPOOL" self-update --coil-only 2>&1)" || fail "self-update --coil-only: $out"
[[ "$("$BIN/coil-fmt")" == "coil-fmt 0.0.0-smoke" ]] || fail "coil's own coil-fmt replaced spool's: $out"
#    Without the asset the rest of setup goes on, with a warning.
mv "$SPOOL_REL/SHA256SUMS" "$S/tools.ok"
: > "$SPOOL_REL/SHA256SUMS"
rm "$BIN/coil-fmt"
out="$("$SPOOL" setup --channel edge --no-wire 2>&1)" || fail "setup failed over coil-fmt: $out"
grep -q "warning: coil-fmt, coil-doc, coil-lsp and coil-verify not installed" <<<"$out" || fail "no warning: $out"
mv "$S/tools.ok" "$SPOOL_REL/SHA256SUMS"

# 7. Flags that exclude each other.
if "$SPOOL" setup --wire-only --no-wire >/dev/null 2>&1; then fail "took --wire-only --no-wire"; fi
if "$SPOOL" self-update --wire-only --coil-only >/dev/null 2>&1; then fail "took --wire-only --coil-only"; fi
if "$SPOOL" setup --wire-only --tools-only >/dev/null 2>&1; then fail "took --wire-only --tools-only"; fi

echo "smoke_setup_extras: ok"
