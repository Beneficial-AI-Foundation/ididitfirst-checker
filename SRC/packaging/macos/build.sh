#!/bin/bash
# The macOS download (Apple silicon), offline and reproducible, from the repository root:
#   bash SRC/packaging/macos/build.sh <deps_dir> <out_dir>
# <deps_dir> is not read: the native command needs only Lean. The pinned toolchain is
# $LEAN_TOOLCHAIN, or else elan's copy of the version in SRC/LEAN/lean-toolchain.
set -euo pipefail
umask 022
[ $# -eq 2 ] || { echo "usage: $0 <deps_dir> <out_dir>" >&2; exit 2; }
ROOT=$(cd "$(dirname "$0")/../../.." && pwd -P)
cd "$ROOT"
mkdir -p "$2"; out=$(cd "$2" && pwd -P)
fail() { echo "build.sh: $*" >&2; exit 1; }
LEAN_VERSION=$(sed -e 's/.*:v//' SRC/LEAN/lean-toolchain | tr -d '[:space:]')
lean=${LEAN_TOOLCHAIN:-$HOME/.elan/toolchains/leanprover--lean4---v$LEAN_VERSION}
[ "$(uname -s)/$(uname -m)" = Darwin/arm64 ] || fail "macOS on Apple silicon required"
"$lean/bin/lean" --version | grep -q "version $LEAN_VERSION," || fail "$lean is not Lean $LEAN_VERSION"
: "${SOURCE_DATE_EPOCH:=$(git log -1 --format=%ct)}"; export SOURCE_DATE_EPOCH

# A fixed environment: nothing from the user, the locale or Homebrew.
export TZ=UTC LC_ALL=C LANG=C LAKE_ARTIFACT_CACHE=false PYTHONDONTWRITEBYTECODE=1
export PATH="$lean/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export MACOSX_DEPLOYMENT_TARGET=14.0 ZERO_AR_DATE=1
unset CFLAGS CPPFLAGS LDFLAGS CC CXX LEAN_PATH LEAN_CC LEAN_SYSROOT
work=$(mktemp -d); work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
app=baif-verify-lean
src=$work/src
dist=$work/dist/$app
mkdir -p "$src" "$dist/notices"

# As on Linux: a fresh directory with the executable target and its implementation library
# only, without the proof-only Mathlib requirement, checked by the guard before Lake runs.
cp -R SRC/LEAN/CODE SRC/LEAN/lean-toolchain "$src/"
awk 'BEGIN { RS = ""; ORS = "\n\n" }
     NR == 1 { sub(/\ndefaultTargets = .*/, ""); print }
     /^\[\[lean_lib\]\]\nname = "CODE"/ || /^\[\[lean_exe\]\]/ { print }' \
    SRC/LEAN/lakefile.toml > "$src/lakefile.toml"
grep -q '^name = "CODE"' "$src/lakefile.toml" && ! grep -q mathlib "$src/lakefile.toml" \
    || fail "unexpected staged lakefile"
CHECKER_STAGE="$src" "$lean/bin/lean" SRC/packaging/linux/Guard.lean
(cd "$src" && lake --no-cache build "$app")

# Lake links Lean's runtime, libuv and GNU MP statically; the rest is macOS's own.
cp "$src/.lake/build/bin/$app" "$dist/$app"
strip -S "$dist/$app"
codesign --force --sign - "$dist/$app"
otool -l "$dist/$app" | grep -A3 LC_BUILD_VERSION | grep -q 'minos 14.0' || fail "does not target macOS 14.0"
! otool -L "$dist/$app" | tail -n +2 | grep -v -E '^\s+/usr/lib/|^\s+/System/' || fail "links a library outside macOS"
"$dist/$app" --help > /dev/null
"$dist/$app" --version

install -m 644 LICENSE SRC/THIRD_PARTY_NOTICES.md "$dist/"
sed -E -e 's|\(SRC/THIRD_PARTY_NOTICES\.md\)|(THIRD_PARTY_NOTICES.md)|g' \
    -e 's|\[([^]]+)\]\((SRC/[^)]+)\)|\1 (`\2`)|g' README.md > "$dist/README.md"
install -m 644 SRC/notices/* "$dist/notices/"
install -m 644 SRC/LEAN/PROOF/CheckerProofs/Fips202/LICENSE.txt "$dist/notices/SymCrypt-MIT.txt"
python3 SRC/packaging/pack_zip.py "$dist" "$out/$app-macos-arm64.zip"
shasum -a 256 "$out/$app-macos-arm64.zip"
