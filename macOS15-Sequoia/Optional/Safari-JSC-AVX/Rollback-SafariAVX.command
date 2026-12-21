#!/usr/bin/python3
"""R251 · 回滚 Safari AVX 补丁（需 root，恢复 *.r251-orig 备份并提示重启）。"""
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
os.execv(sys.executable, [sys.executable, str(HERE / "tools" / "install_cryptex.py"), "--rollback"])
