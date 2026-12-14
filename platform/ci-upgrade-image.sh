#!/usr/bin/env bash
# Run only on the disposable CI image; never on an installed user's system.
set -euo pipefail
here="$(cd -- "$(dirname -- "$0")" && pwd)"
. "$here/boot.env"
img="$(realpath "$1")"
distro="$2"
manifest="$(realpath "$3")"
fixtures="$(realpath "$4")"
old="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["kernel_release"])' "$manifest")"
new="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["kernel_release"])' "$fixtures/kernel/manifest.json")"
[[ "$old" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?-gaokun3-[0-9]+$ ]]
[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?-gaokun3-[0-9]+$ ]]
[[ "$new" != "$old" && "${new%-*}" = "${old%-*}" ]]
[[ "${new##*-}" -eq "$((${old##*-} + 1))" ]]
mnt="$(mktemp -d)"
loop=""
cleanup() {
    set +e
    for p in dev/pts dev proc sys run boot/efi; do umount "$mnt/$p" 2>/dev/null || true; done
    umount "$mnt" 2>/dev/null || true
    [[ -z "$loop" ]] || losetup -d "$loop"
    rmdir "$mnt" 2>/dev/null || true
}
trap cleanup EXIT
loop="$(losetup --show -fP "$img")"
udevadm settle || true
for _ in {1..20}; do
    [[ -b "${loop}p1" && -b "${loop}p2" ]] && break
    sleep 0.2
done
mount "${loop}p2" "$mnt"
mount "${loop}p1" "$mnt/boot/efi"
mount --bind /dev "$mnt/dev"
mount --make-private "$mnt/dev"
mount --bind /dev/pts "$mnt/dev/pts"
mount --make-private "$mnt/dev/pts"
mount -t proc proc "$mnt/proc"
mount -t sysfs sys "$mnt/sys"
mount -t tmpfs tmpfs "$mnt/run"
tmp="$mnt/tmp/gaokun3-upgrade-test"
mkdir -p "$tmp"
chmod 755 "$tmp"
machine_id="$(systemd-id128 new)"
run() { chroot "$mnt" /usr/bin/env -u GAOKUN3_UKI_DEFER LC_ALL=C MACHINE_ID="$machine_id" DEBIAN_FRONTEND=noninteractive "$@"; }
# Use the installed client and its shipped trust policy on this disposable image.
# The live channel can lag a candidate. Reinstall only an identical tracking
# version so that a newer or older public kernel never replaces the test input.
if [[ -e "$mnt/etc/resolv.conf" || -L "$mnt/etc/resolv.conf" ]]; then
    mv "$mnt/etc/resolv.conf" "$tmp/resolv.conf"
fi
if [[ -s /run/systemd/resolve/resolv.conf ]]; then
    cp /run/systemd/resolve/resolv.conf "$mnt/etc/resolv.conf"
else
    cp /etc/resolv.conf "$mnt/etc/resolv.conf"
