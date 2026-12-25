#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../packages.env
. "$REPO_DIR/packages.env"

DISTRO="${1:-}"
case "$DISTRO" in
  ubuntu) CONTAINER="$UBUNTU_CONTAINER" ;;
  debian) CONTAINER="$DEBIAN_CONTAINER" ;;
  *)
    echo "Usage: $0 ubuntu|debian" >&2
    exit 2
    ;;
esac

if [[ -z "${CONTAINER_RUNTIME:-}" ]]; then
  if command -v docker >/dev/null 2>&1; then
    CONTAINER_RUNTIME="docker"
  elif command -v podman >/dev/null 2>&1; then
    CONTAINER_RUNTIME="podman"
  else
    echo "Building $DISTRO packages requires docker or podman." >&2
    exit 1
  fi
fi

WORKDIR="${WORKDIR:-$REPO_DIR/out}"
OUT_DIR="$WORKDIR/$DISTRO"
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd -- "$OUT_DIR" && pwd)"

echo "==> Building $DISTRO ARM64 .deb packages via $CONTAINER_RUNTIME ($CONTAINER)"

"$CONTAINER_RUNTIME" run --rm \
  -v "$REPO_DIR:/repo:ro" \
  -v "$OUT_DIR:/out" \
  -e DISTRO="$DISTRO" \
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
  "$CONTAINER" \
  bash -euo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  build-essential meson ninja-build pkg-config curl ca-certificates patch file dpkg-dev \
  libglib2.0-dev libgudev-1.0-dev libgusb-dev libssl-dev libpixman-1-dev libnss3-dev \
  libprotobuf-c-dev protobuf-c-compiler protobuf-compiler python3-dev libqmi-glib-dev libqrtr-glib-dev \
  libpolkit-gobject-1-dev systemd-dev udev \
  python3-yaml python3-ply python3-jinja2 libyaml-dev libgnutls28-dev openssl \
  libdw-dev libunwind-dev libudev-dev libevent-dev libdrm-dev libjpeg-dev \
  libva-dev libegl-dev libgles-dev libgbm-dev libvulkan-dev glslang-tools

mkdir -p /build
cd /build

