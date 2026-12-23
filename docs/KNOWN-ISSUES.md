# Known issues and qualification limits

## Supported hardware

Xiaomi BE10000 hardware revision RC01 only.

RC03 is the firmware release identifier, not a
hardware revision identifier.

## Current release

- Firmware: RC04, r0-fd8ca842.
- OpenWrt: 25.12-SNAPSHOT.
- Linux: 6.18.64.
- Wireless backports: 7.2-r83.

RC03 remains a release candidate.

## Hardware qualification

The final RC03 firmware successfully completed a
real-world LuCI sysupgrade on Xiaomi BE10000 RC01.

Runtime verification confirmed a healthy boot state,
active external overlay, active swap and successful
package recovery.

Inactive-slot installation and NAND readback
verification were demonstrated during preceding
development builds.

These results apply to the tested scenarios and do
not constitute exhaustive hardware qualification.

## Ethernet

Ethernet throughput, WAN upload performance and
EDMA teardown remain areas for further investigation.

The root cause of the observed throughput limitations
has not been conclusively established.

A carrier recovery failure was observed during
earlier RC02 testing. Its root cause was not
conclusively established.

## Wireless

Simultaneous operation of all three radios has
been tested.

No channel restrictions have been introduced as
a workaround for earlier throughput observations.

Performance depends on radio conditions, channel
configuration and client capabilities.

## External storage

Extroot operation has been verified on RC03.

Physical disconnection of external storage and
all possible storage failure recovery scenarios
have not been exhaustively qualified.

Do not reuse incompatible overlay contents,
kernel modules or package database state.

## Installation and rollback

Native current-slot sysupgrade has been verified.

Direct installation from stock firmware and
automatic rollback still require dedicated
hardware qualification.

Recovery from every possible installation or
upgrade failure is not guaranteed.

## Hardware management

RGB LED management, NFC management and automatic
EMC2305 fan control have been implemented and
verified on the tested hardware.

## Localization

English is the default LuCI language.
Additional translations are installed separately.

## Package compatibility

Kernel modules must match the running kernel ABI.

Package dependency resolution does not guarantee
runtime compatibility of every application.

Historical qualification results remain associated
with their respective firmware releases.

## RC04 development status

RC04 includes additional Ethernet, Direct Switch and
wireless integration changes.

Their effect on Ethernet throughput and WAN upload
performance has not yet been established.

Docker and AmneziaWG packages are optional additions.
Runtime compatibility has not yet been qualified.

RC03 remains the latest qualified public release.
