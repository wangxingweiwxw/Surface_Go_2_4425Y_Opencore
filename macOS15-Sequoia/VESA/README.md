# VESA 初始启动配置 / Initial VESA boot config

`config.plist` 与 `../EFI/OC/config.plist` 内容相同，唯一差别是 `boot-args` 末尾多 `-igfxvesa`：

`config.plist` is identical to `../EFI/OC/config.plist` except `boot-args` has `-igfxvesa` appended:

```text
-v keepsyms=1 debug=0x100 sg2seq=install1 -igfxvesa
```

**用途 / Purpose**：安装 macOS Sequoia 以及在打补丁前进入系统。此时 GPU 加速不启用，只使用 VESA 基本帧缓冲。 / Install macOS Sequoia and enter the system before applying patches. GPU acceleration is disabled; only the basic VESA framebuffer is used.

**用法 / Usage**：把本文件复制为 ESP 上的 `EFI/OC/config.plist`（先填入自己的 SMBIOS 身份），重启后生效。完成 `../Patches/Install-Metal-Patches.command` 后，再把 `../EFI/OC/config.plist`（无 `-igfxvesa`）放回 ESP 并重启进入 Metal。 / Copy this file over `EFI/OC/config.plist` on the ESP (after filling your own SMBIOS identity) and reboot. After running `../Patches/Install-Metal-Patches.command`, put `../EFI/OC/config.plist` (without `-igfxvesa`) back on the ESP and reboot into Metal.
