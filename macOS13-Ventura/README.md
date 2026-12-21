# Surface Go 2 4425Y · macOS Ventura 13.7.8 (22H730)

仓库总览 / Repository index: [README](../README.md) · [macOS 12 Monterey](../macOS12-Monterey/README.md) · **macOS 13 Ventura** · [macOS 15 Sequoia](../macOS15-Sequoia/README.md)

这套 OpenCore 1.0.5 EFI 用于在外置 GPT/APFS SSD 上测试 Ventura。实测硬件为 Pentium Gold 4425Y、8 GB 内存和 UHD Graphics 615。内置 macOS 12.7.6 与 Windows 10 双系统使用 [macOS12-Monterey](../macOS12-Monterey/README.md) 目录的 EFI。

This OpenCore 1.0.5 EFI was prepared for Ventura on an external GPT/APFS SSD. The test device has a Pentium Gold 4425Y, 8 GB of RAM and UHD Graphics 615. The internal Monterey and Windows 10 installation uses the EFI in [macOS12-Monterey](../macOS12-Monterey/README.md).

## 实机结果 / Results on the test device

| 项目 / Feature | 实测范围 / Observed behavior |
| --- | --- |
| 启动与登录 / Boot and login | 外置 SSD 上的测试系统可进入桌面。 / The external SSD test installation reached the desktop. |
| Metal | 实测系统使用单独修改的 KBL 用户态驱动，Metal 枚举为 UHD Graphics 617，基础绘制与像素读回通过。 / With a separately patched KBL userspace driver, Metal reported UHD Graphics 617 and passed basic draw and pixel-readback tests. |
| 壁纸与应用 / Wallpaper and apps | 实机已恢复壁纸显示，应用兼容性有所改善。部分渲染路径仍有问题，WorkBuddy 曾出现白角、三角形花屏或空白窗口。 / Wallpaper rendering recovered and app compatibility improved. Some rendering paths remain unreliable. WorkBuddy has shown white corners, corrupted triangles or blank windows. |
| 其他硬件 / Other hardware | Ventura 下的休眠与恢复、触控、无线连接及外设仍待完整验证。 / Sleep and resume, touch, wireless connectivity and peripherals still need full testing on Ventura. |

**Metal 所需组件 / Metal requirements**

实测组合包括 WhateverGreen、SurfaceGo2BMI2V13 的部分指令兼容支持，以及安装在 `/Library/GPUBundles/AppleIntelKBLGraphicsMTLDriver.bundle` 的 22H730 配套修改版驱动。本预览提供引导 EFI；修改版 Apple 用户态组件及其完整构建流程尚未发布。仅复制 EFI 后的加速桌面仍待验证。

The tested setup combined WhateverGreen, partial instruction compatibility from SurfaceGo2BMI2V13, and a patched driver for build 22H730 at `/Library/GPUBundles/AppleIntelKBLGraphicsMTLDriver.bundle`. This preview distributes the boot EFI. The modified Apple userspace component and a complete build procedure are unavailable in this release. Accelerated desktop operation with the EFI alone remains unverified.

## 准备与启动 / Setup and boot

1. 备份外置 SSD 的 EFI，准备可启动的 Monterey 或恢复介质。通过容量和物理连接确认外置盘，再选择其 FAT32 EFI 系统分区。

   Back up the external EFI and keep a working Monterey or recovery boot option. Identify the external drive by capacity and connection before selecting its FAT32 EFI System Partition.

2. 配置使用 `MacBookAir8,1`。编辑本目录的 `EFI/OC/config.plist`，在 `PlatformInfo → Generic` 填入自己的 `SystemSerialNumber`、`MLB`、`SystemUUID`，并按指南设置六字节 `ROM`。发布版使用空值和全零占位。

   Please add your own serial number and UUID by using GenSMBIOS in this guide. Generate identifiers for `MacBookAir8,1`, enter the serial number, MLB and UUID under `PlatformInfo → Generic`, and set your own six-byte ROM. [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) · [Dortania SMBIOS guide](https://dortania.github.io/OpenCore-Install-Guide/config-laptop.plist/kaby-lake.html#platforminfo)

3. 配置保留了实机测试所用的 `amfi=0x80` 和 `SecureBootModel=Disabled`，会降低启动和代码验证保护。部署前检查这些设置，并用 OpenCore 1.0.5 的 `ocvalidate` 校验填好的配置。

   The test profile includes `amfi=0x80` and `SecureBootModel=Disabled`, which weaken code and boot verification. Review these settings and validate the personalized configuration with OpenCore 1.0.5's `ocvalidate`.

4. 先从可移除介质测试。将本目录的 `EFI/BOOT` 和 `EFI/OC` 放在测试介质的 EFI 系统分区，确认路径为 `EFI/OC/config.plist`。在 OpenCore 中选择外置 Ventura。

   Test from removable media first. Place this directory's `EFI/BOOT` and `EFI/OC` on the test medium's EFI System Partition, verify the path `EFI/OC/config.plist`, and select the external Ventura installation in OpenCore.

## 校验与恢复 / Verification and recovery

在填写个人标识前，进入包含本说明的目录，执行 `shasum -a 256 -c EFI-SHA256SUMS.txt` 核对原始文件。恢复时从备用介质启动，将备份的 EFI 放回外置盘。如曾更换用户态 KBL 驱动，还需单独恢复安装前备份的 bundle。

Before personalizing the configuration, run `shasum -a 256 -c EFI-SHA256SUMS.txt` from this directory to verify the original files. To recover, boot the alternate medium and restore the external EFI backup. If you also changed the userspace KBL bundle, restore that bundle from its own backup.