fi
case "$distro" in
    ubuntu|debian)
        apt_opts=(-o Dir::Etc::sourcelist=/etc/apt/sources.list.d/gaokun3.list -o Dir::Etc::sourceparts=- -o APT::Update::Error-Mode=any)
        run apt-get "${apt_opts[@]}" update
        test -z "$(run apt-mark showhold | grep -E '^(hexagonrpcd|libssc2|libfprint-2-2|iio-sensor-proxy|libspa-0.2-libcamera)$' || true)"
        run apt-get "${apt_opts[@]}" install -y --no-install-recommends --reinstall gaokun3-userspace gaokun3-sensors-config libssc2 libfprint-2-2 libspa-0.2-libcamera
        run apt-get check
        available="$(run apt-cache "${apt_opts[@]}" madison linux-gaokun3 | awk 'NR==1 {print $3}')"
        installed="$(run dpkg-query -W -f='${Version}' linux-gaokun3)"
        if [[ "$available" == "$installed" ]]; then
            run apt-get "${apt_opts[@]}" install -y --no-install-recommends --reinstall "linux-gaokun3=$installed"
        fi
        ;;
    fedora)
        dnf_opts=(-y --repo=gaokun3 --setopt=gaokun3.skip_if_unavailable=False)
        run dnf5 "${dnf_opts[@]}" --refresh reinstall gaokun3-userspace gaokun3-sensors-config libssc libfprint pipewire-plugin-libcamera
        available="$(run dnf5 "${dnf_opts[@]}" --refresh repoquery --available --queryformat '%{version}-%{release}' kernel-gaokun3)"
        installed="$(run rpm -q --qf '%{VERSION}-%{RELEASE}' kernel-gaokun3)"
        if [[ "$available" == "$installed" ]]; then
            run dnf5 "${dnf_opts[@]}" reinstall "kernel-gaokun3-$installed.aarch64"
        fi
        ;;
    arch)
        unit="$mnt/etc/systemd/system/gaokun3-pacman-init.service"
        test -L "$mnt/etc/systemd/system/multi-user.target.wants/gaokun3-pacman-init.service"
        if [[ -n "$(find "$mnt/etc/pacman.d/gnupg" -mindepth 1 -print -quit)" ]]; then
            echo "The image already contains Pacman keyring state before first boot" >&2
            exit 1
        fi
        fingerprint="$(sed -n 's|^ExecStart=/usr/lib/gaokun3/pacman-init ||p' "$unit")"
        [[ "$fingerprint" =~ ^[0-9A-F]{40}$ ]]
        run /usr/lib/gaokun3/pacman-init "$fingerprint"
        test -f "$mnt/etc/pacman.d/gnupg/gaokun3-ready"
        # Refresh only the signed project database, leaving distro databases as built.
        printf '[options]\nArchitecture = aarch64\n' > "$tmp/project.conf"
        awk '/^\[gaokun3\]$/{active=1;print;next} /^\[/{active=0} active' "$mnt/etc/pacman.conf" >> "$tmp/project.conf"
        run pacman --config /tmp/gaokun3-upgrade-test/project.conf -Sy --noconfirm
        run pacman -S --noconfirm gaokun3/gaokun3-userspace gaokun3/gaokun3-sensors-config gaokun3/libssc gaokun3/libfprint gaokun3/pipewire-libcamera
        available="$(run pacman -Sl gaokun3 | awk '$2=="linux-gaokun3" {print $3}')"
        installed="$(run pacman -Q linux-gaokun3 | awk '{print $2}')"
        if [[ "$available" == "$installed" ]]; then
            run pacman -S --noconfirm gaokun3/linux-gaokun3
        fi
        run gpgconf --homedir /etc/pacman.d/gnupg --kill all
        ;;
    *) exit 2 ;;
esac
[[ -n "$available" && -n "$installed" ]]
# The empty registry marker is deliberately shipped as a zero-byte file.
test -f "$mnt/usr/share/gaokun3/hexagonrpcd-root/sensors/registry/registry"
test -s "$mnt/usr/lib/udev/rules.d/99-gaokun3-sensors.rules"
echo "PASS: $distro signed userspace and sensor reinstall"
echo "PASS: $distro signed platform repository, online=$available installed=$installed"
rm "$mnt/etc/resolv.conf"
if [[ -e "$tmp/resolv.conf" || -L "$tmp/resolv.conf" ]]; then
    mv "$tmp/resolv.conf" "$mnt/etc/resolv.conf"
fi

if [[ "$distro" = arch ]]; then
    awk '/^[[:space:]]*LocalFileSigLevel[[:space:]]*=/ {next} {print} /^\[options\]$/ {print "LocalFileSigLevel = Never"}' "$mnt/etc/pacman.conf" > "$tmp/pacman-local.conf"
