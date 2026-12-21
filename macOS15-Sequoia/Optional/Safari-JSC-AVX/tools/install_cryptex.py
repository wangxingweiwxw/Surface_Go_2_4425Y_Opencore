#!/usr/bin/python3
"""R251: install the JavaScriptCore no-AVX patch into the sealed OS cryptex.

The active cryptex tree under /System/Volumes/Preboot/Cryptexes/OS is a
read-only graft of cryptex1/current/os.dmg.  This tool builds a fresh APFS
image from the current tree, applies the patched dyld subcache inside it,
seals it with Apple's apfs_prepare_cryptex, writes a matching AppleImage4
root-hash wrapper, and atomically swaps os.dmg / os.clone.dmg /
os.dmg.root_hash into place (keeping *.r251-orig backups for rollback).

The new image takes effect on the next boot.
"""

import argparse
import os
import plistlib
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
PREBOOT = Path("/System/Volumes/Preboot")
CRYPTEXES = PREBOOT / "Cryptexes"
SRC = CRYPTEXES / "OS"
WORK = CRYPTEXES
MOUNT = Path("/tmp/r251-cryptex-mount")
EMPTY = Path("/tmp/r251-cryptex-empty")
NEW = WORK / "os-r251-new.dmg"
NEWCLONE = WORK / "os-r251-new.clone.dmg"
RH_RAW = Path("/tmp/r251-root-hash.raw")
RH_CSSY = WORK / "os-r251-root_hash.cssy"
TOOL = HERE / "patch_jsc_avx.py"
APFS_RES = Path("/System/Library/Filesystems/apfs.fs/Contents/Resources")
PREPARE = APFS_RES / "apfs_prepare_cryptex"
CHECKSEAL = APFS_RES / "apfs_checkseal"
VOLNAME = "GlowSecurityFizzB24H241.arm64eSystemCryptex"
SUBCACHE_REL = "System/Library/dyld/dyld_shared_cache_x86_64.01"
RH_HEADER = bytes.fromhex("3081e21604494d34501604637373791601300481d0")
APFS_VOLUME_HINT = "41504653-0000-11AA-AA11-00306543ECAC"


def log(msg):
    print("[%s] %s" % (time.strftime("%Y-%m-%dT%H:%M:%S%z"), msg), flush=True)


def run(cmd, check=True, timeout=None):
    log("+ " + " ".join(str(c) for c in cmd))
    r = subprocess.run([str(c) for c in cmd], text=True, errors="replace",
                       stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, timeout=timeout)
    if r.stdout.strip():
        print(r.stdout.rstrip(), flush=True)
    if check and r.returncode != 0:
        raise SystemExit("command failed (rc=%d): %s" % (r.returncode, " ".join(str(c) for c in cmd)))
    return r


def find_current():
    hits = [p / "cryptex1" / "current" for p in PREBOOT.iterdir()
            if (p / "cryptex1" / "current").is_dir()]
    if len(hits) != 1:
        raise SystemExit("expected one Preboot cryptex1/current, found %r" % hits)
    return hits[0]


