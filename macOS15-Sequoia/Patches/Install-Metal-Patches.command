#!/bin/bash
# Install-Metal-Patches.command — 在 macOS 15.8.3 (24H241) 上安装 Sequoia Metal 加速补丁。
# Install the Sequoia Metal acceleration patches on macOS 15.8.3 (24H241).
#
# 用法 / Usage:
#   sudo ./Install-Metal-Patches.command           安装补丁 / install patches
#   ./Install-Metal-Patches.command --status       只读检查 / read-only status
#   ./Install-Metal-Patches.command --help         帮助 / help
#
# 仅适用于 Surface Go 2 / Pentium Gold 4425Y (无 AVX/BMI2) + macOS 15.8.3 (24H241)。
# For Surface Go 2 / Pentium Gold 4425Y (no AVX/BMI2) + macOS 15.8.3 (24H241) only.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_BUILD="24H241"
DRIVER_SHA="b3f32bdbc62270d1ed4b8b5a3f5cfb2c382f4c12ff15cacbec956746ecd75032"
PLUGIN_SHA="fdbee87224cfad930efa4c9935fce3478a664f38028a5abe672126ff87f5e63c"
GPUENCODE_SHA="8e443b555ecb7f1d6a1c4ab827ecc290d97daf4ba5ad5b85eca9096874d39036"
LIBIGC_SHA="7a7557fdfe007f1312a3c722053a2b0bdc58eed1a36b458c1263223d032463ff"
IGC64_SHA="634c34c78a168f2f72414466b945237dfed45a83442cc2da4d125e4d1bfda474"

DRIVER_DIR="/Library/GPUBundles"
DRIVER_BUNDLE="$DRIVER_DIR/AppleIntelKBLGraphicsMTLDriver.bundle"
DRIVER_BIN="$DRIVER_BUNDLE/Contents/MacOS/AppleIntelKBLGraphicsMTLDriver"
R90="/System/Library/AssetsV2/r90.bundle/Contents/MacOS"
PLUGIN="$R90/libMTLIGCCompilerPlugin.dylib"
LIBIGC="$R90/libigc.dylib"
GPUENCODE="$R90/runtime.gpuencode.split"
IGC64="$R90/runtime.igc64.split"
STOCK_SHARED="/System/Library/Extensions/AppleIntelGraphicsShared.bundle"
STOCK_LIBIGC="$STOCK_SHARED/Contents/MacOS/libigc.dylib"
STOCK_IGC64="$STOCK_SHARED/Contents/Resources/runtime.igc64.split"
BACKUP_DIR="/Library/Sequoia-Metal-Patches/backup"
MANIFEST="$BACKUP_DIR/manifest"

say() { printf '%s\n' "$*"; }
die() { printf '错误 / ERROR: %s\n' "$*" >&2; exit 1; }
sha() { [ -f "$1" ] && shasum -a 256 "$1" 2>/dev/null | awk '{print $1}' || true; }
check_file_sha() {
  local f="$1" want="$2" label="$3" got
  [ -f "$f" ] || die "$label 文件不存在 / missing: $f"
  got="$(sha "$f")"
  [ "$got" = "$want" ] || die "$label SHA-256 不符 / mismatch: got $got want $want ($f)"
}

status_report() {
  local rc=0 f
  say "== Sequoia Metal 补丁状态 / patch status =="
  say "macOS build: $(sw_vers -productVersion 2>/dev/null || echo '?') ($(sw_vers -buildVersion 2>/dev/null || echo '?'))"
  for spec in \
    "$DRIVER_BIN|$DRIVER_SHA|KBL Metal driver" \
    "$PLUGIN|$PLUGIN_SHA|IGC compiler plugin" \
    "$LIBIGC|$LIBIGC_SHA|libigc" \
    "$GPUENCODE|$GPUENCODE_SHA|runtime.gpuencode.split" \
    "$IGC64|$IGC64_SHA|runtime.igc64.split"; do
    IFS='|' read -r f want label <<< "$spec"
    if [ -f "$f" ] && [ "$(sha "$f")" = "$want" ]; then
      say "  [OK]   $label"
    else
      say "  [MISS] $label  ($f)"
      rc=1
    fi
  done
  if [ -f "$DRIVER_BUNDLE/Contents/MacOS/libigdmd.dylib" ] && codesign --verify --strict --deep "$DRIVER_BUNDLE" >/dev/null 2>&1; then
    say "  [OK]   driver bundle signature"
  else
    say "  [FAIL] driver bundle signature"; rc=1
  fi
  if [ -f "$PLUGIN" ] && codesign --verify --strict "$PLUGIN" >/dev/null 2>&1; then
    say "  [OK]   IGC plugin signature"
  else
    say "  [FAIL] IGC plugin signature"; rc=1
  fi
  if [ -f "$MANIFEST" ]; then
    say "  [OK]   pre-patch backup manifest: $MANIFEST"
  else
    say "  [INFO] no pre-patch backup yet (install has not been run)"
  fi
  return $rc
}

