![OpenCore](https://github.com/acidanthera/OpenCorePkg/raw/master/Docs/Logos/OpenCore_with_text_Small.png)

# Surface Go 2 — Pentium Gold 4425Y — OpenCore

适用于 Microsoft Surface Go 2（Pentium Gold 4425Y、8 GB 内存、128 GB 内置 SSD）的 OpenCore 配置，按 macOS 版本分为三个独立目录。Core m3 和 eMMC 机型仍待验证。

OpenCore configurations for the Microsoft Surface Go 2 (Pentium Gold 4425Y, 8 GB RAM, 128 GB internal SSD), split into three per-macOS directories. Core m3 and eMMC variants remain untested.

## 系统目录 / macOS directories

| 系统 / System | 目录与状态 / Directory and status |
| --- | --- |
| macOS 12 · Monterey 12.7.6 + Windows 10 | [macOS12-Monterey](macOS12-Monterey/README.md) · 内置双系统 EFI（v19.1），已长期使用。 / Internal dual-boot EFI (v19.1), used long-term. |
| macOS 13 · Ventura 13.7.8 (22H730) | [macOS13-Ventura](macOS13-Ventura/README.md) · 外置 SSD 实验配置；Metal 依赖另行修改的 KBL 用户态驱动，部分应用仍可能花屏。 / Experimental external SSD setup; Metal relies on a separately patched KBL userspace driver, some apps may still show artifacts. |
| macOS 15 · Sequoia 15.8.3 (24H241) | [macOS15-Sequoia](macOS15-Sequoia/README.md) · 初始 VESA 安装 → 安装 KBL/IGC 补丁 → Metal 加速启动 EFI 的完整步骤与必要文件。 / Complete VESA-install → KBL/IGC-patch → Metal-boot EFI steps and required files. |

每个目录都有自己的说明、EFI 和校验文件。先阅读对应系统的 README，再动手操作。

Each directory contains its own guide, EFI and checksum file. Read the matching README before making changes.

## 硬件与系统 / Hardware and software

| 项目 / Item | 配置 / Configuration |
| --- | --- |
| 设备 / Device | Microsoft Surface Go 2 |
| 处理器 / CPU | Intel Pentium Gold 4425Y, 1.70 GHz（无 AVX/AVX2/BMI2） / no AVX/AVX2/BMI2 |
| 内存 / Memory | 8 GB LPDDR3 |
| 内置存储 / Internal storage | 128 GB SSD |
| 核显 / iGPU | Intel UHD Graphics 615 |
| 已验证系统 / Tested OS | Monterey 12.7.6 (21H1320), Ventura 13.7.8 (22H730), Sequoia 15.8.3 (24H241) |
| 双启动 / Dual boot | Windows 10 + macOS（Monterey 配置） / on the Monterey configuration |
| 引导器 / Bootloader | OpenCore 1.0.5 |

## 使用前必读 / Important

**请使用 GenSMBIOS 生成并填写自己的序列号和 UUID。 / Please generate and fill in your own serial number and UUID with GenSMBIOS.**

三个目录中的公开版 `config.plist` 均已清空或置零机器身份字段（`PlatformInfo → Generic` 下的 `SystemSerialNumber`、`MLB`、`SystemUUID`，以及 6 字节 `ROM`）。使用前请按对应系统说明填写自己的身份信息：

The public `config.plist` in all three directories has its machine identity fields cleared or zeroed (`SystemSerialNumber`, `MLB`, `SystemUUID` and the six-byte `ROM` under `PlatformInfo → Generic`). Fill in your own identity as described in each guide:

- [Dortania — Creating your config.plist](https://dortania.github.io/OpenCore-Install-Guide/config.plist/#creating-your-config-plist)
- [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS)

各系统的 `SystemProductName`：Monterey 为 `MacBookPro14,1`，Ventura 为 `MacBookAir8,1`，Sequoia 为 `MacBookPro15,2`。请勿直接使用全空或全零身份登录 Apple 服务。协议 GUID、驱动二进制 UUID 等通用标识不属于 SMBIOS 机器身份，保留原值以保证配置和驱动完整性。

`SystemProductName` per system: `MacBookPro14,1` for Monterey, `MacBookAir8,1` for Ventura and `MacBookPro15,2` for Sequoia. Do not sign in to Apple services with blank or zeroed identity fields. Protocol GUIDs and driver binary UUIDs are not the machine's SMBIOS identity and are retained for configuration and binary integrity.

Sequoia 配置还移除了本机专属的 NVRAM 启动项（`OCBt0080` / `OCBtOrder`）；发布版中所有非系统必需的本机 UUID、序列号与磁盘标识均已去除或置零。

The Sequoia configuration also drops machine-specific NVRAM boot entries (`OCBt0080` / `OCBtOrder`); all local UUIDs, serial numbers and disk identifiers not required by the system have been removed or zeroed in the published files.

## 目录结构 / Repository layout

```text
.
├── README.md                     本总览 / this index
├── LICENSE                       仓库许可证 / repository license
├── HibernationFixup-LICENSE.txt  组件许可证 / component license
├── macOS12-Monterey/             macOS 12 Monterey
│   ├── README.md                 安装、功能与限制 / install, features, limits
│   ├── EFI/                      OpenCore EFI（v19.1）
│   ├── EFI-SHA256SUMS.txt
│   └── Sources/SurfaceGo2SHRX/   Monterey BMI2 兼容源码 / BMI2 compatibility source
├── macOS13-Ventura/              macOS 13 Ventura
│   ├── README.md
│   ├── EFI/                      OpenCore EFI（外置 SSD 实验配置 / external SSD preview）
│   └── EFI-SHA256SUMS.txt
└── macOS15-Sequoia/              macOS 15 Sequoia
    ├── README.md                 截图与 VESA→补丁→Metal 步骤 / screenshot and VESA→patch→Metal guide
    ├── Screenshot-macOS15.png    Metal 桌面实机证明（序列号已隐藏）/ proof of Metal boot (serial redacted)
    ├── EFI/                      最终 Metal 启动 EFI / final Metal-ready EFI
    ├── VESA/config.plist         初始安装用 VESA 配置 / VESA config for initial install
    ├── Patches/                  KBL 驱动与 IGC 补丁及安装/回滚/验证脚本 / patches and scripts
    ├── Optional/Safari-JSC-AVX/  可选 Safari/JavaScriptCore 无 AVX 修复 / optional Safari no-AVX fix
    ├── EFI-SHA256SUMS.txt
    └── PATCHES-SHA256SUMS.txt
```

## 各系统说明 / Per-system guides

- **macOS 12 Monterey** — 内置双系统 EFI、功能清单、限制、休眠设置和安装步骤见 [macOS12-Monterey/README.md](macOS12-Monterey/README.md)。
  Internal dual-boot EFI, confirmed features, limitations, hibernation settings and installation steps: see [macOS12-Monterey/README.md](macOS12-Monterey/README.md).
- **macOS 13 Ventura** — 外置 SSD 实验配置与已知限制见 [macOS13-Ventura/README.md](macOS13-Ventura/README.md)。
  External SSD preview configuration and known limits: see [macOS13-Ventura/README.md](macOS13-Ventura/README.md).
- **macOS 15 Sequoia** — Metal 加速桌面证明、初始 VESA 启动、补丁安装与最终 EFI 切换步骤见 [macOS15-Sequoia/README.md](macOS15-Sequoia/README.md)。
  Proof of Metal-accelerated desktop, initial VESA boot, patch installation and final EFI switch: see [macOS15-Sequoia/README.md](macOS15-Sequoia/README.md).

## 组件与来源 / Components and credits

- [chaeimseu/Surface_Go_2_Opencore](https://github.com/chaeimseu/Surface_Go_2_Opencore) — Pentium 机型参考与 README 组织参考。 / Pentium reference and README organization.
- [atisDu/Surface_go_opencore](https://github.com/atisDu/Surface_go_opencore) — Surface Go 社区适配参考。 / Community Surface Go reference.
- [jlempen/Surface-Go-2-OpenCore](https://github.com/jlempen/Surface-Go-2-OpenCore) — m3 型号适配参考，不代表本仓库支持 m3。 / Core m3 reference; not a claim of m3 support.
- [Acidanthera](https://github.com/acidanthera) — OpenCore, Lilu, WhateverGreen, VirtualSMC, AppleALC, CPUFriend, HibernationFixup and related components.
- [OpenIntelWireless](https://github.com/OpenIntelWireless) — AirportItlwm, itlwm and IntelBluetoothFirmware.
- [VoodooI2C](https://github.com/VoodooI2C/VoodooI2C) — I2C input support.
- [ECEnabler](https://github.com/1Revenger1/ECEnabler), [RealtekCardReader](https://github.com/0xFireWolf/RealtekCardReader), [RealtekCardReaderFriend](https://github.com/0xFireWolf/RealtekCardReaderFriend), [USBInjectAll](https://github.com/RehabMan/OS-X-USB-Inject-All).
- [b00t0x/AMFIAnchor](https://github.com/b00t0x/AMFIAnchor) — Sequoia 使用的 AMFI 锚点机制（`AMFIAnchor.kext` 与项目自有 anchor kext）。 / AMFI anchor mechanism used by the Sequoia setup (`AMFIAnchor.kext` and the project's own anchor kext).

Monterey 的 `SurfaceGo2SHRX` 0.5.0 用于部分 BMI2 指令兼容，限定 Darwin 21.6 并需 `-go2shrx`；它不是通用 AVX/AVX2 模拟器，源码位于 [macOS12-Monterey/Sources/SurfaceGo2SHRX](macOS12-Monterey/Sources/SurfaceGo2SHRX)。

`SurfaceGo2SHRX` 0.5.0 provides partial BMI2 compatibility for Monterey, restricted to Darwin 21.6 with `-go2shrx`. It is not a general AVX/AVX2 emulator; source is in [macOS12-Monterey/Sources/SurfaceGo2SHRX](macOS12-Monterey/Sources/SurfaceGo2SHRX).

Sequoia 15.8.3 (24H241) 的 Metal 支持依赖针对该构建修改的 Apple 用户态组件（`AppleIntelKBLGraphicsMTLDriver` 与 IGC 编译插件）以及自签 CA 锚点；文件、哈希、安装和回滚方法见 [macOS15-Sequoia](macOS15-Sequoia/README.md)。这些修改版组件仅用于兼容不具备 AVX/BMI2 的 CPU，Apple 原组件的许可条款仍然适用。

Metal support on Sequoia 15.8.3 (24H241) relies on Apple userspace components modified for that exact build (`AppleIntelKBLGraphicsMTLDriver` and the IGC compiler plugin) plus a self-signed CA anchor; files, hashes, installation and rollback are documented in [macOS15-Sequoia](macOS15-Sequoia/README.md). These modified components only exist for CPU compatibility on parts without AVX/BMI2; Apple's original license terms still apply.

第三方组件保留各自许可证；仓库许可证不改变其许可条款。

Third-party components remain under their respective licenses; the repository license does not override them.

## 使用范围 / Scope

Monterey、Ventura 和 Sequoia 的验证范围分别为各自目录中说明的 4425Y SSD 机型与对应系统构建。更换 SMBIOS 身份后，请在自己的设备上测试。所有修改系统文件的操作前请先备份，并自行承担风险。

Each of Monterey, Ventura and Sequoia was tested on the 4425Y SSD device and OS build described in its own directory. Test on your own device after setting your SMBIOS identity. Back up before modifying system files; proceed at your own risk.
