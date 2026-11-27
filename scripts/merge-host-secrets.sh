#!/usr/bin/env bash
# Merge the legacy per-service sops files into one file per host.
# Run after scripts/update-secret-keys.sh has added the admin recipient on
# every host and the admin key can decrypt all files.
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")/.."

export SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"

if [ ! -f "$SOPS_AGE_KEY_FILE" ]; then
  echo "error: admin age key not found at $SOPS_AGE_KEY_FILE" >&2
  exit 1
fi
if ! command -v sops >/dev/null 2>&1; then
  echo "error: sops is not in PATH" >&2
  exit 1
fi

exec nix shell nixpkgs#python3 nixpkgs#python3Packages.pyyaml \
  -c python3 scripts/merge-host-secrets.py
