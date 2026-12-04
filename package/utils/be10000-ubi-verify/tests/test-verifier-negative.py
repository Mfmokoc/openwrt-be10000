#!/usr/bin/env python3

import pathlib
import struct
import subprocess
import sys
import tempfile
import zlib

testdir = pathlib.Path(sys.argv[1])
factory = pathlib.Path(sys.argv[2])
readback = pathlib.Path(sys.argv[3])
qemu = sys.argv[4]

PEB = 131072
VID = 2048
DATA = 4096
LEB = PEB - DATA
LAYOUT = 0x7fffefff
VTBL = 172

image = factory.read_bytes()
raw = readback.read_bytes()

engines = {
    "HOST": [str(testdir / "be10000-ubi-verify-host")],
    "AARCH64": [
        qemu,
        str(testdir / "be10000-ubi-verify")
    ],
}

passed = 0

def crc(data):
    return zlib.crc32(data) ^ 0xffffffff

def put32(buf, off, value):
    struct.pack_into(">I", buf, off, value)

def get32(buf, off):
    return struct.unpack_from(">I", buf, off)[0]

def fix_header(buf, off):
    put32(buf, off + 60, crc(buf[off:off+60]))

def find_peb(buf, vol, lnum):
    for off in range(0, len(buf), PEB):
        if buf[off+VID:off+VID+4] != b"UBI!":
            continue

        if (
            get32(buf, off+VID+8) == vol
            and get32(buf, off+VID+12) == lnum
        ):
            return off

    raise RuntimeError("Reference LEB not found")

def fix_vtbl(buf, off):
    put32(buf, off + VTBL - 4,
          crc(buf[off:off+VTBL-4]))

def run_case(name, data, mode="check",
             expect=1, reason=None):
    global passed

    path = work / "test-image.bin"
    path.write_bytes(data)

    for engine, command in engines.items():
        args = (
            ["compare", str(factory), str(path)]
            if mode == "compare"
            else [mode, str(path)]
        )

        p = subprocess.run(
            command + args,
            capture_output=True,
            text=True,
            timeout=60
        )

        output = p.stdout + p.stderr

        if p.returncode != expect:
            raise RuntimeError(
                f"{engine}/{name}: "
                f"unexpected return code {p.returncode}\n"
                + output
            )

        if reason and reason not in output:
            raise RuntimeError(
                f"{engine}/{name}: wrong rejection reason\n"
                + output
            )

        print(f"PASS: {engine}/{name}", flush=True)
        passed += 1

    path.unlink()

def mutate(name, operation, reason=None,
           source=image, mode="check"):
    b = bytearray(source)
    operation(b)
    run_case(name, b, mode=mode, reason=reason)

def flip(buf, off):
    buf[off] ^= 1

k0 = find_peb(image, 0, 0)
k1 = find_peb(image, 0, 1)
r0 = find_peb(image, 1, 0)
l0 = find_peb(image, LAYOUT, 0)
l1 = find_peb(image, LAYOUT, 1)

