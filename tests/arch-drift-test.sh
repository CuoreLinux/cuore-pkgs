#!/bin/bash
# bin/arch-drift (cuore D214): a build of an Arch package is level when Arch
# ships the pkgver and pkgrel it was copied from, and behind when Arch has a
# new release or a rebuild, has dropped the package, or cannot be asked. The
# real PKGBUILDs that are such builds say so.

set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
failures=0
pass() { printf 'ok - %s\n' "$1"; }
fail() {
  printf 'not ok - %s\n' "$1"
  failures=$((failures + 1))
}

# A copy of the tool beside two PKGBUILDs: one a build of Arch's "thing", one
# Cuore's own, which is never compared.
mkdir -p "$tmp/repo/bin" "$tmp/repo/pkgbuilds/cuore-thing" "$tmp/repo/pkgbuilds/own" "$tmp/arch"
cp "$ROOT/bin/arch-drift" "$tmp/repo/bin/"
printf '%s\n' '# arch-package: thing' 'pkgname=cuore-thing' 'pkgver=1.2.0' 'pkgrel=3' >"$tmp/repo/pkgbuilds/cuore-thing/PKGBUILD"
printf '%s\n' 'pkgname=own' 'pkgver=9' 'pkgrel=1' >"$tmp/repo/pkgbuilds/own/PKGBUILD"

# Arch's answer comes from a file: curl reads file:// addresses.
arch_ships() { printf '{"results":[%s]}\n' "$1" >"$tmp/arch/thing"; }
drift() { ARCH_DRIFT_URL="file://$tmp/arch/" "$tmp/repo/bin/arch-drift" 2>&1; }

arch_ships '{"pkgname":"thing","pkgver":"1.2.0","pkgrel":"3","repo":"extra"}'
if out=$(drift) && [[ $out == "cuore-thing is level with Arch's thing 1.2.0-3" ]]; then
  pass "a build of what Arch ships now is level, and Cuore's own packages are not compared"
else fail "a build of what Arch ships now is level, and Cuore's own packages are not compared: $out"; fi

arch_ships '{"pkgname":"thing","pkgver":"1.2.0","pkgrel":"4","repo":"extra"}'
if ! out=$(drift) && [[ $out == *"Arch now ships thing 1.2.0-4"* ]]; then
  pass "a rebuild by Arch is an alarm"
else fail "a rebuild by Arch is an alarm: $out"; fi

arch_ships '{"pkgname":"thing","pkgver":"1.3.0","pkgrel":"1","repo":"extra"}'
if ! out=$(drift) && [[ $out == *"Arch now ships thing 1.3.0-1"* ]]; then
  pass "a new release by Arch is an alarm"
else fail "a new release by Arch is an alarm: $out"; fi

arch_ships '{"pkgname":"thing","pkgver":"1.2.0","pkgrel":"3","repo":"extra-testing"},{"pkgname":"thing","pkgver":"1.2.0","pkgrel":"3","repo":"extra"}'
if out=$(drift); then
  pass "a build in Arch's testing repository is not what Arch ships"
else fail "a build in Arch's testing repository is not what Arch ships: $out"; fi

arch_ships ''
if ! out=$(drift) && [[ $out == *"no longer has thing"* ]]; then
  pass "a package Arch dropped is an alarm"
else fail "a package Arch dropped is an alarm: $out"; fi

rm "$tmp/arch/thing"
if ! out=$(drift) && [[ $out == *"could not be asked"* ]]; then
  pass "an Arch that cannot be asked is an alarm, not a pass"
else fail "an Arch that cannot be asked is an alarm, not a pass: $out"; fi

if ! "$tmp/repo/bin/arch-drift" extra >/dev/null 2>&1 && [[ $("$tmp/repo/bin/arch-drift" extra 2>/dev/null; echo $?) == 2 ]]; then
  pass "an argument is a usage error"
else fail "an argument is a usage error"; fi

# Every PKGBUILD here that takes the place of an Arch package names it for the
# alarm: replaces=(x) without "# arch-package: x" would go unwatched.
unwatched=""
for pkgbuild in "$ROOT"/pkgbuilds/*/PKGBUILD; do
  replaced=$(sed -n 's/^replaces=(\(.*\))$/\1/p' "$pkgbuild" | tr -d "'\"")
  for name in $replaced; do
    grep -qx "# arch-package: $name" "$pkgbuild" || unwatched+=" ${pkgbuild#"$ROOT"/}:$name"
  done
done
if [[ -z $unwatched ]]; then
  pass "every package that replaces an Arch package is watched"
else fail "every package that replaces an Arch package is watched:$unwatched"; fi
if grep -qx '# arch-package: sddm' "$ROOT/pkgbuilds/cuore-sddm/PKGBUILD"; then
  pass "cuore-sddm is watched against Arch's sddm"
else fail "cuore-sddm is watched against Arch's sddm"; fi

((failures == 0))