fi
select_packages() {
    python3 - "$1" "$2" <<'PY'
import hashlib, json, sys
from pathlib import Path
base = Path(sys.argv[1])
m = json.loads((base/"manifest.json").read_text())
roles = set(sys.argv[2].split(","))
selected = set()
for p in m["packages"]:
    if p["role"] not in roles:
        continue
    assert p["role"] not in selected
    if p["role"] in ("el2", "visor"):
        assert p["install"] is False
    else:
        assert p["install"] is True
    f = base / p["file"]
    assert f.name == p["file"] and f.is_file() and not f.is_symlink()
    assert f.stat().st_size == p["size"] and hashlib.sha256(f.read_bytes()).hexdigest() == p["sha256"]
    selected.add(p["role"])
    print(f)
assert selected == roles, (selected, roles)
PY
}
install_selected() {
    local dir="$1" roles="$2" operation="${3:-install}" selected src
    local -a files=()
    selected="$(select_packages "$dir" "$roles")"
    while IFS= read -r src; do
        install -m0644 "$src" "$tmp/$(basename "$src")"
        files+=("/tmp/gaokun3-upgrade-test/$(basename "$src")")
    done <<< "$selected"
    case "$distro" in
        ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- install -y --no-install-recommends --allow-downgrades "${files[@]}" ;;
        fedora) run dnf5 --disable-repo="*" -y --setopt=install_weak_deps=False --setopt=installonly_limit=3 "$operation" "${files[@]}" ;;
        arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -U --noconfirm "${files[@]}" ;;
        *) exit 2 ;;
    esac
}
verify_boot() {
    local uki="$1" dtb="$2" want_cmdline="${3:-$expected_cmdline}" size offset
    test "$(cat "$mnt/etc/kernel/cmdline")" = "$expected_cmdline"
    # Read the PE sections directly. Never rewrite the UKI being tested.
    read -r size offset < <(objdump -h "$uki" | awk '$2 == ".cmdline" {print $3, $6}')
    test "$(dd if="$uki" bs=1 skip="$((16#$offset))" count="$((16#$size))" status=none | tr -d '\0')" = "$want_cmdline"
    offset="$(objdump -h "$uki" | awk '$2 == ".dtb" {print $6}')"
    cmp -n "$(stat -c %s "$dtb")" "$dtb" "$uki" 0 "$((16#$offset))"
}
verify_kernel() {
    local kver="$1" dir="$mnt/usr/lib/modules/$1" uki="$mnt/boot/efi/EFI/Linux/$distro-$1.efi"
    test -s "$dir/vmlinuz"
    test -d "$dir/kernel"
    test -s "$dir/modules.dep"
    test -s "$dir/dtb/$KERNEL_DTB"
    test -s "$uki"
    test -s "$mnt/var/lib/gaokun3/uki/$kver.sha256"
    test ! -e "$mnt/usr/src/linux-headers-$kver"
    test ! -L "$dir/build"
    local sections
    sections="$(objdump -h "$uki")"
    for section in .linux .initrd .dtb .cmdline .uname; do grep -Fq " $section " <<<"$sections"; done
    verify_boot "$uki" "$dir/dtb/$KERNEL_DTB"
}
hashfile() { sha256sum "$1" | cut -d' ' -f1; }
expected_cmdline="$(cat "$mnt/etc/kernel/cmdline")"
verify_kernel "$old"
# Simulate a user replacing the board defaults on the disposable image while
# keeping arm64.nopauth (which EL1 keeps and EL2 strips for hardware PAC).
expected_cmdline="${expected_cmdline%% *} rw arm64.nopauth gaokun3.ci=manual"
expected_el2_cmdline="${expected_cmdline/ arm64.nopauth/}"
printf '%s\n' "$expected_cmdline" > "$mnt/etc/kernel/cmdline"
run gaokun3-uki sync
verify_kernel "$old"
old_uki="$mnt/boot/efi/EFI/Linux/$distro-$old.efi"
old_hash="$(hashfile "$old_uki")"
fw_before="$(cat "$mnt/usr/share/gaokun3/firmware-version")"
support_before="$(cat "$mnt/usr/share/gaokun3/support-version")"
roles=kernel,tracking
[[ "$distro" = arch ]] || roles=kernel,modules,tracking
echo "==> Kernel-only native upgrade $old -> $new"
install_selected "$fixtures/kernel" "$roles"
verify_kernel "$old"
verify_kernel "$new"
test "$old_hash" = "$(hashfile "$old_uki")"
test "$fw_before" = "$(cat "$mnt/usr/share/gaokun3/firmware-version")"
test "$support_before" = "$(cat "$mnt/usr/share/gaokun3/support-version")"
old_stamp="$(cat "$mnt/var/lib/gaokun3/uki/$old.sha256")"
new_stamp="$(cat "$mnt/var/lib/gaokun3/uki/$new.sha256")"
echo "==> Firmware-only native upgrade"
install_selected "$fixtures/firmware" firmware
verify_kernel "$old"
verify_kernel "$new"
test "$fw_before" != "$(cat "$mnt/usr/share/gaokun3/firmware-version")"
test "$old_stamp" != "$(cat "$mnt/var/lib/gaokun3/uki/$old.sha256")"
test "$new_stamp" != "$(cat "$mnt/var/lib/gaokun3/uki/$new.sha256")"
test "$support_before" = "$(cat "$mnt/usr/share/gaokun3/support-version")"
echo "==> Firmware-only downgrade to the original version"
install_selected "$(dirname "$manifest")" firmware downgrade
verify_kernel "$old"
verify_kernel "$new"
test "$fw_before" = "$(cat "$mnt/usr/share/gaokun3/firmware-version")"
test "$old_stamp" = "$(cat "$mnt/var/lib/gaokun3/uki/$old.sha256")"
test "$new_stamp" = "$(cat "$mnt/var/lib/gaokun3/uki/$new.sha256")"
test "$support_before" = "$(cat "$mnt/usr/share/gaokun3/support-version")"
# Failure before generation must not damage the known-good entry.
dtb="$mnt/usr/lib/modules/$old/dtb/$KERNEL_DTB"
old_hash="$(hashfile "$old_uki")"
mv "$dtb" "$dtb.ci-hidden"
if run gaokun3-uki rebuild; then
    mv "$dtb.ci-hidden" "$dtb"; echo "Expected missing DTB failure" >&2; exit 1
fi
mv "$dtb.ci-hidden" "$dtb"
test "$old_hash" = "$(hashfile "$old_uki")"
echo "==> Remove only the validation kernel and its tracking package"
case "$distro" in
    ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- remove -y linux-gaokun3 "linux-image-$new" "linux-modules-$new" ;;
    fedora)
        evr="$(python3 -c 'import json,sys; print(next(p["version"] for p in json.load(open(sys.argv[1]))["packages"] if p["role"]=="kernel"))' "$fixtures/kernel/manifest.json")"
        run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove kernel-gaokun3 "kernel-gaokun3-core-$evr.aarch64" "kernel-gaokun3-modules-$evr.aarch64"
        ;;
    arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm linux-gaokun3 "linux-gaokun3-runtime-${new/-gaokun3-/-}" ;;
esac
verify_kernel "$old"
test ! -e "$mnt/usr/lib/modules/$new/vmlinuz"
for index in alias alias.bin builtin.alias.bin builtin.bin dep dep.bin devname softdep symbols symbols.bin weakdep; do
    test ! -e "$mnt/usr/lib/modules/$new/modules.$index"
done
test ! -e "$mnt/boot/efi/EFI/Linux/$distro-$new.efi"
test ! -e "$mnt/var/lib/gaokun3/uki/$new.sha256"
# Restore tracking after the removal checks.
install_selected "$(dirname "$manifest")" tracking
verify_kernel "$old"

echo "==> Optional gaokun3-el2 install, dual-UKI upgrade, and zero-residue removal"
el1_hash_before="$(hashfile "$old_uki")"
loader_hash_before="$(hashfile "$mnt/boot/efi/loader/loader.conf")"
# A previous kernel without an EL2 DTB must keep its working EL1 entry.
old_el2_dtb="$mnt/usr/lib/modules/$old/dtb/$KERNEL_DTB_EL2"
mv "$old_el2_dtb" "$old_el2_dtb.ci-hidden"
install_selected "$(dirname "$manifest")" el2
test ! -e "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"
test "$el1_hash_before" = "$(hashfile "$old_uki")"
mv "$old_el2_dtb.ci-hidden" "$old_el2_dtb"
run gaokun3-uki sync
test "$el1_hash_before" = "$(hashfile "$old_uki")"
test "$loader_hash_before" = "$(hashfile "$mnt/boot/efi/loader/loader.conf")"
test -s "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"
verify_boot "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi" "$old_el2_dtb" "$expected_el2_cmdline"
test -s "$mnt/var/lib/gaokun3/uki/$old-el2.sha256"
test -s "$mnt/var/lib/gaokun3/el2/ledger.json"
for f in EFI/systemd/drivers/slbounceaa64.efi EFI/systemd/drivers/qebspilaa64.efi tcblaunch.exe \
         firmware/qcom/sc8280xp/HUAWEI/gaokun3/qcadsp8280.mbn \
         firmware/qcom/sc8280xp/HUAWEI/gaokun3/qccdsp8280.mbn \
         firmware/qcom/sc8280xp/HUAWEI/gaokun3/qcslpi8280.mbn; do
    test -s "$mnt/boot/efi/$f"
done

# Upgrading the kernel while gaokun3-el2 is installed must generate the new EL2 UKI too.
install_selected "$fixtures/kernel" "$roles"
verify_kernel "$new"
test -s "$mnt/boot/efi/EFI/Linux/$distro-$new-el2.efi"
verify_boot "$mnt/boot/efi/EFI/Linux/$distro-$new-el2.efi" "$mnt/usr/lib/modules/$new/dtb/$KERNEL_DTB_EL2" "$expected_el2_cmdline"
test -s "$mnt/var/lib/gaokun3/uki/$new-el2.sha256"

# Downgrade tracking back to $old first so removing $new keeps gaokun3-el2 satisfied,
# then verify removing $new cleans up its EL2 UKI while keeping $old's EL2 UKI intact.
install_selected "$(dirname "$manifest")" tracking downgrade
case "$distro" in
    ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- remove -y "linux-image-$new" "linux-modules-$new" ;;
    fedora)
        evr="$(python3 -c 'import json,sys; print(next(p["version"] for p in json.load(open(sys.argv[1]))["packages"] if p["role"]=="kernel"))' "$fixtures/kernel/manifest.json")"
        run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove "kernel-gaokun3-core-$evr.aarch64" "kernel-gaokun3-modules-$evr.aarch64"
        ;;
    arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm "linux-gaokun3-runtime-${new/-gaokun3-/-}" ;;
