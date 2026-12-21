# Surface Go 2 — Pentium Gold 4425Y — macOS Monterey 12.7.6

仓库总览 / Repository index: [README](../README.md) · **macOS 12 Monterey** · [macOS 13 Ventura](../macOS13-Ventura/README.md) · [macOS 15 Sequoia](../macOS15-Sequoia/README.md)

适用于 Microsoft Surface Go 2，Pentium Gold 4425Y、8 GB 内存、128 GB 内置 SSD。本目录的 EFI 在 Monterey 12.7.6 + Windows 10 内置双系统上长期使用。Core m3 和 eMMC 机型仍待验证。

Tested on the Microsoft Surface Go 2 with a Pentium Gold 4425Y, 8 GB RAM and a 128 GB internal SSD. The EFI in this directory is used long-term on an internal dual-boot Monterey 12.7.6 + Windows 10 setup. Core m3 and eMMC variants remain untested.

| 系统 / System | 配置与状态 / Configuration and status |
| --- | --- |
| Monterey 12.7.6 + Windows 10 | [本目录 EFI（v19.1）](EFI/) · 内置双系统，已长期使用。 / Internal dual boot, used long-term. |
| Ventura 13.7.8 (22H730) | [macOS13-Ventura](../macOS13-Ventura/README.md) · 外置 SSD 实验配置。 / Experimental external SSD setup. |
| Sequoia 15.8.3 (24H241) | [macOS15-Sequoia](../macOS15-Sequoia/README.md) · 需要配套 KBL/IGC 补丁才能启用 Metal 加速。 / Requires companion KBL/IGC patches for Metal acceleration. |

下文记录 Monterey 的配置、功能和安装步骤。 / The sections below document the Monterey configuration, features and installation.

## v19.1 更新 / v19.1 update

在 Pentium Gold 4425Y 上，Monterey 读取某些 APFS 压缩文件时，系统解压驱动可能执行 CPU 不支持的 AVX 指令，引发内核崩溃。v19.1 新增 `NoAVXFSCompressionTypeZlib.kext`，仅在 x86_64、Darwin 21.6.0 加载。已在 Monterey 12.7.6（21H1320）确认驱动加载并在启动时匹配。原触发文件的解压结果仍待验证。

On the Pentium Gold 4425Y, reading certain APFS-compressed files in Monterey can cause a kernel panic when the system decompressor executes an unsupported AVX instruction. v19.1 adds `NoAVXFSCompressionTypeZlib.kext` for x86_64 on Darwin 21.6.0. Driver loading and matching at boot were confirmed on Monterey 12.7.6 (21H1320). Decompression of the original triggering file still needs verification.

从 v19 升级时，先备份自己的 EFI。将新增的 kext 复制到 `EFI/OC/Kexts/`，再从本仓库的 `config.plist` 复制同名的 `Kernel → Add` 条目到自己的配置，即可保留现有 SMBIOS 和双启动设置。

To upgrade from v19, back up your EFI, copy the new kext into `EFI/OC/Kexts/`, and copy its entry from `Kernel → Add` in the published `config.plist` into yours. This preserves your existing SMBIOS identity and dual-boot settings.