calc_shlibs() {
  local stage="$1" extra="${2:-}"
  mkdir -p /tmp/shlib/debian
  printf "Source: pkg\n\nPackage: pkg\nArchitecture: arm64\n" > /tmp/shlib/debian/control
  local bins=()
  while IFS= read -r -d "" f; do
    if file "$f" | grep -q "ELF"; then
      bins+=("$f")
    fi
  done < <(find "$stage" -type f \( -executable -o -name "*.so*" \) -print0)
  local deps=""
  if [[ ${#bins[@]} -gt 0 ]]; then
    deps="$(cd /tmp/shlib && dpkg-shlibdeps -O --ignore-missing-info "${bins[@]}" 2>/dev/null | sed -n "s/^shlibs:Depends=//p")"
  fi
  rm -rf /tmp/shlib
  if [[ -n "$deps" && -n "$extra" ]]; then
    printf "%s, %s" "$deps" "$extra"
  else
    printf "%s%s" "$deps" "$extra"
  fi
}

# 1. hexagonrpcd (patched to strip trailing CR on Windows-built SLPI paths)
echo "==> Building hexagonrpcd ${HEXAGONRPC_VERSION}"
mkdir -p /build/hexagonrpc
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 "$HEXAGONRPC_URL" | tar -xz --strip-components=1 -C /build/hexagonrpc
patch -d /build/hexagonrpc -p1 < /repo/patches/hexagonrpc/0001-hexagonfs-strip-cr.patch
meson setup /build/hexagonrpc/b /build/hexagonrpc \
  --prefix=/usr --libdir=lib/aarch64-linux-gnu --buildtype=release
meson compile -C /build/hexagonrpc/b
STAGE=/build/stage-hexagonrpcd
rm -rf "$STAGE"
DESTDIR="$STAGE" meson install -C /build/hexagonrpc/b
rm -rf "$STAGE/usr/include" "$STAGE/usr/lib/aarch64-linux-gnu/pkgconfig" \
  "$STAGE/usr/lib/aarch64-linux-gnu/systemd" \
  "$STAGE/usr/lib/systemd/system/hexagonrpcd-"*.service
install -Dm0644 /repo/files/hexagonrpc/hexagonrpcd.service "$STAGE/usr/lib/systemd/system/hexagonrpcd.service"
install -Dm0644 /repo/files/hexagonrpc/hexagonrpc.sysusers "$STAGE/usr/lib/sysusers.d/hexagonrpc.conf"
install -Dm0644 /repo/files/hexagonrpc/60-hexagonrpcd.rules "$STAGE/usr/lib/udev/rules.d/60-hexagonrpcd.rules"
DEPS="$(calc_shlibs "$STAGE" "udev")"
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: hexagonrpcd
Version: 1:${HEXAGONRPC_VERSION}-1gaokun1
Section: utils
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Provides: libhexagonrpc0.4 (= 1:${HEXAGONRPC_VERSION}-1gaokun1), libhexagonrpc0.5 (= 1:${HEXAGONRPC_VERSION}-1gaokun1)
Replaces: hexagonrpcd, libhexagonrpc0.4
Conflicts: libhexagonrpc0.4
Description: Hexagon DSP FastRPC file server (Gaokun3 CR-strip patch)
EOF
printf "activate-noawait ldconfig\n" > "$STAGE/DEBIAN/triggers"
dpkg-deb --root-owner-group --build "$STAGE" "/out/hexagonrpcd_${HEXAGONRPC_VERSION}-1gaokun1_arm64.deb"

# 2. libssc2 (patched for Gaokun3 continuous ambient_light SUID and SLPI settling retry)
echo "==> Building libssc2 ${LIBSSC_VERSION}"
mkdir -p /build/libssc
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 "$LIBSSC_URL" | tar -xz --strip-components=1 -C /build/libssc
patch -d /build/libssc -p1 < /repo/patches/libssc/0001-gaokun3-continuous-ambient-light-and-retry.patch
meson setup /build/libssc/b /build/libssc \
  --prefix=/usr --libdir=lib/aarch64-linux-gnu --buildtype=release
meson compile -C /build/libssc/b
# Install into build container too so iio-sensor-proxy can link against it on Ubuntu.
meson install -C /build/libssc/b
ldconfig
STAGE=/build/stage-libssc2
rm -rf "$STAGE"
DESTDIR="$STAGE" meson install -C /build/libssc/b
rm -rf "$STAGE/usr/include" "$STAGE/usr/lib/aarch64-linux-gnu/pkgconfig" "$STAGE/usr/bin" \
  "$STAGE/usr/lib/python"* "$STAGE/usr/libexec/installed-tests" "$STAGE/usr/share/installed-tests"
DEPS="$(calc_shlibs "$STAGE" "libqmi-proxy")"
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: libssc2
Version: 1:${LIBSSC_VERSION}-1gaokun1
Section: libs
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Replaces: libssc2
Description: Qualcomm Sensor Core library (Gaokun3 TCS3701/SLPI patch)
EOF
printf "activate-noawait ldconfig\n" > "$STAGE/DEBIAN/triggers"
dpkg-deb --root-owner-group --build "$STAGE" "/out/libssc2_${LIBSSC_VERSION}-1gaokun1_arm64.deb"

# 3. iio-sensor-proxy with SSC support (Ubuntu only; Debian 14 official already links libssc2)
if [[ "$DISTRO" == "ubuntu" ]]; then
  echo "==> Building iio-sensor-proxy ${IIO_SENSOR_PROXY_VERSION} (with libssc)"
  mkdir -p /build/iio-sensor-proxy
  curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 "$IIO_SENSOR_PROXY_URL" | tar -xz --strip-components=1 -C /build/iio-sensor-proxy
  meson setup /build/iio-sensor-proxy/b /build/iio-sensor-proxy \
    --prefix=/usr --libdir=lib/aarch64-linux-gnu --buildtype=release \
    -Dssc-support=enabled -Dtests=false -Dgtk-tests=false -Dgtk_doc=false
  meson compile -C /build/iio-sensor-proxy/b
  STAGE=/build/stage-iio-sensor-proxy
  rm -rf "$STAGE"
  DESTDIR="$STAGE" meson install -C /build/iio-sensor-proxy/b
  DEPS="$(calc_shlibs "$STAGE" "libssc2 (>= 1:${LIBSSC_VERSION}-1gaokun1), udev")"
  mkdir -p "$STAGE/DEBIAN"
  cat > "$STAGE/DEBIAN/control" <<EOF
Package: iio-sensor-proxy
Version: 1:${IIO_SENSOR_PROXY_VERSION}-1gaokun1
Section: utils
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Replaces: iio-sensor-proxy
Description: IIO/SSC sensors to D-Bus proxy (built with libssc for Gaokun3)
EOF
  dpkg-deb --root-owner-group --build "$STAGE" "/out/iio-sensor-proxy_${IIO_SENSOR_PROXY_VERSION}-1gaokun1_arm64.deb"
fi

# 4. libfprint-2-2 (gaokun3_fpcmd Goodix GDIX5125 driver)
echo "==> Building libfprint-2-2 ${LIBFPRINT_VERSION} (gaokun3_fpcmd)"
mkdir -p /build/libfprint
curl -fsSL --connect-timeout 15 --max-time 120 --retry 3 "$LIBFPRINT_URL" | tar -xz --strip-components=1 -C /build/libfprint
meson setup /build/libfprint/b /build/libfprint \
  --prefix=/usr --libdir=lib/aarch64-linux-gnu --buildtype=release \
  -Ddrivers=gaokun3_fpcmd -Dintrospection=false -Ddoc=false \
  -Dgtk-examples=false -Dinstalled-tests=false \
  -Dudev_rules=disabled -Dudev_hwdb=disabled
meson compile -C /build/libfprint/b
STAGE=/build/stage-libfprint
rm -rf "$STAGE"
DESTDIR="$STAGE" meson install -C /build/libfprint/b
rm -rf "$STAGE/usr/include" "$STAGE/usr/lib/aarch64-linux-gnu/pkgconfig"
DEPS="$(calc_shlibs "$STAGE")"
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: libfprint-2-2
Version: 2:${LIBFPRINT_VERSION}-1gaokun3
Section: libs
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Replaces: libfprint-2-2
Description: Fingerprint library with Huawei Gaokun3 Goodix GDIX5125 and FocalTech FTE7001 fpcmd driver
EOF
printf "activate-noawait ldconfig\n" > "$STAGE/DEBIAN/triggers"
dpkg-deb --root-owner-group --build "$STAGE" "/out/libfprint-2-2_${LIBFPRINT_VERSION}-1gaokun3_arm64.deb"

# 5. libcamera-gaokun (0.8.0 with qcom-ife hardware ISP pipeline, isolated in /opt/libcamera-gaokun)
echo "==> Building libcamera-gaokun ${LIBCAMERA_VERSION} (qcom-ife)"
mkdir -p /build/libcamera
curl -fsSL --connect-timeout 15 --max-time 180 --retry 3 "$LIBCAMERA_URL" | tar -xz --strip-components=1 -C /build/libcamera
meson setup /build/libcamera/b /build/libcamera \
  --prefix=/opt/libcamera-gaokun --sysconfdir=/etc \
  --libdir=lib --libexecdir=libexec --datadir=share \
  --buildtype=release --auto-features=disabled \
  -Dudev=enabled \
  -Dpipelines=qcom-ife,simple,uvcvideo -Dipas=qcom-ife,softisp \
  -Dcam=enabled -Dv4l2=enabled -Dgstreamer=disabled \
  -Ddocumentation=disabled -Dtest=false -Dlc-compliance=disabled \
  -Dqcam=disabled -Dpycamera=disabled -Dtracing=disabled -Dwerror=false
meson compile -C /build/libcamera/b
# Install into build container so PipeWire SPA libcamera plugin builds against 0.8.0.
meson install -C /build/libcamera/b
printf "/opt/libcamera-gaokun/lib\n" > /etc/ld.so.conf.d/libcamera-gaokun.conf
ldconfig
STAGE=/build/stage-libcamera
rm -rf "$STAGE"
DESTDIR="$STAGE" meson install -C /build/libcamera/b
rm -rf "$STAGE/opt/libcamera-gaokun/include" "$STAGE/opt/libcamera-gaokun/lib/pkgconfig"
install -d "$STAGE/etc/ld.so.conf.d" "$STAGE/etc/profile.d"
printf "/opt/libcamera-gaokun/lib\n" > "$STAGE/etc/ld.so.conf.d/libcamera-gaokun.conf"
cat > "$STAGE/etc/profile.d/libcamera-gaokun.sh" <<EOF
case ":\$PATH:" in
  *:/opt/libcamera-gaokun/bin:*) ;;
  *) export PATH="/opt/libcamera-gaokun/bin:\$PATH" ;;
esac
EOF
DEPS="$(calc_shlibs "$STAGE")"
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: libcamera-gaokun
Version: ${LIBCAMERA_VERSION}-1gaokun1
Section: libs
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Description: libcamera 0.8.0 with Huawei Gaokun3 qcom-ife hardware ISP pipeline
EOF
printf "activate-noawait ldconfig\n" > "$STAGE/DEBIAN/triggers"
dpkg-deb --root-owner-group --build "$STAGE" "/out/libcamera-gaokun_${LIBCAMERA_VERSION}-1gaokun1_arm64.deb"

# 6. libspa-0.2-libcamera (PipeWire SPA libcamera plugin linked against libcamera-gaokun 0.8.0)
echo "==> Building libspa-0.2-libcamera ${PIPEWIRE_VERSION} (linked to libcamera 0.8.0)"
mkdir -p /build/pipewire
curl -fsSL --connect-timeout 15 --max-time 180 --retry 3 "$PIPEWIRE_URL" | tar -xz --strip-components=1 -C /build/pipewire
PKG_CONFIG_PATH="/opt/libcamera-gaokun/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}" \
meson setup /build/pipewire/b /build/pipewire \
  --prefix=/usr --libdir=lib/aarch64-linux-gnu --buildtype=release \
  --auto-features=disabled -Ddbus=disabled -Dspa-plugins=enabled -Dlibcamera=enabled \
  -Dtests=disabled -Dexamples=disabled -Dman=disabled -Ddocs=disabled \
  -Dinstalled_tests=disabled -Dsession-managers=[]
ninja -C /build/pipewire/b spa/plugins/libcamera/libspa-libcamera.so
STAGE=/build/stage-spa-libcamera
rm -rf "$STAGE"
install -Dm0755 /build/pipewire/b/spa/plugins/libcamera/libspa-libcamera.so \
  "$STAGE/usr/lib/aarch64-linux-gnu/spa-0.2/libcamera/libspa-libcamera.so"
DEPS="$(calc_shlibs "$STAGE" "libspa-0.2-modules, libcamera-gaokun (>= ${LIBCAMERA_VERSION}-1gaokun1)")"
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: libspa-0.2-libcamera
Version: 1:${PIPEWIRE_VERSION}-1gaokun1
Section: libs
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Replaces: libspa-0.2-libcamera
Description: PipeWire SPA libcamera plugin built against libcamera-gaokun 0.8.0
EOF
dpkg-deb --root-owner-group --build "$STAGE" "/out/libspa-0.2-libcamera_${PIPEWIRE_VERSION}-1gaokun1_arm64.deb"

# 7. qcom-va-driver (VA-API hardware video decode & encode backend for Qualcomm Iris)
echo "==> Building qcom-va-driver ${QCOM_VA_DRIVER_VERSION}"
mkdir -p /build/qcom-va-driver
curl -fsSL --connect-timeout 15 --max-time 180 --retry 3 "$QCOM_VA_DRIVER_URL" | tar -xz --strip-components=1 -C /build/qcom-va-driver
meson setup /build/qcom-va-driver/b /build/qcom-va-driver \
  --prefix=/usr --libdir=lib/aarch64-linux-gnu --buildtype=release \
  -Dcdsp_vpp=disabled -Dgpu_copy=enabled -Dvulkan_vpp=enabled -Dtests=false
meson compile -C /build/qcom-va-driver/b
STAGE=/build/stage-qcom-va-driver
rm -rf "$STAGE"
DESTDIR="$STAGE" meson install -C /build/qcom-va-driver/b
install -Dm0644 /build/qcom-va-driver/packaging/environment/60-libva-v4l2.conf \
  "$STAGE/usr/lib/environment.d/60-libva-v4l2.conf"
install -Dm0644 /build/qcom-va-driver/packaging/environment/libva-v4l2.sh \
  "$STAGE/etc/profile.d/libva-v4l2.sh"
DEPS="$(calc_shlibs "$STAGE")"
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: qcom-va-driver
Version: ${QCOM_VA_DRIVER_VERSION}-1gaokun1
Section: video
Priority: optional
Architecture: arm64
Maintainer: cool <bilibili@att.net>
Depends: ${DEPS}
Provides: va-driver
Description: VA-API backend for Qualcomm Iris stateful V4L2 devices
EOF
dpkg-deb --root-owner-group --build "$STAGE" "/out/qcom-va-driver_${QCOM_VA_DRIVER_VERSION}-1gaokun1_arm64.deb"
'

(
  cd "$OUT_DIR"
  sha256sum ./*.deb > SHA256SUMS
)
echo "==> Built $DISTRO packages:"
ls -lh "$OUT_DIR"
