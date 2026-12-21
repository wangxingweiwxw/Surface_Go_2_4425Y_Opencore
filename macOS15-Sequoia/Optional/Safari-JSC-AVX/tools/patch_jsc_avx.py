#!/usr/bin/python3
"""R251: stop macOS 15 JavaScriptCore from assuming AVX on this non-AVX CPU.

Darwin builds of JavaScriptCore hardcode CPUFeature::AVX as supported in
MacroAssemblerX86_64::collectCPUFeatures().  On a CPU without AVX (Pentium
Gold 4425Y) every JIT-compiled JS function therefore contains VEX-encoded
instructions (vmovq/vcvtsi2sd/vaddsd/...), and the first tier-up kills the
WebContent process with SIGILL -> Safari shows
"a problem repeatedly occurred with ...".

The patch removes that hardcode inside the x86_64 dyld shared cache image of
JavaScriptCore (subcache .01) and updates the page hash in the cache's own
CodeDirectory so the embedded ad-hoc signature stays self-consistent.

Sites (RVA inside the JavaScriptCore image, verified against 24H241 cache):
  0x5ce968  movl $0x2, %r15d        -> movl $0x1, %r15d
            (AVX check state: 0 unknown, 1 clear/unsupported, 2 set/supported)
  0x5ce9f5  andl $0x20,%ecx; cmpl $1,%ecx; sbbl $0,%r15d
            -> btl $5,%ecx; adcl $0,%r15d; nop
            (keep the LZCNT feature state computed from the same r15d)
"""

import argparse
import ctypes
import hashlib
import os
import shutil
import stat
import struct
import subprocess
import sys
from pathlib import Path

CACHE_DIR = Path("/System/Volumes/Preboot/Cryptexes/OS/System/Library/dyld")
CACHE = CACHE_DIR / "dyld_shared_cache_x86_64.01"
REAL_CACHE = CACHE
BACKUP = CACHE_DIR / "dyld_shared_cache_x86_64.01.r251-orig"
JSC_IMAGE = b"/System/Library/Frameworks/JavaScriptCore.framework/Versions/A/JavaScriptCore"
JSC_HELPER = "/System/Library/Frameworks/JavaScriptCore.framework/Versions/A/Helpers/jsc"

MAGIC = b"dyld_v1  x86_64\x00"
AVX_FLAG_RVA = 0x431590e0
LZCNT_FLAG_RVA = 0x431590e8
SITE1_ORIG = bytes.fromhex("41bf02000000" + "44893d")
SITE1_NEW = bytes.fromhex("41bf01000000" + "44893d")
SITE2_ORIG = bytes.fromhex("83e12083f9014183df00")
SITE2_NEW = bytes.fromhex("0fbae1054183d7006690")
SITE_DELTA = 0x8d  # 0x5ce9f5 - 0x5ce968

TEST_JS = ("function f(a){let s=0;for(let i=0;i<a;i++){s+=Math.sin(i)+Math.cos(i);}return s;}"
           "for(let k=0;k<200;k++)f(1000);print('JSC_JIT_OK',f(1000));")


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


def u64(b, o):
    return struct.unpack_from("<Q", b, o)[0]


def die(msg):
    raise SystemExit("ERROR: " + msg)


def parse_cache_header(fh):
    h = fh.read(0x400)
    if h[:16] != MAGIC:
        die("not an x86_64 dyld shared cache: %r" % h[:16])
    hdr = {
        "mappingOffset": u32(h, 16),
        "mappingCount": u32(h, 20),
        "codeSignatureOffset": u64(h, 40),
        "codeSignatureSize": u64(h, 48),
        "imagesTextOffset": u64(h, 136),
        "imagesTextCount": u64(h, 144),
    }
    fh.seek(hdr["mappingOffset"])
    md = fh.read(hdr["mappingCount"] * 32)
    maps = []
    for i in range(hdr["mappingCount"]):
        addr, size, foff, maxp, initp = struct.unpack_from("<QQQII", md, i * 32)
        maps.append((addr, size, foff))
    hdr["maps"] = maps
    return hdr