驱动来源 / Driver source: [OpenCore Legacy Patcher 2.4.1 · Monterey payload](https://github.com/dortania/OpenCore-Legacy-Patcher/blob/2.4.1/payloads/Kexts/Misc/NoAVXFSCompressionTypeZlib-v12.3.1.zip)

## 硬件与系统 / Hardware and software

| 项目 / Item | 配置 / Configuration |
| --- | --- |
| 设备 / Device | Microsoft Surface Go 2 |
| 处理器 / CPU | Intel Pentium Gold 4425Y, 1.70GHz |
| 内存 / Memory | 8GB LPDDR3 |
| 内置存储 / Internal storage | 128GB SSD |
| 核显 / iGPU | Intel UHD Graphics 615 |
| 已验证系统 / Tested OS | macOS Monterey 12.7.6, Darwin 21.6.0 |
| 双启动 / Dual boot | Windows 10 + macOS |
| 引导器 / Bootloader | OpenCore 1.0.5 DEBUG |
| SMBIOS | MacBookPro14,1 |

## 使用前必读 / Important

**Please add your own serial number and UUID by using Gen SMBIOS in this guide.**

**请按下方指南使用 GenSMBIOS 生成并填写自己的序列号和 UUID。**

- [Dortania — Creating your config.plist](https://dortania.github.io/OpenCore-Install-Guide/config.plist/#creating-your-config-plist)
- [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS)

发布版已清空 `EFI/OC/config.plist → PlatformInfo → Generic` 的 `SystemSerialNumber`、`MLB`、`SystemUUID`，并将 `ROM` 置零。使用前填写自己的身份信息：通过 GenSMBIOS 生成与 `MacBookPro14,1` 对应的序列号、MLB 和 UUID，按 Dortania 指南设置本机 ROM。请勿直接使用全空或全零身份登录 Apple 服务。

The public configuration has empty `SystemSerialNumber`, `MLB` and `SystemUUID` fields and a zeroed `ROM` under `EFI/OC/config.plist → PlatformInfo → Generic`. Before use, generate your own serial number, MLB and UUID for `MacBookPro14,1` using GenSMBIOS, and configure your machine's ROM following Dortania. Do not sign in to Apple services with blank or zeroed identity fields.

协议 GUID、驱动二进制 UUID 等通用标识不属于 SMBIOS 机器身份，保留原值以保证配置和驱动完整性。

Protocol GUIDs and driver binary UUIDs are not the machine's SMBIOS identity and are retained for configuration and binary integrity.

## 已验证功能 / Confirmed on the tested device

| 功能 / Feature | 状态及实现方法 / Status and approach |
| --- | --- |
| Windows / macOS 双启动 / Dual boot | OpenCore 菜单选择两套系统；保留磁盘现有 Windows 引导文件。 / OpenCore offers OS selection; retain the disk's existing Windows boot files. |
| 显卡与 Metal / Graphics and Metal | Monterey 下已长期稳定使用；WhateverGreen 配合 SurfaceGo2SHRX 的部分 BMI2 指令兼容支持。 / Long-term stable use reported on Monterey; WhateverGreen with partial BMI2 compatibility supplied by SurfaceGo2SHRX. |
| 触摸屏 / Touchscreen | 基础触摸正常，使用 VoodooI2C / VoodooI2CHID。 / Basic touch works through VoodooI2C / VoodooI2CHID. |
| Type Cover | 键盘、基础触控板输入及合盖触发已验证；完整手势与热插拔仍需测试。 / Keyboard, basic trackpad input and lid-triggered hibernation tested; full gestures and hot-plug need further testing. |
| 电池显示 / Battery reporting | 电量与充电状态正常，使用 VirtualSMC、SMCBatteryManager 和 ECEnabler。 / Battery level and charging status work through VirtualSMC, SMCBatteryManager and ECEnabler. |
| Wi-Fi / 网络 / Networking | 无线联网可用，使用 AirportItlwm。 / Wi-Fi connectivity works through AirportItlwm. |
| App Store | 系统日期、时间正确时连接正常；其他 Apple 服务需独立验证。 / Connectivity works with the correct system date and time; other Apple services require separate testing. |
| 菜单及合盖休眠 / Menu and lid hibernation | 模式 25 休眠及电源键恢复已验证，使用 HibernationFixup 和 Surface 唤醒 ACPI 配置。 / Mode 25 hibernation and power-button resume tested, using HibernationFixup and Surface wake ACPI configuration. |

## 限制与待测项目 / Limitations and pending checks

- **普通 S3 睡眠、开盖自动唤醒：未实现或未确认。** 当前采用写入磁盘的模式 25 休眠，按电源键恢复；短时测试通过不代表过夜续航及所有外设恢复均已验证。
  **Conventional S3 sleep and automatic wake on lid opening are not established.** The current setup uses mode 25 disk hibernation and power-button resume. Short tests do not establish overnight battery life or recovery of every peripheral.
- **AirDrop：当前 Intel 无线方案不提供可用的原生 AirDrop；接力、随航、无线屏幕镜像未验证。**
  **AirDrop: native AirDrop is not available with the current Intel wireless setup; Handoff, Sidecar and wireless screen mirroring are unverified.**
- **摄像头：尚未适配。** Surface Pen 压感、侧键、防误触，多指触摸，自动旋转和旋转后的触摸坐标仍待验证。
  **Cameras are not supported by this configuration.** Surface Pen pressure, buttons and palm rejection, multitouch, automatic rotation and rotated touch coordinates remain unverified.
- 蓝牙稳定性、音频输入输出完整功能、亮度快捷键、USB-C 外接显示、microSD、DRM、iMessage / FaceTime 及休眠后的外设恢复需要进一步检查；包含相关驱动不等于已完成所有功能测试。
  Bluetooth reliability, complete audio I/O, brightness hotkeys, USB-C displays, microSD, DRM, iMessage / FaceTime and peripheral recovery after hibernation need further checks. Bundled drivers do not establish full functionality.
- 曾观察到系统拼音输入法连续拼音候选词异常，尚无明确修复结论。
  Multi-syllable candidate issues have been observed with the system Pinyin input method; a fix has not been confirmed.
- 本机为 SSD 型号；不能据此认定 eMMC 型号内置存储可用。
  The tested device uses an SSD; this does not establish internal-storage support for eMMC variants.

## 安装方法 / Installation

1. 备份现有系统和 EFI，准备可恢复的启动介质。参考 [Dortania 安装指南](https://dortania.github.io/OpenCore-Install-Guide/)制作 Monterey 安装介质。
   Back up your systems and EFI and keep working recovery media. Prepare Monterey installation media using the [Dortania guide](https://dortania.github.io/OpenCore-Install-Guide/).
2. 填写上述 SMBIOS 身份信息，保持其余稳定配置，先在 U 盘上测试。
   Fill in your SMBIOS identity, retain the remaining stable configuration and test from a USB drive first.
3. 将 `EFI/BOOT` 和 `EFI/OC` 放入目标磁盘 **FAT32 EFI 系统分区（ESP）**，确保路径为 `EFI/OC/config.plist`。不要写入 MSR 分区，不要嵌套成 `EFI/EFI`。
   Place `EFI/BOOT` and `EFI/OC` on the target drive's **FAT32 EFI System Partition (ESP)** so the configuration is at `EFI/OC/config.plist`. Do not use the MSR partition or create an `EFI/EFI` nesting.
4. 双系统请保留原有 `EFI/Microsoft` 和 BCD。本仓库不分发 Windows 引导文件或机器专属 BCD。
   For dual boot, preserve your existing `EFI/Microsoft` and BCD. Windows boot files and machine-specific BCD are not distributed here.
5. 使用能引导 OpenCore 的 Surface UEFI 设置，分别验证 macOS 和 Windows。确认正常后再考虑部署到内置 ESP；失败时恢复备份。
   Use Surface UEFI settings that permit OpenCore to boot, and verify both macOS and Windows. Deploy to the internal ESP only after successful testing; restore your backup if needed.

### 休眠设置 / Hibernation settings

EFI 与 macOS 电源设置共同实现休眠；复制 EFI 不会自动应用电源参数。以下为本机验证过的设置，仅面向本仓库的 Monterey 配置：

Hibernation requires both EFI support and macOS power settings. Copying the EFI does not apply power settings automatically. These settings were tested on this device with the Monterey configuration:

```bash
sudo pmset -a hibernatemode 25 sleep 0 powernap 0 proximitywake 0 disablesleep 0
sudo pmset -c womp 0
pmset -g custom
```

`sleep 0` 关闭闲置自动睡眠，不阻止菜单或合盖休眠。恢复时短按电源键，在 OpenCore 选择原 macOS；若有解锁提示则解锁。先完成 macOS 恢复，再切换 Windows。不要把此流程视为开盖即唤醒的 S3 睡眠。

`sleep 0` disables idle automatic sleep, not menu- or lid-triggered hibernation. Resume with a short power-button press, select the original macOS in OpenCore and unlock if prompted. Complete the macOS resume before switching to Windows. This is not conventional S3 sleep with automatic lid-open wake.

## 组件与来源 / Components and credits

- [chaeimseu/Surface_Go_2_Opencore](https://github.com/chaeimseu/Surface_Go_2_Opencore) — Pentium 机型参考与 README 组织参考。 / Pentium reference configuration and README organization.
- [atisDu/Surface_go_opencore](https://github.com/atisDu/Surface_go_opencore) — Surface Go 社区适配参考。 / Community Surface Go reference.
- [jlempen/Surface-Go-2-OpenCore](https://github.com/jlempen/Surface-Go-2-OpenCore) — m3 型号适配参考，不代表本仓库支持 m3。 / Core m3 reference; not a claim of m3 support here.
- [Acidanthera](https://github.com/acidanthera) — OpenCore, Lilu, WhateverGreen, VirtualSMC, AppleALC, CPUFriend, HibernationFixup and related components.
- [OpenIntelWireless](https://github.com/OpenIntelWireless) — AirportItlwm and IntelBluetoothFirmware.
- [VoodooI2C](https://github.com/VoodooI2C/VoodooI2C) — I2C input support.
- [ECEnabler](https://github.com/1Revenger1/ECEnabler), [RealtekCardReader](https://github.com/0xFireWolf/RealtekCardReader), [RealtekCardReaderFriend](https://github.com/0xFireWolf/RealtekCardReaderFriend), [USBInjectAll](https://github.com/RehabMan/OS-X-USB-Inject-All).

`SurfaceGo2SHRX` 0.5.0 用于本机 Monterey 的部分 BMI2 指令兼容，限定 Darwin 21.6 并需 `-go2shrx`。它不是通用 AVX/AVX2 模拟器。对应源码位于 [Sources/SurfaceGo2SHRX](Sources/SurfaceGo2SHRX)。第三方组件保留各自许可证；仓库许可证不改变其许可条款。

`SurfaceGo2SHRX` 0.5.0 provides partial BMI2 compatibility for this Monterey setup, restricted to Darwin 21.6 with `-go2shrx`. It is not a general AVX/AVX2 emulator. Its source is in [Sources/SurfaceGo2SHRX](Sources/SurfaceGo2SHRX). Third-party components remain under their respective licenses; the repository license does not override them.

## 使用范围 / Scope

Monterey 的验证范围为 4425Y SSD 机型。更换 SMBIOS 身份后，请在自己的设备上测试。Ventura 与 Sequoia 的验证范围分别见 [macOS13-Ventura](../macOS13-Ventura/README.md) 与 [macOS15-Sequoia](../macOS15-Sequoia/README.md)。

Monterey was tested on the 4425Y SSD model. Test on your own device after setting your SMBIOS identity. The Ventura and Sequoia guides record the results specific to those builds: [macOS13-Ventura](../macOS13-Ventura/README.md) and [macOS15-Sequoia](../macOS15-Sequoia/README.md).
