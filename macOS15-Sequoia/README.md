# Surface Go 2 4425Y · macOS Sequoia 15.8.3 (24H241)

![macOS 15 Sequoia Metal 桌面 / Metal-accelerated Sequoia desktop](Screenshot-macOS15.png)

**图：本机 Surface Go 2（Pentium Gold 4425Y）正常启动 macOS Sequoia 15.8.3 (24H241) 并启用 Metal 加速的桌面截图；“关于本机”显示 Intel UHD Graphics 615、Sequoia 15.8.3，序列号已隐藏。** / **Screenshot of macOS Sequoia 15.8.3 (24H241) booted with Metal acceleration on this Surface Go 2 (Pentium Gold 4425Y). “About This Mac” shows Intel UHD Graphics 615 and Sequoia 15.8.3; the serial number is redacted.**

仓库总览 / Repository index: [README](../README.md) · [macOS 12 Monterey](../macOS12-Monterey/README.md) · [macOS 13 Ventura](../macOS13-Ventura/README.md) · **macOS 15 Sequoia**

## 实机结果 / Verified result

| 项目 / Item | 实测 / Observed |
| --- | --- |
| 设备 / Device | Microsoft Surface Go 2 · Pentium Gold 4425Y · 8 GB · UHD Graphics 615 |
| 系统 / OS | macOS 15.8.3 (24H241)，x86_64 / x86_64 |
| 启动 / Boot | 最终 EFI 下正常进入 Metal 桌面；`IntelAccelerator` 存在，`system_profiler` 报告 `Metal Support: Metal 3`。 / Boots to the Metal desktop with the final EFI; `IntelAccelerator` is present and `system_profiler` reports `Metal Support: Metal 3`. |
| 金属绘制验证 / Metal draw check | `Patches/Verify-Metal.command` 及 37×29 三角形绘制/像素回读探针通过（`all_red`）。 / `Patches/Verify-Metal.command` and the 37×29 triangle draw/readback probe pass (`all_red`). |
| 应用 / Apps | Flutter/Metal 应用 CuteCloud 0.8.94 可启动并显示界面。 / Flutter/Metal app CuteCloud 0.8.94 launches and renders. |
| 其余硬件 / Other hardware | Wi-Fi 驱动（itlwm）与 Realtek 读卡器 kext 已包含在 EFI；触控、音频、休眠、蓝牙、摄像头等未在 Sequoia 下完整验证。 / Wi-Fi (itlwm) and Realtek card-reader kexts are in the EFI; touch, audio, sleep, Bluetooth, camera etc. were not fully verified on Sequoia. |

> **重要 / Important**
> 本目录的 Metal 支持依赖针对 **macOS 15.8.3 (24H241)** 精确构建修改的 Apple 用户态组件（`AppleIntelKBLGraphicsMTLDriver` 与 IGC 编译插件）以及自有 CA 的 AMFI 锚点。只适用于同机型、同构建；系统更新或 MobileAsset 更新覆盖这些文件后需要重新安装补丁。修改系统文件前请完整备份。
>
> Metal support here relies on Apple userspace components modified for the exact **macOS 15.8.3 (24H241)** build (`AppleIntelKBLGraphicsMTLDriver` and the IGC compiler plugin) plus an AMFI anchor from a project-owned CA. Use only on this machine type and build; reinstall the patches after a system or MobileAsset update overwrites them. Back up fully before modifying system files.

## 为什么需要补丁 / Why patches are needed

Pentium Gold 4425Y 没有 AVX/AVX2/BMI2，而 macOS 15 的 KBL Metal 驱动、着色器编译插件（IGC）以及 Safari 的 JavaScriptCore 在 x86_64 路径上会执行这些指令，导致：

The Pentium Gold 4425Y has no AVX/AVX2/BMI2. On x86_64, macOS 15's KBL Metal driver, shader compiler plugin (IGC) and Safari's JavaScriptCore execute such instructions, causing:

