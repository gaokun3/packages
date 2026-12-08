#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage:
  ./build.sh ubuntu|debian|fedora|arch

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
  help|--help|-h)
    usage
    ;;
  *)
    echo "Unknown target: $1" >&2
    usage >&2
    exit 2
    ;;
esac
