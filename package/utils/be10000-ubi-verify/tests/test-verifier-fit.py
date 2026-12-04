#!/usr/bin/env python3

import hashlib
import pathlib
import struct
import subprocess
import sys
import tempfile
import zlib

testdir = pathlib.Path(sys.argv[1])
factory = pathlib.Path(sys.argv[2])
qemu = sys.argv[3]

PEB = 131072
VID = 2048
DATA = 4096
LEB = PEB - DATA

image = factory.read_bytes()

engines = {
    "HOST": [str(testdir / "be10000-ubi-verify-host")],
    "AARCH64": [
        qemu,
        str(testdir / "be10000-ubi-verify")
    ],
}

passed = 0

def get32(b, off):
    return struct.unpack_from(">I", b, off)[0]

def command(*args):
    return subprocess.check_output(
        [str(x) for x in args],
        stderr=subprocess.STDOUT
    )

def put_string(path, node, prop, value):
    command("fdtput", "-t", "s",
            path, node, prop, value)

def put_u32(path, node, prop, value):
    command("fdtput", "-t", "x",
            path, node, prop, f"{value:x}")

def put_bytes(path, node, prop, data):
    command("fdtput", "-t", "bx",
            path, node, prop,
            *[f"{x:02x}" for x in data])

def get_bytes(path, node, prop):
    out = command("fdtget", "-t", "bx",
                  path, node, prop)

    return bytes(int(x, 16) for x in out.split())

kernel_pebs = {}

for off in range(0, len(image), PEB):
    if image[off+VID:off+VID+4] != b"UBI!":
        continue

    if get32(image, off+VID+8) == 0:
        lnum = get32(image, off+VID+12)
        kernel_pebs[lnum] = off

assert sorted(kernel_pebs) == list(
    range(len(kernel_pebs))
)

kernel = b"".join(
    image[kernel_pebs[i]+DATA:
          kernel_pebs[i]+PEB]
    for i in range(len(kernel_pebs))
)

fit_size = get32(kernel, 4)
original_fit = kernel[:fit_size]

def replace_fit(fit):
    capacity = len(kernel)

    if not capacity - LEB < len(fit) <= capacity:
        raise RuntimeError(
            "Modified FIT changed required LEB count"
        )

    payload = fit.ljust(capacity, b"\xff")
    result = bytearray(image)

    for i, off in kernel_pebs.items():
        result[off+DATA:off+PEB] = \
            payload[i*LEB:(i+1)*LEB]

    return result

def run_case(name, fit, expect, reason):
    global passed

    path = work / "test-image.ubi"
    path.write_bytes(replace_fit(fit))

    for engine, args in engines.items():
        p = subprocess.run(
            args + ["check", str(path)],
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

        if reason not in output:
            raise RuntimeError(
                f"{engine}/{name}: wrong result\n"
                + output
            )

        print(f"PASS: {engine}/{name}", flush=True)
        passed += 1

    path.unlink()

def new_fit():
    path = work / "test.itb"
    path.write_bytes(original_fit)
    return path

with tempfile.TemporaryDirectory(
    prefix="fit-tests.",
    dir=testdir
) as tmp:
    work = pathlib.Path(tmp)

    kn = "/images/kernel-1"
    dn = "/images/fdt-1"

    run_case(
        "valid-fit",
        original_fit, 0,
        "IMAGE_CHECK=PASS"
    )

    f = new_fit()

    put_string(f, kn, "arch", "arm")

    run_case(
        "wrong-architecture",
        f.read_bytes(), 1,
        "incompatible FIT kernel properties"
    )

    f = new_fit()

    put_u32(f, kn, "load", 0x42000000)

    run_case(
        "wrong-load-address",
        f.read_bytes(), 1,
        "incompatible FIT kernel properties"
    )

    f = new_fit()

    put_u32(f, kn, "entry", 0x42000000)

    run_case(
        "wrong-entry-address",
        f.read_bytes(), 1,
        "incompatible FIT kernel properties"
    )

    f = new_fit()

    crc = get_bytes(f, kn + "/hash-1", "value")

    put_bytes(
        f, kn + "/hash-1", "value",
        bytes([crc[0] ^ 1]) + crc[1:]
    )

    run_case(
        "kernel-crc-mismatch",
        f.read_bytes(), 1,
        "FIT CRC32 mismatch"
    )

    f = new_fit()

    sha = get_bytes(f, kn + "/hash-2", "value")

    put_bytes(
        f, kn + "/hash-2", "value",
        bytes([sha[0] ^ 1]) + sha[1:]
    )

    run_case(
        "kernel-sha1-mismatch",
        f.read_bytes(), 1,
        "FIT SHA1 mismatch"
    )

    f = new_fit()

    command(
        "fdtput", "-r",
        f, kn + "/hash-2"
    )

    run_case(
        "missing-kernel-sha1",
        f.read_bytes(), 1,
        "required FIT hashes missing"
    )

    # Modify compressed kernel bytes without changing
    # the FIT structure or stored component hashes.

    b = bytearray(original_fit)

    gzip_offset = b.find(b"\x1f\x8b\x08")

    if gzip_offset < 0:
        raise RuntimeError("Kernel gzip not found")

    b[gzip_offset + 1024] ^= 1

    run_case(
        "kernel-payload-corruption",
        b, 1,
        "FIT CRC32 mismatch"
    )

    # Locate the embedded DTB through its actual
    # FIT data property.

    f = new_fit()

    dtb = get_bytes(f, dn, "data")

    assert dtb[:4] == b"\xd0\x0d\xfe\xed"

    dtb_offset = original_fit.find(dtb)

    assert dtb_offset >= 0
    assert original_fit.count(dtb) == 1

    # Corrupted DTB without updating hashes.

    b = bytearray(original_fit)
    b[dtb_offset + 100] ^= 1

    run_case(
        "dtb-payload-corruption",
        b, 1,
        "FIT CRC32 mismatch"
    )

    # Wrong device with valid DTB structure and
    # recalculated FIT component hashes.

    dtb_new = dtb.replace(
        b"xiaomi,be10000\x00",
        b"xiaomi,xx10000\x00"
    )

    assert dtb_new != dtb
    assert len(dtb_new) == len(dtb)

    b = bytearray(original_fit)

    b[dtb_offset:dtb_offset+len(dtb)] = dtb_new

    f.write_bytes(b)

    put_u32(
        f, dn + "/hash-1", "value",
        zlib.crc32(dtb_new)
    )

    put_bytes(
        f, dn + "/hash-2", "value",
        hashlib.sha1(dtb_new).digest()
    )

    run_case(
        "wrong-device-valid-hashes",
        f.read_bytes(), 1,
        "DTB is not Xiaomi BE10000"
    )

print(f"ALL {passed} TARGETED FIT TESTS PASSED")
