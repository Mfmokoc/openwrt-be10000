import os
import pathlib
import random
import struct
import subprocess
import sys
import tempfile
import zlib

test = pathlib.Path(sys.argv[1])
factory = pathlib.Path(sys.argv[2])
readback = pathlib.Path(sys.argv[3])
qemu = sys.argv[4]

PEB = 131072
VID = 2048

original = factory.read_bytes()
raw = readback.read_bytes()

engines = {
    "HOST": [
        str(test / "be10000-ubi-verify-host")
    ],
    "AARCH64": [
        qemu,
        str(test / "be10000-ubi-verify")
    ],
}

passed = 0

def run(name, args, expected, reason):
    global passed

    for engine, cmd in engines.items():
        p = subprocess.run(
            cmd + args,
            capture_output=True,
            text=True,
            timeout=60
        )

        output = p.stdout + p.stderr

        if p.returncode != expected or reason not in output:
            raise RuntimeError(
                f"{engine}/{name}: FAIL\n" + output
            )

        print(f"PASS: {engine}/{name}", flush=True)
        passed += 1

def reject(name, path, reason):
    run(name, ["check", str(path)], 1, reason)

def fix_crc(data, off):
    crc = zlib.crc32(
        data[off:off+60]
    ) ^ 0xffffffff

    struct.pack_into(">I", data, off+60, crc)

with tempfile.TemporaryDirectory(
    prefix="final-security.",
    dir=test
) as tmp:
    work = pathlib.Path(tmp)
    f = work / "modified.ubi"

    b = bytearray(original)
    b[5] = 1
    fix_crc(b, 0)
    f.write_bytes(b)

    reject("ec-reserved-fields", f,
           "invalid EC reserved fields")

    b = bytearray(original)
    b[64] = 0
    f.write_bytes(b)

    reject("ec-page-padding", f,
           "invalid EC page padding")

    b = bytearray(original)
    b[VID+36] = 1
    fix_crc(b, VID)
    f.write_bytes(b)

    reject("vid-reserved-fields", f,
           "invalid VID reserved fields")

    b = bytearray(original)
    b[VID+64] = 0
    f.write_bytes(b)

    reject("vid-page-padding", f,
           "invalid VID page padding")

    link = work / "symlink.ubi"
    link.symlink_to(factory)

    reject("symlink", link, str(link))

    fifo = work / "fifo.ubi"
    os.mkfifo(fifo)

    reject("fifo", fifo,
           "Expected regular image file")

    reject("directory", work,
           "Expected regular image file")

    # Logical comparison must not depend
    # on physical eraseblock order.

    pebs = [
        raw[i:i+PEB]
        for i in range(0, len(raw), PEB)
    ]

    random.Random(10000).shuffle(pebs)

    shuffled = b"".join(pebs)

    assert shuffled != raw

    f.write_bytes(shuffled)

    run(
        "shuffled-readback-pebs",
        ["compare", str(factory), str(f)],
        0,
        "LOGICAL_READBACK=PASS"
    )

    # Reject FIT with additional configuration.

    kernel_pebs = {}

    for off in range(0, len(original), PEB):
        if original[off+VID:off+VID+4] != b"UBI!":
            continue

        vol, lnum = struct.unpack_from(
            ">II", original, off+VID+8
        )

        if vol == 0:
            kernel_pebs[lnum] = off

    leb_size = PEB - 4096

    kernel = b"".join(
        original[kernel_pebs[i]+4096:
                 kernel_pebs[i]+PEB]
        for i in range(len(kernel_pebs))
    )

    fit_size = struct.unpack_from(">I", kernel, 4)[0]

    fit = work / "extra-config.itb"
    fit.write_bytes(kernel[:fit_size])

    subprocess.run(
        [
            "fdtput", "-c", str(fit),
            "/configurations/unexpected-config"
        ],
        check=True
    )

    modified = fit.read_bytes()

    assert len(kernel)-leb_size < len(modified) <= len(kernel)

    payload = modified.ljust(len(kernel), b"\xff")

    b = bytearray(original)

    for i, off in kernel_pebs.items():
        b[off+4096:off+PEB] = \
            payload[i*leb_size:(i+1)*leb_size]

    f.write_bytes(b)

    reject("extra-fit-configuration", f,
           "unexpected FIT node layout")

print(f"ALL {passed} FINAL SECURITY TESTS PASSED")
