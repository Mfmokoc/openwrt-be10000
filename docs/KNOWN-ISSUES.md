Supported hardware: XIAOMI BE10000 RC01 only.
Firmware base: OpenWrt 25.12.6 SNAPSHOT.
Linux kernel: 6.18.64.

> [!WARNING]
> Do not install this firmware on other Xiaomi BE10000 hardware revisions.
> Wireless hardware may differ between revisions.

# Known issues and qualification limits

## Hardware qualification

The final release candidate has passed static firmware
qualification but is awaiting final hardware smoke tests.

Stock installation and automatic rollback require
hardware confirmation.

## Ethernet performance

Reduced upload throughput and asymmetric bidirectional
performance were observed during earlier hardware tests.

The cause has not been conclusively established.

TCP retransmissions also require further investigation.

## EDMA

Safe teardown improvements are included.

Forced live module removal, DMA failure injection and
hardware reset stress testing are outside the current
release smoke-test scope.

## LEDs and ambient RGB

LAN, WAN, SFP and ambient RGB improvements are included.

Final physical LED mapping and behavior require
hardware verification.

WAN reachability indication currently uses IPv4 probes.

## NFC

NFC management is not implemented.

## Wi-Fi

Additional extended Wi-Fi validation remains planned.

## Localization

English is the default LuCI language.

Russian localization is not included in firmware.
Additional language packages require an available
compatible package repository.

## Security

Configure a root password after initial installation.

The default RADIUS configuration is disabled.
Its inactive runtime state must be verified.

## External storage

Do not attach external storage during installation
or initial qualification.

## Qualification notes for r0-0efcf8f

The corrected RGB and WAN behavior has been demonstrated using
temporary runtime corrections. The integrated firmware still
requires a short hardware acceptance test.

Stock installation and automatic rollback have not yet been
demonstrated for this release. The existing Ethernet upload
performance limitation remains deferred.

The kernel contains build-machine identity metadata.
Public distribution is not authorized by this qualification.

## Final qualification update

Integrated RGB and front WAN LED acceptance has been completed successfully.
Earlier pending statements for these tests are superseded by this update.
Hardware revision discrimination, automatic rollback, stock installation, extended wireless testing, and Ethernet upload investigation remain pending.
