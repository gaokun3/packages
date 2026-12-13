#!/usr/bin/env bash
set -euo pipefail
img="$(realpath "$1")"
distro="$2"
manifest="$(realpath "$3")"
kver="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["kernel_release"])' "$manifest")"
[[ "$kver" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?-gaokun3-[0-9]+$ ]]
mnt="$(mktemp -d)"
loop=""
cleanup() {
    if [[ "$distro" == arch ]]; then umount "$mnt/root/dev" 2>/dev/null || true; fi
    umount "$mnt/esp" 2>/dev/null || true
    umount "$mnt/root" 2>/dev/null || true
    if [[ -n "$loop" ]]; then losetup -d "$loop" || true; fi
    rmdir "$mnt/esp" "$mnt/root" "$mnt" 2>/dev/null || true
}
trap cleanup EXIT
mkdir "$mnt/root" "$mnt/esp"
loop="$(losetup --show -fPr "$img")"
udevadm settle || true
for i in $(seq 1 20); do
    [[ -b "${loop}p1" && -b "${loop}p2" ]] && break
    sleep 0.2
done
mount -o ro,noload "${loop}p2" "$mnt/root"
mount -o ro "${loop}p1" "$mnt/esp"
root="$mnt/root"
test -s "$root/usr/lib/modules/$kver/vmlinuz"
test -s "$root/usr/lib/modules/$kver/modules.dep"
test -s "$root/usr/lib/modules/$kver/dtb/qcom/sc8280xp-huawei-gaokun3.dtb"
test -s "$root/usr/lib/modules/$kver/dtb/qcom/sc8280xp-huawei-gaokun3-el2.dtb"
test ! -e "$root/usr/share/gaokun3/el2-version"
test ! -e "$mnt/esp/EFI/Linux/$distro-$kver-el2.efi"
test ! -e "$mnt/esp/EFI/systemd/drivers/slbounceaa64.efi"
test ! -e "$mnt/esp/tcblaunch.exe"
test -s "$root/usr/share/gaokun3/firmware-version"
test -s "$root/usr/share/gaokun3/support-version"
test -s "$root/usr/lib/firmware/updates/ath11k/WCN6855/hw2.0/board-2.bin"
test ! -e "$root/usr/src/linux-headers-$kver"
test ! -L "$root/usr/lib/modules/$kver/build"
test -s "$mnt/esp/EFI/Linux/$distro-$kver.efi"
sections="$(objdump -h "$mnt/esp/EFI/Linux/$distro-$kver.efi")"
printf '%s\n' "$sections"
for section in .linux .initrd .dtb .cmdline .uname; do
    grep -Fq " $section " <<<"$sections"
done
case "$distro" in
    ubuntu|debian) chroot "$root" dpkg-query -W "linux-image-$kver" "linux-modules-$kver" linux-gaokun3 firmware-gaokun3 gaokun3-support ;;
    fedora) chroot "$root" rpm -q kernel-gaokun3 kernel-gaokun3-core kernel-gaokun3-modules gaokun3-firmware gaokun3-support ;;
    arch)
        # Read the local database without opening signed sync databases before first boot.
        # The on-disk /dev directory is empty in this read-only inspection chroot.
        mount --bind /dev "$root/dev"
        mount --make-private "$root/dev"
        chroot "$root" pacman --config /dev/null -Q linux-gaokun3 "linux-gaokun3-runtime-${kver/-gaokun3-/-}" linux-firmware-gaokun3 gaokun3-support
        ;;
esac
echo "Verified package database, runtime files, no headers and UKI sections for $distro $kver"