with tempfile.TemporaryDirectory(
    prefix="negative.",
    dir=testdir
) as tmp:
    work = pathlib.Path(tmp)

    run_case("valid-factory", image,
             expect=0, reason="IMAGE_CHECK=PASS")

    run_case("valid-readback", raw,
             mode="compare", expect=0,
             reason="LOGICAL_READBACK=PASS")

    run_case("empty-file", b"")

    run_case("truncated-image", image[:-1])

    run_case("oversized-image",
             image + b"\xff" * (481*PEB-len(image)))

    mutate("ec-magic",
           lambda b: flip(b, 0),
           "invalid EC header")

    mutate("ec-crc",
           lambda b: flip(b, 60),
           "EC CRC mismatch")

    mutate("vid-crc",
           lambda b: flip(b, k0+VID+60),
           "VID CRC mismatch")

    def wrong_geometry(b):
        put32(b, 16, 512)
        fix_header(b, 0)

    mutate("geometry", wrong_geometry,
           "invalid UBI geometry")

    def wrong_sequence(b):
        put32(b, PEB+24, get32(b, 24) ^ 1)
        fix_header(b, PEB)

    mutate("mixed-image-sequence",
           wrong_sequence,
           "mixed image sequences")

    def duplicate_leb(b):
        put32(b, k1+VID+12, 0)
        fix_header(b, k1+VID)

    mutate("duplicate-leb", duplicate_leb,
           "duplicate LEB")

    def missing_leb(b):
        put32(b, k1+VID+12, 479)
        fix_header(b, k1+VID)

    mutate("missing-leb", missing_leb,
           "missing LEB")

    def unknown_volume(b):
        put32(b, k0+VID+8, 77)
        fix_header(b, k0+VID)

    mutate("unknown-volume", unknown_volume,
           "invalid volume or LEB")

    mutate("layout-copy-mismatch",
           lambda b: flip(b, l0+DATA),
           "Layout volume copies differ")

    def broken_vtbl_crc(b):
        for off in (l0, l1):
            flip(b, off+DATA+VTBL-1)

    mutate("volume-table-crc", broken_vtbl_crc,
           "CRC mismatch")

    def wrong_volume_name(b):
        for off in (l0, l1):
            pos = off + DATA
            b[pos+16] = ord("X")
            fix_vtbl(b, pos)

    mutate("volume-name", wrong_volume_name,
           "Invalid VTBL record")

    def insufficient_reserve(b):
        for off in (l0, l1):
            pos = off + DATA + 2*VTBL
            put32(b, pos, 400)
            fix_vtbl(b, pos)

    mutate("insufficient-system-reserve",
           insufficient_reserve,
           "Insufficient UBI operational reserve")

    def insufficient_overlay(b):
        for off in (l0, l1):
            pos = off + DATA + 2*VTBL
            put32(b, pos, 8)
            fix_vtbl(b, pos)

    mutate("insufficient-rootfs-data",
           insufficient_overlay,
           "Insufficient rootfs_data reservation")

    mutate("fit-magic",
           lambda b: flip(b, k0+DATA),
           "invalid FIT structure")

    def wrong_fit_config(b):
        needle = b"config@al02-c4\x00"
        pos = b.find(needle, k0+DATA, k0+PEB)

        if pos < 0:
            # Search all kernel LEBs, not physical order.
            for off in range(0, len(b), PEB):
                if (
                    b[off+VID:off+VID+4] == b"UBI!"
                    and get32(b, off+VID+8) == 0
                ):
                    pos = b.find(
                        needle, off+DATA, off+PEB
                    )
                    if pos >= 0:
                        break

        if pos < 0:
            raise RuntimeError("FIT configuration not found")

        b[pos] = ord("X")

    mutate("wrong-fit-config", wrong_fit_config)

    mutate("squashfs-magic",
           lambda b: flip(b, r0+DATA),
           "invalid SquashFS superblock")

    def wrong_squashfs_size(b):
        struct.pack_into("<Q", b, r0+DATA+40, 2**40)

    mutate("squashfs-size", wrong_squashfs_size,
           "invalid SquashFS size or padding")

    raw_r0 = find_peb(raw, 1, 0)

    mutate("readback-rootfs-corruption",
           lambda b: flip(b, raw_r0+DATA+4096),
           "content mismatch",
           source=raw,
           mode="compare")

    run_case("incomplete-readback",
             raw[:-PEB],
             mode="compare",
             reason="Incomplete NAND readback")

    empty_peb = next(
        off for off in range(0, len(raw), PEB)
        if raw[off+VID:off+VID+64] == b"\xff"*64
    )

    mutate("dirty-empty-peb",
           lambda b: flip(b, empty_peb+DATA),
           "unexpected empty PEB",
           source=raw,
           mode="compare")

print(f"ALL {passed} VERIFIER TESTS PASSED")
