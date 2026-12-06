/* SPDX-License-Identifier: GPL-2.0-only */

enum fallback_profile {
    FALLBACK_UNKNOWN = 0,
    FALLBACK_STOCK,
    FALLBACK_LEGACY,
    FALLBACK_NATIVE
};

static enum fallback_profile fallback_classify(
    unsigned int kernel_type,
    const char *root_name,
    uint32_t load,
    uint32_t entry)
{
    if (load != entry)
        return FALLBACK_UNKNOWN;

    if (kernel_type == 2 &&
        !strcmp(root_name, "ubi_rootfs")) {
        switch (load) {
        case 0x42080000:
            return FALLBACK_STOCK;
        case 0x42000000:
            return FALLBACK_LEGACY;
        default:
            return FALLBACK_UNKNOWN;
        }
    }

    if (kernel_type == 1 &&
        !strcmp(root_name, "rootfs") &&
        load == 0x41000000)
        return FALLBACK_NATIVE;

    return FALLBACK_UNKNOWN;
}
