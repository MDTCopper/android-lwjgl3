#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Package the staged natives of one ABI into a release archive.
#
#   <outdir>/lwjgl-<lwjgl version>-android-<abi>.zip
#
# The file name is stable on purpose: it contains no build counter, so the
# download URL can be hard-coded by consumers.
#
# The archive carries the native payload and nothing else:
#     linux/<lwjgl_arch>/org/lwjgl/liblwjgl.so
#     linux/<lwjgl_arch>/org/lwjgl/opengles/liblwjgl_opengles.so
#
# No checksum and no build information are bundled. The release publishes a
# single merged SHA256SUMS.txt covering every archive, and the per-ABI
# provenance is rendered into the release notes; consumers extract all three
# archives into one tree, where only files that differ per ABI - which is what
# linux/<lwjgl_arch>/ already is - survive.
# ---------------------------------------------------------------------------

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

usage() {
    cat <<EOF
Usage: $(basename "$0") --abi <abi> --indir <staging dir> --outdir <dist dir>

Options:
  --abi <abi>        one of: ${ALL_ABIS[*]}
  --indir <dir>      staging directory produced by build.sh (default: dist)
  --outdir <dir>     directory the archive is written to (default: release)
  -h, --help         show this help
EOF
}

ABI=""
INDIR="dist"
OUTDIR="release"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --abi)    ABI="$2";    shift 2 ;;
        --indir)  INDIR="$2";  shift 2 ;;
        --outdir) OUTDIR="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "unknown argument: $1" ;;
    esac
done

[[ -n "$ABI" ]] || { usage >&2; die "--abi is required"; }
abi_supported "$ABI" || die "unsupported ABI '$ABI'"

require_cmd zip

LWJGL_ARCH="$(abi_lwjgl_arch "$ABI")"

[[ -d "$INDIR" ]] || die "staging directory not found: $INDIR"
INDIR="$(cd "$INDIR" && pwd)"
mkdir -p "$OUTDIR"
OUTDIR="$(cd "$OUTDIR" && pwd)"

STAGE_DIR="$INDIR/linux/$LWJGL_ARCH"
[[ -d "$STAGE_DIR/org/lwjgl" ]] || die "staged natives not found: $STAGE_DIR/org/lwjgl"

ARCHIVE_NAME="lwjgl-${LWJGL_VERSION}-android-${ABI}.zip"
ARCHIVE="$OUTDIR/$ARCHIVE_NAME"

PKG_ROOT="$(mktemp -d)"
trap 'rm -rf "$PKG_ROOT"' EXIT

# The archive layout mirrors LWJGL's natives-jar resource tree.
# Only this ABI's tree is copied, so a shared --indir used for several ABIs is safe.
mkdir -p "$PKG_ROOT/linux"
cp -r "$STAGE_DIR" "$PKG_ROOT/linux/$LWJGL_ARCH"

rm -f "$ARCHIVE"
( cd "$PKG_ROOT" && zip -r -X -q "$ARCHIVE" . )

# Reported for the build log only: the published checksum is the merged
# SHA256SUMS.txt the release job computes over all archives at once.
HASH="$(if command -v sha256sum >/dev/null 2>&1; then sha256sum "$ARCHIVE" | cut -d' ' -f1; else shasum -a 256 "$ARCHIVE" | cut -d' ' -f1; fi)"

info "packaged $ARCHIVE_NAME"
info "  contents: linux/$LWJGL_ARCH/org/lwjgl/ (natives only)"
info "  size    : $(du -h "$ARCHIVE" | cut -f1)"
info "  sha256  : $HASH"
