#!/usr/bin/env bash
# build_webrtc_macos.sh — Build WebRTC.framework for macOS (arm64, Apple Silicon).
#
# Prerequisites:
#   - Run sync_webrtc.sh first (its .gclient already lists target_os "mac")
#   - Xcode.app selected via xcode-select
#
# Output:
#   $OUT_DIR/macos_arm64/WebRTC.framework
#
# Usage:
#   ./build_webrtc_macos.sh
#   WEBRTC_REFRESH_BEFORE_PATCHES=0 ./build_webrtc_macos.sh   # skip pre-patch reset
#
# Then run package_xcframework.sh, which adds the macOS slice when this output exists.
set -euo pipefail

# shellcheck source=webrtc_build_common.sh
source "$(cd "$(dirname "$0")" && pwd)/webrtc_build_common.sh"

apply_webrtc_patches

# --- GN args for macOS ---
#   target_os="mac"                  — native macOS build (uses CoreAudio ADM, not the iOS audio unit)
#   mac_deployment_target="14.0"     — matches the Swift packages' .macOS(.v14) floor
#   rtc_use_h264 / vp9 / protobuf    — same codec posture as the tvOS slices
#   rtc_enable_objc_symbol_export    — export ObjC classes from the framework (see tvOS script)
#   mac_sdk_path                     — see WEBRTC_MAC_SDK_PATH below
#   x86_64 is intentionally not built: Apple Silicon only, like the tvOS simulator slice.
GN_ARGS='
  target_os="mac"
  target_cpu="arm64"
  mac_deployment_target="14.0"
  is_debug=false
  rtc_enable_protobuf=false
  rtc_use_h264=true
  rtc_libvpx_build_vp9=false
  use_rtti=true
  rtc_enable_objc_symbol_export=true
  rtc_include_tests=false
'

# --- macOS SDK selection ---
# The pinned WebRTC revision's bundled clang targets the macOS 26 SDK. The macOS 27 SDK's
# math.h includes <float.h> with __need_infinity_nan, which that clang's float.h does not
# understand: it sets its include guard without defining FLT_EPSILON etc., breaking libc++
# and protobuf ("use of undeclared identifier 'FLT_EPSILON'", "module 'std_float_h' is
# needed"). So build against a 26.x SDK. WEBRTC_MAC_SDK_PATH overrides the choice; the
# default is the newest MacOSX26*.sdk from Command Line Tools or Xcode.
if [ -z "${WEBRTC_MAC_SDK_PATH:-}" ]; then
    for sdk_dir in /Library/Developer/CommandLineTools/SDKs \
                   "$(xcode-select -p)/Platforms/MacOSX.platform/Developer/SDKs"; do
        candidate="$(ls -d "$sdk_dir"/MacOSX26.*.sdk 2>/dev/null | sort -V | tail -1 || true)"
        if [ -n "$candidate" ]; then
            WEBRTC_MAC_SDK_PATH="$candidate"
            break
        fi
    done
fi
if [ -n "${WEBRTC_MAC_SDK_PATH:-}" ]; then
    echo "[build_webrtc] Using macOS SDK: $WEBRTC_MAC_SDK_PATH"
    GN_ARGS="$GN_ARGS mac_sdk_path=\"$WEBRTC_MAC_SDK_PATH\""
else
    echo "[build_webrtc] WARNING: no MacOSX26.x SDK found; using Xcode's default SDK (may fail on macOS 27+ SDKs)" >&2
fi

echo "[build_webrtc] Configuring macOS (arm64)..."
mkdir -p "$OUT_DIR/macos_arm64"
$GN gen "$OUT_DIR/macos_arm64" --args="$GN_ARGS"
echo "[build_webrtc] Building macOS (arm64)..."
"$NINJA" -C "$OUT_DIR/macos_arm64" mac_framework_objc

echo "[build_webrtc] macOS build complete: $OUT_DIR/macos_arm64/WebRTC.framework"
echo "[build_webrtc] Run package_xcframework.sh to add it to WebRTC.xcframework"
