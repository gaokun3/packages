#!/usr/bin/env python3
"""Install the current CI run’s local runtime candidates into a disposable rootfs."""
import sys
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from package import OPTIONAL_ROLES


def validate(directory, distro, commit, firmware, kernel_release, firmware_version, support_version):
    fmt = {"ubuntu": "deb", "debian": "deb", "fedora": "rpm", "arch": "arch"}[distro]
    manifest = json.loads((directory / "manifest.json").read_text())
    if manifest["format"] != fmt or manifest["kernel_commit"] != commit or manifest["firmware_commit"] != firmware:
        raise ValueError("Platform artifact format/source pins do not match the selected sources")
    kver = manifest["kernel_release"]
    if kver != kernel_release or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-rc[0-9]+)?-gaokun3-[0-9]+", kver):
        raise ValueError("Unexpected kernel release")
    suffix = kver.replace("-gaokun3-", "-")
    names = {
        "deb": {"firmware": "firmware-gaokun3", "support": "gaokun3-support", "kernel": "linux-image-" + kver,
                "modules": "linux-modules-" + kver, "tracking": "linux-gaokun3"},
        "rpm": {"firmware": "gaokun3-firmware", "support": "gaokun3-support", "kernel": "kernel-gaokun3-core",
                "modules": "kernel-gaokun3-modules", "tracking": "kernel-gaokun3"},
        "arch": {"firmware": "linux-firmware-gaokun3", "support": "gaokun3-support",
                 "kernel": "linux-gaokun3-runtime-" + suffix, "tracking": "linux-gaokun3"},
    }[fmt]
    extension = {"deb": ".deb", "rpm": ".rpm", "arch": ".pkg.tar.zst"}[fmt]
    selected = {}
    version, revision = kver.split("-gaokun3-")
    kernel_version = version.replace("-rc", "rc" if fmt == "arch" else "~rc") + "-" + revision
    native_arch = {"deb": "arm64", "rpm": "aarch64", "arch": "aarch64"}[fmt]
    data_arch = {"deb": "all", "rpm": "noarch", "arch": "any"}[fmt]
    for package in manifest["packages"]:
        role = package["role"]
        if role in OPTIONAL_ROLES:
            if package["install"]:
                raise ValueError("Optional package must not be installed by default: " + role)
            continue
        if role not in names or role in selected or package["name"] != names[role] or package["install"] is not True:
            raise ValueError("Invalid runtime package selection: " + repr(package))
        expected_version = {"firmware": firmware_version, "support": support_version}.get(role, kernel_version)
        expected_arch = data_arch if role in ("firmware", "support") else native_arch
        if package["version"] != expected_version or package["architecture"] != expected_arch:
            raise ValueError("Platform package version/architecture mismatch: " + package["name"])
        name = package["file"]
        if Path(name).name != name or not name.endswith(extension):
            raise ValueError("Invalid package filename")
        path = directory / name
        if path.is_symlink() or not path.is_file():
            raise FileNotFoundError(path)
        with path.open("rb") as f:
            actual = hashlib.file_digest(f, "sha256").hexdigest()
        if actual != package["sha256"] or path.stat().st_size != package["size"]:
            raise ValueError("Package integrity failure: " + name)
        selected[role] = path
    if set(names) != set(selected):
        raise ValueError("Incomplete runtime package set")
    return kver, list(selected.values())


def install(root, distro, packages):
    if not (root / "etc/os-release").exists() or root == Path("/"):
        raise ValueError("A separate target rootfs is required")
    (root / "tmp").mkdir(exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="gaokun3-platform-", dir=root / "tmp"))
    tmp.chmod(0o755)
    backups = []
    try:
        args = []
        for package in packages:
            target = tmp / package.name
            shutil.copyfile(package, target)
            target.chmod(0o644)
            args.append("/" + str(target.relative_to(root)))
        # Temporarily supply build-host DNS and suppress daemon starts.
        for relative, content, mode in (
            ("etc/resolv.conf", (Path("/run/systemd/resolve/resolv.conf") if Path("/run/systemd/resolve/resolv.conf").is_file() else Path("/etc/resolv.conf")).read_bytes(), 0o644),
            ("usr/sbin/policy-rc.d", b"#!/bin/sh\nexit 101\n", 0o755),
        ):
            path = root / relative
            backup = tmp / ("backup-" + path.name)
            if path.exists() or path.is_symlink():
                os.replace(path, backup)
            backups.append((path, backup))
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
            path.chmod(mode)
        cmd = ["chroot", str(root), "/usr/bin/env", "LC_ALL=C", "GAOKUN3_UKI_DEFER=1", "DEBIAN_FRONTEND=noninteractive"]
        if distro in ("ubuntu", "debian"):
            subprocess.run(cmd + ["apt-get", "update"], check=True)
            subprocess.run(cmd + ["apt-get", "install", "-y", "--no-install-recommends"] + args, check=True)
            subprocess.run(cmd + ["apt-get", "clean"], check=True)
        elif distro == "fedora":
            subprocess.run(cmd + ["dnf5", "-y", "--setopt=install_weak_deps=False", "install"] + args, check=True)
            subprocess.run(cmd + ["dnf5", "clean", "all"], check=True)
        else:
            # Local packages are unsigned; validate their pinned manifest before
            # allowing only this local transaction. Keep repository policy intact.
            conf = tmp / "pacman-local.conf"
            original = (root / "etc/pacman.conf").read_text()
            if "[options]" not in original:
                raise ValueError("pacman configuration has no [options]")
            lines = original.splitlines()
            lines = [line for line in lines if not re.match(r"^\s*LocalFileSigLevel\s*=", line)]
            i = lines.index("[options]")
            lines.insert(i + 1, "LocalFileSigLevel = Never")
            conf.write_text("\n".join(lines) + "\n")
            conf.chmod(0o644)
            subprocess.run(cmd + ["pacman", "--config", "/" + str(conf.relative_to(root)), "-U", "--noconfirm"] + args, check=True)
    finally:
        for path, backup in reversed(backups):
            path.unlink(missing_ok=True)
            if backup.exists() or backup.is_symlink():
                os.replace(backup, path)
        shutil.rmtree(tmp)


if __name__ == "__main__":
    directory, root = (Path(arg).resolve() for arg in sys.argv[1:3])
    distro, kernel, firmware, revision, fwrevision, support = sys.argv[3:]
    manifest = json.loads((directory / "manifest.json").read_text())
    krel = manifest["kernel_release"]
    if not krel.endswith("-gaokun3-" + revision):
        raise ValueError("Unexpected kernel revision")
    fw = manifest["firmware_version"] + "-" + fwrevision
    _, paths = validate(directory, distro, kernel, firmware, krel, fw, support)
    if root == Path("/") or root.name not in (distro + "-gnome", distro + "-minimal") or not (root / "etc").is_dir():
        raise ValueError("Expected the CI validation rootfs")
    # The caller starts a private mount namespace which exits with this process.
    # Pacman resolves the download cache against mountinfo inside the chroot.
    # Give the target a visible root mount, as arch-chroot does.
    subprocess.run(["mount", "--bind", root, root], check=True)
    for volume in ("dev", "dev/pts", "proc", "sys"):
        subprocess.run(["mount", "--bind", "/" + volume, root / volume], check=True)
    subprocess.run(["mount", "-t", "tmpfs", "tmpfs", root / "run"], check=True)
    install(root, distro, paths)