case "${1:-}" in
  --help|-h)
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
    exit 0
    ;;
  --status)
    status_report || true
    exit 0
    ;;
  "") ;;
  *) die "未知参数 / unknown argument: $1" ;;
esac

if [ "$(id -u)" -ne 0 ]; then
  say "需要管理员权限，正在请求 sudo… / Administrator permission required; requesting sudo..."
  exec sudo /bin/bash "$0" "$@"
fi

[ "$(uname -m)" = "x86_64" ] || die "仅支持 x86_64 / x86_64 only"
BUILD="$(sw_vers -buildVersion 2>/dev/null || echo unknown)"
[ "$BUILD" = "$TARGET_BUILD" ] || die "仅适用于 macOS 15.8.3 (24H241)，当前构建为 $BUILD / requires build 24H241, got $BUILD"

say "== 预检 / Preflight =="
check_file_sha "$HERE/AppleIntelKBLGraphicsMTLDriver.bundle/Contents/MacOS/AppleIntelKBLGraphicsMTLDriver" "$DRIVER_SHA" "payload driver"
check_file_sha "$HERE/r90/libMTLIGCCompilerPlugin.dylib" "$PLUGIN_SHA" "payload plugin"
check_file_sha "$HERE/r90/runtime.gpuencode.split" "$GPUENCODE_SHA" "payload gpuencode split"
codesign --verify --strict --deep "$HERE/AppleIntelKBLGraphicsMTLDriver.bundle" >/dev/null 2>&1 \
  || die "payload driver bundle 签名无效 / invalid signature"
codesign --verify --strict "$HERE/r90/libMTLIGCCompilerPlugin.dylib" >/dev/null 2>&1 \
  || die "payload plugin 签名无效 / invalid signature"
check_file_sha "$STOCK_LIBIGC" "$LIBIGC_SHA" "system stock libigc"
check_file_sha "$STOCK_IGC64" "$IGC64_SHA" "system stock runtime.igc64.split"
say "  [OK] payload 与系统原文件校验通过 / payload and stock inputs verified"

say "== 备份原始文件（仅首次）/ Back up original files (first run only) =="
if [ ! -f "$MANIFEST" ]; then
  mkdir -p "$BACKUP_DIR/r90"
  if [ -e "$DRIVER_BUNDLE" ]; then
    rm -rf "$BACKUP_DIR/AppleIntelKBLGraphicsMTLDriver.bundle"
    cp -Rp "$DRIVER_BUNDLE" "$BACKUP_DIR/AppleIntelKBLGraphicsMTLDriver.bundle"
    had_driver=1
  else
    had_driver=0
  fi
  had_plugin=0; had_libigc=0; had_gpuencode=0; had_igc64=0
  [ -f "$PLUGIN" ]    && { cp -p "$PLUGIN"    "$BACKUP_DIR/r90/libMTLIGCCompilerPlugin.dylib"; had_plugin=1; }
  [ -f "$LIBIGC" ]    && { cp -p "$LIBIGC"    "$BACKUP_DIR/r90/libigc.dylib"; had_libigc=1; }
  [ -f "$GPUENCODE" ] && { cp -p "$GPUENCODE" "$BACKUP_DIR/r90/runtime.gpuencode.split"; had_gpuencode=1; }
  [ -f "$IGC64" ]     && { cp -p "$IGC64"     "$BACKUP_DIR/r90/runtime.igc64.split"; had_igc64=1; }
  {
    echo "build=$BUILD"
    echo "had_driver=$had_driver"
    echo "had_plugin=$had_plugin"
    echo "had_libigc=$had_libigc"
    echo "had_gpuencode=$had_gpuencode"
    echo "had_igc64=$had_igc64"
  } > "$MANIFEST"
  chown -R root:wheel "$BACKUP_DIR"
  say "  [OK] 已备份到 / backed up to $BACKUP_DIR"
else
  say "  [OK] 已存在原始备份，保留不动 / existing original backup kept: $BACKUP_DIR"
fi