esac
test ! -e "$mnt/boot/efi/EFI/Linux/$distro-$new-el2.efi"
test ! -e "$mnt/var/lib/gaokun3/uki/$new-el2.sha256"
test -s "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"

# Uninstalling gaokun3-el2 must leave zero residue on ESP and preserve the EL1 boot entry.
case "$distro" in
    ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- purge -y gaokun3-el2 ;;
    fedora) run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove gaokun3-el2 ;;
    arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm gaokun3-el2 ;;
esac
test ! -e "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"
test ! -e "$mnt/var/lib/gaokun3/uki/$old-el2.sha256"
test ! -e "$mnt/var/lib/gaokun3/el2"
test ! -e "$mnt/boot/efi/EFI/systemd/drivers/slbounceaa64.efi"
test ! -e "$mnt/boot/efi/EFI/systemd/drivers/qebspilaa64.efi"
test ! -e "$mnt/boot/efi/tcblaunch.exe"
test ! -e "$mnt/boot/efi/firmware"
test "$el1_hash_before" = "$(hashfile "$old_uki")"
test "$loader_hash_before" = "$(hashfile "$mnt/boot/efi/loader/loader.conf")"
verify_kernel "$old"

echo "==> Optional gaokun3-visor install, EL2 driver coexistence, and clean systemd-boot restore"
boot_efi_before="$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
sd_boot_before="$(hashfile "$mnt/boot/efi/EFI/systemd/systemd-bootaa64.efi")"
# Case 1: Visor alone (EL1), then add EL2, then remove EL2 while keeping Visor.
install_selected "$(dirname "$manifest")" visor
visor_efi_hash="$(hashfile "$mnt/usr/lib/gaokun3/visor/visor_aa64.efi")"
test "$visor_efi_hash" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
test "$visor_efi_hash" = "$(hashfile "$mnt/boot/efi/EFI/visor/visor_aa64.efi")"
test "$sd_boot_before" = "$(hashfile "$mnt/boot/efi/EFI/systemd/systemd-bootaa64.efi")"
test "$loader_hash_before" = "$(hashfile "$mnt/boot/efi/loader/loader.conf")"
test -s "$mnt/boot/efi/EFI/visor/boot.conf"
test -s "$mnt/boot/efi/EFI/visor/logo.png"
test -s "$mnt/boot/efi/EFI/visor/icons/ubuntu.png"
test ! -e "$mnt/boot/efi/EFI/visor/drivers"
test -s "$mnt/var/lib/gaokun3/visor/ledger.json"

