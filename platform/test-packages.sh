#!/usr/bin/env bash
# Package the validation fixtures independently from the normal artifact set.
set -euo pipefail
HERE="$(cd -- "$(dirname -- "$0")" && pwd)"
. "$HERE/versions.env"
fmt="$1"
payload="$(realpath "$2")"
out="$(realpath -m "$3")"
PLATFORM_KERNEL_REVISION="$((KERNEL_REVISION + 1))" "$HERE/package.sh" "$fmt" "$payload/kernel" "$out/kernel"
PLATFORM_FIRMWARE_REVISION="$((FIRMWARE_REVISION + 1))" "$HERE/package.sh" "$fmt" "$payload/firmware" "$out/firmware"
