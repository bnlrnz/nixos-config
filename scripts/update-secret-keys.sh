#!/usr/bin/env bash
# Add the admin age recipient to every sops file this host can decrypt.
# Run as root on the host, from anywhere inside the repository.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "error: run this script as root (needed to read the SSH host key)" >&2
  exit 1
fi

cd "$(dirname "$(readlink -f "$0")")/.."

if ! command -v sops >/dev/null 2>&1; then
  echo "error: sops is not in PATH" >&2
  exit 1
fi
if ! command -v ssh-to-age >/dev/null 2>&1; then
  echo "error: ssh-to-age is not in PATH" >&2
  exit 1
fi

key_file=$(mktemp)
trap 'rm -f "$key_file"' EXIT
ssh-to-age -private-key -i /etc/ssh/ssh_host_ed25519_key > "$key_file"
chmod 600 "$key_file"
export SOPS_AGE_KEY_FILE="$key_file"

updated=0
while IFS= read -r -d '' file; do
  if sops -d "$file" >/dev/null 2>&1; then
    echo "updating recipients: $file"
    sops updatekeys --yes "$file"
    updated=$((updated + 1))
  fi
done < <(find secrets -type f -name '*.yaml' -print0)

echo "done: updated $updated file(s)"
