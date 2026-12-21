#!/usr/bin/python3
"""R251 · 验证 Safari AVX 补丁是否生效（普通用户即可，补丁安装并重启后运行）。"""
import hashlib
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
JSC = "/System/Library/Frameworks/JavaScriptCore.framework/Versions/A/Helpers/jsc"
TESTS = [
    ("baseline/DFG/FTL tier-up",
     "function f(a){let s=0;for(let i=0;i<a;i++){s+=Math.sin(i)+Math.cos(i);}return s;}"
     "for(let k=0;k<200;k++)f(1000);print('JSC_JIT_OK',f(1000));"),
    ("float conversions + comparisons",
     "let s=0;for(let i=0;i<3e7;i++){s+=Math.sqrt(i)*1.000001;}print('JSC_LOOP_OK',s);"),
]


def main():
    ok = True
    sys.path.insert(0, str(HERE / "tools"))
    try:
        import patch_jsc_avx as p
        st = p.inspect()
        print("cache state: %s, signature_consistent: %s" %
              (st.get("state"), st.get("signature_consistent")))
        if st.get("state") != "patched" or not st.get("signature_consistent"):
            print("FAIL: patch not installed (or cache was replaced by an OS update)")
            return 1
    except Exception as e:
        print("WARN: status check failed: %r" % (e,))
    for name, js in TESTS:
        try:
            r = subprocess.run([JSC, "--useConcurrentJIT=0", "-e", js],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               text=True, timeout=90)
            out = (r.stdout or "").strip().splitlines()
            tail = out[-1] if out else ""
            passed = (r.returncode == 0 and "OK" in tail)
            print("%s: %s rc=%d %s" % (name, "PASS" if passed else "FAIL", r.returncode, tail))
            ok = ok and passed
        except subprocess.TimeoutExpired:
            print("%s: FAIL timeout" % name)
            ok = False
    print("RESULT:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
