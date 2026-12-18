#!/bin/bash
# cuore and cuore-settings carry code that began under the MIT licence, which
# asks for its copyright and permission notice in every copy. Both packages
# install Cuore's LICENSE and NOTICE, and name both licences.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
fails=0
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then echo "ok - $name"; else
    echo "not ok - $name"
    fails=$((fails + 1))
  fi
}

for pkg in cuore cuore-settings; do
  file="$ROOT/pkgbuilds/$pkg/PKGBUILD"
  check "$pkg installs LICENSE and NOTICE" \
    grep -qF 'install -Dm644 -t "$pkgdir/usr/share/licenses/$pkgname" LICENSE NOTICE' "$file"
  check "$pkg names both licences" grep -qxF "license=('GPL-3.0-only' 'MIT')" "$file"
done

((fails == 0)) || exit 1
echo "all licence-notices tests passed"
