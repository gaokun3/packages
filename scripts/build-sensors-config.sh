#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
FORMAT="${1:?usage: build-sensors-config.sh deb|rpm|arch OUT_DIR}"
OUT_DIR="${2:?usage: build-sensors-config.sh deb|rpm|arch OUT_DIR}"

if [[ "$FORMAT" == deb ]]; then
  exec bash "$REPO_DIR/scripts/build-sensors-config-deb.sh" "$OUT_DIR"
fi

VERSION="$(<"$REPO_DIR/files/gaokun3-sensors/VERSION")"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
mkdir -p "$OUT_DIR" "$TMP/stage"
bash "$REPO_DIR/scripts/stage-sensors-config.sh" "$TMP/stage"
tar -czf "$TMP/gaokun3-sensors-config.tar.gz" -C "$TMP/stage" usr
case "$FORMAT" in
  rpm)
    mkdir -p "$TMP/rpm/SOURCES"
    cp "$TMP/gaokun3-sensors-config.tar.gz" "$TMP/rpm/SOURCES/"
    rpmbuild -bb --define "_topdir $TMP/rpm" --define "sensor_version $VERSION" \
      "$REPO_DIR/rpm/gaokun3-sensors-config.spec"
    cp "$TMP/rpm"/RPMS/noarch/gaokun3-sensors-config-*.noarch.rpm "$OUT_DIR/"
    ;;
  arch)
    install -m0644 "$REPO_DIR/arch/gaokun3-sensors-config/PKGBUILD" "$TMP/"
    install -m0644 "$REPO_DIR/files/gaokun3-sensors/VERSION" "$TMP/"
    (cd "$TMP" && PKGEXT=.pkg.tar.zst makepkg --nodeps --noconfirm)
    cp "$TMP"/gaokun3-sensors-config-*-any.pkg.tar.zst "$OUT_DIR/"
    ;;
  *) exit 2 ;;
esac
