#!/usr/bin/env bash
# webrtc_build_common.sh — Shared checkout resolution and patch application for the
# per-platform build scripts (build_webrtc_tvos.sh, build_webrtc_macos.sh).
#
# Source this file; do not execute it. It sets:
#   ROOT_DIR SCRIPT_DIR SRC_DIR OUT_DIR DEPOT_TOOLS_DIR PATCHES_DIR GN NINJA
# and defines apply_webrtc_patches.
#
# Every platform applies the full patch set so all xcframework slices are built from
# identical sources. Platform-specific patches are guarded in C/ObjC by TARGET_OS_TV
# (or GN is_tvos-style conditions) and are no-ops on other platforms.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
WEBRTC_SRC_BASE="${WEBRTC_SRC_DIR:-$ROOT_DIR/.cache/webrtc/src}"
if [ -d "$WEBRTC_SRC_BASE/src" ] && [ -f "$WEBRTC_SRC_BASE/.gclient" ]; then
    SRC_DIR="$WEBRTC_SRC_BASE/src"
elif [ -d "$WEBRTC_SRC_BASE/build" ] && [ -f "$WEBRTC_SRC_BASE/DEPS" ]; then
    # Caller already passed the checkout root (contains BUILD.gn/DEPS).
    SRC_DIR="$WEBRTC_SRC_BASE"
else
    echo "[build_webrtc] ERROR: could not locate WebRTC checkout under WEBRTC_SRC_DIR=$WEBRTC_SRC_BASE" >&2
    echo "[build_webrtc] Expected either <dir>/.gclient + <dir>/src/ or direct checkout root with DEPS/build/." >&2
    exit 1
fi
OUT_DIR="${WEBRTC_OUT_DIR:-$ROOT_DIR/.cache/webrtc/out}"
DEPOT_TOOLS_DIR="${DEPOT_TOOLS_DIR:-$ROOT_DIR/.cache/depot_tools}"
PATCHES_DIR="$SCRIPT_DIR/patches"
WEBRTC_REFRESH_BEFORE_PATCHES="${WEBRTC_REFRESH_BEFORE_PATCHES:-1}"

# depot_tools must be on PATH for gclient helpers, but we invoke gn and ninja
# via their wrapper scripts directly to avoid the autoninja/siso indirection.
export PATH="$DEPOT_TOOLS_DIR:$PATH"

# gn and ninja are both bundled in the source tree.
# We invoke ninja directly to avoid the autoninja/Siso cloud-build indirection
# (autoninja now defaults to Siso which requires a Google build account).
GN="$SRC_DIR/buildtools/mac/gn"
NINJA="$SRC_DIR/third_party/ninja/ninja"

echo "[build_webrtc] SRC_DIR=$SRC_DIR"
echo "[build_webrtc] OUT_DIR=$OUT_DIR"

refresh_checkout_before_patching() {
    local refresh_flag_lower
    refresh_flag_lower="$(echo "$WEBRTC_REFRESH_BEFORE_PATCHES" | tr '[:upper:]' '[:lower:]')"

    case "$refresh_flag_lower" in
        0|false|no)
            echo "[build_webrtc] Skipping source refresh before patching (WEBRTC_REFRESH_BEFORE_PATCHES=$WEBRTC_REFRESH_BEFORE_PATCHES)"
            return
            ;;
    esac

    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        echo "[build_webrtc] ERROR: $SRC_DIR is not a git checkout; cannot refresh before patching." >&2
        exit 1
    fi

    echo "[build_webrtc] Refreshing source checkout before patching..."
    if git diff --quiet && git diff --cached --quiet; then
        echo "  source tree already clean"
        return
    fi

    git reset --hard HEAD >/dev/null
    echo "  reset tracked local changes to HEAD"
}

apply_patch_file() {
    local patch="$1"
    local patch_name
    patch_name="$(basename "$patch")"

    if [ "$patch_name" = "0005-tvos-remove-use-blink-assertion.patch" ]; then
        # Newer/previously-patched trees may already have this assertion removed.
        if [ ! -f "$SRC_DIR/build/config/apple/mobile_config.gni" ]; then
            echo "  skipped (upstream no longer has build/config/apple/mobile_config.gni)"
            return
        fi
        if ! grep -Fq 'assert(use_blink, "tvOS builds require use_blink=true")' "$SRC_DIR/build/config/apple/mobile_config.gni"; then
            echo "  already applied (tvOS use_blink assertion not present)"
            return
        fi
    fi

    if git apply --ignore-whitespace --check "$patch" 2>/dev/null; then
        git apply --ignore-whitespace "$patch"
        echo "  applied"
        return
    fi

    # Already applied is acceptable (idempotent behavior).
    if git apply --ignore-whitespace --reverse --check "$patch" 2>/dev/null; then
        echo "  already applied"
        return
    fi

    echo "  ERROR: failed to apply $(basename "$patch") and it does not appear to be already applied" >&2
    echo "  Hint: WebRTC upstream likely changed; refresh this patch in Tools/webrtc-build/patches/." >&2
    exit 1
}

apply_webrtc_patches() {
    echo "[build_webrtc] Applying patches..."
    cd "$SRC_DIR"
    refresh_checkout_before_patching

    for patch in "$PATCHES_DIR"/*.patch; do
        echo "  Applying: $(basename "$patch")"
        apply_patch_file "$patch"
    done
}