- 使用原厂 `AppleIntelKBLGraphicsMTLDriver` 时进程/WindowServer 触发 `SIGILL`（非法指令）；/ processes or WindowServer hit `SIGILL` (illegal instruction) with the stock `AppleIntelKBLGraphicsMTLDriver`;
- Metal 着色器编译阶段崩溃或报 `CompilerError`；/ crashes or `CompilerError` during Metal shader compilation;
- Safari 页面 `WebContent` 在复杂脚本 JIT 时 `SIGILL`。 / Safari `WebContent` hits `SIGILL` when complex JavaScript JITs (optional patch below).

补丁组合 / Patch set:

| 组件 / Component | 位置 / Location | 作用 / Purpose |
| --- | --- | --- |
| Patched KBL Metal driver (R252) | `/Library/GPUBundles/AppleIntelKBLGraphicsMTLDriver.bundle` | 将该 CPU 不支持的 AVX/BMI 指令翻译为 SSE/标量等价指令。 / Translates unsupported AVX/BMI instructions to SSE/scalar equivalents. |
| Patched IGC compiler plugin (R151, own-CA signed) + patched `runtime.gpuencode.split` (R181) | `/System/Library/AssetsV2/r90.bundle/Contents/MacOS/` | 让 Metal 着色器编译在无 AVX 的 CPU 上工作。 / Lets Metal shader compilation work on the no-AVX CPU. |
| `AMFIAnchor.kext` + `SequoiaR108Anchor.kext` | `EFI/OC/Kexts`（`Kernel → Add`） | 由 `AMFIAnchor` 登记项目自有 CA，信任自签的 IGC 插件；并允许 ad-hoc 签名的修改版驱动加载。 / `AMFIAnchor` registers the project CA that trusts the self-signed IGC plugin and lets the ad-hoc-signed patched driver load. |
| `NoAVXFSCompressionTypeZlib-AVXpel.kext` | `EFI/OC/Kexts` | 避免非 AVX CPU 读取 APFS 压缩文件时内核崩溃。 / Avoids kernel panic when reading APFS-compressed files on a non-AVX CPU. |
| Optional Safari JSC AVX fix (R251) | 见 [Optional/Safari-JSC-AVX](Optional/Safari-JSC-AVX/README.md) | 修复 Safari/WebKit 的 JavaScriptCore 硬编码 AVX 问题（不影响 Metal 启用）。 / Fixes JavaScriptCore assuming AVX in Safari/WebKit (not required for Metal). |

## 目录与文件说明 / Directory and file guide

| 路径 / Path | 说明（中 / EN） |
| --- | --- |
| `Screenshot-macOS15.png` | 正常启动 Metal 加速的实机截图（序列号已隐藏）。 / Proof screenshot of the Metal-accelerated boot (serial redacted). |
| `EFI/` | **最终 Metal 启动 EFI**：`BOOT/BOOTx64.efi`、`OC/config.plist`（无 `-igfxvesa`）、ACPI、Drivers、Kexts、`OpenCore.efi`。已去除机器序列号/MLB/UUID/ROM 与本机 NVRAM 启动项。 / **Final Metal-ready EFI**: `BOOT/BOOTx64.efi`, `OC/config.plist` (no `-igfxvesa`), ACPI, Drivers, Kexts, `OpenCore.efi`. Machine serial/MLB/UUID/ROM and local NVRAM boot entries are removed. |
| `VESA/config.plist` | **初始 VESA 启动配置**：与最终配置相同，仅 `boot-args` 多 `-igfxvesa`，用于安装和打补丁阶段。 / **Initial VESA boot config**: identical to the final config except `boot-args` includes `-igfxvesa`, used for installation and patch installation. |
| `Patches/` | 修改版 KBL 驱动 bundle、IGC 插件与 split、安装/回滚/验证脚本、Metal 探针。详见 [Patches/README.md](Patches/README.md)。 / Patched KBL driver bundle, IGC plugin and split, install/rollback/verify scripts, Metal probe. See [Patches/README.md](Patches/README.md). |
| `Optional/Safari-JSC-AVX/` | 可选的 Safari/JavaScriptCore 无 AVX 修复工具与说明。 / Optional Safari/JavaScriptCore no-AVX patch tools and guide. |
| `EFI-SHA256SUMS.txt` | EFI 文件校验清单（修改 SMBIOS 前先校验）。 / EFI checksum list (verify before personalizing SMBIOS). |
| `PATCHES-SHA256SUMS.txt` | `Patches/` 与 `VESA/` 的校验清单。 / Checksum list for `Patches/` and `VESA/`. |

