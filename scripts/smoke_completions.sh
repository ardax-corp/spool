#!/usr/bin/env bash
# Tab completion and the PATH check: `spool completions SHELL` (rendered by
# coil) loads in bash and completes commands, coil's forwarded flags and
# values; `spool doctor` names the user's shell and says how to put a
# directory on PATH in it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPOOL="${SPOOL_BIN:-$ROOT/target/spool}"
BASE="$ROOT/scratch/completions"

fail() {
  echo "smoke_completions: $*" >&2
  exit 1
}

rm -rf "$BASE"
mkdir -p "$BASE/home"

# --- doctor: the Shell panel and its hints (no network) ----------------------
doc() { HOME="$BASE/home" XDG_CONFIG_HOME= ZDOTDIR= SHELL="$1" PATH=/usr/bin:/bin "$SPOOL" doctor --plain 2>&1 || true; }
out="$(doc /usr/bin/zsh)"
grep -q "shell zsh" <<<"$out" || fail "doctor names no zsh: $out"
grep -q "add this line to $BASE/home/.zshrc" <<<"$out" || fail "no zsh PATH advice: $out"
grep -q "export PATH='" <<<"$out" || fail "no export line: $out"
out="$(doc /usr/bin/fish)"
grep -q "fish_add_path '" <<<"$out" || fail "no fish PATH advice: $out"
out="$(doc /usr/bin/pwsh)"
grep -q "shell powershell" <<<"$out" || fail "pwsh is not PowerShell: $out"
grep -q 'PathSeparator' <<<"$out" || fail "no PowerShell PATH line: $out"
out="$(HOME="$BASE/home" SHELL=/bin/bash "$SPOOL" doctor --json 2>/dev/null || true)"
grep -q '"title":"Shell"' <<<"$out" || fail "doctor --json has no Shell section: $out"

# --- completions -------------------------------------------------------------
"$SPOOL" completions --spec | grep -q $'^cmd\tspool\t' || fail "completions --spec"
"$SPOOL" completions tcsh >/dev/null 2>&1 && fail "tcsh has no completions"
if ! "$SPOOL" coil completions bash >/dev/null 2>&1; then
  echo "smoke_completions: this coil has no \`coil completions\`; skipping the scripts"
  exit 0
fi
for sh in bash zsh fish powershell pwsh elvish nushell nu clink cmd; do
  "$SPOOL" completions "$sh" >"$BASE/spool.$sh" || fail "completions $sh"
  [[ -s "$BASE/spool.$sh" ]] || fail "completions $sh is empty"
done

# Load the bash script and ask it, as bash would on <Tab>.
reply() {
  bash -c '
    source "$1"; shift
    COMP_WORDS=("$@"); COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
    COMP_LINE="$*"; COMP_POINT=${#COMP_LINE}
    _spool spool "${COMP_WORDS[-1]}" "${COMP_WORDS[-2]}"
    echo "${COMPREPLY[*]}"
  ' bash "$BASE/spool.bash" "$@"
}
grep -qw setup <<<"$(reply spool se)" || fail "spool se<Tab>"
grep -qw self-update <<<"$(reply spool se)" || fail "spool se<Tab> has no self-update"
grep -q -- "--completions" <<<"$(reply spool setup --comp)" || fail "spool setup --comp<Tab>"
grep -qw fish <<<"$(reply spool setup --shell '')" || fail "spool setup --shell <Tab>"
grep -qw gc <<<"$(reply spool cache '')" || fail "spool cache <Tab>"
# Forwarded to coil test: coil's own flags.
grep -q -- "--seed" <<<"$(reply spool test --se)" || fail "spool test --se<Tab>"
grep -q -- "--dap" <<<"$(reply spool debug --da)" || fail "spool debug --da<Tab>"

if command -v fish >/dev/null; then
  out="$(fish -c "source '$BASE/spool.fish'; complete -C 'spool doctor --o'")"
  grep -q -- "--online" <<<"$out" || fail "fish: $out"
fi
if command -v zsh >/dev/null; then
  zsh -c "autoload -U compinit; compinit -u -d '$BASE/zcomp'; source '$BASE/spool.zsh'; (( \${+functions[_spool]} ))" || fail "zsh script does not load"
fi
echo "smoke_completions: ok"
