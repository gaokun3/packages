#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../packages.env
. "$REPO_DIR/packages.env"

if [[ "$EUID" -ne 0 ]]; then
  echo "Building Arch ARM packages requires root (for chroot): sudo ./build.sh arch" >&2
  exit 1
fi

if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "aarch64" ]]; then
  echo "Arch ARM package build requires an ARM64 Linux host (detected: $(uname -s)/$(uname -m))." >&2
  exit 1
fi

WORKDIR="${WORKDIR:-$REPO_DIR/out}"
mkdir -p "$WORKDIR/cache" "$WORKDIR/arch"
WORKDIR="$(cd -- "$WORKDIR" && pwd)"
OUT_DIR="$WORKDIR/arch"

ARCH_TAR="$WORKDIR/cache/https-ArchLinuxARM-aarch64-latest.tar.gz"
ARCH_BOOT="$WORKDIR/cache/arch-pkg-builder-https"

if [[ ! -s "$ARCH_TAR" ]]; then
  echo "==> Fetching Arch Linux ARM bootstrap rootfs"
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$ARCH_TAR.part" "$ARCH_BOOTSTRAP_URL"
  mv -f "$ARCH_TAR.part" "$ARCH_TAR"
fi

if [[ ! -x "$ARCH_BOOT/usr/bin/pacman" ]]; then
  echo "==> Extracting Arch Linux ARM builder into $ARCH_BOOT"
  rm -rf "$ARCH_BOOT"
  mkdir -p "$ARCH_BOOT"
  if command -v bsdtar >/dev/null 2>&1; then
    bsdtar -xpf "$ARCH_TAR" -C "$ARCH_BOOT"
  else
    tar --numeric-owner -xzf "$ARCH_TAR" -C "$ARCH_BOOT"
  fi
fi

cleanup() {
  set +e
  umount "$ARCH_BOOT/out" 2>/dev/null || true
  umount "$ARCH_BOOT/repo" 2>/dev/null || true
  umount "$ARCH_BOOT/dev/pts" 2>/dev/null || true
  umount "$ARCH_BOOT/dev" 2>/dev/null || true
  umount "$ARCH_BOOT/proc" 2>/dev/null || true
  umount "$ARCH_BOOT/sys" 2>/dev/null || true
  umount "$ARCH_BOOT/run" 2>/dev/null || true
  umount "$ARCH_BOOT" 2>/dev/null || true
}
trap cleanup EXIT

rm -f "$ARCH_BOOT/etc/resolv.conf"
if [[ -s /run/systemd/resolve/resolv.conf ]]; then
  cp /run/systemd/resolve/resolv.conf "$ARCH_BOOT/etc/resolv.conf"
else
  cp /etc/resolv.conf "$ARCH_BOOT/etc/resolv.conf"
fi

mkdir -p "$ARCH_BOOT/repo" "$ARCH_BOOT/out"
mount --bind "$ARCH_BOOT" "$ARCH_BOOT"
mount --make-private "$ARCH_BOOT"
mount --bind /dev "$ARCH_BOOT/dev"
mount --make-private "$ARCH_BOOT/dev"
mount --bind /dev/pts "$ARCH_BOOT/dev/pts"
mount --make-private "$ARCH_BOOT/dev/pts"
mount -t proc proc "$ARCH_BOOT/proc"
mount -t sysfs sys "$ARCH_BOOT/sys"
mount -t tmpfs tmpfs "$ARCH_BOOT/run"
mount --bind "$REPO_DIR" "$ARCH_BOOT/repo"
mount --make-private "$ARCH_BOOT/repo"
mount --bind "$OUT_DIR" "$ARCH_BOOT/out"
mount --make-private "$ARCH_BOOT/out"

echo "==> Building Arch Linux ARM .pkg.tar.zst packages via makepkg"

chroot "$ARCH_BOOT" /usr/bin/env LC_ALL=C bash -euo pipefail -c '
if [[ ! -f /etc/pacman.d/gnupg/trustdb.gpg ]]; then
  pacman-key --init
  pacman-key --populate archlinuxarm
fi

pacman -Syu --noconfirm --needed \
  base-devel meson ninja pkgconf git curl xz \
  glib2 glib2-devel libgudev libgusb nss openssl pixman protobuf-c libqmi libqrtr-glib \
  python-yaml python-ply python-jinja libyaml gnutls libelf libunwind libevent libdrm libjpeg-turbo \
  libva libglvnd mesa vulkan-icd-loader vulkan-headers glslang

if ! id -u builder >/dev/null 2>&1; then
  useradd -m -s /bin/bash builder
fi
printf "builder ALL=(ALL) NOPASSWD: ALL\n" > /etc/sudoers.d/builder
chmod 0440 /etc/sudoers.d/builder
# Compress with zstd and skip debug split packages.
sed -i -E \
  -e "s|^#?PKGEXT=.*|PKGEXT=\".pkg.tar.zst\"|" \
  -e "s| debug | !debug |g" \
  /etc/makepkg.conf

rm -f /out/*.pkg.tar.zst
rm -rf /tmp/pkgbuild
mkdir -p /tmp/pkgbuild
chown builder:builder /tmp/pkgbuild

build_pkg() {
  local name="$1" install_after="${2:-no}"
  echo "==> makepkg: $name"
  local dir="/tmp/pkgbuild/$name"
  rm -rf "$dir"
  cp -a "/repo/arch/$name" "$dir"
  if [[ "$name" == "hexagonrpc" ]]; then
    cp /repo/patches/hexagonrpc/0001-hexagonfs-strip-cr.patch /repo/files/hexagonrpc/* "$dir/"
  elif [[ "$name" == "libssc" ]]; then
    cp /repo/patches/libssc/0001-gaokun3-continuous-ambient-light-and-retry.patch "$dir/"
  fi
  chown -R builder:builder "$dir"
  su - builder -c "cd \"$dir\" && makepkg -f --noconfirm"
  for pkg in "$dir"/*.pkg.tar.zst; do
    base="$(basename "$pkg")"
    [[ "$base" == *-debug-* ]] && continue
    # Replace epoch colon with underscore for artifact/filesystem portability (pacman reads .PKGINFO).
    cp "$pkg" "/out/${base//:/_}"
    if [[ "$install_after" == "yes" ]]; then
      pacman -U --noconfirm "$pkg"
    fi
  done
}

build_pkg qrtr yes
build_pkg pd-mapper no
build_pkg hexagonrpc no
build_pkg libssc no
build_pkg libfprint no
build_pkg libcamera-gaokun yes
build_pkg pipewire-libcamera no
build_pkg qcom-va-driver no
'

cleanup
trap - EXIT

(
  cd "$OUT_DIR"
  sha256sum ./*.pkg.tar.zst > SHA256SUMS
)
if [[ -n "${SUDO_UID:-}" && -n "${SUDO_GID:-}" ]]; then
  chown -R "$SUDO_UID:$SUDO_GID" "$OUT_DIR"
fi
echo "==> Built Arch Linux ARM packages:"
ls -lh "$OUT_DIR"
