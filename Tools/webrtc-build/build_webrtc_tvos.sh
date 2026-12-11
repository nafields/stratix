#!/usr/bin/env bash
# build_webrtc_tvos.sh — Build WebRTC for tvOS device (arm64) and simulator (arm64 only).
#
# Note: x86_64 simulator is intentionally skipped. WebRTC's GN toolchain for x64 simulator
# uses ios_clang_x64 which stamps NASM objects as "iOS Simulator" platform, causing the
# tvOS Simulator linker to reject them (platform mismatch). Apple Silicon Macs run
# arm64 simulator natively so x86_64 is not needed.
#
# Prerequisites:
#   - Run sync_webrtc.sh first to fetch source
#   - depot_tools on PATH
#   - Xcode.app selected via xcode-select
#
# Output:
#   $OUT_DIR/tvos_arm64/      — device framework
#   $OUT_DIR/tvos_sim_arm64/  — simulator arm64 (Apple Silicon host)
#
# Usage:
#   WEBRTC_SRC_DIR=/path/to/webrtc/src ./build_webrtc_tvos.sh
#   (also accepts WEBRTC_SRC_DIR=/path/to/webrtc/src/src)
#   WEBRTC_REFRESH_BEFORE_PATCHES=0 ./build_webrtc_tvos.sh   # skip pre-patch reset
set -euo pipefail

# shellcheck source=webrtc_build_common.sh
source "$(cd "$(dirname "$0")" && pwd)/webrtc_build_common.sh"

# --- Apply patches (shared with the macOS build) ---
apply_webrtc_patches

# --- GN args common to all tvOS targets ---
# Key decisions (see ADR-0002 and research):
#   target_os="ios"                   — GN uses "ios" for all Apple mobile targets
#   target_platform="tvos"            — Selects tvOS SDK (appletvos/appletvsimulator)
#   target_environment="device"       — GN env values: "device" or "simulator" (NOT SDK names)
#   (rtc_use_metal_rendering omitted) — obsolete/unused in current WebRTC GN args
#   (use_goma omitted)                — removed from WebRTC; ninja invoked directly
#   rtc_libvpx_build_vp9=false        — Reduces build size; app uses H264
#   enable_ios_bitcode                — removed; no longer in WebRTC build system (Xcode 14+)
#   is_debug=false                    — Release build for framework
#   use_rtti=true                     — Required for some ObjC++ bridge code
#   use_blink=true                    — Satisfies upstream tvOS GN assertion in mobile_config.gni
#                                       (assertion removed by patch 0005, kept for safety)

GN_ARGS_BASE='
  target_os="ios"
  target_platform="tvos"
  ios_deployment_target="17.0"
  is_debug=false
  rtc_enable_protobuf=false
  rtc_use_h264=true
  rtc_libvpx_build_vp9=false
  ios_enable_code_signing=false
  use_rtti=true
  rtc_enable_objc_symbol_export=true
  use_blink=true
'
# Note: target_platform="tvos" uses target_environment="device"/"simulator"
# (NOT "appletvos"/"appletvsimulator" — those are SDK names, not GN env values).
# Keep use_blink=true as a compatibility guard for upstream tvOS GN assertion checks.
#
# rtc_enable_objc_symbol_export=true: Required so ObjC class symbols (RTCConfiguration,
# RTCPeerConnectionFactory, etc.) are exported from the dylib with default visibility.
# Without this flag, RTC_OBJC_EXPORT expands to empty and all symbols are hidden.

# --- Build: tvOS device (arm64) ---
echo "[build_webrtc] Configuring tvOS device (arm64)..."
mkdir -p "$OUT_DIR/tvos_arm64"
$GN gen "$OUT_DIR/tvos_arm64" --args="$GN_ARGS_BASE target_cpu=\"arm64\" target_environment=\"device\""
echo "[build_webrtc] Building tvOS device (arm64)..."
"$NINJA" -C "$OUT_DIR/tvos_arm64" framework_objc

# x86_64 simulator is intentionally skipped — see header comment for why.

# --- Build: tvOS simulator arm64 (Apple Silicon Macs) ---
echo "[build_webrtc] Configuring tvOS simulator (arm64)..."
mkdir -p "$OUT_DIR/tvos_sim_arm64"
$GN gen "$OUT_DIR/tvos_sim_arm64" --args="$GN_ARGS_BASE target_cpu=\"arm64\" target_environment=\"simulator\""
echo "[build_webrtc] Building tvOS simulator (arm64)..."
"$NINJA" -C "$OUT_DIR/tvos_sim_arm64" framework_objc

echo "[build_webrtc] All builds complete. Run package_xcframework.sh to create WebRTC.xcframework"
