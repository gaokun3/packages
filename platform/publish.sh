#!/usr/bin/env bash
# Publish only explicitly selected successful platform build artifacts.
set -euo pipefail
HERE="$(cd -- "$(dirname -- "$0")" && pwd)"
. "$HERE/release.env"
REPO=gaokun3/packages
[[ "$RELEASE_RUN_ID" =~ ^[0-9]+$ && "$RELEASE_SOURCE_COMMIT" =~ ^[0-9a-f]{40}$ ]]
run="$(gh api "repos/$REPO/actions/runs/$RELEASE_RUN_ID")"
python3 -c 'import json,sys; r=json.load(sys.stdin); assert r["conclusion"]=="success" and r["head_sha"]==sys.argv[1] and r["path"]==".github/workflows/platform-packages.yml" and r["head_repository"]["full_name"]=="gaokun3/packages"' "$RELEASE_SOURCE_COMMIT" <<<"$run"
# Source must be present in main, not an unmerged experiment.
gh api "repos/$REPO/compare/$RELEASE_SOURCE_COMMIT...main" --jq .status | grep -Ex 'ahead|identical'
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for fmt in deb rpm arch; do
    gh run download "$RELEASE_RUN_ID" -R "$REPO" --name "platform-$fmt" --dir "$tmp/artifacts/$fmt"
done
python3 "$HERE/prepare-release.py" "$tmp/artifacts" "$tmp/releases" "$RELEASE_COMPONENTS" "$RELEASE_RUN_ID" "$RELEASE_SOURCE_COMMIT"
# Check all names before creating any release. Never replace a published asset.
for dir in "$tmp/releases/"*; do
    tag="$(basename "$dir")"
    if gh release view "$tag" -R "$REPO" >/dev/null 2>&1; then
        echo "Release already exists: $tag; select a new version" >&2
        exit 1
    fi
    (cd "$dir"; sha256sum -c SHA256SUMS)
done
for dir in "$tmp/releases/"*; do
    tag="$(basename "$dir")"
    gh release create "$tag" "$dir/"* -R "$REPO" --target "$RELEASE_SOURCE_COMMIT" \
        --draft --latest=false --title "$tag" \
        --notes "Native Gaokun3 packages from successful Actions run $RELEASE_RUN_ID. See manifest.json and SHA256SUMS. Install only the matching distribution/runtime packages; headers are optional. Artifacts are not signed repositories. CI verifies packaging and image assembly, not physical hardware. Firmware provenance and vendor redistribution caveats are included in the firmware packages."
    # Verify the actual draft assets before making the release visible.
    gh release download "$tag" -R "$REPO" --dir "$tmp/verify/$tag" --pattern '*'
    cmp "$dir/SHA256SUMS" "$tmp/verify/$tag/SHA256SUMS"
    (cd "$tmp/verify/$tag"; sha256sum -c SHA256SUMS)
    gh release edit "$tag" -R "$REPO" --draft=false --latest=false
done
