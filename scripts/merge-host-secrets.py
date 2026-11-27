#!/usr/bin/env python3
"""Merge legacy sops files into secrets/<host>.yaml.

Requires the admin age key in SOPS_AGE_KEY_FILE. The wrapper script
scripts/merge-host-secrets.sh provides both sops and PyYAML.
"""

import os
import pathlib
import subprocess
import sys

import yaml

REPO = pathlib.Path(__file__).resolve().parent.parent
os.chdir(REPO)


def decrypt(relative_path: str) -> dict:
    data = yaml.safe_load(subprocess.check_output(["sops", "-d", relative_path]))
    data.pop("sops", None)
    return data


def merge(*dicts: dict) -> dict:
    result: dict = {}
    for data in dicts:
        for key, value in data.items():
            if (
                key in result
                and isinstance(result[key], dict)
                and isinstance(value, dict)
            ):
                result[key] = merge(result[key], value)
            else:
                result[key] = value
    return result


def write(host: str, data: dict) -> None:
    out = REPO / "secrets" / f"{host}.yaml"
    if out.exists():
        print(f"error: {out} already exists; refusing to overwrite", file=sys.stderr)
        sys.exit(1)

    out.write_text(yaml.safe_dump(data, sort_keys=False))
    try:
        subprocess.run(["sops", "-e", "-i", str(out)], check=True)
    except Exception:
        out.unlink(missing_ok=True)
        raise
    print(f"wrote {out}")


webdav_nix = decrypt("secrets/nix/webdav_bscw.yaml")
webdav_test = decrypt("secrets/nix-test/webdav_bscw.yaml")
webdav_tp = decrypt("secrets/tp-belo/webdav_bscw.yaml")
wireguard_tp = decrypt("secrets/tp-belo/wireguard.yaml")
temis_vpn = decrypt("secrets/tp-belo/temis_vpn.yaml")
shared = decrypt("secrets/secrets.yaml")
n8n = decrypt("secrets/nix-vps/n8n_task_runner_token.yaml")
opencloud = decrypt("secrets/nix-vps/opencloud.yaml")

write("nix", {"webdav_bscw": webdav_nix["webdav_bscw"]})
write("nix-test", {"webdav_bscw": webdav_test["webdav_bscw"]})
write("tp-belo", merge(webdav_tp, wireguard_tp, temis_vpn))
write("nix-pi", {"wireguard": {"pi_private": shared["wireguard"]["pi_private"]}})
write(
    "nix-vps",
    merge(
        {
            "wireguard": {"vps_private": shared["wireguard"]["vps_private"]},
            "wstunnel": shared["wstunnel"],
        },
        n8n,
        opencloud,
    ),
)