install_selected "$(dirname "$manifest")" el2
test -s "$mnt/boot/efi/EFI/systemd/drivers/slbounceaa64.efi"
test -s "$mnt/boot/efi/EFI/systemd/drivers/qebspilaa64.efi"
test -s "$mnt/boot/efi/EFI/visor/drivers/slbounceaa64.efi"
test -s "$mnt/boot/efi/EFI/visor/drivers/qebspilaa64.efi"
test -s "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"

# Removing EL2 while Visor remains must clean EFI/visor/drivers without touching Visor.
case "$distro" in
    ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- purge -y gaokun3-el2 ;;
    fedora) run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove gaokun3-el2 ;;
    arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm gaokun3-el2 ;;
esac
test ! -e "$mnt/boot/efi/EFI/visor/drivers"
test ! -e "$mnt/boot/efi/EFI/systemd/drivers/slbounceaa64.efi"
test "$visor_efi_hash" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
test -s "$mnt/boot/efi/EFI/visor/boot.conf"

# Remove Visor cleanly (unmodified boot.conf + simulated runtime boot.log/state.dat) -> zero residue.
printf 'simulated boot log\n' > "$mnt/boot/efi/EFI/visor/boot.log"
printf 'simulated state\n' > "$mnt/boot/efi/EFI/visor/state.dat"
case "$distro" in
    ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- remove -y gaokun3-visor ;;
    fedora) run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove gaokun3-visor ;;
    arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm gaokun3-visor ;;
