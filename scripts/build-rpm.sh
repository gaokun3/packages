#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../packages.env
. "$REPO_DIR/packages.env"

if [[ -z "${CONTAINER_RUNTIME:-}" ]]; then
  if command -v docker >/dev/null 2>&1; then
    CONTAINER_RUNTIME="docker"
  elif command -v podman >/dev/null 2>&1; then
    CONTAINER_RUNTIME="podman"
  else
    echo "Building Fedora packages requires docker or podman." >&2
    exit 1
  fi
fi

WORKDIR="${WORKDIR:-$REPO_DIR/out}"
OUT_DIR="$WORKDIR/fedora"
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd -- "$OUT_DIR" && pwd)"

echo "==> Building Fedora 45 ARM64 .rpm packages via $CONTAINER_RUNTIME ($FEDORA_CONTAINER)"

"$CONTAINER_RUNTIME" run --rm \
  -v "$REPO_DIR:/repo:ro" \
  -v "$OUT_DIR:/out" \
  -e PD_MAPPER_VERSION="$PD_MAPPER_VERSION" \
  -e PD_MAPPER_URL="$PD_MAPPER_URL" \
  -e HEXAGONRPC_VERSION="$HEXAGONRPC_VERSION" \
  -e HEXAGONRPC_URL="$HEXAGONRPC_URL" \
  -e LIBSSC_VERSION="$LIBSSC_VERSION" \
  -e LIBSSC_URL="$LIBSSC_URL" \
  -e IIO_SENSOR_PROXY_VERSION="$IIO_SENSOR_PROXY_VERSION" \
  -e IIO_SENSOR_PROXY_URL="$IIO_SENSOR_PROXY_URL" \
  -e LIBFPRINT_VERSION="$LIBFPRINT_VERSION" \
  -e LIBFPRINT_URL="$LIBFPRINT_URL" \
  -e LIBCAMERA_VERSION="$LIBCAMERA_VERSION" \
  -e LIBCAMERA_URL="$LIBCAMERA_URL" \
  -e PIPEWIRE_VERSION="$PIPEWIRE_VERSION" \
  -e PIPEWIRE_URL="$PIPEWIRE_URL" \
  -e QCOM_VA_DRIVER_VERSION="$QCOM_VA_DRIVER_VERSION" \
  -e QCOM_VA_DRIVER_URL="$QCOM_VA_DRIVER_URL" \
  "$FEDORA_CONTAINER" \
  bash -euo pipefail -c '
dnf5 -y install \
  rpm-build gcc gcc-c++ make meson ninja-build pkgconf-pkg-config curl patch \
  systemd-rpm-macros qrtr-devel xz-devel glib2-devel libgudev-devel libgusb-devel \
  openssl-devel pixman-devel nss-devel protobuf-c-devel libqmi-devel \
  libqrtr-glib-devel polkit-devel python3-devel \
  python3-pyyaml python3-ply python3-jinja2 libyaml-devel gnutls-devel openssl \
  elfutils-devel libunwind-devel systemd-devel libevent-devel libdrm-devel \
  libjpeg-turbo-devel \
  libva-devel mesa-libEGL-devel mesa-libGLES-devel mesa-libgbm-devel vulkan-loader-devel glslang

TOP=/root/rpmbuild
mkdir -p "$TOP/SOURCES" "$TOP/SPECS" "$TOP/RPMS"

curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 -o "$TOP/SOURCES/pd-mapper-${PD_MAPPER_VERSION}.tar.gz" "$PD_MAPPER_URL"
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 -o "$TOP/SOURCES/hexagonrpc-${HEXAGONRPC_VERSION}.tar.gz" "$HEXAGONRPC_URL"
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 -o "$TOP/SOURCES/libssc-${LIBSSC_VERSION}.tar.gz" "$LIBSSC_URL"
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 -o "$TOP/SOURCES/iio-sensor-proxy-${IIO_SENSOR_PROXY_VERSION}.tar.gz" "$IIO_SENSOR_PROXY_URL"
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 -o "$TOP/SOURCES/libfprint-gaokun-${LIBFPRINT_VERSION}.tar.gz" "$LIBFPRINT_URL"
curl -fsSL --connect-timeout 15 --max-time 180 --retry 3 -o "$TOP/SOURCES/libcamera-gaokun-${LIBCAMERA_VERSION}.tar.gz" "$LIBCAMERA_URL"
curl -fsSL --connect-timeout 15 --max-time 180 --retry 3 -o "$TOP/SOURCES/pipewire-${PIPEWIRE_VERSION}.tar.gz" "$PIPEWIRE_URL"
curl -fsSL --connect-timeout 15 --max-time 180 --retry 3 -o "$TOP/SOURCES/qcom-va-driver-${QCOM_VA_DRIVER_VERSION}.tar.gz" "$QCOM_VA_DRIVER_URL"

cp /repo/patches/hexagonrpc/0001-hexagonfs-strip-cr.patch "$TOP/SOURCES/"
cp /repo/patches/libssc/0001-gaokun3-continuous-ambient-light-and-retry.patch "$TOP/SOURCES/"
cp /repo/files/hexagonrpc/* "$TOP/SOURCES/"
cp /repo/rpm/*.spec "$TOP/SPECS/"

rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/pd-mapper.spec"
rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/hexagonrpc.spec"
rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/libssc.spec"

# Install libssc + libssc-devel into build container so iio-sensor-proxy builds against it.
dnf5 -y install "$TOP/RPMS/aarch64/libssc-"*.rpm

rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/iio-sensor-proxy.spec"
rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/libfprint.spec"
rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/libcamera-gaokun.spec"

# Install libcamera-gaokun + -devel so pipewire-plugin-libcamera links against 0.8.0.
dnf5 -y install "$TOP/RPMS/aarch64/libcamera-gaokun-"*.rpm

QA_RPATHS=0x0002 rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/pipewire-plugin-libcamera.spec"
rpmbuild -bb --define "_build_id_links none" "$TOP/SPECS/qcom-va-driver.spec"

rm -f /out/*.rpm
for rpm in "$TOP"/RPMS/aarch64/*.rpm; do
  case "$(basename "$rpm")" in
    *-debuginfo-*|*-debugsource-*|libssc-devel-*|libcamera-gaokun-devel-*) continue ;;
    *) cp "$rpm" /out/ ;;
  esac
done
'

(
  cd "$OUT_DIR"
  sha256sum ./*.rpm > SHA256SUMS
)
echo "==> Built Fedora packages:"
ls -lh "$OUT_DIR"
