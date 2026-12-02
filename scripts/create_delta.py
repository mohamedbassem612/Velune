#!/usr/bin/env python3
"""Create a VLD1 delta patch + manifest for Velune in-app incremental updates.

Patch format (big endian), read by DeltaUpdater.applyVld1:
  "VLD1" | int64 baseSize | int64 targetSize | int32 commandCount
  command 0 (copy):    uint8 0 | int64 baseOffset | int32 length
  command 1 (literal): uint8 1 | int32 length | bytes
"""
import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path

MAGIC = b"VLD1"
BLOCK = 512
MAX_LITERAL = 1 << 20
MAX_COPY = (1 << 31) - 1 - 4096
MAX_RATIO = 0.80


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def common_prefix(a: bytes, ai: int, b: bytes, bi: int, limit: int) -> int:
    n = 0
    while n + 4096 <= limit and a[ai + n:ai + n + 4096] == b[bi + n:bi + n + 4096]:
        n += 4096
    while n < limit and a[ai + n] == b[bi + n]:
        n += 1
    return n


def build_commands(base: bytes, target: bytes):
    index = {}
    for off in range(0, len(base) - BLOCK + 1, BLOCK):
        index.setdefault(base[off:off + BLOCK], off)

    commands = []  # ("c", off, len) or ("l", start, end) into target
    lit_start = 0
    pos = 0
    tlen = len(target)
    while pos <= tlen - BLOCK:
        off = index.get(target[pos:pos + BLOCK])
        if off is None:
            pos += 1
            continue
        # extend backward into pending literal bytes
        back = 0
        while (pos - back > lit_start and off - back > 0
               and target[pos - back - 1] == base[off - back - 1]):
            back += 1
        start_t = pos - back
        start_b = off - back
        fwd = common_prefix(target, start_t, base, start_b,
                            min(tlen - start_t, len(base) - start_b))
        if fwd < BLOCK:
            pos += 1
            continue
        if start_t > lit_start:
            commands.append(("l", lit_start, start_t))
        commands.append(("c", start_b, fwd))
        pos = start_t + fwd
        lit_start = pos
    if lit_start < tlen:
        commands.append(("l", lit_start, tlen))
    return commands


def write_patch(path: Path, base: bytes, target: bytes, commands) -> int:
    expanded = []
    for kind, a, b in commands:
        if kind == "c":
            o, n = a, b
            while n > 0:
                step = min(n, MAX_COPY)
                expanded.append((0, o, step))
                o += step
                n -= step
        else:
            s = a
            while s < b:
                e = min(b, s + MAX_LITERAL)
                expanded.append((1, s, e))
                s = e
    with open(path, "wb") as f:
        f.write(MAGIC)
        f.write(struct.pack(">qqi", len(base), len(target), len(expanded)))
        for kind, a, b in expanded:
            if kind == 0:
                f.write(struct.pack(">Bqi", 0, a, b))
            else:
                f.write(struct.pack(">Bi", 1, b - a))
                f.write(target[a:b])
    return len(expanded)


def apply_check(patch: Path, base: bytes, target: bytes):
    data = patch.read_bytes()
    assert data[:4] == MAGIC
    bs, ts, cnt = struct.unpack(">qqi", data[4:24])
    assert bs == len(base) and ts == len(target)
    p = 24
    out = bytearray()
    for _ in range(cnt):
        kind = data[p]
        p += 1
        if kind == 0:
            off, n = struct.unpack(">qi", data[p:p + 12])
            p += 12
            out += base[off:off + n]
        else:
            (n,) = struct.unpack(">i", data[p:p + 4])
            p += 4
            out += data[p:p + n]
            p += n
    assert p == len(data), "trailing data"
    assert bytes(out) == target, "patch does not reproduce target"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--target", required=True)
    ap.add_argument("--patch", required=True)
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--device", required=True, choices=["mobile", "tv"])
    ap.add_argument("--package", required=True)
    ap.add_argument("--base-version-code", required=True, type=int)
    ap.add_argument("--target-version-code", required=True, type=int)
    ap.add_argument("--cert-sha256", required=True)
    ap.add_argument("--patch-url", required=True)
    a = ap.parse_args()

    base_p, target_p, patch_p = Path(a.base), Path(a.target), Path(a.patch)
    base, target = base_p.read_bytes(), target_p.read_bytes()
    commands = build_commands(base, target)
    count = write_patch(patch_p, base, target, commands)
    apply_check(patch_p, base, target)

    patch_size = patch_p.stat().st_size
    print(f"Delta: base={len(base)} target={len(target)} patch={patch_size} "
          f"commands={count} ratio={patch_size / len(target):.3f}")
    if patch_size >= len(target) * MAX_RATIO:
        print("Patch is not small enough; no manifest written", file=sys.stderr)
        patch_p.unlink()
        return 3

    manifest = {
        "format": "VLD1",
        "packageName": a.package,
        "device": a.device,
        "baseVersionCode": a.base_version_code,
        "targetVersionCode": a.target_version_code,
        "baseSha256": sha256_file(base_p),
        "targetApkSha256": sha256_file(target_p),
        "patchSha256": sha256_file(patch_p),
        "signingCertificateSha256": a.cert_sha256.replace(":", "").lower(),
        "patchUrl": a.patch_url,
        "patchSizeBytes": patch_size,
        "apkSizeBytes": len(target),
    }
    Path(a.manifest).write_text(json.dumps(manifest, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
