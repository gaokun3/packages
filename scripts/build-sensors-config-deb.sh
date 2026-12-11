#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${1:?usage: build-sensors-config-deb.sh OUT_DIR}"
VERSION="$(<"$REPO_DIR/files/gaokun3-sensors/VERSION")"
STAGE="$(mktemp -d)"
trap 'rm -rf -- "$STAGE"' EXIT
mkdir -p "$OUT_DIR" "$STAGE/DEBIAN"
bash "$REPO_DIR/scripts/stage-sensors-config.sh" "$STAGE"

cat > "$STAGE/DEBIAN/control" <<CONTROL
Package: gaokun3-sensors-config
Version: $VERSION-1
Architecture: all
Section: misc
Priority: optional
Maintainer: cool <bilibili@att.net>
Depends: hexagonrpcd, iio-sensor-proxy
Description: Gaokun3 Qualcomm SSC sensor configuration
 Board-specific FastRPC, SLPI sensor data files and udev setup for
 Huawei MateBook E Go 2023; requires the board firmware separately.
CONTROL

dpkg-deb --root-owner-group --build "$STAGE" \
  "$OUT_DIR/gaokun3-sensors-config_${VERSION}-1_all.deb"
