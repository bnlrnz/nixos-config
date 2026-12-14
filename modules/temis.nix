{
  pkgs,
  config,
  lib,
  ...
}:
let
  # Build NetworkManager-openconnect against OpenSSL instead of GnuTLS.
  # OpenSSL 3.5 defaults to the hybrid post-quantum X25519MLKEM768 group,
  # while GnuTLS has no ML-KEM support and falls back to classical X25519.
  networkmanager-openconnect-openssl = pkgs.networkmanager-openconnect.override {
    openconnect = pkgs.openconnect_openssl;
  };
in
{
  # No global 10.50.1.1 nameserver: it is only reachable via the VPN, so it
  # is declared on the VPN profile below (split DNS for *.temislab.de).
  # NFS mounts and Fortinet VPN are client-side only: outbound connections
  # plus conntrack replies suffice; no inbound ports need to be opened.

  # nfs mounts
  services.rpcbind.enable = true;

  users.groups.fuse = { };

  # since 25.11 this is kind of broken
  environment.systemPackages = with pkgs; [
    openconnect_openssl
    networkmanager-openconnect-openssl
  ];
  networking.networkmanager.plugins = [
    networkmanager-openconnect-openssl
  ];

  networking.networkmanager.ensureProfiles.profiles = {
    "TEMIS VPN" = {
      connection = {
        autoconnect = "false";
        id = "TEMIS VPN";
        type = "vpn";
        uuid = "060dd53b-2787-4487-81d3-d2d2f119cef2";
      };
      ipv4 = {
        method = "auto";
        never-default = "true";
        # Split DNS via tun0: only *.temislab.de goes to the Temis resolver;
        # all other names keep using the host's global nameservers. The
        # gateway pushes 10.50.1.1/~temislab.de too, but the openconnect
        # plugin drops the routing domain ("not yet implemented"), leaving
        # tun0 without a DNS scope in resolved — so declare it statically.
        dns = "10.50.1.1";
        dns-search = "~temislab.de";
        routed-dns = "yes";
      };
      ipv6 = {
        addr-gen-mode = "stable-privacy";
        method = "auto";
      };
      proxy = { };
      vpn = {
        authtype = "password";
        autoconnect-flags = "0";
        certsigs-flags = "0";
        cookie-flags = "2";
        # No DTLS: on some paths (VirtualBox NAT on nix-test, carrier-grade
        # NAT on cellular) UDP to the gateway dies silently. The tunnel then
        # comes up over TLS, shows as connected, and drops on the first real
        # traffic once data switches to DTLS. TLS-only is robust everywhere.
        disable_udp = "yes";
        enable_csd_trojan = "no";
        gateway = "vpn.temislab.de:4431";
        gateway-flags = "2";
        gwcert-flags = "2";
        lasthost-flags = "0";
        pem_passphrase_fsid = "no";
        prevent_invalid_cert = "no";
        protocol = "fortinet";
        resolve-flags = "2";
        service-type = "org.freedesktop.NetworkManager.openconnect";
        stoken_source = "disabled";
        useragent = "belo";
        xmlconfig-flags = "0";
      };
      vpn-secrets = {
        # openconnect keys the accepted gateway certificate by the numeric
        # address it connected to, so pin it for each gateway address.
        "certificate:207.89.107.2:4431" =
          "pin-sha256:uqrIE1lFD0L4iSDjvTlcnPzZ0VJzrZ2jeffMbi4a5UQ=";
        "certificate:91.137.126.52:4431" =
          "pin-sha256:uqrIE1lFD0L4iSDjvTlcnPzZ0VJzrZ2jeffMbi4a5UQ=";
        "certificate:\\5b64:ff9b::cf59:6b02\\5d:4431" =
          "pin-sha256:uqrIE1lFD0L4iSDjvTlcnPzZ0VJzrZ2jeffMbi4a5UQ=";
        "form:_login:username" = "belo";
        lasthost = "vpn.temislab.de:4431";
        save_passwords = "yes";
      };
    };
  };
  fileSystems."/mnt/org-sz31" = {
    device = "fs1.temislab.de:/vsanfs/org-sz31";
    fsType = "nfs";
    options = [
      "x-systemd.automount"
      "noauto"
      "x-systemd.idle-timeout=600"
      "hard"
      "nfsvers=4.1"
      "sec=sys"
      "rw"
      "intr"
      "noexec"
      "nosuid"
      "timeo=20"
    ];
  };

  fileSystems."/mnt/user-belo" = {
    device = "fs1.temislab.de:/vsanfs/user-belo";
    fsType = "nfs";
    options = [
      "x-systemd.automount"
      "noauto"
      "x-systemd.idle-timeout=600"
      "nfsvers=4.1"
    ];
  };

  fileSystems."/mnt/svc-specbutler" = {
    device = "fs1.temislab.de:/vsanfs/svc-specbutler";
    fsType = "nfs";
    options = [
      "x-systemd.automount"
      "noauto"
      "x-systemd.idle-timeout=600"
      "nfsvers=4.1"
    ];
  };

  fileSystems."/mnt/svc-scasbrowser" = {
    device = "fs1.temislab.de:/vsanfs/svc-scasbrowser";
    fsType = "nfs";
    options = [
      "x-systemd.automount"
      "noauto"
      "x-systemd.idle-timeout=600"
      "nfsvers=4.1"
    ];
  };

  services.davfs2.enable = true;

  sops.secrets."webdav_bscw/webdav_bscw_secret" = {};
  sops.templates."davfs2-secrets" = {
  path = "/etc/davfs2/secrets";
  mode = "0600";
  content = ''
    ${config.sops.placeholder."webdav_bscw/webdav_bscw_secret"}
  '';
  };


  fileSystems."/mnt/BSCW" = {
    device = "https://bscw.bund.de/sec/bscw.cgi/home/";
    fsType = "davfs";
    options = [
      "x-systemd.automount"
      "noauto"
      "_netdev"
      "uid=1000"
      "gid=1000"
      "dir_mode=0755"
      "file_mode=0664"
    ];
  };

  # PKI / self signed certificates
  security.pki.certificates = [
    # temislab.de root
    ''
      -----BEGIN CERTIFICATE-----
      MIIDFjCCApygAwIBAgIUF1TmYthu0kJaORTqPcyH4XuvKDMwCgYIKoZIzj0EAwQw
      gbkxCzAJBgNVBAYTAkRFMQ8wDQYDVQQIDAZTYXhvbnkxEDAOBgNVBAcMB0ZyZWl0
      YWwxPTA7BgNVBAoMNEJ1bmRlc2FtdCBmdWVyIFNpY2hlcmhlaXQgaW4gZGVyIElu
      Zm9ybWF0aW9uc3RlY2huaWsxDjAMBgNVBAsMBVRFTUlTMRYwFAYDVQQDDA1URU1J
      UyBSb290IENBMSAwHgYJKoZIhvcNAQkBFhF0ZW1pc0Bic2kuYnVuZC5kZTAeFw0y
      MzA3MDMxMjQxMzZaFw0zMzA2MzAxMjQxMzZaMIG5MQswCQYDVQQGEwJERTEPMA0G
      A1UECAwGU2F4b255MRAwDgYDVQQHDAdGcmVpdGFsMT0wOwYDVQQKDDRCdW5kZXNh
      bXQgZnVlciBTaWNoZXJoZWl0IGluIGRlciBJbmZvcm1hdGlvbnN0ZWNobmlrMQ4w
      DAYDVQQLDAVURU1JUzEWMBQGA1UEAwwNVEVNSVMgUm9vdCBDQTEgMB4GCSqGSIb3
      DQEJARYRdGVtaXNAYnNpLmJ1bmQuZGUwdjAQBgcqhkjOPQIBBgUrgQQAIgNiAAQW
      7uCygAm+cxyJxpfsHX2asI2MWzS3r+H2CHSHqbYKI+fdkqshk1RKKQIfHs9uD8Xs
      oGLbqLPgTaq5dWufM1wxVEuLe76z/CXv3Bz5c/deTqaYlBFYDP3NYeK5To10TVCj
      YzBhMB0GA1UdDgQWBBRP6LtKYef3ks0a8s3fcTvn4USXUjAfBgNVHSMEGDAWgBRP
      6LtKYef3ks0a8s3fcTvn4USXUjAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQE
      AwIBhjAKBggqhkjOPQQDBANoADBlAjAPdJq/UvbZuRR6DgVOdSXhrLNwwhe+GKSn
      8y93XlAk9xblafZzIXM/t0F7I1dJ65YCMQCZ02S7H1DTSNkXUnhjTyEZ9YPojanG
      C2w/T5Mu9fLr8G7ig39cUJTvR8YhDAq3ROU=
      -----END CERTIFICATE-----
    ''
  ];
}
