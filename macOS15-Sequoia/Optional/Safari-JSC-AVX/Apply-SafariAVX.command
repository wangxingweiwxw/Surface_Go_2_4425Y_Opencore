#!/usr/bin/python3
"""R251 · 修复 Safari 在无 AVX CPU 上的 WebContent SIGILL（需 root + 重启生效）。

Cryptexes/OS 是 os.dmg 的只读 graft 视图，不能直接改；本脚本构建新的
APFS cryptex 镜像（内嵌已打补丁的 JavaScriptCore dyld 子缓存）、重新封存并
原子替换 cryptex1/current/{os.dmg,os.clone.dmg,os.dmg.root_hash}。

用法:
    sudo python3 Apply-SafariAVX.command --apply     # 构建并安装（需约数分钟）
    sudo python3 Apply-SafariAVX.command --rollback  # 恢复原镜像和 root hash
    python3 Apply-SafariAVX.command --status         # 查看当前 graft 缓存状态
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOOLS = HERE / "tools"


def main():
    args = sys.argv[1:]
    if not args or args == ["--status"]:
        import os
        os.execv(sys.executable, [sys.executable, str(TOOLS / "patch_jsc_avx.py"), "--status"])
    if "--rollback" in args or "--restore" in args:
        import os
        os.execv(sys.executable, [sys.executable, str(TOOLS / "install_cryptex.py"), "--rollback"])
    if "--apply" in args:
        import os
        os.execv(sys.executable, [sys.executable, str(TOOLS / "install_cryptex.py"), "--apply"])
    sys.exit("unknown arguments: %r" % (args,))


if __name__ == "__main__":
    main()
