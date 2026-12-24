#!/usr/bin/env python3
"""Create native package files from immutable platform payloads; also unpack/verify."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
OPTIONAL_ROLES = {"headers", "headers-tracking", "el2", "visor", "plymouth-theme"}
PROVENANCE_ROLES = {"firmware", "support", "el2", "visor", "plymouth-theme"}


def run(*args, **kw):
    print("+", shlex.join(map(str, args)), flush=True)
    return subprocess.run([str(x) for x in args], check=True, **kw)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def shell_quote(s):
    return shlex.quote(str(s))


def files_in(root):
    return sorted(p for p in root.rglob("*") if p.is_symlink() or p.is_file())


def settings():
    result = dict(line.strip().split("=", 1) for line in (HERE / "versions.env").read_text().splitlines()
                  if line.strip() and not line.startswith("#"))
    if os.environ.get("PLATFORM_KERNEL_REVISION"):
        result["KERNEL_REVISION"] = os.environ["PLATFORM_KERNEL_REVISION"]
    if os.environ.get("PLATFORM_FIRMWARE_REVISION"):
        result["FIRMWARE_REVISION"] = os.environ["PLATFORM_FIRMWARE_REVISION"]
    for key in ("KERNEL_REVISION", "FIRMWARE_REVISION", "SUPPORT_REVISION"):
        if not re.fullmatch(r"[1-9][0-9]*", result[key]):
            raise ValueError("Invalid revision: " + key)
    return result


def package_plan(fmt, payload):
    v = settings()
    items = []
    krel = (payload / "kernel.release").read_text().strip() if (payload / "kernel.release").exists() else None
    fwver = (payload / "firmware.version").read_text().strip() if (payload / "firmware.version").exists() else None
    def add(name, version, rel, arch, role, roots=(), deps=(), hook="", provides=()):
        items.append(dict(name=name, version=version, release=rel, arch=arch, role=role,
                          roots=list(roots), deps=list(deps), hook=hook, provides=list(provides)))
    arch = "arm64" if fmt == "deb" else "aarch64"
    anyarch = {"deb": "all", "rpm": "noarch", "arch": "any"}[fmt]
    fwname = {"deb": "firmware-gaokun3", "rpm": "gaokun3-firmware", "arch": "linux-firmware-gaokun3"}[fmt]
    support = "gaokun3-support"
    if fwver:
        if (payload / "firmware.commit").read_text().strip() != v["FIRMWARE_COMMIT"]:
            raise ValueError("Firmware payload source mismatch")
        if (payload / "firmware/usr/share/gaokun3/firmware-version").read_text().strip() != fwver + "-" + v["FIRMWARE_REVISION"]:
            raise ValueError("Firmware payload revision mismatch")
        add(fwname, fwver, v["FIRMWARE_REVISION"], anyarch, "firmware", ("firmware",), hook="refresh")
    if (payload / "support").is_dir():
        if (payload / "support/usr/share/gaokun3/support-version").read_text().strip() != v["SUPPORT_VERSION"] + "-" + v["SUPPORT_REVISION"]:
            raise ValueError("Support payload revision mismatch")
        deps = {
            "deb": (fwname, "bash", "systemd", "dracut", "systemd-boot-efi", "systemd-ukify | systemd-ukify-efi", "kmod", "util-linux", "binutils", "python3", "libasound2t64 | libasound2", "alsa-ucm-conf"),
            "rpm": (fwname, "bash", "systemd", "dracut", "systemd-boot-unsigned", "systemd-ukify", "kmod", "util-linux", "binutils", "python3", "alsa-lib", "alsa-ucm"),
            "arch": (fwname, "bash", "systemd", "dracut", "systemd-ukify", "kmod", "util-linux", "binutils", "python", "alsa-lib", "alsa-ucm-conf"),
        }[fmt]
        add(support, v["SUPPORT_VERSION"], v["SUPPORT_REVISION"], anyarch, "support", ("support",), deps, "support")
    if (payload / "el2").is_dir():
        sup_ver = v["SUPPORT_VERSION"] + "-" + v["SUPPORT_REVISION"]
        if (payload / "el2/usr/share/gaokun3/el2-version").read_text().strip() != sup_ver:
            raise ValueError("EL2 payload revision mismatch")
        m_min = re.fullmatch(r"([0-9]+\.[0-9]+\.[0-9]+)(?:-rc([0-9]+))?-([0-9]+)", v["EL2_MIN_KERNEL_VERSION"])
        if not m_min:
            raise ValueError("Invalid EL2_MIN_KERNEL_VERSION: " + v["EL2_MIN_KERNEL_VERSION"])
        min_kver = m_min[1] + (("rc" if fmt == "arch" else "~rc") + m_min[2] if m_min[2] else "") + "-" + m_min[3]
        el2_deps = {
            "deb": (f"{support} (>= {sup_ver})", fwname, f"linux-gaokun3 (>= {min_kver})"),
            "rpm": (f"{support} >= {sup_ver}", fwname, f"kernel-gaokun3 >= {min_kver}"),
            "arch": (f"{support}>={sup_ver}", fwname, f"linux-gaokun3>={min_kver}"),
        }[fmt]
        add("gaokun3-el2", v["SUPPORT_VERSION"], v["SUPPORT_REVISION"], anyarch, "el2", ("el2",), el2_deps, "el2")
    if (payload / "visor").is_dir():
        sup_ver = v["SUPPORT_VERSION"] + "-" + v["SUPPORT_REVISION"]
        if (payload / "visor/usr/share/gaokun3/visor-version").read_text().strip() != sup_ver:
            raise ValueError("Visor payload revision mismatch")
        visor_deps = {
            "deb": (f"{support} (>= {sup_ver})",),
            "rpm": (f"{support} >= {sup_ver}",),
            "arch": (f"{support}>={sup_ver}",),
        }[fmt]
        add("gaokun3-visor", v["SUPPORT_VERSION"], v["SUPPORT_REVISION"], anyarch, "visor", ("visor",), visor_deps, "visor")
    if (payload / "plymouth-theme").is_dir():
        plymouth_deps = {
            "deb": ("plymouth", "plymouth-label"),
            "rpm": ("plymouth-plugin-script", "plymouth-plugin-label", "plymouth-scripts"),
            "arch": ("plymouth",),
        }[fmt]
        add("gaokun3-plymouth-theme", v["SUPPORT_VERSION"], v["SUPPORT_REVISION"], anyarch,
            "plymouth-theme", ("plymouth-theme",), plymouth_deps)
    if krel:
        if (payload / "kernel.commit").read_text().strip() != v["KERNEL_COMMIT"]:
            raise ValueError("Kernel payload source mismatch")
        m = re.fullmatch(r"([0-9]+\.[0-9]+\.[0-9]+)(?:-rc([0-9]+))?-gaokun3-([0-9]+)", krel)
        if not m or m[3] != v["KERNEL_REVISION"]:
            raise ValueError("Unexpected kernel release: " + krel)
        version = m[1] + (("rc" if fmt == "arch" else "~rc") + m[2] if m[2] else "")
        rel = m[3]
        vr = version + "-" + rel
        if fmt == "deb":
            core, mods, devel = ("linux-image-" + krel, "linux-modules-" + krel, "linux-headers-" + krel)
            add(mods, version, rel, arch, "modules", ("kernel-modules",), ("kmod",), "refresh")
            add(core, version, rel, arch, "kernel", ("kernel-core",), (f"{mods} (= {vr})", support, fwname), "kernel")
            add("linux-gaokun3", version, rel, arch, "tracking", deps=(f"{core} (= {vr})",))
            add(devel, version, rel, arch, "headers", ("kernel-devel",), ("gcc", "make", "libc6-dev", "binutils", "libelf-dev", "libssl-dev"))
            add("linux-headers-gaokun3", version, rel, arch, "headers-tracking", deps=(f"{devel} (= {vr})",))
        elif fmt == "rpm":
            core, mods, devel = ("kernel-gaokun3-core", "kernel-gaokun3-modules", "kernel-gaokun3-devel")
            add(mods, version, rel, arch, "modules", ("kernel-modules",), ("kmod",), "refresh",
                ("installonlypkg(kernel)", f"gaokun3-kernel-modules-uname-r({krel})"))
            add(core, version, rel, arch, "kernel", ("kernel-core",), (f"{mods} = {vr}", support, fwname), "kernel",
                ("installonlypkg(kernel)", f"gaokun3-kernel-uname-r({krel})"))
            add("kernel-gaokun3", version, rel, arch, "tracking", deps=(f"{core} = {vr}",))
            add(devel, version, rel, arch, "headers", ("kernel-devel",), ("gcc", "make", "glibc-devel", "binutils", "elfutils-libelf-devel", "openssl-devel"),
                provides=("installonlypkg(kernel)", f"gaokun3-kernel-devel-uname-r({krel})"))
        else:
            # A normal rolling linux package would remove previous modules on upgrade.
            # Versioned payload names allow the previous UKI AND modules to coexist.
            suffix = krel.replace("-gaokun3-", "-")
            core, devel = ("linux-gaokun3-runtime-" + suffix, "linux-gaokun3-headers-" + suffix)
            add(core, version, rel, arch, "kernel", ("kernel-core", "kernel-modules"), (support, fwname, "kmod"), "kernel")
            add("linux-gaokun3", version, rel, arch, "tracking", deps=(f"{core}={vr}",))
            add(devel, version, rel, arch, "headers", ("kernel-devel",), ("gcc", "make", "glibc", "binutils", "libelf", "openssl"))
            add("linux-gaokun3-headers", version, rel, arch, "headers-tracking", deps=(f"{devel}={vr}",))
    return items, krel, fwver


REFRESH = "if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki sync; fi"
UCM_REFRESH = 'if [ "${GAOKUN3_UKI_DEFER:-0}" != 1 ] && [ -x /usr/libexec/gaokun3/ucm-alias ]; then /usr/libexec/gaokun3/ucm-alias --all; fi'
UCM_REMOVE = "if [ -x /usr/libexec/gaokun3/ucm-alias ]; then /usr/libexec/gaokun3/ucm-alias --remove; fi"

def guard(krel):
    return f'if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki guard-remove {krel}; elif [ "$(uname -r)" = "{krel}" ]; then echo "Refusing to remove the running kernel" >&2; exit 1; fi'


def cleanup_indexes(krel):
    # Run after modules have been removed; keep headers and third-party files.
    indexes = "alias alias.bin builtin.alias.bin builtin.bin dep dep.bin devname softdep symbols symbols.bin weakdep".split()
    files = " ".join(f'"$dir/modules.{name}"' for name in indexes)
    return (f'dir=/usr/lib/modules/{krel}; '
            'if [ -d "$dir" ] && [ ! -L "$dir" ] && [ ! -e "$dir/modules.order" ]; then '
            f'rm -f -- {files} && {{ rmdir -- "$dir" 2>/dev/null || :; }}; fi')


def stage_item(item, payload, stage, fmt):
    stage.mkdir()
    for name in item["roots"]:
        if not (payload / name).is_dir():
            raise FileNotFoundError(payload / name)
        shutil.copytree(payload / name, stage, dirs_exist_ok=True, symlinks=True)
    if fmt == "arch" and item["hook"] == "support":
        hook = stage / "usr/share/libalpm/hooks/95-gaokun3-uki.hook"
        hook.parent.mkdir(parents=True, exist_ok=True)
        hook.write_text("""[Trigger]
