# 可选：Safari / JavaScriptCore 无 AVX 修复 / Optional: Safari / JavaScriptCore no-AVX fix

上级说明 / Parent guide: [macOS15-Sequoia](../../README.md)

**此补丁与 Metal 加速无关，仅用于修复 Safari 在无 AVX CPU 上的 WebContent 崩溃。 / This patch is unrelated to Metal acceleration; it only fixes Safari WebContent crashes on the no-AVX CPU.**

## 症状 / Symptom

在 Pentium Gold 4425Y（无 AVX）上，macOS 15 的 JavaScriptCore 在 x86_64 构建里硬编码认为 CPU 支持 AVX；页面复杂脚本进入 JIT 后执行 VEX/AVX 指令，`com.apple.WebKit.WebContent` 触发 `SIGILL`，Safari 显示 “A problem repeatedly occurred with …”。 / On the Pentium Gold 4425Y (no AVX), macOS 15's x86_64 JavaScriptCore hardcodes AVX as supported; once complex page scripts JIT, VEX/AVX instructions cause `com.apple.WebKit.WebContent` to hit `SIGILL` and Safari shows “A problem repeatedly occurred with …”.

## 修复 / Fix

修改 sealed OS cryptex 内 dyld 子缓存中的 JavaScriptCore 镜像，把 AVX 特性状态强制为“不支持”，让 JIT 走 SSE 回退路径；同时更新该子缓存的页哈希与 ad-hoc 签名。因为 `/System/Volumes/Preboot/Cryptexes/OS` 只是只读 graft 视图，脚本会重建并重新封存 `cryptex1/current/os.dmg`、`os.clone.dmg`、`os.dmg.root_hash`。 / Patches the JavaScriptCore image in the sealed OS cryptex dyld subcache so the AVX feature state reports unsupported, making the JIT take SSE fallback paths; page hashes and the ad-hoc signature are updated too. Because `/System/Volumes/Preboot/Cryptexes/OS` is a read-only graft view, the script rebuilds and reseals `cryptex1/current/os.dmg`, `os.clone.dmg` and `os.dmg.root_hash`.

## 使用 / Usage

需要 macOS 15.8.3 (24H241)、管理员权限、Python 3（脚本使用 `/usr/bin/python3`）和足够的 Preboot 空间。 / Requires macOS 15.8.3 (24H241), administrator rights, Python 3 (`/usr/bin/python3`) and free Preboot space.

```bash
# 安装（约需数十分钟）；完成后重启生效 / install (takes tens of minutes); reboot to apply
sudo /usr/bin/python3 Apply-SafariAVX.command --apply

# 重启后验证 / verify after reboot
./Verify-SafariAVX.command

# 查看状态（只读）/ status (read-only)
/usr/bin/python3 Apply-SafariAVX.command --status

# 回滚，然后重启 / rollback, then reboot
sudo /usr/bin/python3 Rollback-SafariAVX.command
```

## 文件 / Files

| 文件 / File | 说明 / Description |
| --- | --- |
| `Apply-SafariAVX.command` | 入口：`--apply` 调用 `tools/install_cryptex.py --apply`；`--status` 调用 `tools/patch_jsc_avx.py --status`；`--rollback` 调用回滚。 / Entry point: `--apply` runs `tools/install_cryptex.py --apply`; `--status` runs `tools/patch_jsc_avx.py --status`; `--rollback` restores. |
| `Rollback-SafariAVX.command` | 恢复 `*.r251-orig` 备份镜像与 root hash。 / Restores the `*.r251-orig` backup images and root hash. |
| `Verify-SafariAVX.command` | 检查缓存状态并运行 JavaScriptCore 重 JIT 测试（`JSC_JIT_OK`）。 / Checks cache state and runs heavy-JIT JavaScriptCore tests (`JSC_JIT_OK`). |
| `tools/patch_jsc_avx.py` | JavaScriptCore dyld 子缓存补丁核心（状态 / 应用 / 恢复 / 测试）。 / Core JavaScriptCore dyld subcache patch (status/apply/restore/test). |
| `tools/install_cryptex.py` | 重建 APFS cryptex 镜像、封存、校验、原子替换与回滚（备份 `*.r251-orig`）。 / Rebuilds, seals, checks and atomically swaps the APFS cryptex image; keeps `*.r251-orig` backups. |

## 说明 / Notes

- 仅适用于 24H241 的 dyld 共享缓存；系统更新重建缓存后补丁失效，脚本会识别站点字节不匹配并拒绝改动。 / Specific to the 24H241 dyld shared cache; after an OS update rebuilds the cache the patch is gone, and the script detects mismatched site bytes and refuses to change anything.
- 安装前会自动保留 `os.dmg.r251-orig`、`os.clone.dmg.r251-orig`、`os.dmg.root_hash.r251-orig`；回滚后需重启。 / Creates `os.dmg.r251-orig`, `os.clone.dmg.r251-orig` and `os.dmg.root_hash.r251-orig` before replacing anything; reboot after rollback.
- 这是对系统启动镜像的修改；请先完成 Metal 补丁并确认系统稳定，再考虑应用此可选修复。 / This modifies the boot cryptex image; finish the Metal setup and confirm stability before applying this optional fix.
