#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage:
  ./build.sh ubuntu|debian|fedora|arch
  ./build.sh platform-payload all|kernel|firmware|support|data OUT_DIR
  ./build.sh platform-package deb|rpm|arch PAYLOAD_DIR OUT_DIR

Optional environment variables:
  WORKDIR            Build work/output directory (default: ./out)
  CONTAINER_RUNTIME  Container CLI for ubuntu/debian/fedora (auto: docker or podman)
EOF
}

case "${1:-help}" in
  ubuntu|debian)
    exec bash "$REPO_DIR/scripts/build-deb.sh" "$1"
    ;;
  fedora)
    exec bash "$REPO_DIR/scripts/build-rpm.sh"
    ;;
  arch)
    exec bash "$REPO_DIR/scripts/build-arch.sh"
    ;;
  platform-payload)
    [[ $# -eq 3 ]] || { usage >&2; exit 2; }
    exec bash "$REPO_DIR/platform/build-payload.sh" "$2" "$3"
    ;;
  platform-package)
    [[ $# -eq 4 ]] || { usage >&2; exit 2; }
    exec bash "$REPO_DIR/platform/package.sh" "$2" "$3" "$4"
    ;;
  help|--help|-h)
    usage
    ;;
  *)
    echo "Unknown target: $1" >&2
    usage >&2
    exit 2
    ;;
esac
