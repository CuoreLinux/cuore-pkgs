#!/bin/bash
# bin/send-signing-subkey on a throwaway key: CI's copy is the subkey alone,
# signs without a passphrase, and the keyring it came from is left as it was.
# Nothing is sent anywhere.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'gpgconf --homedir "$tmp/key" --kill all 2>/dev/null || true; gpgconf --homedir "$tmp/ci" --kill all 2>/dev/null || true; rm -rf "$tmp"' EXIT
fails=0
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then echo "ok - $name"; else
    echo "not ok - $name"
    fails=$((fails + 1))
  fi
}

install -d -m 700 "$tmp/key" "$tmp/ci"
pass="a long test passphrase"
gpg --homedir "$tmp/key" --batch --quiet --pinentry-mode loopback --passphrase "$pass" \
  --quick-generate-key "Test <test@example.org>" ed25519 cert 1d
main=$(gpg --homedir "$tmp/key" --list-keys --with-colons | awk -F: '/^fpr/ { print $10; exit }')
gpg --homedir "$tmp/key" --batch --quiet --pinentry-mode loopback --passphrase "$pass" \
  --quick-add-key "$main" ed25519 sign 1d
gpgconf --homedir "$tmp/key" --kill all
before=$(gpg --homedir "$tmp/key" --list-keys --with-colons | grep -E '^(pub|sub|fpr|uid)' | cut -d: -f1,2,5,7,10)

send() {
  CUORE_RELEASE_KEYRING="$tmp/key" CUORE_RELEASE_SECRET_FILE="$tmp/secret.asc" "$ROOT/bin/send-signing-subkey" <<<"$1"
}

check "a wrong passphrase sends nothing" bash -c "! $(declare -f send); ROOT='$ROOT' tmp='$tmp' send wrong; [[ ! -e '$tmp/secret.asc' ]]"
send "$pass" >/dev/null 2>&1 || true
check "the right passphrase writes CI's copy" test -s "$tmp/secret.asc"
gpg --homedir "$tmp/ci" --batch --quiet --import "$tmp/secret.asc" 2>/dev/null || true
check "CI's copy holds no main key" bash -c "gpg --homedir '$tmp/ci' --list-secret-keys --with-colons | awk -F: '\$1 == \"sec\" && \$15 != \"#\" { bad = 1 } END { exit bad }'"
check "CI's copy signs without a passphrase" bash -c "gpg --homedir '$tmp/ci' --batch --pinentry-mode loopback --passphrase '' --detach-sign -o '$tmp/s.sig' '$0'"
check "the signature verifies against the key" gpg --homedir "$tmp/key" --verify "$tmp/s.sig" "$0"
after=$(gpg --homedir "$tmp/key" --list-keys --with-colons | grep -E '^(pub|sub|fpr|uid)' | cut -d: -f1,2,5,7,10)
check "the keyring is as it was" test "$before" == "$after"
check "the key here still wants its passphrase" bash -c "! gpg --homedir '$tmp/key' --batch --pinentry-mode loopback --passphrase '' --detach-sign -o '$tmp/n.sig' '$0'"

((fails == 0)) || exit 1
echo "all send-subkey tests passed"
