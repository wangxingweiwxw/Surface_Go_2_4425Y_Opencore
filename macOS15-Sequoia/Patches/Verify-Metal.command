#!/bin/bash
# Verify-Metal.command — 只读验证 Sequoia Metal 加速是否生效（普通用户即可）。
# Read-only verification of Sequoia Metal acceleration (normal user is enough).
#
# 用法 / Usage: ./Verify-Metal.command
# 全部通过时退出码 0 并打印 RESULT: PASS / exits 0 and prints RESULT: PASS when everything passes.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_BUILD="24H241"
DRIVER_SHA="b3f32bdbc62270d1ed4b8b5a3f5cfb2c382f4c12ff15cacbec956746ecd75032"
PLUGIN_SHA="fdbee87224cfad930efa4c9935fce3478a664f38028a5abe672126ff87f5e63c"
GPUENCODE_SHA="8e443b555ecb7f1d6a1c4ab827ecc290d97daf4ba5ad5b85eca9096874d39036"
LIBIGC_SHA="7a7557fdfe007f1312a3c722053a2b0bdc58eed1a36b458c1263223d032463ff"
IGC64_SHA="634c34c78a168f2f72414466b945237dfed45a83442cc2da4d125e4d1bfda474"

DRIVER_BUNDLE="/Library/GPUBundles/AppleIntelKBLGraphicsMTLDriver.bundle"
DRIVER_BIN="$DRIVER_BUNDLE/Contents/MacOS/AppleIntelKBLGraphicsMTLDriver"
R90="/System/Library/AssetsV2/r90.bundle/Contents/MacOS"
PLUGIN="$R90/libMTLIGCCompilerPlugin.dylib"
LIBIGC="$R90/libigc.dylib"
GPUENCODE="$R90/runtime.gpuencode.split"
IGC64="$R90/runtime.igc64.split"
PROBE="$HERE/tools/metal_probe"

FAIL=0
say() { printf '%s\n' "$*"; }
ok()   { say "  [PASS] $*"; }
bad()  { say "  [FAIL] $*"; FAIL=1; }
sha() { [ -f "$1" ] && shasum -a 256 "$1" 2>/dev/null | awk '{print $1}' || true; }

say "== Sequoia Metal 验证 / Metal verification =="
BUILD="$(sw_vers -buildVersion 2>/dev/null || echo unknown)"
VER="$(sw_vers -productVersion 2>/dev/null || echo unknown)"
say "macOS $VER ($BUILD), arch=$(uname -m)"
[ "$BUILD" = "$TARGET_BUILD" ] && ok "build is $TARGET_BUILD" || bad "build is $BUILD, patches expect $TARGET_BUILD"

BOOTARGS="$(sysctl -n kern.bootargs 2>/dev/null || echo '')"
say "boot-args: ${BOOTARGS:-<empty>}"
case " $BOOTARGS " in
  *" -igfxvesa "*) bad "boot-args still contains -igfxvesa (VESA mode)" ;;
  *) ok "boot-args has no -igfxvesa (Metal mode)" ;;
esac

for spec in \
  "$DRIVER_BIN|$DRIVER_SHA|KBL Metal driver" \
  "$PLUGIN|$PLUGIN_SHA|IGC compiler plugin" \
  "$LIBIGC|$LIBIGC_SHA|libigc" \
  "$GPUENCODE|$GPUENCODE_SHA|runtime.gpuencode.split" \
  "$IGC64|$IGC64_SHA|runtime.igc64.split"; do
  IFS='|' read -r f want label <<< "$spec"
  if [ -f "$f" ] && [ "$(sha "$f")" = "$want" ]; then ok "$label SHA-256"; else bad "$label missing or SHA-256 mismatch ($f)"; fi
done

codesign --verify --strict --deep "$DRIVER_BUNDLE" >/dev/null 2>&1 && ok "driver bundle signature" || bad "driver bundle signature"
codesign --verify --strict "$PLUGIN" >/dev/null 2>&1 && ok "IGC plugin signature" || bad "IGC plugin signature"

if [ "$(/usr/sbin/ioreg -l 2>/dev/null | grep -c 'IntelAccelerator')" -gt 0 ]; then
  ok "IntelAccelerator present in IORegistry"
else
  bad "IntelAccelerator not found in IORegistry"
fi
DISPLAY_INFO="$(system_profiler SPDisplaysDataType 2>/dev/null || true)"
if grep -q 'Metal' <<< "$DISPLAY_INFO"; then
  ok "system_profiler reports Metal support"
  grep -E 'Chipset Model|Metal' <<< "$DISPLAY_INFO" | sed 's/^/    /'
else
  bad "system_profiler does not report Metal support"
fi

if [ -x "$PROBE" ]; then
  PROBE_OUT="$("$PROBE" 2>&1)"; PROBE_RC=$?
  if [ "$PROBE_RC" -eq 0 ] && printf '%s' "$PROBE_OUT" | grep -q 'RESULT status=PASS'; then
    ok "Metal draw/readback probe: PASS (37x29 triangle, all_red)"
  elif [ "$PROBE_RC" -eq 0 ] && printf '%s' "$PROBE_OUT" | grep -q 'status=SKIP_VESA'; then
    bad "Metal probe skipped because boot-args contains -igfxvesa"
  else
    bad "Metal draw/readback probe failed (rc=$PROBE_RC)"
    printf '%s\n' "$PROBE_OUT" | tail -8 | sed 's/^/    /'
  fi
else
  bad "probe binary missing: $PROBE"
fi

say ""
if [ "$FAIL" -eq 0 ]; then
  say "RESULT: PASS — Metal 加速正常工作 / Metal acceleration is active."
  exit 0
else
  say "RESULT: FAIL — 请检查上面的失败项；可先回 VESA 启动排查。/ Fix the failed checks above; boot VESA to diagnose."
  exit 1
fi
