# XIAOMI BE10000 RC01 — Installation from OpenWrt

> [!IMPORTANT]
> Current corrected release: r0-d3199913.
> Hardware test results referring to r0-31149fe5 apply to the preceding build.
> Final hardware qualification of r0-d3199913 remains pending.

Firmware: OpenWrt 25.12 SNAPSHOT
Kernel: Linux 6.18.64
Release: RC02 / r0-d3199913

> [!WARNING]
> Only the XIAOMI BE10000 RC01 hardware revision is
> supported. Do not install on another hardware revision.

## Qualification status

Installation using the A/B installer has been
demonstrated on the supported hardware from a
previous confirmed project firmware.

Installation from arbitrary third-party OpenWrt
builds has not been established.

## Requirements

- Working SSH access.
- Independently verified supported hardware revision.
- A confirmed and working active firmware slot.
- A verified release installer archive.
- Adequate RAM and temporary storage.
- Stable power.
- No attached external storage during installation.

## Factory installation via SSH

This procedure installs the factory UBI image into
the inactive firmware slot without overwriting the
currently running firmware slot.

Do not use the factory UBI image with sysupgrade.
Use the complete verified installation kit.

### 1. Download the installer

Download the following archive from the GitHub release:

    BE10000-RC02-r0-d3199913-installer.tar

Expected archive SHA256:

    22a55b329174db82d7d8e47992695ba314d43a0ea2926c03ae33f747165ab69c

Expected installation manifest SHA256:

    797359953514cc5d885285790ab06fa35d063d36b44956c9e2d7e57b947c5dee

### 2. Transfer the archive to the router

Transfer the archive to /tmp using SCP or SFTP.

For example, from a computer with SSH access to the
router and a local copy of the installer:

    scp BE10000-RC02-r0-d3199913-installer.tar root@192.168.1.1:/tmp/

Replace 192.168.1.1 with the actual router address.

Connect to the router:

    ssh root@192.168.1.1

All remaining commands are executed on the router.

### 3. Inspect the running firmware

    cat /etc/openwrt_release
    cat /tmp/sysinfo/board_name
    cat /proc/cmdline
    cat /proc/mounts
    cat /proc/swaps
    df -h /tmp

The board name must be xiaomi,be10000.
Verify the supported RC01 hardware revision separately.

The currently running firmware must be confirmed,
working and suitable as a fallback.

On project firmware, inspect its boot status:

    /usr/sbin/be10000-bootconfirm status

Installation requires inactive swap and safe storage
conditions. Do not disconnect a mounted external drive.
Resolve active Extroot, external mounts and swap before
continuing with the supported installation procedure.

### 4. Verify and extract the installation kit

Run the following block as root:

    echo CHECK
    (
    set -eu
    cd /tmp

    ARCHIVE=BE10000-RC02-r0-d3199913-installer.tar
    ARCHIVE_SHA=22a55b329174db82d7d8e47992695ba314d43a0ea2926c03ae33f747165ab69c
    MANIFEST_SHA=797359953514cc5d885285790ab06fa35d063d36b44956c9e2d7e57b947c5dee
    IMAGE=openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-factory.ubi

    test -f "$ARCHIVE"
    test ! -L "$ARCHIVE"

    printf '%s  %s\n' "$ARCHIVE_SHA" "$ARCHIVE" | sha256sum -c -

    FILES="SHA256SUMS be10000-install be10000-install.sh be10000-env-verify be10000-sealed-exec be10000-ubi-verify $IMAGE"

    for FILE in $FILES; do
        if [ -e "/tmp/$FILE" ] || [ -L "/tmp/$FILE" ]; then
            echo "Destination already exists: /tmp/$FILE"
            exit 1
        fi
    done

    umask 077
    WORK=$(mktemp -d /tmp/be10000-kit.XXXXXXXX)
    trap 'rm -rf "$WORK"' EXIT

    tar -xf "$ARCHIVE" -C "$WORK"

    cd "$WORK"

    printf '%s  SHA256SUMS\n' "$MANIFEST_SHA" | sha256sum -c -
    sha256sum -c SHA256SUMS

    for FILE in $FILES; do
        test -f "$FILE"
        test ! -L "$FILE"
        chown 0:0 "$FILE"
    done

    chmod 755 be10000-install be10000-env-verify \
        be10000-sealed-exec be10000-ubi-verify

    chmod 644 SHA256SUMS be10000-install.sh "$IMAGE"

    for FILE in $FILES; do
        cp -p "$FILE" "/tmp/$FILE"
    done

    cd /tmp

    printf '%s  SHA256SUMS\n' "$MANIFEST_SHA" | sha256sum -c -
    sha256sum -c SHA256SUMS

    echo "INSTALLATION_KIT_INTEGRITY=PASS"
    )

Stop if any command fails.

### 5. Run read-only installer checks

    /tmp/be10000-install status 797359953514cc5d885285790ab06fa35d063d36b44956c9e2d7e57b947c5dee

    /tmp/be10000-install check 797359953514cc5d885285790ab06fa35d063d36b44956c9e2d7e57b947c5dee

Expected results include:

    INSTALLER_STATUS=PASS
    INSTALLER_CHECK=PASS
    NAND_WRITE=NOT_PERFORMED
    ENV_WRITE=NOT_PERFORMED
    REBOOT=NOT_PERFORMED

Review ACTIVE_SLOT, TARGET_SLOT and TARGET_MTD.

Slot mapping:

| Active slot | Installation target |
|---|---|
| 0 (rootfs, mtd24) | 1 (rootfs_1, mtd25) |
| 1 (rootfs_1, mtd25) | 0 (rootfs, mtd24) |

The installer selects the target automatically.

### 6. Install the factory image

WARNING: The following command overwrites the
inactive firmware slot. Maintain stable power.

    /tmp/be10000-install install 797359953514cc5d885285790ab06fa35d063d36b44956c9e2d7e57b947c5dee

Expected final results:

    NAND_WRITE_VERIFIED=PASS
    READBACK_VERIFICATION=PASS
    COMBINED_ACTIVATION=PASS
    COMBINED_TRANSACTION=PASS
    INSTALLER_INSTALL=PASS
    REBOOT=NOT_PERFORMED

The installer performs NAND programming, logical
readback verification and controlled boot activation.

The router does not reboot automatically.

Do not reboot or automatically retry installation
if the transaction fails.

## Reboot and automatic confirmation

After successful installation, review the installer
result and boot flags, then reboot the router.

    reboot

RC02 automatically confirms a healthy firmware boot
after late-boot health checks.

No manual boot confirmation command is required.

Optional read-only diagnostics:

    /usr/sbin/be10000-bootconfirm status

The expected final state is boot_state=confirmed.

The boot trial deadline is 600 seconds. Automatic
rollback remains subject to its safety conditions.

## RC02 qualification notice

The corrected r0-d3199913 installer archive has passed
software integrity verification.

Inactive-slot installation from a confirmed project
OpenWrt firmware and subsequent automatic boot
confirmation have passed hardware testing.

The installer archive was subsequently repacked
with root ownership without changing its contents.

Do not install while external storage or swap is
in active use. Any storage shutdown procedure must
be planned separately.

Do not disconnect a mounted external drive.
