#!/bin/bash
# Rollback-Metal-Patches.command — 还原安装 KBL/IGC 补丁前的原始文件。
# Restore the original files saved before installing the KBL/IGC patches.
#
# 用法 / Usage:
#   sudo ./Rollback-Metal-Patches.command     还原（需要重启/新进程生效）
#                                             restore (takes effect on reboot / new processes)
# 还原后若要回到 VESA，请把 VESA/config.plist 放到 EFI/OC/config.plist 再重启。
# If you also want VESA back, copy VESA/config.plist over EFI/OC/config.plist and reboot.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="/Library/Sequoia-Metal-Patches/backup"
MANIFEST="$BACKUP_DIR/manifest"
DRIVER_BUNDLE="/Library/GPUBundles/AppleIntelKBLGraphicsMTLDriver.bundle"
R90="/System/Library/AssetsV2/r90.bundle/Contents/MacOS"
PLUGIN="$R90/libMTLIGCCompilerPlugin.dylib"
LIBIGC="$R90/libigc.dylib"
GPUENCODE="$R90/runtime.gpuencode.split"
IGC64="$R90/runtime.igc64.split"

say() { printf '%s\n' "$*"; }
die() { printf '错误 / ERROR: %s\n' "$*" >&2; exit 1; }

case "${1:-}" in
  --help|-h)
    sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
  "") ;;
  *) die "未知参数 / unknown argument: $1" ;;
esac

if [ "$(id -u)" -ne 0 ]; then
  say "需要管理员权限，正在请求 sudo… / Administrator permission required; requesting sudo..."
  exec sudo /bin/bash "$0" "$@"
fi

[ -f "$MANIFEST" ] || die "找不到安装前备份 / pre-install backup not found: $MANIFEST"

get() { awk -F= -v k="$1" '$1 == k {print $2}' "$MANIFEST" | tail -1; }

say "== 回滚 KBL/IGC 补丁 / Roll back KBL/IGC patches =="

if [ "$(get had_driver)" = "1" ] && [ -d "$BACKUP_DIR/AppleIntelKBLGraphicsMTLDriver.bundle" ]; then
  mkdir -p /Library/GPUBundles
  TMP="/Library/GPUBundles/.AppleIntelKBLGraphicsMTLDriver.bundle.rollback-tmp.$$"
  OLD="/Library/GPUBundles/.AppleIntelKBLGraphicsMTLDriver.bundle.rollback-old.$$"
  rm -rf "$TMP" "$OLD"
  cp -Rp "$BACKUP_DIR/AppleIntelKBLGraphicsMTLDriver.bundle" "$TMP"
  chown -R root:wheel "$TMP"
  [ -e "$DRIVER_BUNDLE" ] && mv "$DRIVER_BUNDLE" "$OLD"
  mv "$TMP" "$DRIVER_BUNDLE"
  rm -rf "$OLD"
  say "  [OK] 已恢复原驱动 bundle / restored original driver bundle"
else
  rm -rf "$DRIVER_BUNDLE"
  say "  [OK] 原始系统没有该 bundle，已移除安装的 bundle / removed installed bundle (none existed before)"
fi

restore_or_remove() {
  local key="$1" name="$2" dest="$3"
  local bak="$BACKUP_DIR/r90/$name"
  if [ "$(get "$key")" = "1" ] && [ -f "$bak" ]; then
    local tmp
    tmp="$(dirname "$dest")/.sequoia-metal-rollback-$(basename "$dest").$$"
    rm -f "$tmp"
    cp -p "$bak" "$tmp"
    chown root:wheel "$tmp"
    mv -f "$tmp" "$dest"
    say "  [OK] 已恢复 / restored $dest"
  else
    rm -f "$dest"
    say "  [OK] 原始系统没有该文件，已移除 / removed installed file $dest"
  fi
}

mkdir -p "$R90"
restore_or_remove had_plugin    libMTLIGCCompilerPlugin.dylib "$PLUGIN"
restore_or_remove had_libigc    libigc.dylib                 "$LIBIGC"
restore_or_remove had_gpuencode runtime.gpuencode.split      "$GPUENCODE"
restore_or_remove had_igc64     runtime.igc64.split          "$IGC64"

say ""
say "回滚完成 / Rollback complete. 重启后生效 / Reboot to apply."
say "备份仍保留在 / backup kept at: $BACKUP_DIR"
say "提示 / Tip: 将 VESA/config.plist 复制为 ESP 上的 EFI/OC/config.plist 后重启可回到 VESA 启动。"
say "          Copy VESA/config.plist over EFI/OC/config.plist on the ESP and reboot to boot in VESA mode."
