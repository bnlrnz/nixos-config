{ ... }:
{
  # Hosts decrypt their sops secrets with their SSH host key. The matching age
  # recipient is listed in .sops.yaml. No long-lived age key is stored on disk.
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
}
