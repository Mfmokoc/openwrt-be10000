/* SPDX-License-Identifier: GPL-2.0-only */

#ifndef BE10000_SYSUPGRADE_FORMAT_H
#define BE10000_SYSUPGRADE_FORMAT_H

enum {
    TAR_BLOCK_SIZE = 512,
    FW_TRAILER_SIZE = 16,
    FW_INFO_HEADER_SIZE = 8,
    FW_INFO_MAX_SIZE = 30 * 1024,
    FW_SIGNATURE_MAX_SIZE = 1024,
    FW_TYPE_SIGNATURE = 0,
    FW_TYPE_INFO = 1
};

#define FW_TRAILER_MAGIC UINT32_C(0x46577830)

struct sysupgrade_layout {
    size_t tar_size;
    size_t metadata_offset;
    size_t metadata_size;
    size_t signature_offset;
    size_t signature_size;
};

#endif
