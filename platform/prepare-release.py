#!/usr/bin/env python3
"""Prepare immutable component releases from verified native package artifacts."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil

from package import OPTIONAL_ROLES

FORMATS = ("deb", "rpm", "arch")
EXT = {"deb": ".deb", "rpm": ".rpm", "arch": ".pkg.tar.zst"}
KERNEL_ROLES = {"kernel", "modules", "tracking", "headers", "headers-tracking"}


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("artifacts", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("components", choices=("all", "kernel", "firmware", "support", "data"))
    p.add_argument("run_id", type=int)
    p.add_argument("source_commit")
    a = p.parse_args()
    versions = dict(line.split("=", 1) for line in Path(__file__).with_name("versions.env").read_text().splitlines()
                    if line and not line.startswith("#"))
    if not re.fullmatch(r"[0-9a-f]{40}", a.source_commit):
        raise ValueError("Invalid source commit")
    components = {"all": ("kernel", "firmware", "support"),
                  "data": ("firmware", "support")}.get(a.components, (a.components,))
    manifests = {fmt: json.loads((a.artifacts / fmt / "manifest.json").read_text()) for fmt in FORMATS}
    for fmt, m in manifests.items():
        if m["format"] != fmt:
            raise ValueError("Wrong artifact format: " + fmt)
    a.output.mkdir(parents=True, exist_ok=True)
    for component in components:
        if component == "kernel":
            krel = manifests["deb"]["kernel_release"]
            if not krel or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-rc[0-9]+)?-gaokun3-" + re.escape(versions["KERNEL_REVISION"]), krel):
                raise ValueError("Kernel release does not match versions.env")
            tag = "kernel-v" + krel.replace("-gaokun3-", "-")
            source = {"kernel_release": krel, "kernel_commit": versions["KERNEL_COMMIT"]}
        elif component == "firmware":
            fw = manifests["deb"]["firmware_version"]
            if not fw or not re.fullmatch(r"[0-9]+(?:\.[0-9]+)+", fw):
                raise ValueError("Invalid firmware version")
            version = fw + "-" + versions["FIRMWARE_REVISION"]
            tag = "firmware-v" + version
            source = {"firmware_version": version, "firmware_commit": versions["FIRMWARE_COMMIT"]}
        else:
            version = versions["SUPPORT_VERSION"] + "-" + versions["SUPPORT_REVISION"]
            if not re.fullmatch(r"[0-9]+(?:\.[0-9]+)+-[0-9]+", version):
                raise ValueError("Invalid support version")
            tag = "support-v" + version
            source = {"support_version": version}
        out = a.output / tag
        out.mkdir()
        release = dict(component=component, tag=tag, source_run=a.run_id,
                       package_source_commit=a.source_commit, **source, formats={})
        sums = {}
        for fmt, m in manifests.items():
            if component == "kernel":
                if m["kernel_release"] != krel or m["kernel_commit"] != source["kernel_commit"]:
                    raise ValueError("Kernel source mismatch")
                roles = {"kernel", "tracking", "headers"}
                if fmt != "arch":
                    roles.add("modules")
                if fmt != "rpm":
                    roles.add("headers-tracking")
                base, revision = krel.split("-gaokun3-")
                version = base.replace("-rc", "rc" if fmt == "arch" else "~rc") + "-" + revision
                selected = [x for x in m["packages"] if x["role"] in KERNEL_ROLES]
            elif component == "support":
                roles = {"support", "el2", "visor", "plymouth-theme"}
                selected = [x for x in m["packages"] if x["role"] in roles]
                version = source["support_version"]
            else:
                roles = {component}
                selected = [x for x in m["packages"] if x["role"] == component]
                version = source[component + "_version"]
                if component == "firmware" and (m["firmware_commit"] != source["firmware_commit"] or m["firmware_version"] + "-" + versions["FIRMWARE_REVISION"] != version):
                    raise ValueError("Firmware source mismatch")
            if {x["role"] for x in selected} != roles or len(selected) != len(roles):
                raise ValueError(f"Incomplete {component}/{fmt} artifact")
            release["formats"][fmt] = []
            for item in selected:
                if item["version"] != version or item["install"] is not (item["role"] not in OPTIONAL_ROLES):
                    raise ValueError("Incorrect package version or install role")
                name = item["file"]
                if not re.fullmatch(r"[A-Za-z0-9_.+~-]+", name) or not name.endswith(EXT[fmt]):
                    raise ValueError("Invalid native filename")
                path = a.artifacts / fmt / name
                if path.is_symlink() or not path.is_file() or path.stat().st_size != item["size"] or digest(path) != item["sha256"]:
                    raise ValueError("Artifact checksum mismatch: " + name)
                # GitHub may normalize special characters in asset names.
                # Keep the native filename in the manifest for installation.
                asset = name.replace("~", "_").replace("+", "_")
                if asset in sums:
                    raise ValueError("Duplicate asset: " + asset)
                shutil.copyfile(path, out / asset)
                sums[asset] = item["sha256"]
                release["formats"][fmt].append(dict(item, asset=asset))
        manifest = out / "manifest.json"
        manifest.write_text(json.dumps(release, sort_keys=True, indent=2) + "\n")
        sums["manifest.json"] = digest(manifest)
        (out / "SHA256SUMS").write_text("".join(f"{sums[name]}  {name}\n" for name in sorted(sums)))
        print(f"{tag}: {len(sums) - 1} packages, manifest sha256={sums['manifest.json']}")


if __name__ == "__main__":
    main()