## 从初始 VESA 到 Metal 加速的步骤 / Steps from initial VESA to Metal acceleration

### 0. 准备 / Prerequisites

1. 一台同机型设备（Surface Go 2 / Pentium Gold 4425Y / UHD Graphics 615 / SSD）和 **macOS Sequoia 15.8.3 完整安装器（Build 24H241）**；一个 16 GB 以上 U 盘；可用的备份介质（至少备份原 EFI 和重要数据）。 / A matching device (Surface Go 2 / Pentium Gold 4425Y / UHD Graphics 615 / SSD), the **full macOS Sequoia 15.8.3 installer (Build 24H241)**, a 16 GB+ USB drive, and backup media (at least back up your existing EFI and data).
2. 在任意可用的 Mac 上用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 为 **`MacBookPro15,2`** 生成自己的序列号、MLB、UUID 与 ROM（参考 [Dortania SMBIOS 指南](https://dortania.github.io/OpenCore-Install-Guide/config.plist/kaby-lake.html#platforminfo)）。把身份填入 `EFI/OC/config.plist` 和 `VESA/config.plist` 的 `PlatformInfo → Generic`（两者使用同一身份）。发布版这些字段为空/全零，请勿用空身份登录 Apple 服务。 / On a working Mac, use [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) to generate your own serial, MLB, UUID and ROM for **`MacBookPro15,2`** (see the [Dortania SMBIOS guide](https://dortania.github.io/OpenCore-Install-Guide/config.plist/kaby-lake.html#platforminfo)). Enter the same identity under `PlatformInfo → Generic` in both `EFI/OC/config.plist` and `VESA/config.plist`. The published fields are empty/zero; do not sign in to Apple services with blank identity.
3. 使用补丁前请确认构建号 / Check the build before applying patches:

   ```bash
   sw_vers -productVersion   # 应为 15.8.3 / expected 15.8.3
   sw_vers -buildVersion     # 应为 24H241 / expected 24H241
   ```

4. 本配置为实测可用而设置了 `csr-active-config = 03080000`（0x803）、`SecureBootModel = Disabled`、禁用 Library Validation 的内核补丁，以及自有 CA 的 AMFI 锚点（`AMFIAnchor.kext` + `SequoiaR108Anchor.kext`），会削弱系统完整性/代码签名保护。请仅在信任来源和自行备份的前提下使用；不要用于日常敏感环境。 / The tested profile sets `csr-active-config = 03080000` (0x803), `SecureBootModel = Disabled`, a kernel patch disabling library validation, and an AMFI anchor from a private CA (`AMFIAnchor.kext` + `SequoiaR108Anchor.kext`), weakening system integrity/code-signing protection. Use only with trusted sources and backups; avoid sensitive use.

### 1. 制作安装 U 盘并以 VESA 模式安装 / Create the installer USB and install in VESA mode

1. 制作安装 U 盘（会抹掉 U 盘）： / Create the installer USB (erases the USB drive):

   ```bash
   sudo /Applications/Install\ macOS\ Sequoia.app/Contents/Resources/createinstallmedia --volume /Volumes/MyUSB
   ```

2. 挂载 U 盘的 FAT32 EFI 系统分区（ESP），复制本目录的 `EFI/BOOT` 与 `EFI/OC` 到 U 盘 `EFI/`，然后用 `VESA/config.plist` 替换 `EFI/OC/config.plist`： / Mount the USB's FAT32 EFI System Partition (ESP), copy `EFI/BOOT` and `EFI/OC` from this directory to the USB `EFI/`, then replace `EFI/OC/config.plist` with `VESA/config.plist`:

   ```bash
   diskutil list
   sudo diskutil mount diskXs1
   cp -R EFI/BOOT EFI/OC /Volumes/EFI/
   cp VESA/config.plist /Volumes/EFI/OC/config.plist
   plutil -p /Volumes/EFI/OC/config.plist | grep boot-args
   # 应看到 / should show: ... sg2seq=install1 -igfxvesa
   ```

   这里 VESA 配置的 `boot-args` 为 `-v keepsyms=1 debug=0x100 sg2seq=install1 -igfxvesa`，因此 GPU 加速被跳过，系统以 VESA 基本帧缓冲显示。 / This VESA config uses `boot-args = -v keepsyms=1 debug=0x100 sg2seq=install1 -igfxvesa`, so GPU acceleration is skipped and the system uses the basic VESA framebuffer.

3. 从 U 盘启动 Surface（与 Monterey/Ventura 配置相同的 OpenCore 启动方式），在 OpenCore 菜单选择 Sequoia 安装器。用“磁盘工具”把目标卷格式化为 APFS，安装 macOS Sequoia。安装过程中画面为 VESA 非加速模式，属正常现象。 / Boot the Surface from the USB (same OpenCore boot approach as the Monterey/Ventura setups) and select the Sequoia installer in OpenCore. Format the target volume as APFS in Disk Utility and install macOS Sequoia. The display runs in VESA non-accelerated mode during installation; this is expected.

4. 安装完成后仍用上述 **VESA 配置** 从 U 盘（或先复制到目标盘 ESP）启动刚安装好的 Sequoia，登录桌面。此时没有 Metal 加速。 / After installation, boot the new Sequoia volume with the **VESA config** (from the USB, or after copying the EFI to the target disk ESP) and log in. Metal is not active yet.

### 2. 在 VESA 会话中安装 Metal 补丁 / Install the Metal patches in the VESA session

1. 把本 `macOS15-Sequoia` 目录复制到本机（例如 `~/Desktop/macOS15-Sequoia`）。 / Copy this `macOS15-Sequoia` folder onto the machine (e.g. `~/Desktop/macOS15-Sequoia`).
2. 打开“终端”，运行安装脚本（会请求管理员密码）： / Open Terminal and run the installer (asks for an administrator password):

   ```bash
   cd ~/Desktop/macOS15-Sequoia/Patches
   sudo ./Install-Metal-Patches.command
   ```

   脚本会 / The script will:
   - 校验 macOS 构建为 `24H241`，并校验仓库内补丁文件以及系统原文件（`libigc.dylib`、`runtime.igc64.split`）的 SHA-256；不匹配即退出，不修改系统。 / Verify the macOS build is `24H241` and check SHA-256 of repo payloads and stock system files (`libigc.dylib`, `runtime.igc64.split`); abort without changes on mismatch.
   - 首次运行时把原始文件备份到 `/Library/Sequoia-Metal-Patches/backup/`（含 manifest）。 / Back up original files on first run to `/Library/Sequoia-Metal-Patches/backup/` (with a manifest).
   - 安装修改版 `AppleIntelKBLGraphicsMTLDriver.bundle` 到 `/Library/GPUBundles/`（使用目录替换，避免旧 inode 代码签名缓存）。 / Install the patched `AppleIntelKBLGraphicsMTLDriver.bundle` into `/Library/GPUBundles/` via directory replacement (avoids stale inode code-signing caches).
   - 安装修改版 IGC 插件和 `runtime.gpuencode.split`，并从系统原位置复制 `libigc.dylib` 与 `runtime.igc64.split` 到 `/System/Library/AssetsV2/r90.bundle/Contents/MacOS/`。 / Install the patched IGC plugin and `runtime.gpuencode.split`, and copy stock `libigc.dylib` and `runtime.igc64.split` to `/System/Library/AssetsV2/r90.bundle/Contents/MacOS/`.
   - 清理旧的 `com.apple.metal` 着色器缓存。 / Clear old `com.apple.metal` shader caches.
3. 可用只读方式检查补丁状态 / Read-only status check:

   ```bash
   ./Install-Metal-Patches.command --status
   ```

### 3. 切换到最终 Metal EFI 并启动 / Switch to the final Metal EFI and boot

1. 确认目标磁盘 ESP 上使用本目录的最终 `EFI`（`EFI/OC/config.plist` 中 `boot-args` **不含** `-igfxvesa`），并且你已经把自己的 SMBIOS 身份填入这个最终 `config.plist`。 / Make sure the target disk ESP uses this directory's final `EFI` (`EFI/OC/config.plist` has **no** `-igfxvesa` in `boot-args`) and that your own SMBIOS identity is filled into that final `config.plist`.

   ```bash
   diskutil list
   sudo diskutil mount diskXs1
   # 备份并替换 EFI/OC 与 EFI/BOOT；保留自己已有的 EFI/Microsoft 等其它系统引导文件
   # Back up and replace EFI/OC and EFI/BOOT; keep existing EFI/Microsoft or other OS boot files
   sudo rm -rf /Volumes/EFI/EFI/OC /Volumes/EFI/EFI/BOOT
   sudo cp -R ~/Desktop/macOS15-Sequoia/EFI/BOOT ~/Desktop/macOS15-Sequoia/EFI/OC /Volumes/EFI/EFI/
   ```

   最终配置的 `boot-args` 为 `-v keepsyms=1 debug=0x100 sg2seq=install1`（无 `-igfxvesa`），并会删除/覆盖 NVRAM 中的旧 `boot-args`。 / The final config uses `boot-args = -v keepsyms=1 debug=0x100 sg2seq=install1` (no `-igfxvesa`) and removes/overrides stale NVRAM `boot-args`.
2. 重启 Surface，在 OpenCore 菜单选择 Sequoia 启动。首次 Metal 启动会重新编译 Metal 着色器缓存，可能比平时慢；登录后应看到正常加速桌面。 / Reboot, select Sequoia in OpenCore. The first Metal boot rebuilds shader caches and may take longer; after login the accelerated desktop should appear.

### 4. 验证 Metal 加速 / Verify Metal acceleration

```bash
cd ~/Desktop/macOS15-Sequoia/Patches
./Verify-Metal.command
```

脚本只读检查：构建 `24H241`、`boot-args` 无 `-igfxvesa`、驱动/插件/`libigc`/两个 split 的 SHA-256、驱动与插件的代码签名、`IntelAccelerator`、`system_profiler` 的 Metal 支持，并运行 `tools/metal_probe`（37×29 三角形绘制 + 像素回读，要求 `all_red`）。全部通过时输出 `RESULT: PASS` 并返回 0。 / The read-only script checks build `24H241`, absence of `-igfxvesa`, SHA-256 of driver/plugin/`libigc`/both splits, code signatures, `IntelAccelerator`, `system_profiler` Metal support, and runs `tools/metal_probe` (37×29 triangle draw + pixel readback, expects `all_red`). It prints `RESULT: PASS` and exits 0 only when everything passes.

也可以在“系统信息 → 图形卡/显示器”或下面命令看到 `Metal Support: Metal 3`： / You can also check “System Information → Graphics/Displays” or:

```bash
system_profiler SPDisplaysDataType | grep -E 'Chipset Model|Metal'
```

### 5. 可选：Safari/WebKit 无 AVX 修复 / Optional: Safari/WebKit no-AVX fix

Safari 在无 AVX 的 CPU 上执行复杂 JavaScript 时，WebContent 会因 JIT 生成的 AVX 指令 `SIGILL`。此修复不在 Metal 启动路径上，但可让 Safari 正常浏览；仅适用于 `24H241`，需要 root 并重建 Preboot cryptex（约数十分钟），完成后需重启。详见 [Optional/Safari-JSC-AVX/README.md](Optional/Safari-JSC-AVX/README.md)。 / On this no-AVX CPU Safari's WebContent can hit `SIGILL` when JIT-compiled JavaScript executes AVX instructions. This fix is not on the Metal boot path but makes Safari usable; it is specific to `24H241`, needs root, rebuilds the Preboot cryptex (tens of minutes) and requires a reboot. See [Optional/Safari-JSC-AVX/README.md](Optional/Safari-JSC-AVX/README.md).

```bash
cd ~/Desktop/macOS15-Sequoia/Optional/Safari-JSC-AVX
sudo /usr/bin/python3 Apply-SafariAVX.command --apply
# 重启后 / after reboot
./Verify-SafariAVX.command
```

### 6. 回滚 / Rollback

1. 驱动与 IGC 补丁： / Driver and IGC patches:

   ```bash
   cd ~/Desktop/macOS15-Sequoia/Patches
   sudo ./Rollback-Metal-Patches.command
   ```

   脚本从 `/Library/Sequoia-Metal-Patches/backup/` 还原安装前文件（原始系统中不存在的文件会被移除），重启或新进程生效。 / The script restores pre-install files from `/Library/Sequoia-Metal-Patches/backup/` (removes files that did not exist originally); effective after reboot or for new processes.

2. 回到 VESA 启动：把 `VESA/config.plist` 复制为 ESP 上的 `EFI/OC/config.plist`（保留你自己的 SMBIOS 身份），重启即可。 / To return to VESA boot: copy `VESA/config.plist` over `EFI/OC/config.plist` on the ESP (keeping your SMBIOS identity) and reboot.
3. Safari 补丁：`sudo /usr/bin/python3 Rollback-SafariAVX.command` 后重启。 / Safari patch: `sudo /usr/bin/python3 Rollback-SafariAVX.command`, then reboot.

## 校验 / Checksums

在修改任何配置之前，在本目录运行： / Before modifying anything, run in this directory:

```bash
shasum -a 256 -c EFI-SHA256SUMS.txt
shasum -a 256 -c PATCHES-SHA256SUMS.txt
```

## 注意事项与限制 / Notes and limitations

- **仅支持 24H241**：补丁的站点、签名与哈希均针对 macOS 15.8.3 (24H241)。其他构建/小版本会拒绝安装；系统更新或 MobileAsset 更新可能覆盖 `/Library/GPUBundles`、`r90.bundle` 或 cryptex，需要重新检查并按新构建制备补丁。 / **Build 24H241 only**: patch sites, signatures and hashes target macOS 15.8.3 (24H241). Other builds are refused by the installer; system or MobileAsset updates may overwrite `/Library/GPUBundles`, `r90.bundle` or the cryptex, requiring re-checking and new patches for the new build.
- 更新驱动后若个别应用仍使用旧 Metal 缓存而花屏/缺字，注销重启或清理 `com.apple.metal` 缓存；安装脚本已自动清理一次。 / If an app shows stale rendering after a driver change, log out/reboot or clear `com.apple.metal` caches; the installer already clears them once.
- 触控、音频（需 AppleALC）、蓝牙、休眠/唤醒、摄像头、DRM、iCloud/Apple 服务等未在 Sequoia 上完整验证；EFI 中的 `itlwm.kext` 需要另行安装 HeliPort 客户端配置 Wi-Fi。 / Touch, audio (needs AppleALC), Bluetooth, sleep/wake, camera, DRM and iCloud/Apple services were not fully verified on Sequoia; `itlwm.kext` in the EFI needs the HeliPort client for Wi-Fi configuration.
- 修改版 Apple 组件与自签插件仅为本机 CPU 兼容目的提供，Apple 原组件许可仍然适用。 / Modified Apple components and the self-signed plugin are provided only for CPU compatibility here; Apple's original component licenses still apply.
- 相关上游 / Related upstream: [b00t0x/AMFIAnchor](https://github.com/b00t0x/AMFIAnchor)（AMFI 锚点机制 / AMFI anchor mechanism）、Acidanthera（Lilu、WhateverGreen、VirtualSMC、CryptexFixup 等）、OpenIntelWireless（itlwm）、RealtekCardReader。
