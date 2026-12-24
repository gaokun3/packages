#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd -- "$(dirname -- "$0")" && pwd)"
. "$HERE/versions.env"
. "$HERE/boot.env"
KERNEL_REVISION="${PLATFORM_KERNEL_REVISION:-$KERNEL_REVISION}"
[[ "$KERNEL_REVISION" =~ ^[1-9][0-9]*$ ]]
mode="${1:-all}"
out="$(realpath -m "${2:-$HERE/../out/platform-payload}")"
work="$(realpath -m "${PLATFORM_WORK:-$HERE/../out/platform-work}")"
[[ "$out" != / && "$work" != / && "$out" != "$work" ]]
mkdir -p "$out" "$work"
checkout() {
    local url="$1" sha="$2" dest="$3"
    [[ "$sha" =~ ^[0-9a-f]{40}$ ]]
    if [[ ! -d "$dest/.git" ]]; then
        mkdir -p "$dest"
        git -C "$dest" init -q
    fi
    if [[ -n "$(git -C "$dest" status --porcelain --untracked-files=normal)" ]]; then
        echo "Refusing to overwrite dirty checkout: $dest" >&2; exit 1
    fi
    git -C "$dest" fetch --depth=1 "$url" "$sha"
    git -C "$dest" checkout --detach FETCH_HEAD
    test "$(git -C "$dest" rev-parse HEAD)" = "$sha"
}
build_kernel() {
    [[ "$(uname -m)" = aarch64 ]] || { echo "Native ARM64 build required (headers include native Kbuild tools)" >&2; exit 1; }
    local src="$work/linux"
    checkout "$KERNEL_REPO" "$KERNEL_COMMIT" "$src"
    export ARCH=arm64 CC=gcc HOSTCC=gcc
    unset CROSS_COMPILE KCONFIG_CONFIG
    make -C "$src" "$KERNEL_DEFCONFIG"
    "$src/scripts/config" --file "$src/.config" --set-str LOCALVERSION "-gaokun3-$KERNEL_REVISION" --disable LOCALVERSION_AUTO
    make -C "$src" LOCALVERSION= olddefconfig
    make -C "$src" LOCALVERSION= -j"${JOBS:-$(nproc)}" Image modules "$KERNEL_DTB" "$KERNEL_DTB_EL2"
    local kver
    kver="$(make -s -C "$src" LOCALVERSION= kernelrelease)"
    [[ "$kver" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?-gaokun3-[0-9]+$ ]]
    rm -rf "$out/kernel-core" "$out/kernel-modules" "$out/kernel-devel" "$work/modules"
    local core="$out/kernel-core/usr/lib/modules/$kver" mods="$out/kernel-modules/usr/lib/modules" hdr="$out/kernel-devel/usr/src/linux-headers-$kver"
    install -Dm0644 "$src/arch/arm64/boot/Image" "$core/vmlinuz"
    install -Dm0644 "$src/arch/arm64/boot/dts/$KERNEL_DTB" "$core/dtb/$KERNEL_DTB"
    install -Dm0644 "$src/arch/arm64/boot/dts/$KERNEL_DTB_EL2" "$core/dtb/$KERNEL_DTB_EL2"
    install -Dm0644 "$src/System.map" "$core/System.map"
    install -Dm0644 "$src/.config" "$core/config"
    printf '%s\n' "$KERNEL_COMMIT" > "$core/gaokun3-kernel"
    make -C "$src" LOCALVERSION= INSTALL_MOD_PATH="$work/modules" INSTALL_MOD_STRIP=1 DEPMOD=true modules_install
    mkdir -p "$mods"
    mv "$work/modules/lib/modules/$kver" "$mods/"
    rm -f "$mods/$kver/build" "$mods/$kver/source"
    # Derived indexes must be generated on the target, not owned by the package.
    rm -f "$mods/$kver"/modules.{alias,alias.bin,dep,dep.bin,devname,softdep,symbols,symbols.bin,builtin.bin,builtin.alias.bin,weakdep}
    test -n "$(find "$mods/$kver/kernel" -type f -name '*.ko*' -print -quit)"
    mkdir -p "$hdr"
    (cd "$src"; srctree=. SRCARCH=arm64 CC=gcc HOSTCC=gcc MAKE=make sh scripts/package/install-extmod-build "$hdr")
    install -m0644 "$src/.config" "$hdr/.config"
    mkdir -p "$out/kernel-devel/usr/lib/modules/$kver"
    ln -s "/usr/src/linux-headers-$kver" "$out/kernel-devel/usr/lib/modules/$kver/build"
    # Smoke-test the prepared build directory; never ship the smoke-test module.
    mkdir -p "$work/extmod"
    printf '#include <linux/module.h>\nstatic int __init smoke(void) { return 0; }\nstatic void __exit leave(void) {}\nmodule_init(smoke); module_exit(leave); MODULE_LICENSE("GPL"); MODULE_DESCRIPTION("Gaokun3 external module build smoke test");\n' > "$work/extmod/smoke.c"
    printf 'obj-m := smoke.o\n' > "$work/extmod/Makefile"
    make -C "$hdr" ARCH=arm64 M="$work/extmod" modules
    test -s "$work/extmod/smoke.ko"
    printf '%s\n' "$kver" > "$out/kernel.release"
    printf '%s\n' "$KERNEL_COMMIT" > "$out/kernel.commit"
    echo "Built runtime and external-module headers: $kver"
}
build_firmware() {
    local src="$work/firmware" dest="$out/firmware"
    checkout "$FIRMWARE_REPO" "$FIRMWARE_COMMIT" "$src"
    (cd "$src/firmware"; sha256sum -c SHA256SUMS)
    (cd "$src/companion"; sha256sum -c SHA256SUMS)
    rm -rf "$dest"
    local fw="$dest/usr/lib/firmware"
    mkdir -p "$fw/updates/qcom" "$fw/qcom" "$dest/usr/share/gaokun3"
    # Generic files go in the kernel's higher-priority updates directory,
    # not over paths owned by linux-firmware or distribution firmware packages.
    cp -a "$src/firmware/ath11k" "$src/firmware/qca" "$fw/updates/"
    cp -a "$src/firmware/qcom/a660_sqe.fw" "$src/firmware/qcom/a660_gmu.bin" "$fw/updates/qcom/"
    cp -a "$src/firmware/qcom/sc8280xp" "$fw/qcom/"
    cp -a "$src/firmware/fingerpr.mbn" "$src/firmware/gaokun3-goodix-cfg.bin" "$fw/"
    cp -a "$src/companion/hexagonrpcd-root" "$dest/usr/share/gaokun3/"
    install -Dm0644 "$src/README.md" "$dest/usr/share/doc/gaokun3-firmware/README.md"
    install -Dm0644 "$src/firmware/README.md" "$dest/usr/share/doc/gaokun3-firmware/PROVENANCE.md"
    install -Dm0644 "$src/firmware/SHA256SUMS" "$dest/usr/share/doc/gaokun3-firmware/SOURCE-SHA256SUMS"
    printf '%s-%s\n' "$(cat "$src/VERSION")" "$FIRMWARE_REVISION" > "$dest/usr/share/gaokun3/firmware-version"
    printf '%s\n' "$(cat "$src/VERSION")" > "$out/firmware.version"
    printf '%s\n' "$FIRMWARE_COMMIT" > "$out/firmware.commit"
}
build_support() {
    local d="$out/support" b="$HERE/board"
    rm -rf "$d"
    install -Dm0644 "$HERE/boot.env" "$d/usr/share/gaokun3/boot.env"
    install -Dm0755 "$HERE/uki/gaokun3-uki" "$d/usr/bin/gaokun3-uki"
    install -Dm0755 "$HERE/uki/90-gaokun3-uki.install" "$d/usr/lib/gaokun3/90-gaokun3-uki.install"
    install -Dm0755 "$HERE/uki/el2-esp" "$d/usr/libexec/gaokun3/el2-esp"
    install -Dm0755 "$HERE/uki/visor-esp" "$d/usr/libexec/gaokun3/visor-esp"
    install -Dm0644 "$b/dracut/90-gaokun3.conf" "$d/etc/dracut.conf.d/90-gaokun3.conf"
    install -Dm0644 "$b/fingerprint/10-gaokun.conf" "$d/etc/systemd/system/fprintd.service.d/10-gaokun.conf"
    install -Dm0644 "$b/network/10-gaokun3-wifi-mac.conf" "$d/etc/NetworkManager/conf.d/10-gaokun3-wifi-mac.conf"
    install -Dm0644 "$b/camera/configuration.yaml" "$d/etc/libcamera/configuration.yaml"
    install -Dm0644 "$b/vaapi/90-gaokun3-vaapi.conf" "$d/etc/environment.d/90-gaokun3-vaapi.conf"
    install -Dm0644 "$b/vaapi/gaokun3-vaapi.sh" "$d/etc/profile.d/gaokun3-vaapi.sh"
    install -Dm0644 "$b/systemd/50-gaokun3.preset" "$d/usr/lib/systemd/system-preset/50-gaokun3.preset"
    install -Dm0755 "$b/bluetooth/patch-nvm-bdaddr.py" "$d/usr/libexec/gaokun3/patch-nvm-bdaddr.py"
    install -Dm0644 "$b/bluetooth/patch-nvm-bdaddr.service" "$d/etc/systemd/system/patch-nvm-bdaddr.service"
    cp -a "$b/modules/." "$d/etc/"
    install -Dm0644 "$b/audio/51-gaokun-audio.conf" "$d/etc/wireplumber/wireplumber.conf.d/51-gaokun-audio.conf"
    for f in HUAWEI-Gaokun3.conf HUAWEI-Gaokun3-HiFi.conf; do
        install -Dm0644 "$b/audio/$f" "$d/usr/share/alsa/ucm2/Qualcomm/sc8280xp/$f"
    done
    # Register the real card-specific alias without replacing distro UCM files.
    install -Dm0755 "$HERE/uki/ucm-alias" "$d/usr/libexec/gaokun3/ucm-alias"
    install -Dm0644 "$HERE/uki/90-gaokun3-ucm.rules" "$d/usr/lib/udev/rules.d/90-gaokun3-ucm.rules"
    install -Dm0644 "$HERE/uki/gaokun3-ucm.service" "$d/usr/lib/systemd/system/gaokun3-ucm.service"
    install -Dm0644 "$HERE/uki/gaokun3-ucm@.service" "$d/usr/lib/systemd/system/gaokun3-ucm@.service"
    mkdir -p "$d/usr/lib/systemd/system/multi-user.target.wants"
    ln -s ../gaokun3-ucm.service "$d/usr/lib/systemd/system/multi-user.target.wants/gaokun3-ucm.service"
    install -Dm0644 "$b/audio/sc8280xp.conf" "$d/usr/share/gaokun3/ucm2/sc8280xp.conf"
    install -Dm0644 "$HERE/README.md" "$d/usr/share/doc/gaokun3-support/README.md"
    printf '%s-%s\n' "$SUPPORT_VERSION" "$SUPPORT_REVISION" > "$d/usr/share/gaokun3/support-version"
    build_el2
    build_visor
    build_plymouth_theme
}
build_plymouth_theme() {
    local d="$out/plymouth-theme" src="$HERE/board/plymouth"
    local theme="$d/usr/share/plymouth/themes/gaokun3"
    rm -rf "$d"
    install -d "$theme"
    install -m0644 "$src/gaokun3.plymouth" "$src/gaokun3.script" "$src/"*.png "$theme/"
    install -Dm0644 "$src/PROVENANCE.md" "$d/usr/share/doc/gaokun3-plymouth-theme/PROVENANCE.md"
}
fetch_pinned() {
    local url="$1" expected="$2" dest="$3"
    [[ "$expected" =~ ^[0-9a-f]{64}$ ]]
    if [[ ! -f "$dest" ]] || [[ "$(sha256sum "$dest" | cut -d' ' -f1)" != "$expected" ]]; then
        mkdir -p "$(dirname "$dest")"
        curl -fsSL --retry 3 --retry-delay 2 -o "$dest.tmp" "$url"
        mv -f "$dest.tmp" "$dest"
    fi
    printf '%s  %s\n' "$expected" "$dest" | sha256sum -c -
}
build_el2() {
    local d="$out/el2" cache="$work/el2-cache"
    (cd "$HERE/el2"; sha256sum -c SHA256SUMS)
    fetch_pinned "$SLBOUNCE_URL" "$SLBOUNCE_SHA256" "$cache/slbounceaa64.efi"
    fetch_pinned "$QEBSPIL_URL" "$QEBSPIL_SHA256" "$cache/qebspilaa64.efi"
    rm -rf "$d"
    install -Dm0644 "$cache/slbounceaa64.efi" "$d/usr/lib/gaokun3/el2/slbounceaa64.efi"
    install -Dm0644 "$cache/qebspilaa64.efi" "$d/usr/lib/gaokun3/el2/qebspilaa64.efi"
    install -Dm0644 "$HERE/el2/tcblaunch.exe" "$d/usr/lib/gaokun3/el2/tcblaunch.exe"
    install -Dm0644 "$HERE/el2/PROVENANCE.md" "$d/usr/share/doc/gaokun3-el2/PROVENANCE.md"
    install -Dm0644 "$HERE/el2/SHA256SUMS" "$d/usr/share/doc/gaokun3-el2/SOURCE-SHA256SUMS"
    mkdir -p "$d/usr/share/gaokun3"
    printf '%s-%s\n' "$SUPPORT_VERSION" "$SUPPORT_REVISION" > "$d/usr/share/gaokun3/el2-version"
}
build_visor() {
    local d="$out/visor" cache="$work/visor-cache"
    fetch_pinned "$VISOR_EFI_URL" "$VISOR_EFI_SHA256" "$cache/visor_aa64.efi"
    fetch_pinned "$VISOR_ASSETS_URL" "$VISOR_ASSETS_SHA256" "$cache/visor-esp-assets.tar"
    rm -rf "$d"
    install -Dm0644 "$cache/visor_aa64.efi" "$d/usr/lib/gaokun3/visor/visor_aa64.efi"
    install -Dm0644 "$HERE/visor/boot.conf" "$d/usr/lib/gaokun3/visor/boot.conf"
    mkdir -p "$d/usr/lib/gaokun3/visor/assets"
    tar --no-same-owner -xf "$cache/visor-esp-assets.tar" -C "$d/usr/lib/gaokun3/visor/assets"
    test -s "$d/usr/lib/gaokun3/visor/assets/logo.png"
    test -s "$d/usr/lib/gaokun3/visor/assets/icons/ubuntu.png"
    install -Dm0644 "$HERE/visor/PROVENANCE.md" "$d/usr/share/doc/gaokun3-visor/PROVENANCE.md"
    mkdir -p "$d/usr/share/gaokun3"
    printf '%s-%s\n' "$SUPPORT_VERSION" "$SUPPORT_REVISION" > "$d/usr/share/gaokun3/visor-version"
}
case "$mode" in
    kernel) build_kernel ;;
    firmware) build_firmware ;;
    support) build_support ;;
    data) build_firmware; build_support ;;
    all) build_kernel; build_firmware; build_support ;;
    *) echo "Usage: $0 {kernel|firmware|support|data|all} [payload-dir]" >&2; exit 2 ;;
esac