def locate_jsc(path):
    """Return (image_file_base, text_size) of the JavaScriptCore image."""
    with open(path, "rb") as fh:
        hdr = parse_cache_header(fh)
        fh.seek(hdr["imagesTextOffset"])
        tbl = fh.read(hdr["imagesTextCount"] * 32)
        for i in range(hdr["imagesTextCount"]):
            uuid, load, tsz, poff = struct.unpack_from("<16sQII", tbl, i * 32)
            if poff == 0 or poff > 0x10000000:
                continue
            fh.seek(poff)
            p = fh.read(len(JSC_IMAGE) + 1)
            if p[:len(JSC_IMAGE)] == JSC_IMAGE and p[-1:] == b"\0":
                for addr, size, foff in hdr["maps"]:
                    if addr <= load < addr + size:
                        return foff + (load - addr), tsz
                die("JSC load address 0x%x not in any mapping" % load)
    die("JavaScriptCore image not found in imagesText table")


def parse_code_directory(fh, sig_off, sig_size):
    fh.seek(sig_off)
    blob = fh.read(sig_size)
    magic, length, count = struct.unpack_from(">III", blob, 0)
    if magic != 0xFADE0CC0:
        die("unexpected signature blob magic 0x%x" % magic)
    cds = []
    for i in range(count):
        typ, off = struct.unpack_from(">II", blob, 12 + i * 8)
        sub = blob[off:]
        m, l = struct.unpack_from(">II", sub, 0)
        if m == 0xFADE0C02:
            (version, flags, hash_off, ident_off, n_special, n_code,
             code_limit) = struct.unpack_from(">IIIIIII", sub, 8)
            hash_size, hash_type, platform, page_shift = struct.unpack_from(">BBBB", sub, 36)
            cds.append({
                "sig_blob_file_off": sig_off + off,
                "hash_off": hash_off,
                "n_code": n_code,
                "code_limit": code_limit,
                "hash_size": hash_size,
                "hash_type": hash_type,
                "page_size": 1 << page_shift,
            })
    if not cds:
        die("no CodeDirectory in cache signature")
    return cds


def find_sites(data, img_base, text_size):
    """Locate the two patch sites; verify their context (original layout)."""
    begin, end = img_base, img_base + text_size
    pos = data.find(SITE1_ORIG, begin, end)
    if pos < 0:
        die("site1 pattern not found in JavaScriptCore text")
    if data.find(SITE1_ORIG, pos + 1, end) >= 0:
        die("site1 pattern is not unique")
    disp = struct.unpack_from("<i", data, pos + 9)[0]
    if (pos - img_base) + 13 + disp != AVX_FLAG_RVA:
        die("site1 global target mismatch")
    ctx1 = bytes.fromhex("488d5de4c703000000004c8d75d849c70604000000")
    if data[pos + 13:pos + 13 + len(ctx1)] != ctx1:
        die("site1 following context mismatch")
    site2 = data.find(SITE2_ORIG, pos, pos + 0x200)
    if site2 < 0 or data.find(SITE2_ORIG, site2 + 1, pos + 0x200) >= 0:
        die("site2 pattern missing or duplicated")
    if site2 != pos + SITE_DELTA:
        die("site2 offset 0x%x != expected 0x%x" % (site2 - pos, SITE_DELTA))
    if data[site2 + 10:site2 + 13] != bytes.fromhex("44893d"):
        die("site2 following store missing")
    disp2 = struct.unpack_from("<i", data, site2 + 13)[0]
    if (site2 - img_base) + 17 + disp2 != LZCNT_FLAG_RVA:
        die("site2 global target mismatch")
    if data[site2 - 0x16:site2 - 0x0f] != bytes.fromhex("b8010000800fa2"):
        die("site2 cpuid context mismatch")
    return pos, site2


def find_sites_patched(data, img_base, text_size):
    begin, end = img_base, img_base + text_size
    i1 = data.find(SITE1_NEW, begin, end)
    i2 = data.find(SITE2_NEW, begin, end)
    if i1 < 0 or i2 < 0:
        die("patched site patterns not found")
    if data.find(SITE1_ORIG, begin, end) >= 0 or data.find(SITE2_ORIG, begin, end) >= 0:
        die("mixed patch state")
    return i1, i2


