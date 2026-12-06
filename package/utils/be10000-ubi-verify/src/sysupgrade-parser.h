/* SPDX-License-Identifier: GPL-2.0-only */

#ifndef BE10000_SYSUPGRADE_PARSER_H
#define BE10000_SYSUPGRADE_PARSER_H

#include <stddef.h>
#include <stdint.h>
#include "sysupgrade-format.h"
#include "sysupgrade-metadata.h"

static int parse_fw_trailer(const uint8_t *data,
                            size_t end,
                            unsigned int type,
                            size_t min_size,
                            size_t max_size,
                            size_t *start)
{
    if (end < FW_TRAILER_SIZE)
        return -1;

    const uint8_t *t = data + end - FW_TRAILER_SIZE;
    uint32_t size = be32(t + 12);

    if (be32(t) != FW_TRAILER_MAGIC ||
        t[8] != type || !all_zero(t + 9, 3) ||
        size < FW_TRAILER_SIZE ||
        size > end ||
        size - FW_TRAILER_SIZE < min_size ||
        size - FW_TRAILER_SIZE > max_size)
        return -1;

    *start = end - size;
    return 0;
}


static int parse_sysupgrade_layout(const uint8_t *data,
                                  size_t size,
                                  struct sysupgrade_layout *layout)
{
    size_t end = size, start;
    struct sysupgrade_layout result = {0};

    if (size < FW_TRAILER_SIZE)
        return -1;

    if (size % TAR_BLOCK_SIZE == 0 &&
        size >= 2 * TAR_BLOCK_SIZE &&
        all_zero(data + size - 2 * TAR_BLOCK_SIZE,
                 2 * TAR_BLOCK_SIZE)) {
        result.tar_size = size;
        *layout = result;
        return 0;
    }

    if (data[end - FW_TRAILER_SIZE + 8] == FW_TYPE_SIGNATURE) {
        if (parse_fw_trailer(data, end, FW_TYPE_SIGNATURE,
                             1, FW_SIGNATURE_MAX_SIZE, &start))
            return -1;
        result.signature_offset = start;
        result.signature_size = end - start - FW_TRAILER_SIZE;
        end = start;
    }

    if (parse_fw_trailer(data, end, FW_TYPE_INFO,
                         FW_INFO_HEADER_SIZE + 1,
                         FW_INFO_HEADER_SIZE + FW_INFO_MAX_SIZE,
                         &start))
        return -1;

    if (start < 2 * TAR_BLOCK_SIZE || start % TAR_BLOCK_SIZE ||
        !all_zero(data + start, FW_INFO_HEADER_SIZE))
        return -1;

    result.tar_size = start;
    result.metadata_offset = start + FW_INFO_HEADER_SIZE;
    result.metadata_size = end - result.metadata_offset - FW_TRAILER_SIZE;
    *layout = result;
    return 0;
}


static int parse_tar_octal(const uint8_t *p, size_t n,
                           uint64_t *value)
{
    uint64_t v = 0;
    size_t i = 0;

    while (i < n && p[i] == ' ')
        i++;
    size_t first = i;

    while (i < n && p[i] >= '0' && p[i] <= '7') {
        unsigned int digit = p[i++] - '0';
        if (v > (UINT64_MAX - digit) / 8)
            return -1;
        v = v * 8 + digit;
    }

    if (i == first || i == n)
        return -1;

    for (; i < n; i++)
        if (p[i] != 0 && p[i] != ' ')
            return -1;

    *value = v;
    return 0;
}


static int check_tar_header(const uint8_t *h, uint64_t *size)
{
    uint64_t stored, length;
    uint64_t sum = 0;

    if (memcmp(h + 257, "ustar  \0", 8) ||
        (h[156] != '0' && h[156] != '5') ||
        !all_zero(h + 157, 100))
        return -1;

    if (parse_tar_octal(h + 148, 8, &stored) ||
        parse_tar_octal(h + 124, 12, &length))
        return -1;

    for (size_t i = 0; i < TAR_BLOCK_SIZE; i++)
        sum += (i >= 148 && i < 156) ? 32 : h[i];

    if (sum != stored ||
        length > (uint64_t)MAX_PEBS * PEB_SIZE ||
        (h[156] == '5' && length != 0))
        return -1;

    *size = length;
    return 0;
}


enum tar_entry {
    TAR_DIRECTORY = 0,
    TAR_CONTROL,
    TAR_KERNEL,
    TAR_ROOT,
    TAR_ENTRY_COUNT
};

static int identify_tar_entry(const uint8_t *h)
{
    static const char *names[TAR_ENTRY_COUNT] = {
        "sysupgrade-xiaomi_be10000/",
        "sysupgrade-xiaomi_be10000/CONTROL",
        "sysupgrade-xiaomi_be10000/kernel",
        "sysupgrade-xiaomi_be10000/root"
    };

    if (!all_zero(h + 345, 167))
        return -1;

    for (int i = 0; i < TAR_ENTRY_COUNT; i++) {
        size_t n = strlen(names[i]);
        if (!memcmp(h, names[i], n) &&
            all_zero(h + n, 100 - n))
            return h[156] == (i == TAR_DIRECTORY ? '5' : '0') ? i : -1;
    }
    return -1;
}


struct tar_payload {
    size_t offset, size;
};

static int parse_tar_entries(const uint8_t *data, size_t size,
                             struct tar_payload *entries)
{
    size_t pos = 0;
    unsigned int seen = 0;
    struct tar_payload result[TAR_ENTRY_COUNT] = {0};

