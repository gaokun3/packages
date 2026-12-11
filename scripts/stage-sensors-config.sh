#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="$REPO_DIR/files/gaokun3-sensors"
STAGE="${1:?usage: stage-sensors-config.sh DESTDIR}"
[[ -n "$STAGE" && "$STAGE" != / ]] || exit 2

(cd "$PROFILE" && sha256sum -c SHA256SUMS >/dev/null)
install -Dm0644 "$PROFILE/hexagonrpcd-gaokun3.conf" \
  "$STAGE/usr/lib/systemd/system/hexagonrpcd.service.d/gaokun3.conf"
install -Dm0644 "$PROFILE/99-gaokun3-sensors.rules" \
  "$STAGE/usr/lib/udev/rules.d/99-gaokun3-sensors.rules"

while read -r _ path; do
  case "$path" in
    hexagonrpcd-root/sensors/*|hexagonrpcd-root/socinfo/*)
      install -Dm0644 "$PROFILE/$path" "$STAGE/usr/share/gaokun3/$path"
      ;;
    *) printf 'Unexpected sensor configuration path: %s\n' "$path" >&2; exit 1 ;;
  esac
done < "$PROFILE/SHA256SUMS"