def hash_pos_for(cd, page_index):
    return cd["sig_blob_file_off"] + cd["hash_off"] + page_index * cd["hash_size"]


def sig_hash(data, cd, page_index):
    p = hash_pos_for(cd, page_index)
    return data[p:p + cd["hash_size"]]


def inspect(path=None):
    if path is None:
        path = CACHE
    with open(path, "rb") as fh:
        hdr = parse_cache_header(fh)
        img_base, text_size = locate_jsc(path)
        fh.seek(img_base)
        text = fh.read(text_size)
        st = {"path": str(path), "size": os.path.getsize(path),
              "img_base": img_base, "text_size": text_size}
        o1, o2 = text.find(SITE1_ORIG), text.find(SITE2_ORIG)
        n1, n2 = text.find(SITE1_NEW), text.find(SITE2_NEW)
        if o1 >= 0 and o2 >= 0 and n1 < 0 and n2 < 0:
            state, i1, i2 = "original", img_base + o1, img_base + o2
        elif n1 >= 0 and n2 >= 0 and o1 < 0 and o2 < 0:
            state, i1, i2 = "patched", img_base + n1, img_base + n2
        else:
            state = "unknown"
            i1 = i2 = None
        st["state"] = state
        cds = parse_code_directory(fh, hdr["codeSignatureOffset"], hdr["codeSignatureSize"])
        st["code_directories"] = len(cds)
        st["code_signature_sha256"] = None
        if i1 is not None:
            cd = cds[0]
            ps = cd["page_size"]
            pages = sorted({i1 // ps, i2 // ps})
            st["pages"] = pages
            ok = True
            for p in pages:
                fh.seek(p * ps)
                page = fh.read(ps)
                d = hashlib.sha256(page).digest()
                st["page%d_sha256" % p] = d.hex()
                for cd in cds:
                    if cd["hash_type"] != 2:
                        die("unsupported hash type %d" % cd["hash_type"])
                    if sig_hash(fh.read() if False else open(path, "rb").read(0), cd, p):
                        pass
                    with open(path, "rb") as g:
                        g.seek(hash_pos_for(cd, p))
                        cur = g.read(cd["hash_size"])
                    if cur != d:
                        ok = False
            st["signature_consistent"] = ok
        else:
            st["signature_consistent"] = None
        return st


def run_jsc_test(timeout=60):
    try:
        r = subprocess.run([JSC_HELPER, "--useConcurrentJIT=0", "-e", TEST_JS],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=timeout)
        return r.returncode, (r.stdout or "").strip()
    except subprocess.TimeoutExpired:
        return 124, "timeout"


def rewrite_page_and_hash(src_path, page_index, page_size, new_page, hash_updates, dst_path):
    """Stream-copy src to dst applying the page bytes and signature hash edits."""
    page_start = page_index * page_size
    page_end = page_start + page_size
    with open(src_path, "rb") as src, open(dst_path, "wb") as dst:
        pos = 0
        while True:
            chunk = src.read(1 << 22)
            if not chunk:
                break
            end = pos + len(chunk)
            if pos < page_end and end > page_start:
                buf = bytearray(chunk)
                lo = max(page_start, pos) - pos
                hi = min(page_end, end) - pos
                buf[lo:hi] = new_page[max(page_start, pos) - page_start:
                                      min(page_end, end) - page_start]
                chunk = bytes(buf)
            dst.write(chunk)
            pos = end
        for abs_off, new_hash in hash_updates:
            dst.seek(abs_off)
            dst.write(new_hash)
        dst.flush()
        os.fsync(dst.fileno())


def install_file(tmp, target):
    st = os.stat(target)
    os.chmod(tmp, stat.S_IMODE(st.st_mode))
    try:
        os.chown(tmp, st.st_uid, st.st_gid)
    except OSError:
        pass
    os.replace(tmp, target)


def make_backup():
    if BACKUP.exists():
        return
    try:
        libc = ctypes.CDLL(None, use_errno=True)
        rc = libc.clonefile(os.fsencode(CACHE), os.fsencode(BACKUP), 0)
        if rc != 0:
            raise OSError(ctypes.get_errno(), "clonefile")
        print("backup created (clone): %s" % BACKUP)
    except Exception as e:
        print("clonefile unavailable (%s); copying backup..." % e)
        shutil.copy2(CACHE, BACKUP)
    print("backup: %s (%d bytes)" % (BACKUP, BACKUP.stat().st_size))


def apply_patch(do_apply):
    if not CACHE.exists():
        die("cache not found: %s" % CACHE)
    st = inspect()
    print("cache: %s" % CACHE)
    print("state: %s  img_base=0x%x  text=0x%x  signature_consistent=%s" %
          (st["state"], st["img_base"], st["text_size"], st["signature_consistent"]))
    if st["state"] == "patched" and st["signature_consistent"]:
        print("already patched; nothing to do")
        return
    if st["state"] == "unknown":
        die("cache is in an unknown state; refusing to touch it")
    if not do_apply:
        if st["state"] == "original":
            print("dry-run: would patch page(s) %s and update CodeDirectory hash" % st.get("pages"))
            print("  0x%x: %s -> %s" % (st["img_base"] + 0x5ce968, SITE1_ORIG.hex(), SITE1_NEW.hex()))
            print("  0x%x: %s -> %s" % (st["img_base"] + 0x5ce9f5, SITE2_ORIG.hex(), SITE2_NEW.hex()))
        print("pass --apply (with sudo) to install")
        return
    if os.geteuid() != 0 and CACHE == REAL_CACHE:
        die("--apply needs root: run with sudo")

    with open(CACHE, "rb") as fh:
        hdr = parse_cache_header(fh)
        cds = parse_code_directory(fh, hdr["codeSignatureOffset"], hdr["codeSignatureSize"])
    if len(cds) != 1:
        die("expected 1 CodeDirectory, found %d" % len(cds))
    cd = cds[0]
    page_size = cd["page_size"]
    data = open(CACHE, "rb").read()
    img_base, text_size = st["img_base"], st["text_size"]
    if st["state"] == "original":
        i1, i2 = find_sites(data, img_base, text_size)
        page_index, page2 = i1 // page_size, i2 // page_size
        if page_index != page2:
            die("patch sites span two pages (not handled)")
        page_start = page_index * page_size
        old_page = data[page_start:page_start + page_size] if False else data[page_start:page_start + page_size]
        if hashlib.sha256(old_page).digest() != sig_hash(data, cd, page_index):
            die("original page hash does not match CodeDirectory; refusing")
        new_page = bytearray(old_page)
        new_page[i1 - page_start:i1 - page_start + len(SITE1_NEW)] = SITE1_NEW
        new_page[i2 - page_start:i2 - page_start + len(SITE2_NEW)] = SITE2_NEW
        new_page = bytes(new_page)
        new_hash = hashlib.sha256(new_page).digest()
        make_backup()
        tmp = CACHE.parent / (".%s.r251-tmp" % CACHE.name)
        rewrite_page_and_hash(CACHE, page_index, page_size, new_page,
                              [(hash_pos_for(cd, page_index), new_hash)], tmp)
        install_file(tmp, CACHE)
        print("patched %s (page %d, site1 @0x%x, site2 @0x%x)" %
              (CACHE.name, page_index, i1, i2))
    else:  # patched bytes but stale hash (e.g. manual partial patch): repair hash
        i1, i2 = find_sites_patched(data, img_base, text_size)
        page_index = i1 // page_size
        page_start = page_index * page_size
        page = data[page_start:page_start + page_size]
        new_hash = hashlib.sha256(page).digest()
        tmp = CACHE.parent / (".%s.r251-tmp" % CACHE.name)
        rewrite_page_and_hash(CACHE, page_index, page_size, page,
                              [(hash_pos_for(cd, page_index), new_hash)], tmp)
        install_file(tmp, CACHE)
        print("repaired CodeDirectory page hash for page %d" % page_index)

    st2 = inspect()
    print("after: state=%s signature_consistent=%s" % (st2["state"], st2["signature_consistent"]))
    if st2["state"] != "patched" or not st2["signature_consistent"]:
        die("post-patch verification failed; run --restore")
    if str(CACHE) != str(REAL_CACHE):
        print("rehearsal copy patched; skipping live jsc test")
        return
    rc, out = run_jsc_test()
    print("jsc test now: rc=%d out=%s" % (rc, out.splitlines()[-1] if out else ""))
    if rc == 0 and "JSC_JIT_OK" in out:
        print("PATCH ACTIVE: JIT runs without AVX and no longer SIGILLs.")
    else:
        print("Patch written; the current boot may still map the old cache. "
              "Reboot, then run Verify-SafariAVX.command.")


def restore_patch():
    if not CACHE.exists():
        die("cache not found: %s" % CACHE)
    if os.geteuid() != 0 and CACHE == REAL_CACHE:
        die("--restore needs root: run with sudo")
    st = inspect()
    print("state: %s signature_consistent=%s" % (st["state"], st["signature_consistent"]))
    if st["state"] == "original":
        print("already original; nothing to do")
        return
    if st["state"] != "patched":
        die("unknown state; not touching")
    with open(CACHE, "rb") as fh:
        hdr = parse_cache_header(fh)
        cds = parse_code_directory(fh, hdr["codeSignatureOffset"], hdr["codeSignatureSize"])
    cd = cds[0]
    page_size = cd["page_size"]
    data = open(CACHE, "rb").read()
    img_base, text_size = st["img_base"], st["text_size"]
    i1, i2 = find_sites_patched(data, img_base, text_size)
    page_index = i1 // page_size
    if i2 // page_size != page_index:
        die("sites span pages")
    page_start = page_index * page_size
    page = bytearray(data[page_start:page_start + page_size])
    page[i1 - page_start:i1 - page_start + len(SITE1_ORIG)] = SITE1_ORIG
    page[i2 - page_start:i2 - page_start + len(SITE2_ORIG)] = SITE2_ORIG
    page = bytes(page)
    new_hash = hashlib.sha256(page).digest()
    tmp = CACHE.parent / (".%s.r251-tmp" % CACHE.name)
    rewrite_page_and_hash(CACHE, page_index, page_size, page,
                          [(hash_pos_for(cd, page_index), new_hash)], tmp)
    install_file(tmp, CACHE)
    st2 = inspect()
    print("restored: state=%s signature_consistent=%s" % (st2["state"], st2["signature_consistent"]))


def main():
    ap = argparse.ArgumentParser(description="R251 JavaScriptCore no-AVX cache patch")
    ap.add_argument("--cache", default=None, help="override cache path (rehearsal on a copy)")
    ap.add_argument("--apply", action="store_true", help="install the patch (needs sudo)")
    ap.add_argument("--restore", action="store_true", help="revert the patch (needs sudo)")
    ap.add_argument("--test", action="store_true", help="run the jsc heavy-JIT test")
    ap.add_argument("--status", action="store_true", help="show cache patch state (default)")
    a = ap.parse_args()
    if a.cache:
        global CACHE, BACKUP
        CACHE = Path(a.cache)
        BACKUP = CACHE.with_name(CACHE.name + ".r251-orig")
    if a.restore:
        restore_patch()
    elif a.apply:
        apply_patch(True)
    elif a.test:
        rc, out = run_jsc_test()
        print("rc=%d" % rc)
        print(out)
        sys.exit(0 if rc == 0 and "JSC_JIT_OK" in out else 1)
    else:
        st = inspect()
        for k in ("path", "size", "state", "img_base", "text_size", "signature_consistent",
                  "code_directories", "pages"):
            if k in st and st[k] is not None:
                v = st[k]
                print("%s: %s" % (k, hex(v) if k in ("size", "img_base", "text_size") else v))
        for k in st:
            if k.startswith("page") and k.endswith("sha256"):
                print("%s: %s" % (k, st[k]))
        if st["state"] == "original":
            apply_patch(False)


if __name__ == "__main__":
    main()