    while (size - pos >= TAR_BLOCK_SIZE) {
        const uint8_t *h = data + pos;
        uint64_t length;
        if (all_zero(h, TAR_BLOCK_SIZE))
            break;
        if (check_tar_header(h, &length))
            return -1;
        int id = identify_tar_entry(h);
        if (id < 0 || (seen & (1U << id)))
            return -1;
        pos += TAR_BLOCK_SIZE;
        if (length > size - pos)
            return -1;
        size_t n = (size_t)length;
        size_t pad = (TAR_BLOCK_SIZE - n % TAR_BLOCK_SIZE) % TAR_BLOCK_SIZE;
        if (pad > size - pos - n || !all_zero(data + pos + n, pad))
            return -1;
        result[id] = (struct tar_payload){pos, n};
        seen |= 1U << id;
        pos += n + pad;
    }
    if (seen != (1U << TAR_ENTRY_COUNT) - 1 ||
        size - pos < 2 * TAR_BLOCK_SIZE ||
        !all_zero(data + pos, size - pos))
        return -1;
    memcpy(entries, result, sizeof(result));
    return 0;
}


static int check_tar_payloads(const uint8_t *data,
                              const struct tar_payload *entries)
{
    static const char control[] = "BOARD=xiaomi_be10000\n";
    size_t kernel = entries[TAR_KERNEL].size;
    size_t root = entries[TAR_ROOT].size;

    if (entries[TAR_CONTROL].size != sizeof(control) - 1 ||
        memcmp(data + entries[TAR_CONTROL].offset,
               control, sizeof(control) - 1))
        return payload_error("invalid sysupgrade CONTROL");

    if (kernel < 40 || root < 96)
        return payload_error("invalid sysupgrade payload size");

    uint64_t k_lebs = kernel / LEB_SIZE + (kernel % LEB_SIZE != 0);
    uint64_t r_lebs = root / LEB_SIZE + (root % LEB_SIZE != 0);

    if (k_lebs + r_lebs + 9 > MAX_PEBS - 44)
        return payload_error("insufficient sysupgrade UBI capacity");

    printf("SYSUPGRADE_KERNEL_LEBS=%llu\n", (unsigned long long)k_lebs);
    printf("SYSUPGRADE_ROOTFS_LEBS=%llu\n", (unsigned long long)r_lebs);
    puts("SYSUPGRADE_CONTROL=PASS");
    puts("SYSUPGRADE_IMAGE_CAPACITY=PASS");
    return 0;
}


static int check_sysupgrade_payload_data(uint8_t *data,
                                        const struct tar_payload *entries)
{
    uint8_t *fit = data + entries[TAR_KERNEL].offset;
    uint8_t *root = data + entries[TAR_ROOT].offset;
    size_t kernel = entries[TAR_KERNEL].size;
    size_t capacity = entries[TAR_ROOT].size;

    if (kernel < 40 || capacity < 96)
        return payload_error("invalid sysupgrade payload size");

    if (be32(fit + 4) != kernel)
        return payload_error("invalid sysupgrade FIT length");

    uint64_t bytes = le64(root + 40);
    if (bytes < 96 || bytes > capacity ||
        capacity - bytes >= 4096 ||
        !all_zero(root + bytes, capacity - bytes))
        return payload_error("invalid sysupgrade SquashFS padding");

    if (check_fit_data(fit, kernel) ||
        check_squashfs_data(root, (size_t)bytes))
        return -1;

    puts("SYSUPGRADE_PAYLOAD_COMPATIBILITY=PASS");
    return 0;
}


static int check_sysupgrade(const char *path)
{
    struct stat st;
    struct sysupgrade_layout layout;
    struct tar_payload entries[TAR_ENTRY_COUNT];
    uint8_t *data = NULL;
    int rc = 74;
    int fd = open(path, O_RDONLY | O_CLOEXEC |
                        O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) {
        perror(path);
        return 74;
    }

    if (fstat(fd, &st) || !S_ISREG(st.st_mode) ||
        st.st_size < 1024 ||
        st.st_size > (off_t)MAX_PEBS * PEB_SIZE) {
        payload_error("invalid sysupgrade image file");
        goto out;
    }

    size_t size = (size_t)st.st_size;
    data = malloc(size);
    if (!data) {
        perror("malloc");
        goto out;
    }


    size_t done = 0;
    while (done < size) {
        ssize_t n = read(fd, data + done, size - done);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0) {
            payload_error("incomplete sysupgrade image read");
            goto out;
        }
        done += (size_t)n;
    }

    if (parse_sysupgrade_layout(data, size, &layout)) {
        payload_error("invalid sysupgrade container");
        goto out;
    }

    if (parse_tar_entries(data, layout.tar_size, entries)) {
        payload_error("invalid sysupgrade container");
        goto out;
    }

    if (check_tar_payloads(data, entries) ||
        check_sysupgrade_payload_data(data, entries))
        goto out;

    printf("SYSUPGRADE_SIGNATURE_PRESENT=%u\n",
           layout.signature_size ? 1U : 0U);
    printf("SYSUPGRADE_SIGNATURE_BYTES=%zu\n",
           layout.signature_size);
    printf("SYSUPGRADE_METADATA_BYTES=%zu\n",
           layout.metadata_size);
    puts("SYSUPGRADE_STRUCTURE=PASS");
    if (!layout.metadata_size) {
        fprintf(stderr, "sysupgrade metadata not present\n");
        rc = 1;
    } else {
        rc = meta_validate(data + layout.metadata_offset,
                           layout.metadata_size) ? 1 : 0;
    }
out:
    free(data);
    close(fd);
    return rc;
}

#endif
