# BE10000 UBI verifier dependencies

## libfdt

Source: U-Boot 2025.10
Directory: scripts/dtc/libfdt
License: GPL-2.0-or-later OR BSD-2-Clause
Selected license: GPL-2.0
Original copyright and SPDX notices retained.

## SHA1

Source: OpenWrt firmware-utils
Version: 2026.03.05~6a87eaf4
Files: src/sha1.c, src/sha1.h
License: LGPL-2.1
Copyright: Christophe Devine

## Integration

Dependencies are copied without modification.
SHA1 is used for FIT component integrity checks.
SHA1 is not used as a firmware authenticity mechanism.