Type = Path
Operation = Install
Operation = Upgrade
Target = usr/lib/modules/*/gaokun3-kernel
Target = usr/share/gaokun3/firmware-version
Target = usr/share/gaokun3/support-version
Target = usr/share/gaokun3/el2-version

[Action]
Description = Refresh Gaokun3 unified kernel images
When = PostTransaction
Exec = /usr/bin/gaokun3-uki sync
""")
        (hook.parent / "05-gaokun3-kernel-remove.hook").write_text("""[Trigger]
Type = Path
Operation = Remove
Target = usr/lib/modules/*/gaokun3-kernel
Target = usr/share/gaokun3/el2-version
Target = usr/share/gaokun3/visor-version

[Action]
Description = Protect the running Gaokun3 kernel and boot entry
When = PreTransaction
Exec = /usr/bin/gaokun3-uki guard-remove-paths
NeedsTargets
AbortOnFail
""")
    if not item["roots"]:
        # An explicit metapackage marker (no runtime payload or headers).
        marker = stage / "usr/share/doc" / item["name"] / "README"
        marker.parent.mkdir(parents=True)
        marker.write_text("Gaokun3 version tracking metapackage.\n")


def deb(item, stage, out, krel):
    control = stage / "DEBIAN"
    control.mkdir()
    ver = item["version"] + "-" + item["release"]
    fields = [f"Package: {item['name']}", f"Version: {ver}", f"Architecture: {item['arch']}",
              "Maintainer: Gaokun3 project <gaokun3@users.noreply.github.com>",
              "Section: misc" if item["role"] in PROVENANCE_ROLES else "Section: kernel",
              "Priority: optional", f"Description: Gaokun3 {item['role']} package"]
    if item["deps"]:
        fields.append("Depends: " + ", ".join(item["deps"]))
    (control / "control").write_text("\n".join(fields) + "\n")
    configs = ["/" + str(p.relative_to(stage)) for p in files_in(stage / "etc")] if (stage / "etc").exists() else []
    if configs:
        (control / "conffiles").write_text("\n".join(configs) + "\n")
    hook = item["hook"]
    if hook:
        if hook == "support":
            (control / "triggers").write_text("interest-noawait gaokun3-uki-refresh\n")
            script = '#!/bin/sh\nset -e\ncase "$1" in\n  configure) ' + UCM_REFRESH + '; dpkg-trigger --no-await gaokun3-uki-refresh ;;\n  triggered) ' + REFRESH + ' ;;\nesac\n'
        elif hook == "visor":
            script = '#!/bin/sh\nset -e\nif [ "$1" = configure ] && [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp install; fi\n'
        else:
            script = '#!/bin/sh\nset -e\nif [ "$1" = configure ]; then dpkg-trigger --no-await gaokun3-uki-refresh; fi\n'
        (control / "postinst").write_text(script)
        (control / "postinst").chmod(0o755)
    if item["role"] in ("kernel", "modules"):
        (control / "prerm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ] || [ "$1" = deconfigure ]; then ' + guard(krel) + '; fi\n')
        (control / "prerm").chmod(0o755)
    if hook == "support":
        (control / "prerm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ]; then ' + UCM_REMOVE + '; fi\n')
        (control / "prerm").chmod(0o755)
    if hook == "el2":
        (control / "prerm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ] || [ "$1" = deconfigure ]; then if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki guard-remove-el2; fi; fi\n')
        (control / "prerm").chmod(0o755)
        (control / "postrm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ] || [ "$1" = purge ]; then if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki remove-el2; fi; fi\n')
        (control / "postrm").chmod(0o755)
    if hook == "visor":
        (control / "prerm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ] || [ "$1" = deconfigure ]; then if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp guard-remove; fi; fi\n')
        (control / "prerm").chmod(0o755)
        (control / "postrm").write_text('#!/bin/sh\nset -e\ncase "$1" in\n  remove) if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp remove; fi ;;\n  purge) if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp purge; fi ;;\nesac\n')
        (control / "postrm").chmod(0o755)
    if hook == "kernel":
        (control / "postrm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ] && [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki remove ' + krel + '; fi\n')
        (control / "postrm").chmod(0o755)
    if item["role"] == "modules":
        (control / "postrm").write_text('#!/bin/sh\nset -e\nif [ "$1" = remove ] || [ "$1" = purge ]; then ' + cleanup_indexes(krel) + '; fi\n')
        (control / "postrm").chmod(0o755)
    pkg = out / f"{item['name']}_{ver}_{item['arch']}.deb"
    run("dpkg-deb", "--root-owner-group", "-Zxz", "--build", stage, pkg)
    shutil.rmtree(control)
    run("dpkg-deb", "-f", pkg, "Package", "Version", "Architecture", "Depends")
    return pkg


def rpm(item, stage, out, krel, work):
    top = work / "rpm"
    for p in ("BUILD", "BUILDROOT", "RPMS", "SOURCES", "SPECS", "SRPMS"):
        (top / p).mkdir(parents=True)
    fields = ["%global debug_package %{nil}", "%global __os_install_post %{nil}", "%global _build_id_links none",
              f"Name: {item['name']}", f"Version: {item['version']}", f"Release: {item['release']}",
              f"Summary: Gaokun3 {item['role']} package",
              "License: See included source provenance" if item["role"] in PROVENANCE_ROLES else "License: GPL-2.0-only",
              f"BuildArch: {item['arch']}", "AutoReqProv: no"]
    fields += ["Requires: " + d for d in item["deps"]]
    fields += ["Provides: " + d for d in item["provides"]]
    fields += ["%description", f"Gaokun3 {item['role']} package.", "%prep", "%build", "%install",
               "mkdir -p %{buildroot}", f"cp -a {shell_quote(stage)}/. %{{buildroot}}/"]
    if item["hook"]:
        if item["hook"] == "visor":
            fields += ["%posttrans", "if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp install; fi"]
        else:
            fields += ["%posttrans", (UCM_REFRESH + "\n" if item["hook"] == "support" else "") + REFRESH]
    if item["role"] in ("kernel", "modules"):
        fields += ["%preun", guard(krel)]
    if item["hook"] == "support":
        fields += ["%preun", 'if [ "$1" = 0 ]; then ' + UCM_REMOVE + '; fi']
    if item["hook"] == "el2":
        fields += ["%preun", 'if [ "$1" = 0 ] && [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki guard-remove-el2; fi']
        fields += ["%postun", 'if [ "$1" = 0 ] && [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki remove-el2; fi']
    if item["hook"] == "visor":
        fields += ["%preun", 'if [ "$1" = 0 ] && [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp guard-remove; fi']
        fields += ["%postun", 'if [ "$1" = 0 ] && [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp remove; fi']
    if item["hook"] == "kernel":
        fields += ["%postun", f'if [ ! -f /usr/lib/modules/{krel}/vmlinuz ] && [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki remove {krel}; fi']
    if item["role"] == "modules":
        fields += ["%postun", cleanup_indexes(krel)]
    fields += ["%files", "%defattr(-,root,root,-)"]
    # Explicit files and links, no ownership of unrelated distro directories.
    for p in files_in(stage):
        path = "/" + str(p.relative_to(stage))
        fields.append(("%config(noreplace) " if path.startswith("/etc/") else "") + '"' + path.replace("%", "%%") + '"')
    spec = top / "SPECS/package.spec"
    spec.write_text("\n".join(fields) + "\n")
    # The data package needs no architecture override; binary payloads are ARM64.
    command = ["rpmbuild", "-bb", "--define", f"_topdir {top}"]
    if item["arch"] == "aarch64":
        command += ["--target", "aarch64"]
    run(*command, spec)
    matches = list((top / "RPMS").rglob("*.rpm"))
    if len(matches) != 1:
        raise RuntimeError(f"Expected one RPM, got {matches}")
    pkg = out / matches[0].name
    shutil.copy2(matches[0], pkg)
    run("rpm", "-qp", "--qf", "%{NAME} %{VERSION}-%{RELEASE} %{ARCH}\n", pkg)
    run("rpm", "-qp", "--requires", pkg)
    return pkg


def arch_package(item, stage, out, krel, work):
    build = work / "arch"
    build.mkdir()
    deps = " ".join(shell_quote(d) for d in item["deps"])
    configs = " ".join(shell_quote(str(p.relative_to(stage))) for p in files_in(stage / "etc")) if (stage / "etc").exists() else ""
    fields = [f"pkgname={shell_quote(item['name'])}", f"pkgver={item['version']}", f"pkgrel={item['release']}",
              f"pkgdesc={shell_quote('Gaokun3 ' + item['role'] + ' package')}", f"arch=('{item['arch']}')",
              "license=('custom:Gaokun3 provenance' )" if item["role"] in PROVENANCE_ROLES else "license=('GPL-2.0-only')",
              f"depends=({deps})", f"backup=({configs})", "options=('!strip' '!debug' '!lto' '!buildflags' '!zipman')"]
    if item["hook"] in ("support", "kernel", "el2", "visor"):
        # Refresh UKIs only in the PostTransaction hook, after all packages
        # are installed. A per-package post_install is too early.
        if item["hook"] == "support":
            script = f"post_install() {{ {UCM_REFRESH}; }}\npost_upgrade() {{ {UCM_REFRESH}; }}\npre_remove() {{ {UCM_REMOVE}; }}\n"
        elif item["hook"] == "el2":
            script = "pre_remove() { if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki guard-remove-el2; fi; }\npost_remove() { if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki remove-el2; fi; }\n"
        elif item["hook"] == "visor":
            script = (
                "post_install() { if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp install; fi; }\n"
                "post_upgrade() { if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp install; fi; }\n"
                "pre_remove() { if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp guard-remove; fi; }\n"
                "post_remove() { if [ -x /usr/libexec/gaokun3/visor-esp ]; then /usr/libexec/gaokun3/visor-esp remove; fi; }\n"
            )
        else:
            script = f"post_remove() {{ if [ -x /usr/bin/gaokun3-uki ]; then /usr/bin/gaokun3-uki remove {krel} || return $?; fi; {cleanup_indexes(krel)}; }}\n"
        (build / "package.install").write_text(script)
        fields += ["install=package.install"]
    fields += ["package() {", f'    cp -a {shell_quote(stage)}/. "$pkgdir"/', "}"]
    (build / "PKGBUILD").write_text("\n".join(fields) + "\n")
    # makepkg is only wrapping prebuilt ARM64 payloads, never compiling on x86.
    conf = build / "makepkg.conf"
    conf.write_text(Path("/etc/makepkg.conf").read_text() + '\nCARCH="aarch64"\nCHOST="aarch64-unknown-linux-gnu"\nPKGEXT=".pkg.tar.zst"\n')
    env = dict(os.environ, PKGDEST=str(out))
    run("makepkg", "--config", conf, "--ignorearch", "--nodeps", "--noconfirm", "--clean", cwd=build, env=env)
    pkg = out / f"{item['name']}-{item['version']}-{item['release']}-{item['arch']}.pkg.tar.zst"
    if not pkg.is_file():
        raise FileNotFoundError(pkg)
    run("bsdtar", "-xOf", pkg, ".PKGINFO")
    return pkg


def verify(pkg, stage, fmt, work):
    dest = work / "unpacked"
    dest.mkdir()
    if fmt == "deb":
        run("dpkg-deb", "-x", pkg, dest)
    elif fmt == "rpm":
        p = subprocess.Popen(["rpm2cpio", str(pkg)], stdout=subprocess.PIPE)
        try:
            run("cpio", "-idm", "--quiet", cwd=dest, stdin=p.stdout)
        finally:
            p.stdout.close()
        if p.wait():
            raise RuntimeError("rpm2cpio failed")
    else:
        run("bsdtar", "-xf", pkg, "-C", dest)
    n = 0
    for p in files_in(stage):
        q = dest / p.relative_to(stage)
        if p.is_symlink():
            if not q.is_symlink() or os.readlink(p) != os.readlink(q):
                raise RuntimeError("Symlink mismatch: " + str(p.relative_to(stage)))
        elif not q.is_file() or digest(p) != digest(q):
            raise RuntimeError("Payload mismatch: " + str(p.relative_to(stage)))
        if not p.is_symlink() and (p.stat().st_mode & 0o111) != (q.stat().st_mode & 0o111):
            raise RuntimeError("Executable mode mismatch: " + str(p.relative_to(stage)))
        n += 1
    expected = {str(p.relative_to(stage)) for p in files_in(stage)}
    actual = {str(p.relative_to(dest)) for p in files_in(dest)}
    unexpected = actual - expected - {".PKGINFO", ".BUILDINFO", ".MTREE", ".INSTALL"}
    if unexpected:
        raise RuntimeError(f"Unexpected extracted files: {sorted(unexpected)[:20]}")
    print(f"Verified by unpacking: {pkg.name}, {n} payload files, {pkg.stat().st_size} bytes")
    return n


def main():
    p = argparse.ArgumentParser()
    p.add_argument("format", choices=["deb", "rpm", "arch"])
    p.add_argument("payload", type=Path)
    p.add_argument("output", type=Path)
    a = p.parse_args()
    payload, out = a.payload.resolve(), a.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    items, krel, fwver = package_plan(a.format, payload)
    if not items:
        raise SystemExit("No payloads found")
    manifest = {"format": a.format, "kernel_release": krel, "kernel_commit": (payload / "kernel.commit").read_text().strip() if krel else None,
                "firmware_version": fwver, "firmware_commit": (payload / "firmware.commit").read_text().strip() if fwver else None,
                "packages": []}
    for item in items:
        with tempfile.TemporaryDirectory(prefix="gaokun3-package-") as tmp:
            work = Path(tmp)
            stage = work / "payload"
            stage_item(item, payload, stage, a.format)
            if a.format == "deb":
                pkg = deb(item, stage, out, krel)
            elif a.format == "rpm":
                pkg = rpm(item, stage, out, krel, work)
            else:
                pkg = arch_package(item, stage, out, krel, work)
            count = verify(pkg, stage, a.format, work)
            manifest["packages"].append(dict(name=item["name"], version=item["version"] + "-" + item["release"],
                                             role=item["role"], architecture=item["arch"], file=pkg.name, sha256=digest(pkg),
                                             size=pkg.stat().st_size, files=count, install=item["role"] not in OPTIONAL_ROLES))
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (out / "SHA256SUMS").write_text("".join(f"{x['sha256']}  {x['file']}\n" for x in manifest["packages"]))
    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
