{ ... }:
{
  # Key sources are configured per host:
  # - PQ-migrated hosts use sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt".
  # - Hosts not migrated yet keep sops.age.sshKeyPaths as the classical fallback.
  # Remove the SSH fallback once every host uses its PQ identity.
}
