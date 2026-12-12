#!/usr/bin/env bash
set -euo pipefail
fmt="$1"
payload="$(realpath "$2")"
out="$(realpath -m "$3")"
revision="${PLATFORM_KERNEL_REVISION:-}"
fwrevision="${PLATFORM_FIRMWARE_REVISION:-}"
here="$(cd -- "$(dirname -- "$0")" && pwd)"
mkdir -p "$out"
case "$fmt" in
  deb)
    PLATFORM_KERNEL_REVISION="$revision" PLATFORM_FIRMWARE_REVISION="$fwrevision" python3 "$here/package.py" deb "$payload" "$out"
    ;;
  rpm)
    docker run --rm -v "$here:/src:ro" -v "$payload:/payload:ro" -v "$out:/out" \
      -e PLATFORM_KERNEL_REVISION="$revision" -e PLATFORM_FIRMWARE_REVISION="$fwrevision" \
      registry.fedoraproject.org/fedora:45 bash -euc '
        dnf5 -y install rpm-build cpio python3
        python3 /src/package.py rpm /payload /out
      '
    sudo chown -R "$(id -u):$(id -g)" "$out"
    ;;
  arch)
    docker run --rm -v "$here:/src:ro" -v "$payload:/payload:ro" -v "$out:/out" \
      -e PLATFORM_KERNEL_REVISION="$revision" -e PLATFORM_FIRMWARE_REVISION="$fwrevision" \
      archlinux:base-devel bash -euc '
        pacman -Syu --noconfirm --needed python libarchive
        useradd -m builder
        chown builder /out
        runuser -u builder -- env PLATFORM_KERNEL_REVISION="$PLATFORM_KERNEL_REVISION" PLATFORM_FIRMWARE_REVISION="$PLATFORM_FIRMWARE_REVISION" python /src/package.py arch /payload /out
      '
    sudo chown -R "$(id -u):$(id -g)" "$out"
    ;;
  *) exit 2 ;;
esac
(cd "$out"; sha256sum -c SHA256SUMS)