install_file_atomic() {
  local src="$1" dst="$2" mode="$3" tmp
  mkdir -p "$(dirname "$dst")"
  tmp="$(dirname "$dst")/.sequoia-metal-tmp-$(basename "$dst").$$"
  rm -f "$tmp"
  cp "$src" "$tmp"
  chown root:wheel "$tmp"
  chmod "$mode" "$tmp"
  xattr -cr "$tmp" >/dev/null 2>&1 || true
  mv -f "$tmp" "$dst"
}

say "== 安装 KBL Metal 驱动 / Install KBL Metal driver =="
mkdir -p "$DRIVER_DIR"
TMP_BUNDLE="$DRIVER_DIR/.AppleIntelKBLGraphicsMTLDriver.bundle.sequoia-tmp.$$"
OLD_BUNDLE="$DRIVER_DIR/.AppleIntelKBLGraphicsMTLDriver.bundle.sequoia-old.$$"
rm -rf "$TMP_BUNDLE" "$OLD_BUNDLE"
cp -Rp "$HERE/AppleIntelKBLGraphicsMTLDriver.bundle" "$TMP_BUNDLE"
chown -R root:wheel "$TMP_BUNDLE"
chmod 755 "$TMP_BUNDLE/Contents/MacOS/AppleIntelKBLGraphicsMTLDriver" "$TMP_BUNDLE/Contents/MacOS/libigdmd.dylib"
xattr -cr "$TMP_BUNDLE" >/dev/null 2>&1 || true
codesign --verify --strict --deep "$TMP_BUNDLE" >/dev/null 2>&1 \
  || { rm -rf "$TMP_BUNDLE"; die "临时驱动签名校验失败 / temp driver signature invalid"; }
[ -e "$DRIVER_BUNDLE" ] && mv "$DRIVER_BUNDLE" "$OLD_BUNDLE"
mv "$TMP_BUNDLE" "$DRIVER_BUNDLE"
rm -rf "$OLD_BUNDLE"
[ "$(sha "$DRIVER_BIN")" = "$DRIVER_SHA" ] || die "驱动安装后哈希不符 / installed driver hash mismatch"
say "  [OK] /Library/GPUBundles/AppleIntelKBLGraphicsMTLDriver.bundle"

say "== 安装 IGC 编译组件 / Install IGC compiler components =="
install_file_atomic "$HERE/r90/libMTLIGCCompilerPlugin.dylib" "$PLUGIN" 755
install_file_atomic "$STOCK_LIBIGC" "$LIBIGC" 755
install_file_atomic "$HERE/r90/runtime.gpuencode.split" "$GPUENCODE" 644
install_file_atomic "$STOCK_IGC64" "$IGC64" 644
[ "$(sha "$PLUGIN")" = "$PLUGIN_SHA" ] || die "plugin 安装后哈希不符 / installed plugin hash mismatch"
[ "$(sha "$LIBIGC")" = "$LIBIGC_SHA" ] || die "libigc 安装后哈希不符 / installed libigc hash mismatch"
[ "$(sha "$GPUENCODE")" = "$GPUENCODE_SHA" ] || die "gpuencode split 安装后哈希不符 / mismatch"
[ "$(sha "$IGC64")" = "$IGC64_SHA" ] || die "igc64 split 安装后哈希不符 / mismatch"
codesign --verify --strict "$PLUGIN" >/dev/null 2>&1 || die "plugin 签名校验失败 / plugin signature invalid"
say "  [OK] $R90"

say "== 清理 Metal 着色器缓存 / Clear Metal shader caches =="
while IFS= read -r d; do
  [ -n "$d" ] || continue
  rm -rf "$d"
done < <(find /private/var/folders -type d -name 'com.apple.metal' 2>/dev/null || true)
say "  [OK] 旧缓存已清理；下次启动会按新驱动重新编译 / old caches removed; rebuilt on next boot"

say ""
say "安装完成 / Installation complete."
say "下一步 / Next steps:"
say "  1. 把最终 Metal 版 EFI（本仓库的 EFI/OC/config.plist，已填入你自己的 SMBIOS）放回 ESP；"
say "     Put the final Metal EFI config (this repo's EFI/OC/config.plist with your own SMBIOS) on the ESP;"
say "  2. 确认 boot-args 中没有 -igfxvesa / make sure boot-args has no -igfxvesa;"
say "  3. 重启进入 Sequoia，登录后运行 ./Verify-Metal.command 验证 / reboot into Sequoia and run ./Verify-Metal.command."
