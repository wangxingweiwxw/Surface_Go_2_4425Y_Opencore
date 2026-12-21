# macOS 15 Sequoia · Metal 补丁包 / Metal patch pack

本目录包含让 Surface Go 2（Pentium Gold 4425Y，无 AVX/AVX2/BMI2）在 **macOS 15.8.3 (24H241)** 上启用 Metal 加速所需的补丁文件与脚本。安装步骤见 [上级 README](../README.md)。

This directory contains the patched files and scripts that enable Metal acceleration on **macOS 15.8.3 (24H241)** for the Surface Go 2 (Pentium Gold 4425Y, no AVX/AVX2/BMI2). See the [parent README](../README.md) for the full procedure.

## 文件 / Files

| 文件 / File | SHA-256 | 说明 / Description |
| --- | --- | --- |
| `AppleIntelKBLGraphicsMTLDriver.bundle/` | 主程序 `b3f32bdbc62270d1ed4b8b5a3f5cfb2c382f4c12ff15cacbec956746ecd75032` | 基于 24H241 原厂 KBL Metal 驱动的修改版（ad-hoc 签名），把该 CPU 不支持的 AVX/BMI 指令翻译为基线 SSE/标量实现；安装到 `/Library/GPUBundles/`。 / Patched 24H241 stock KBL Metal driver (ad-hoc signed) with unsupported AVX/BMI instructions translated to baseline SSE/scalar code; installed to `/Library/GPUBundles/`. |
| `r90/libMTLIGCCompilerPlugin.dylib` | `fdbee87224cfad930efa4c9935fce3478a664f38028a5abe672126ff87f5e63c` | 修改版 IGC 着色器编译插件（`plugin-r151`），以项目自有 CA “Sequoia R108 Software Signing” 重签，由 EFI 中的 `AMFIAnchor.kext` + `SequoiaR108Anchor.kext` 信任；安装到 `/System/Library/AssetsV2/r90.bundle/Contents/MacOS/`。 / Patched IGC compiler plugin (`plugin-r151`) re-signed by the project CA “Sequoia R108 Software Signing” and trusted via `AMFIAnchor.kext` + `SequoiaR108Anchor.kext`; installed to `/System/Library/AssetsV2/r90.bundle/Contents/MacOS/`. |
| `r90/runtime.gpuencode.split` | `8e443b555ecb7f1d6a1c4ab827ecc290d97daf4ba5ad5b85eca9096874d39036` | 修改版 GPU encode AIR builtin split；安装到同一目录。 / Patched GPU encode AIR builtin split; installed to the same directory. |
| 系统原文件（脚本自动复制） / stock files (copied by script) | `libigc.dylib` `7a7557fd…`；`runtime.igc64.split` `634c34c7…` | 从本机 `AppleIntelGraphicsShared.bundle` 复制到 `r90.bundle/Contents/MacOS/`，脚本会校验哈希。 / Copied from the system's `AppleIntelGraphicsShared.bundle` into `r90.bundle/Contents/MacOS/` with hash checks. |
| `Install-Metal-Patches.command` | — | 安装补丁的脚本（需要 root，默认会请求 sudo）；先校验构建号和所有哈希，再把原文件备份到 `/Library/Sequoia-Metal-Patches/backup/` 后安装。 `--status` 只读检查。 / Installer (root via sudo); verifies build and hashes, backs up originals to `/Library/Sequoia-Metal-Patches/backup/`, then installs. `--status` is read-only. |
| `Rollback-Metal-Patches.command` | — | 从备份恢复安装前的原始驱动与 r90 文件（原始不存在的文件会被移除）。 / Restores pre-install driver and r90 files from the backup (removes files that did not exist before). |
| `Verify-Metal.command` | — | 只读验证 Metal 加速：哈希、签名、`IntelAccelerator`、`system_profiler`、并运行 `tools/metal_probe` 绘制/回读探针。 / Read-only verification: hashes, signatures, `IntelAccelerator`, `system_profiler`, and a draw/readback run of `tools/metal_probe`. |
| `tools/metal_probe`、`tools/metal_probe.m` | 见上级 `PATCHES-SHA256SUMS.txt` | 公开 Metal API 探针（x86_64 可执行文件 + 源码）：37×29 三角形绘制、blit 回读并逐字节校验 `all_red`；含 `--self-test` 离线自测。 / Public-API Metal probe (x86_64 binary + source): 37×29 triangle draw, blit readback and byte-wise `all_red` check; includes `--self-test`. |

## 使用 / Usage

```bash
# 在 VESA 会话中安装 / install from the VESA session
sudo ./Install-Metal-Patches.command
./Install-Metal-Patches.command --status

# 重启进入 Metal 后验证 / verify after rebooting into Metal
./Verify-Metal.command

# 还原 / rollback
sudo ./Rollback-Metal-Patches.command
```

## 说明 / Notes

- 所有哈希与偏移只针对 macOS 15.8.3 (24H241)；脚本遇到其它构建会拒绝执行。 / All hashes and offsets are for macOS 15.8.3 (24H241) only; the script refuses other builds.
- 原文件备份位于 `/Library/Sequoia-Metal-Patches/backup/`（`manifest` 记录原始文件是否存在）。安装脚本不会覆盖已存在的备份。 / Original files are backed up under `/Library/Sequoia-Metal-Patches/backup/` (`manifest` records whether each file existed). The installer never overwrites an existing backup.
- 这些修改版 Apple 二进制仅用于不具备 AVX/BMI2 的 CPU 兼容；Apple 原组件许可条款适用。 / These modified Apple binaries exist only for CPU compatibility on parts without AVX/BMI2; Apple's original component license terms apply.
