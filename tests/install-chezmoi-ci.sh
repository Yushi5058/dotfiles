#!/bin/bash
# Installs chezmoi for CI with a pinned version and a pinned SHA-256.
#
# Not `curl get.chezmoi.io | sh`: that runs whatever the network serves at
# build time. Both digests below are hard-coded from the release's
# chezmoi_<version>_checksums.txt, so a replaced download (or a replaced
# checksum file) fails the hash instead of executing.
#
# Bump CHEZMOI_VERSION and every digest together. An architecture without a
# pinned digest is refused rather than falling back to a downloaded checksum.
#
# Usage: tests/install-chezmoi-ci.sh [install-dir]
set -euo pipefail

CHEZMOI_VERSION="2.75.0"

case "$(uname -m)" in
    x86_64 | amd64)
        arch=amd64
        sha256="b98d9f3b398399417924a8f999b36a3bad6f970d0758897f7299abf437e18f84"
        ;;
    aarch64 | arm64)
        arch=arm64
        sha256="e591b245c90a553ca7c5cdf124db4f91fecce93a7e1d8ebdb7bc9cca07143133"
        ;;
    *)
        echo "install-chezmoi-ci: unsupported architecture: $(uname -m)" >&2
        exit 1
        ;;
esac

dest="${1:-/usr/local/bin}"
tarball="chezmoi_${CHEZMOI_VERSION}_linux_${arch}.tar.gz"
url="https://github.com/twpayne/chezmoi/releases/download/v${CHEZMOI_VERSION}/${tarball}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 3 --connect-timeout 15 --max-time 120 -o "$tmp/$tarball" "$url"
echo "${sha256}  $tmp/$tarball" | sha256sum -c --quiet -
tar -xzf "$tmp/$tarball" -C "$tmp"
install -m755 "$tmp/chezmoi" "$dest/chezmoi"
"$dest/chezmoi" --version