esac
test "$boot_efi_before" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
test "$sd_boot_before" = "$(hashfile "$mnt/boot/efi/EFI/systemd/systemd-bootaa64.efi")"
test ! -e "$mnt/boot/efi/EFI/visor"
test ! -e "$mnt/var/lib/gaokun3/visor"

# Case 2: Install EL2 first, then install Visor -> Visor triggers EL2 driver sync immediately.
install_selected "$(dirname "$manifest")" el2
test ! -e "$mnt/boot/efi/EFI/visor"
install_selected "$(dirname "$manifest")" visor
test -s "$mnt/boot/efi/EFI/visor/drivers/slbounceaa64.efi"
test -s "$mnt/boot/efi/EFI/visor/drivers/qebspilaa64.efi"
test "$visor_efi_hash" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"

# User-modified boot.conf: on deb, remove restores systemd-boot while keeping boot.conf, purge cleans all.
if [[ "$distro" = ubuntu || "$distro" = debian ]]; then
    printf '\n# custom user setting\ntimeout=10\n' >> "$mnt/boot/efi/EFI/visor/boot.conf"
    run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- remove -y gaokun3-visor
    test "$boot_efi_before" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
    test ! -e "$mnt/boot/efi/EFI/visor/drivers"
    test ! -e "$mnt/boot/efi/EFI/visor/visor_aa64.efi"
    test -s "$mnt/boot/efi/EFI/visor/boot.conf"
    # EL2 under systemd-boot stays completely intact!
    test -s "$mnt/boot/efi/EFI/systemd/drivers/slbounceaa64.efi"
    test -s "$mnt/boot/efi/EFI/systemd/drivers/qebspilaa64.efi"
    test -s "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"
    run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- purge -y gaokun3-visor
    test ! -e "$mnt/boot/efi/EFI/visor"
    test ! -e "$mnt/var/lib/gaokun3/visor"
else
    case "$distro" in
        fedora) run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove gaokun3-visor ;;
        arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm gaokun3-visor ;;
    esac
    test "$boot_efi_before" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
    test ! -e "$mnt/boot/efi/EFI/visor"
    test ! -e "$mnt/var/lib/gaokun3/visor"
    test -s "$mnt/boot/efi/EFI/systemd/drivers/slbounceaa64.efi"
    test -s "$mnt/boot/efi/EFI/systemd/drivers/qebspilaa64.efi"
    test -s "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"
fi

# Clean up EL2 as well and verify ESP is completely back to initial EL1 systemd-boot state.
case "$distro" in
    ubuntu|debian) run apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- purge -y gaokun3-el2 ;;
    fedora) run dnf5 --disable-repo="*" -y --setopt=clean_requirements_on_remove=False remove gaokun3-el2 ;;
    arch) run pacman --config /tmp/gaokun3-upgrade-test/pacman-local.conf -R --noconfirm gaokun3-el2 ;;
esac
test ! -e "$mnt/boot/efi/EFI/Linux/$distro-$old-el2.efi"
test ! -e "$mnt/var/lib/gaokun3/el2"
test ! -e "$mnt/boot/efi/EFI/systemd/drivers/slbounceaa64.efi"
test ! -e "$mnt/boot/efi/EFI/visor"
test ! -e "$mnt/var/lib/gaokun3/visor"
test "$boot_efi_before" = "$(hashfile "$mnt/boot/efi/EFI/BOOT/BOOTAA64.EFI")"
test "$el1_hash_before" = "$(hashfile "$old_uki")"
test "$loader_hash_before" = "$(hashfile "$mnt/boot/efi/loader/loader.conf")"
verify_kernel "$old"

rm -rf "$tmp"
sync
echo "PASS: $distro real kernel-only upgrade, previous kernel/UKI retention, firmware-only upgrade/downgrade UKI refresh, failed generation protection, versioned removal and index cleanup, optional gaokun3-el2 and gaokun3-visor install/coexistence/zero-residue removal, no default headers, custom cmdline and per-kernel DTBs in both UKIs, EL1-only kernel"