def attach_nomount(image):
    r = subprocess.run(["/usr/bin/hdiutil", "attach", "-nomount", "-plist", str(image)],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if r.returncode != 0:
        raise SystemExit("hdiutil attach -nomount failed: %s" % r.stderr.decode(errors="replace"))
    d = plistlib.loads(r.stdout)
    ents = d.get("system-entities", [])
    vols = [e["dev-entry"] for e in ents if e.get("content-hint") == APFS_VOLUME_HINT]
    if not vols:
        vols = [e["dev-entry"] for e in ents if e.get("dev-entry", "").endswith("s1")]
    if not vols:
        raise SystemExit("could not find APFS volume device in hdiutil output")
    whole = [e["dev-entry"] for e in ents if e.get("dev-entry") == vols[0].rsplit("s", 1)[0]]
    return vols[-1], (whole[0] if whole else None)


def detach_best(devs):
    for d in devs:
        if not d:
            continue
        r = subprocess.run(["/usr/bin/hdiutil", "detach", d], text=True,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        log("detach %s rc=%d %s" % (d, r.returncode, r.stdout.strip()))
        if r.returncode == 0:
            return
    raise SystemExit("failed to detach %r" % (devs,))


def wrap_root_hash(raw):
    if len(raw) != 208:
        raise SystemExit("unexpected metadata-hash length %d (expected 208)" % len(raw))
    return RH_HEADER + raw


def build_and_apply():
    if os.geteuid() != 0:
        raise SystemExit("must run as root")
    current = find_current()
    if not SRC.is_dir():
        raise SystemExit("missing cryptex source tree: %s" % SRC)
    for p in (NEW, NEWCLONE, RH_CSSY):
        if p.exists():
            raise SystemExit("stale work file exists: %s" % p)
    for name in ("os.dmg", "os.clone.dmg", "os.dmg.root_hash"):
        bak = current / (name + ".r251-orig")
        if bak.exists():
            raise SystemExit("backup already exists, refusing to overwrite: %s" % bak)
    if MOUNT.exists():
        shutil.rmtree(MOUNT)
    MOUNT.mkdir(parents=True)
    EMPTY.mkdir(parents=True, exist_ok=True)

    log("building fresh 8 GiB APFS cryptex image: %s" % NEW)
    run(["/usr/bin/hdiutil", "create", "-size", "8g", "-fs", "APFS",
         "-volname", VOLNAME, "-layout", "NONE", "-srcfolder", EMPTY,
         "-format", "UDRW", "-ov", NEW], timeout=300)
    log("new image size: %d bytes" % NEW.stat().st_size)

    log("mounting new image rw (owners on) and copying %s" % SRC)
    r = subprocess.run(["/usr/bin/hdiutil", "attach", "-readwrite", "-noverify",
                        "-nobrowse", "-owners", "on", "-mountpoint", str(MOUNT),
                        str(NEW)], text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT)
    print(r.stdout.rstrip(), flush=True)
    if r.returncode != 0:
        raise SystemExit("failed to mount new image")
    try:
        run(["/usr/bin/ditto", "--rsrc", "--extattr", "--acl",
             "--persistRootless", "--preserveHFSCompression",
             str(SRC) + "/", str(MOUNT) + "/"], timeout=1800)

        cache = MOUNT / SUBCACHE_REL
        if not cache.is_file():
            raise SystemExit("cache missing in copied image: %s" % cache)
        if cache.stat().st_size != 804945920:
            raise SystemExit("unexpected cache size %d" % cache.stat().st_size)
        log("cache in image: size=%d flags=0x%x uid=%d gid=%d" %
            (cache.stat().st_size, getattr(cache.stat(), "st_flags", 0),
             cache.stat().st_uid, cache.stat().st_gid))

        log("applying JavaScriptCore AVX patch inside image")
        r = run(["/usr/bin/python3", TOOL, "--cache", cache, "--apply"], timeout=600)
        if "state=patched" not in r.stdout or "signature_consistent=True" not in r.stdout:
            raise SystemExit("patch verification output unexpected")
        bak = cache.with_name(cache.name + ".r251-orig")
        if bak.exists():
            bst = bak.stat()
            if bst.st_uid == cache.stat().st_uid and bst.st_gid == cache.stat().st_gid:
                pass
            bak.unlink()
            log("removed in-image backup %s" % bak.name)
        run(["/usr/sbin/chown", "root:admin", cache])
        run(["/bin/chmod", "0755", cache])
        run(["/usr/bin/chflags", "restricted", cache])
        st = cache.stat()
        log("patched cache attrs: uid=%d gid=%d mode=%o flags=0x%x size=%d" %
            (st.st_uid, st.st_gid, st.st_mode & 0o7777, getattr(st, "st_flags", 0), st.st_size))
        r = run(["/usr/bin/python3", TOOL, "--cache", cache, "--status"], timeout=300)
        if "state: patched" not in r.stdout or "signature_consistent: True" not in r.stdout:
            raise SystemExit("in-image cache status check failed")
    finally:
        d = subprocess.run(["/usr/bin/hdiutil", "detach", str(MOUNT)], text=True,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        log("detach mount rc=%d %s" % (d.returncode, d.stdout.strip()))
        if d.returncode != 0:
            raise SystemExit("failed to detach new image mount")

    log("sealing new image with apfs_prepare_cryptex")
    vol, whole = attach_nomount(NEW)
    log("attached new image: volume=%s whole=%s" % (vol, whole))
    try:
        if RH_RAW.exists():
            RH_RAW.unlink()
        run([PREPARE, "-M", RH_RAW, vol], timeout=1800)
        if not RH_RAW.is_file() or RH_RAW.stat().st_size != 208:
            raise SystemExit("apfs_prepare_cryptex did not produce 208-byte root hash")
        raw = RH_RAW.read_bytes()
        log("root hash: %s..." % raw[:48].hex())
        isys = Path("/tmp/r251-root-hash.isys.rh")
        isys.write_bytes(wrap_root_hash(raw).replace(b"cssy", b"isys", 1))
        r = run([CHECKSEAL, "-P", "-I", isys, vol], timeout=1800, check=False)
        if r.returncode != 0:
            raise SystemExit("apfs_checkseal failed; refusing to install")
        log("apfs_checkseal PASSED")
        RH_CSSY.write_bytes(wrap_root_hash(raw))
    finally:
        detach_best([vol, whole])

    log("cloning sealed image for os.clone.dmg")
    run(["/bin/cp", "-c", NEW, NEWCLONE], timeout=300)
    if NEW.stat().st_size != NEWCLONE.stat().st_size or NEW.stat().st_ino == NEWCLONE.stat().st_ino:
        raise SystemExit("clone verification failed")
    for p in (NEW, NEWCLONE, RH_CSSY):
        run(["/usr/sbin/chown", "root:wheel", p])
        run(["/bin/chmod", "0644", p])
    if RH_CSSY.stat().st_size != 229:
        raise SystemExit("bad root hash wrapper size")

    log("backing up current cryptex images and root hash")
    for name in ("os.dmg", "os.clone.dmg", "os.dmg.root_hash"):
        src = current / name
        bak = current / (name + ".r251-orig")
        if name.endswith(".dmg"):
            run(["/bin/cp", "-c", src, bak], timeout=300)
        else:
            shutil.copy2(src, bak)
        run(["/usr/sbin/chown", "root:wheel", bak])
        run(["/bin/chmod", "0644", bak])
        log("backup: %s (%d bytes)" % (bak, bak.stat().st_size))

    log("installing new images and root hash")
    run(["/bin/mv", "-f", NEW, current / "os.dmg"])
    run(["/bin/mv", "-f", NEWCLONE, current / "os.clone.dmg"])
    tmp_rh = current / ".os.dmg.root_hash.r251-new"
    shutil.copy2(RH_CSSY, tmp_rh)
    run(["/usr/sbin/chown", "root:wheel", tmp_rh])
    run(["/bin/chmod", "0644", tmp_rh])
    os.replace(tmp_rh, current / "os.dmg.root_hash")
    for p in (RH_CSSY, RH_RAW):
        if p.exists():
            p.unlink()
    subprocess.run(["sync"], check=False)
    for name in ("os.dmg", "os.clone.dmg", "os.dmg.root_hash"):
        st = (current / name).stat()
        log("installed %s: size=%d uid=%d gid=%d mode=%o" %
            (name, st.st_size, st.st_uid, st.st_gid, st.st_mode & 0o7777))
    for p in (MOUNT, EMPTY):
        try:
            p.rmdir()
        except OSError:
            pass
    for p in (Path("/tmp/r251-root-hash.isys.rh"),):
        if p.exists():
            p.unlink()
    log("OK: patched OS cryptex installed; reboot to activate")
    log("backups in %s: *.r251-orig" % current)


def rollback():
    if os.geteuid() != 0:
        raise SystemExit("must run as root")
    current = find_current()
    for name in ("os.dmg", "os.clone.dmg", "os.dmg.root_hash"):
        bak = current / (name + ".r251-orig")
        if not bak.exists():
            raise SystemExit("missing backup: %s" % bak)
    for name in ("os.dmg", "os.clone.dmg", "os.dmg.root_hash"):
        bak = current / (name + ".r251-orig")
        tmp = current / (".restore-" + name)
        if name.endswith(".dmg"):
            run(["/bin/cp", "-c", bak, tmp], timeout=300)
        else:
            shutil.copy2(bak, tmp)
        run(["/usr/sbin/chown", "root:wheel", tmp])
        run(["/bin/chmod", "0644", tmp])
        os.replace(tmp, current / name)
        log("restored %s from backup" % name)
    for p in (NEW, NEWCLONE, RH_CSSY, RH_RAW):
        if p.exists():
            p.unlink()
    log("rollback installed; reboot to return to the original cryptex")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--rollback", action="store_true")
    a = ap.parse_args()
    if a.rollback:
        rollback()
    elif a.apply:
        build_and_apply()
    else:
        print("usage: sudo python3 install_cryptex.py --apply | --rollback")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
