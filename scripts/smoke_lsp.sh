#!/usr/bin/env bash
# Ask a language server over its pipes: that it starts, hovers, tells what is wrong and
# ends with exit code 0.
#
#   scripts/smoke_lsp.sh path/to/coil-lsp
set -euo pipefail

server="$(realpath "$1")"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT

say() {
  printf 'Content-Length: %d\r\n\r\n%s' "${#1}" "$1"
}

uri="file://$root/main.coil"
text='/// Twice `n`.\nfn twice(int n) -> int {\n    return n * 2;\n}\nfn main() {\n    let x: bool = twice(1);\n}\n'
{
  say "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"rootUri\":\"file://$root\",\"capabilities\":{}}}"
  say '{"jsonrpc":"2.0","method":"initialized","params":{}}'
  say "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didOpen\",\"params\":{\"textDocument\":{\"uri\":\"$uri\",\"languageId\":\"coil\",\"version\":1,\"text\":\"$text\"}}}"
  say "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"textDocument/hover\",\"params\":{\"textDocument\":{\"uri\":\"$uri\"},\"position\":{\"line\":5,\"character\":19}}}"
  say '{"jsonrpc":"2.0","id":3,"method":"shutdown"}'
  say '{"jsonrpc":"2.0","method":"exit"}'
} | timeout 60 "$server" --root "$root" >"$root/said"

for wanted in '"hoverProvider":true' 'fn twice(int n) -> int' 'Twice `n`.' \
  'expected `bool`, found `int`' '"id":3'; do
  if ! grep -qF -- "$wanted" "$root/said"; then
    echo "smoke_lsp: no $wanted in:" >&2
    cat "$root/said" >&2
    exit 1
  fi
done
echo "smoke_lsp: ok"
