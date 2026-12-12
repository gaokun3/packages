#!/usr/bin/env bash
# Test-only payloads; never publish their versions or install on a user device.
set -euo pipefail
HERE="$(cd -- "$(dirname -- "$0")" && pwd)"
. "$HERE/versions.env"
base="$(realpath "$1")"
out="$(realpath -m "$2")"
[[ "$out" != / && "$out" != "$base" && "$out" != "$base/"* ]]
mkdir -p "$out/kernel" "$out/firmware"
PLATFORM_KERNEL_REVISION="$((KERNEL_REVISION + 1))" "$HERE/build-payload.sh" kernel "$out/kernel"
cp -a "$base/firmware" "$base/firmware.commit" "$base/firmware.version" "$out/firmware/"
printf '%s-%s\n' "$(cat "$out/firmware/firmware.version")" "$((FIRMWARE_REVISION + 1))" > "$out/firmware/firmware/usr/share/gaokun3/firmware-version"
