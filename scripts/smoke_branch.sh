#!/usr/bin/env bash
# `rev = "<branch>"` tracks that branch: the lock records the sha, `install`
# (and `install --locked`) keep it, `update` moves it to the branch tip.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPOOL="${SPOOL_BIN:-$ROOT/target/spool}"
COIL_BIN="${COIL:-coil}"
CACHE="$ROOT/scratch/cache_branch"
BASE="$ROOT/scratch/branch"

fail() {
  echo "smoke_branch: $1" >&2
  exit 1
}

rm -rf "$CACHE" "$BASE"
mkdir -p "$BASE"

init_git() {
  git init -q "$1"
  git -C "$1" config user.email "spool@test"
  git -C "$1" config user.name "spool"
}

commit() {
  git -C "$1" add -A
  git -C "$1" commit -q -m "$2"
}

# l: default branch `master`, a `dev` branch, and a v1.0.0 tag on master.
L="$BASE/l"
mkdir -p "$L/src"
printf '[package]\nname = "l"\nversion = "0.1.0"\n[module]\nroots = ["./src"]\n' > "$L/coil.toml"
echo "// l 1" > "$L/src/lib.coil"
init_git "$L"
git -C "$L" checkout -q -b master
commit "$L" "l 1"
git -C "$L" tag v1.0.0
git -C "$L" checkout -q -b dev
echo "// l dev 1" > "$L/src/lib.coil"
commit "$L" "l dev 1"
DEV1="$(git -C "$L" rev-parse HEAD)"
git -C "$L" checkout -q master
MASTER1="$(git -C "$L" rev-parse HEAD)"
L_URL="file://$L"

P="$BASE/p"
mkdir -p "$P/src"
printf '[package]\nname = "app"\nversion = "0.0.1"\n[module]\nroots = ["./src"]\n' > "$P/coil.toml"
echo "// app" > "$P/src/main.coil"

export COIL="$COIL_BIN"
export XDG_CACHE_HOME="$CACHE"
export SPOOL_PROJECT="$P"

# 1. --rev dev locks the dev tip with ref = 'dev'.
"$SPOOL" add l --git "$L_URL" --rev dev
grep -q "l = { git = \"$L_URL\", rev = \"dev\" }" "$P/coil.toml" || fail "manifest lacks rev = dev"
grep -q "rev = '$DEV1'" "$P/coil.lock" || fail "lock is not at the dev tip"
grep -q "ref = 'dev'" "$P/coil.lock" || fail "lock lacks ref = dev"
if grep -q "$MASTER1" "$P/coil.lock"; then fail "picked master"; fi

# 2. A new commit on dev: install and install --locked keep the pin.
git -C "$L" checkout -q dev
echo "// l dev 2" > "$L/src/lib.coil"
commit "$L" "l dev 2"
DEV2="$(git -C "$L" rev-parse HEAD)"
git -C "$L" checkout -q master
cp "$P/coil.lock" "$BASE/lock.before"
"$SPOOL" install
cmp -s "$P/coil.lock" "$BASE/lock.before" || fail "install rewrote the lock"
"$SPOOL" install --locked
cmp -s "$P/coil.lock" "$BASE/lock.before" || fail "install --locked rewrote the lock"
(cd "$P" && "$SPOOL" outdated) | grep -q "${DEV2:0:10}" || fail "outdated does not show the new dev tip"

# 3. A fresh checkout of the project installs the locked sha, not the tip.
rm -rf "$P/.spool"
"$SPOOL" install --locked
grep -q "rev = '$DEV1'" "$P/coil.lock" || fail "locked install moved the pin"
grep -q "l dev 1" "$P/.spool/deps/l/lib.coil" || fail "locked install did not check out the locked sha"

# 4. update moves the pin to the tip and rewrites the lock; a second update is a no-op.
"$SPOOL" update l
grep -q "rev = '$DEV2'" "$P/coil.lock" || fail "update l did not move the dev pin"
grep -q "ref = 'dev'" "$P/coil.lock" || fail "update dropped ref = dev"
grep -q "l dev 2" "$P/.spool/deps/l/lib.coil" || fail "update did not relink the new sha"
cp "$P/coil.lock" "$BASE/lock.after"
"$SPOOL" update
cmp -s "$P/coil.lock" "$BASE/lock.after" || fail "update without a move rewrote the lock"

# 5. A bare `update` moves branch pins too.
git -C "$L" checkout -q dev
echo "// l dev 3" > "$L/src/lib.coil"
commit "$L" "l dev 3"
DEV3="$(git -C "$L" rev-parse HEAD)"
git -C "$L" checkout -q master
"$SPOOL" update
grep -q "rev = '$DEV3'" "$P/coil.lock" || fail "bare update did not move the dev pin"

# 6. Switching the manifest to another branch re-resolves on install.
sed -i "s/rev = \"dev\"/rev = \"master\"/" "$P/coil.toml"
"$SPOOL" install
grep -q "rev = '$MASTER1'" "$P/coil.lock" || fail "install did not follow the new branch"
grep -q "ref = 'master'" "$P/coil.lock" || fail "lock lacks ref = master"

# 7. A commit sha pin does not move on update.
sed -i "s/rev = \"master\"/rev = \"$DEV1\"/" "$P/coil.toml"
"$SPOOL" install
grep -q "rev = '$DEV1'" "$P/coil.lock" || fail "sha pin not locked"
"$SPOOL" update
grep -q "rev = '$DEV1'" "$P/coil.lock" || fail "update moved a sha pin"

# 8. A branch that does not exist is an error naming it.
sed -i "s/rev = \"$DEV1\"/rev = \"nope\"/" "$P/coil.toml"
set +e
OUT="$("$SPOOL" install 2>&1)"
RC=$?
set -e
[[ "$RC" -ne 0 ]] || fail "missing branch should fail"
echo "$OUT" | grep -q "nope" || fail "error does not name the branch: $OUT"

# 9. A branch name as `version` is refused with a pointer to `rev`, by add too.
P2="$BASE/p2"
mkdir -p "$P2/src"
printf '[package]\nname = "app"\nversion = "0.0.1"\n[module]\nroots = ["./src"]\n' > "$P2/coil.toml"
cp "$P2/coil.toml" "$BASE/p2.toml"
export SPOOL_PROJECT="$P2"
set +e
OUT="$("$SPOOL" add l --git "$L_URL" --version dev 2>&1)"
RC=$?
set -e
[[ "$RC" -ne 0 ]] || fail "add --version dev should fail"
echo "$OUT" | grep -q 'rev = "dev"' || fail "add --version dev does not point at rev: $OUT"
cmp -s "$P2/coil.toml" "$BASE/p2.toml" || fail "failed add changed coil.toml"

echo "smoke_branch: ok"
