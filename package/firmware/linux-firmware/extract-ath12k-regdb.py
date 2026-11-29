#!/usr/bin/env python3

import hashlib
import struct
import sys
from pathlib import Path

MAGIC = b"QCA-ATH12K-BOARD\x00"

NAME = b"bus=pci,qmi-chip-id=0,qmi-board-id=255"

def align4(n):
    return (n + 3) & ~3

def parse(data, pos=0):
    while pos < len(data):
        assert len(data) - pos >= 8

        kind, length = struct.unpack_from("<II", data, pos)
        pos += 8

        assert pos + align4(length) <= len(data)

        yield kind, data[pos:pos + length]

        pos += align4(length)

    assert pos == len(data)

source = Path(sys.argv[1])
target = Path(sys.argv[2])

data = source.read_bytes()

assert data.startswith(MAGIC)

matches = []

for kind, payload in parse(data, align4(len(MAGIC))):
    if kind != 1:
        continue

    names = []
    values = []

    for subkind, value in parse(payload):
        if subkind == 0:
            names.append(value.rstrip(b"\x00"))
        elif subkind == 1:
            values.append(value)

    if names == [NAME] and len(values) == 1:
        matches.append(values[0])

assert len(matches) == 1, "Expected exactly one matching REGDB"

regdb = matches[0]
digest = hashlib.sha256(regdb).hexdigest()

if len(sys.argv) > 3:
    assert digest == sys.argv[3], "REGDB checksum mismatch"

target.parent.mkdir(parents=True, exist_ok=True)
if target.exists():
    assert target.read_bytes() == regdb, "Existing REGDB mismatch"
else:
    target.write_bytes(regdb)

print("SOURCE:", source)
print("REGDB NAME:", NAME.decode())
print("OUTPUT:", target)
print("SIZE:", len(regdb))
print("SHA256:", digest)
print("REGDB EXTRACTION: OK")
