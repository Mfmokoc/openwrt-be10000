# Xiaomi BE10000 sealed installer validation

## DEV-I-01 / I5

Hardware:
- Xiaomi BE10000, RC01
- Qualcomm IPQ9574
- STOCK Linux 5.4.164
- OpenWrt development kernel 6.18.64

Validated components:
- Readback regression: 8/8 PASS
- NAND health regression: 17/17 PASS
- Pending write marker: PASS
- Sealed FD policy: 11/11 PASS
- Native sealed FD validation: PASS
- Native integrated sealed transaction: PASS
- Backend fault injection: 15/15 PASS
- Write dispatcher regression: 5/5 PASS

Hardware write:
- Active STOCK: slot0, mtd24
- Target OpenWrt: slot1, mtd25
- Image: DEV-H-07-R2 factory UBI
- Image size: 19267584 bytes
- Target size: 62914560 bytes
- Image SHA256:
  427442a284e57b26cdbd1604e75f7ac816f3d2ee34bf6a104f3fd23decb6f74f
- Readback SHA256:
  6393e3f44dd7aae00ae407d24757f080c2ba2a7c23df31897b73f5012ab5aa6e
- Sealed memfd to ubiformat: PASS
- Image consumption: PASS
- Logical comparison: 147 LEBs, PASS
- Readback: 480 PEBs
- Bad blocks: 0
- Uncorrectable ECC errors: 0
- Corrected bitflips: 5
- Erase counter range: 33-61
- Pending marker cleanup: PASS
- Workspace cleanup: PASS
- Boot flags unchanged: 0 0 1 0 0 0
- Active STOCK preserved: PASS
- Target activation: not performed

Package validation:
- Static ARM64 binaries: PASS
- APK compilation: PASS
- Device profile integration: PASS
- ARM64 verifier image/readback execution: PASS
- ARM64 production active swap rejection: PASS

Limitations:
- Hardware write validated only from STOCK slot0 to slot1.
- Native sealed memfd support was tested on both kernels.
- Packaged helper has not yet been executed on the router.
- Public installer interface remains dry-run only.
- Internal hardware write mode has temporary STOCK/slot restrictions.
- Pending marker is volatile and does not survive power loss.
- STOCK OTA does not participate in the project A/B lock.
- Target must be reverified before activation.
- No protection against arbitrary privileged process interference.
- No USB SSD writes were authorized or performed by these tests.
- Final firmware package inclusion requires full image validation.
- Release reproducibility is not yet established.
