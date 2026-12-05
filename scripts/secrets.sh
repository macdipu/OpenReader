#!/usr/bin/env bash
# Release secrets live encrypted in secrets/secrets.tar.gpg (AES-256, gpg
# symmetric). The repo is public, so the bundle is only as safe as the
# passphrase: it is 256 random bits, kept in the GitHub Actions secret
# SECRETS_PASSPHRASE. GitHub secrets cannot be read back, which is why the
# bundle itself is committed: clone + passphrase is enough to rebuild a
# release on a new machine.
#
# Usage:
#   bash scripts/secrets.sh pack     # local files -> secrets/secrets.tar.gpg
#   bash scripts/secrets.sh restore  # secrets/secrets.tar.gpg -> local files
#   bash scripts/secrets.sh list     # show what the bundle holds
# Passphrase: env SECRETS_PASSPHRASE, else the file named by
# SECRETS_PASSPHRASE_FILE, else prompted.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE=secrets/secrets.tar.gpg
# android/key.properties points at keystore/upload-keystore.jks (relative to
# android/), so restoring both paths is all a signed release build needs.
FILES=(
  android/key.properties
  android/keystore/upload-keystore.jks
)

pass_args() {
  if [ -n "${SECRETS_PASSPHRASE:-}" ]; then
    printf '%s' "$SECRETS_PASSPHRASE" > "$tmp/pass"
    echo --batch --pinentry-mode loopback --passphrase-file "$tmp/pass"
  elif [ -n "${SECRETS_PASSPHRASE_FILE:-}" ]; then
    echo --batch --pinentry-mode loopback --passphrase-file "$SECRETS_PASSPHRASE_FILE"
  fi
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

case "${1:-}" in
  pack)
    for f in "${FILES[@]}"; do
      [ -f "$f" ] || { echo "Missing $f" >&2; exit 1; }
    done
    mkdir -p secrets
    tar -cf "$tmp/secrets.tar" "${FILES[@]}"
    # shellcheck disable=SC2046
    gpg --yes --symmetric --cipher-algo AES256 --s2k-digest-algo SHA512 \
      --s2k-count 65011712 $(pass_args) -o "$BUNDLE" "$tmp/secrets.tar"
    echo "Packed ${#FILES[@]} files into $BUNDLE"
    ;;
  restore)
    # shellcheck disable=SC2046
    gpg --yes --quiet $(pass_args) -o "$tmp/secrets.tar" -d "$BUNDLE"
    tar -xf "$tmp/secrets.tar"
    echo "Restored: ${FILES[*]}"
    ;;
  list)
    # shellcheck disable=SC2046
    gpg --yes --quiet $(pass_args) -o "$tmp/secrets.tar" -d "$BUNDLE"
    tar -tvf "$tmp/secrets.tar"
    ;;
  *)
    echo "Usage: bash scripts/secrets.sh pack|restore|list" >&2
    exit 2
    ;;
esac
