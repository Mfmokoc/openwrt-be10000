/* SPDX-License-Identifier: GPL-2.0-only */
/* Xiaomi BE10000 UBI verifier - DEV-I-01 */

#define _FILE_OFFSET_BITS 64

#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <libfdt.h>
#include "sha1.h"

enum {
    PEB_SIZE = 131072,
    VID_OFFSET = 2048,
    DATA_OFFSET = 4096,
    LEB_SIZE = 126976,
    MAX_PEBS = 480,
    HDR_SIZE = 64
};

#define EC_MAGIC     UINT32_C(0x55424923)
#define VID_MAGIC    UINT32_C(0x55424921)
#define LAYOUT_ID    UINT32_C(0x7fffefff)
#define CRC_INIT     UINT32_C(0xffffffff)
#define EC_MAX       UINT32_C(0x7fffffff)

struct image {
    FILE *fp;
    const char *path;
    unsigned int pebs;
    unsigned int empty;
    unsigned int count[4];
    int leb[4][MAX_PEBS];
    uint32_t sequence;
    uint64_t ec_min;
    uint64_t ec_max;
};

static uint32_t be32(const uint8_t *p)
{
    return ((uint32_t)p[0] << 24) |
           ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8) |
           (uint32_t)p[3];
}

static uint64_t be64(const uint8_t *p)
{
    return ((uint64_t)be32(p) << 32) |
           be32(p + 4);
}

static uint32_t ubi_crc32(const uint8_t *p, size_t n)
{
    uint32_t crc = CRC_INIT;

    while (n--) {
        crc ^= *p++;

        for (unsigned int i = 0; i < 8; i++)
            crc = (crc >> 1) ^
                ((crc & 1) ? UINT32_C(0xedb88320) : 0);
    }

    return crc;
}

static int all_ff(const uint8_t *p, size_t n)
{
    while (n--)
        if (*p++ != 0xff)
            return 0;

    return 1;
}

static int fail(const struct image *im,
                unsigned int peb,
                const char *reason)
{
    fprintf(stderr, "%s: PEB %u: %s\n",
            im->path, peb, reason);

    return -1;
}

static int volume_index(uint32_t id)
{
    switch (id) {
    case 0:
        return 0;
    case 1:
        return 1;
    case 2:
        return 2;
    case LAYOUT_ID:
        return 3;
    default:
        return -1;
    }
}


#define VTBL_RECORD_SIZE 172
#define VTBL_RECORDS 128
#define VTBL_SIZE (VTBL_RECORD_SIZE * VTBL_RECORDS)

static uint16_t be16(const uint8_t *p)
{
    return ((uint16_t)p[0] << 8) | p[1];
}

static int all_zero(const uint8_t *p, size_t n)
{
    while (n--)
        if (*p++ != 0)
            return 0;

    return 1;
}

static int read_peb(struct image *im, unsigned int peb,
                    uint8_t *buf)
{
    if (peb >= im->pebs)
        return -1;

    if (fseeko(im->fp, (off_t)peb * PEB_SIZE, SEEK_SET))
        return -1;

    return fread(buf, 1, PEB_SIZE, im->fp) == PEB_SIZE
        ? 0 : -1;
}

static int check_vtbl(struct image *im)
{
    static const char *names[] = {
        "kernel", "rootfs", "rootfs_data"
    };

    uint8_t *a = malloc(PEB_SIZE);
    uint8_t *b = malloc(PEB_SIZE);
    uint64_t reserved_total = 0;
    int rc = -1;

    if (!a || !b)
        goto out;

    if (read_peb(im, im->leb[3][0], a) ||
        read_peb(im, im->leb[3][1], b)) {
        fprintf(stderr, "Cannot read layout volume\n");
        goto out;
    }

    if (memcmp(a + DATA_OFFSET, b + DATA_OFFSET, LEB_SIZE)) {
        fprintf(stderr, "Layout volume copies differ\n");
        goto out;
    }

    for (unsigned int i = 0; i < VTBL_RECORDS; i++) {
        const uint8_t *r =
            a + DATA_OFFSET + i * VTBL_RECORD_SIZE;

        if (ubi_crc32(r, VTBL_RECORD_SIZE - 4) !=
            be32(r + VTBL_RECORD_SIZE - 4)) {
            fprintf(stderr, "VTBL record %u: CRC mismatch\n", i);
            goto out;
        }

        if (i >= 3) {
            if (!all_zero(r, VTBL_RECORD_SIZE - 4)) {
                fprintf(stderr, "Unexpected volume %u\n", i);
                goto out;
            }

            continue;
        }

        uint32_t reserved = be32(r);
        uint32_t alignment = be32(r + 4);
        uint32_t data_pad = be32(r + 8);
        uint16_t name_len = be16(r + 14);
        size_t expected_len = strlen(names[i]);

        if (!reserved || reserved > MAX_PEBS ||
            alignment != 1 || data_pad != 0 ||
            r[12] != 1 || r[13] != 0 ||
            name_len != expected_len ||
            memcmp(r + 16, names[i], expected_len) ||
            !all_zero(r + 16 + expected_len,
                      128 - expected_len) ||
            r[144] != (i == 2 ? 1 : 0) ||
            !all_zero(r + 145, 23)) {
            fprintf(stderr, "Invalid VTBL record %u\n", i);
            goto out;
        }

        if (i < 2 && reserved != im->count[i]) {
            fprintf(stderr, "Volume %u: LEB count mismatch\n", i);
            goto out;
        }

        reserved_total += reserved;

        printf("VOLUME_%u_NAME=%s\n", i, names[i]);
        printf("VOLUME_%u_RESERVED=%u\n", i, reserved);
    }

    /*
     * BE10000 NAND: 2048 physical eraseblocks in the chip.
     * CONFIG_MTD_UBI_BEB_LIMIT=20 per 1024 eraseblocks.
     * Reserve: 40 bad-block + 2 layout + 1 EBA + 1 WL.
     */
    const unsigned int system_reserve = 44;
    const unsigned int user_capacity = MAX_PEBS - system_reserve;

    if (reserved_total > user_capacity) {
        fprintf(stderr, "Insufficient UBI operational reserve\n");
        goto out;
    }

    if (be32(a + DATA_OFFSET + 2 * VTBL_RECORD_SIZE) < 9) {
        fprintf(stderr, "Insufficient rootfs_data reservation\n");
        goto out;
    }

    printf("SYSTEM_RESERVED_PEBS=%u\n", system_reserve);
    printf("USER_CAPACITY_LEBS=%u\n", user_capacity);
    printf("IMAGE_RESERVED_LEBS=%llu\n",
           (unsigned long long)reserved_total);
    printf("AUTORE_SIZE_AVAILABLE_LEBS=%llu\n",
           (unsigned long long)(user_capacity - reserved_total));

    puts("CAPACITY_POLICY=PASS");

    if (!all_ff(a + DATA_OFFSET + VTBL_SIZE,
                LEB_SIZE - VTBL_SIZE)) {
        fprintf(stderr, "Unexpected layout volume padding\n");
        goto out;
    }

    puts("VOLUME_TABLE=PASS");
    rc = 0;

out:
    free(a);
    free(b);
    return rc;
}

static int compare_images(struct image *a, struct image *b)
{
    uint8_t *pa = malloc(PEB_SIZE);
    uint8_t *pb = malloc(PEB_SIZE);
    unsigned int compared = 0;
    int rc = -1;

    if (!pa || !pb)
        goto out;

    for (unsigned int v = 0; v < 4; v++) {
        if (a->count[v] != b->count[v]) {
            fprintf(stderr, "Volume %u: count mismatch\n", v);
            goto out;
        }

        for (unsigned int l = 0; l < a->count[v]; l++) {
            if (read_peb(a, a->leb[v][l], pa) ||
                read_peb(b, b->leb[v][l], pb)) {
                fprintf(stderr, "Volume %u LEB %u: read error\n",
                        v, l);
                goto out;
            }

            if (memcmp(pa + VID_OFFSET, pb + VID_OFFSET,
                       PEB_SIZE - VID_OFFSET)) {
                fprintf(stderr,
                        "Volume %u LEB %u: content mismatch\n",
                        v, l);
                goto out;
            }

            compared++;
        }
    }

    if (b->empty != MAX_PEBS - compared) {
        fprintf(stderr, "Unexpected readback empty PEB count\n");
        goto out;
    }

    printf("COMPARED_LEBS=%u\n", compared);
    puts("LOGICAL_READBACK=PASS");
    rc = 0;

out:
    free(pa);
    free(pb);
    return rc;
}

static int inspect(struct image *im, int readback)
{
    struct stat st;
    uint8_t *buf = NULL;
    int rc = -1;

    int fd = open(im->path,
                  O_RDONLY | O_CLOEXEC |
                  O_NOFOLLOW | O_NONBLOCK);

    if (fd < 0) {
        perror(im->path);
        return -1;
    }

    if (fstat(fd, &st) || !S_ISREG(st.st_mode)) {
        fprintf(stderr, "Expected regular image file\n");
        close(fd);
        return -1;
    }

    im->fp = fdopen(fd, "rb");

    if (!im->fp) {
        close(fd);
        return -1;
    }

    if (st.st_size <= 0 ||
        st.st_size % PEB_SIZE ||
        st.st_size > (off_t)MAX_PEBS * PEB_SIZE) {
        fprintf(stderr, "Invalid image size\n");
        goto out;
    }

    im->pebs = (unsigned int)(st.st_size / PEB_SIZE);

    if (readback && im->pebs != MAX_PEBS) {
        fprintf(stderr, "Incomplete NAND readback\n");
        goto out;
    }

    for (unsigned int v = 0; v < 4; v++)
        for (unsigned int l = 0; l < MAX_PEBS; l++)
            im->leb[v][l] = -1;

    im->ec_min = UINT64_MAX;
    im->ec_max = 0;

    buf = malloc(PEB_SIZE);

    if (!buf) {
        perror("malloc");
        goto out;
    }

    for (unsigned int p = 0; p < im->pebs; p++) {
        const uint8_t *ec = buf;
        const uint8_t *vid = buf + VID_OFFSET;

        if (fread(buf, 1, PEB_SIZE, im->fp) != PEB_SIZE) {
            fail(im, p, "short read");
            goto out;
        }

        if (be32(ec) != EC_MAGIC || ec[4] != 1) {
            fail(im, p, "invalid EC header");
            goto out;
        }

        if (ubi_crc32(ec, 60) != be32(ec + 60)) {
            fail(im, p, "EC CRC mismatch");
            goto out;
        }

        if (be32(ec + 16) != VID_OFFSET ||
            be32(ec + 20) != DATA_OFFSET) {
            fail(im, p, "invalid UBI geometry");
            goto out;
        }

        if (!all_zero(ec + 5, 3) ||
            !all_zero(ec + 28, 32)) {
            fail(im, p, "invalid EC reserved fields");
            goto out;
        }

        if (!all_ff(buf + HDR_SIZE,
                    VID_OFFSET - HDR_SIZE)) {
            fail(im, p, "invalid EC page padding");
            goto out;
        }

        uint64_t counter = be64(ec + 8);

        if (counter > EC_MAX) {
            fail(im, p, "invalid erase counter");
            goto out;
        }

        if (counter < im->ec_min)
            im->ec_min = counter;

        if (counter > im->ec_max)
            im->ec_max = counter;

        uint32_t seq = be32(ec + 24);

        if (p == 0)
            im->sequence = seq;
        else if (seq != im->sequence) {
            fail(im, p, "mixed image sequences");
            goto out;
        }

        if (all_ff(vid, HDR_SIZE)) {
            if (!readback ||
                !all_ff(buf + VID_OFFSET,
                        PEB_SIZE - VID_OFFSET)) {
                fail(im, p, "unexpected empty PEB");
                goto out;
            }

            im->empty++;
            continue;
        }

        if (be32(vid) != VID_MAGIC || vid[4] != 1) {
            fail(im, p, "invalid VID header");
            goto out;
        }

        if (ubi_crc32(vid, 60) != be32(vid + 60)) {
            fail(im, p, "VID CRC mismatch");
            goto out;
        }

        if (!all_zero(vid + 16, 4) ||
            !all_zero(vid + 36, 4) ||
            !all_zero(vid + 48, 12)) {
            fail(im, p, "invalid VID reserved fields");
            goto out;
        }

        if (!all_ff(vid + HDR_SIZE,
                    DATA_OFFSET - VID_OFFSET - HDR_SIZE)) {
            fail(im, p, "invalid VID page padding");
            goto out;
        }

        uint32_t id = be32(vid + 8);
        uint32_t lnum = be32(vid + 12);
        int v = volume_index(id);

        if (v < 0 || lnum >= MAX_PEBS) {
            fail(im, p, "invalid volume or LEB");
            goto out;
        }

        if (vid[5] != 1 ||
            vid[6] != 0 ||
            vid[7] != (v == 3 ? 5 : 0)) {
            fail(im, p, "unsupported VID attributes");
            goto out;
        }

        if (be32(vid + 20) ||
            be32(vid + 24) ||
            be32(vid + 28) ||
            be32(vid + 32)) {
            fail(im, p, "unexpected dynamic volume fields");
            goto out;
        }

        if (im->leb[v][lnum] >= 0) {
            fail(im, p, "duplicate LEB");
            goto out;
        }

        im->leb[v][lnum] = (int)p;
        im->count[v]++;
    }

    for (unsigned int v = 0; v < 4; v++) {
        for (unsigned int l = 0; l < im->count[v]; l++) {
            if (im->leb[v][l] < 0) {
                fail(im, l, "missing LEB");
                goto out;
            }
        }
    }

    if (im->count[0] == 0 ||
        im->count[1] == 0 ||
        im->count[2] != 0 ||
        im->count[3] != 2) {
        fprintf(stderr, "Unexpected volume layout\n");
        goto out;
    }

    if (check_vtbl(im))
        goto out;

    printf("PEBS=%u\n", im->pebs);
    printf("EMPTY_PEBS=%u\n", im->empty);
    printf("KERNEL_LEBS=%u\n", im->count[0]);
    printf("ROOTFS_LEBS=%u\n", im->count[1]);
    printf("ROOTFS_DATA_LEBS=%u\n", im->count[2]);
    printf("LAYOUT_LEBS=%u\n", im->count[3]);

    printf("IMAGE_SEQUENCE=%u\n", im->sequence);

    printf("EC_MIN=%llu\n",
           (unsigned long long)im->ec_min);

    printf("EC_MAX=%llu\n",
           (unsigned long long)im->ec_max);

    rc = 0;

out:
    free(buf);

    if (rc) {
        fclose(im->fp);
        im->fp = NULL;
    }

    return rc;
}


static uint16_t le16(const uint8_t *p)
{
    return (uint16_t)p[0] |
           ((uint16_t)p[1] << 8);
}

static uint32_t le32(const uint8_t *p)
{
    return (uint32_t)p[0] |
           ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) |
           ((uint32_t)p[3] << 24);
}

static uint64_t le64(const uint8_t *p)
{
    return (uint64_t)le32(p) |
           ((uint64_t)le32(p + 4) << 32);
}

static int payload_error(const char *reason)
{
    fprintf(stderr, "Payload validation: %s\n", reason);
    return -1;
}

static uint8_t *read_volume(struct image *im,
                            unsigned int vol,
                            size_t *size)
{
    uint8_t *out;
    uint8_t *peb;

    if (vol >= 3 || !im->count[vol])
        return NULL;

    *size = (size_t)im->count[vol] * LEB_SIZE;

    out = malloc(*size);
    peb = malloc(PEB_SIZE);

    if (!out || !peb)
        goto fail;

    for (unsigned int l = 0; l < im->count[vol]; l++) {
        if (read_peb(im, im->leb[vol][l], peb))
            goto fail;

        memcpy(out + (size_t)l * LEB_SIZE,
               peb + DATA_OFFSET, LEB_SIZE);
    }

    free(peb);
    return out;

fail:
    free(out);
    free(peb);
    return NULL;
}

static int prop_string(const void *fdt, int node,
                       const char *name,
                       const char *expected)
{
    int len;
    const char *p;

    p = fdt_getprop(fdt, node, name, &len);

    return p &&
           len == (int)strlen(expected) + 1 &&
           !memcmp(p, expected, (size_t)len);
}

static int prop_u32(const void *fdt, int node,
                    const char *name, uint32_t expected)
{
    int len;
    const uint8_t *p;

    p = fdt_getprop(fdt, node, name, &len);

    return p && len == 4 && be32(p) == expected;
}

static int check_fit_hashes(const void *fit, int node,
                            const uint8_t *data,
                            size_t size)
{
    int child;
    int crc_seen = 0;
    int sha_seen = 0;

    fdt_for_each_subnode(child, fit, node) {
        int len;
        const uint8_t *value;

        value = fdt_getprop(fit, child, "value", &len);

        if (!value)
            return payload_error("missing FIT hash value");

        if (prop_string(fit, child, "algo", "crc32")) {
            uint32_t crc = ubi_crc32(data, size) ^
                           UINT32_C(0xffffffff);

            if (++crc_seen != 1 ||
                len != 4 ||
                be32(value) != crc)
                return payload_error("FIT CRC32 mismatch");

        } else if (prop_string(fit, child, "algo", "sha1")) {
            uint8_t digest[20];

            sha1_csum((unsigned char *)data,
                      (unsigned int)size, digest);

            if (++sha_seen != 1 ||
                len != 20 ||
                memcmp(value, digest, sizeof(digest)))
                return payload_error("FIT SHA1 mismatch");

        } else {
            return payload_error("unexpected FIT hash algorithm");
        }
    }

    if (child != -FDT_ERR_NOTFOUND)
        return payload_error("invalid FIT hash node");

    if (crc_seen != 1 || sha_seen != 1)
        return payload_error("required FIT hashes missing");

    return 0;
}

static int check_child_count(const void *fdt,
                             int parent,
                             unsigned int expected)
{
    unsigned int count = 0;
    int child;

    fdt_for_each_subnode(child, fdt, parent)
        count++;

    return child == -FDT_ERR_NOTFOUND &&
           count == expected;
}

static int check_fit_data(uint8_t *fit, size_t capacity)
{
    uint8_t *dtb = NULL;
    const uint8_t *kernel_data;
    const uint8_t *fdt_data;
    uint32_t fit_size;
    int cfgs, cfg, images, kernel, fdt;
    int kernel_len, fdt_len;
    int rc = -1;

    if (capacity < 40 ||
        fdt_check_full(fit, capacity)) {
        payload_error("invalid FIT structure");
        goto out;
    }

    fit_size = fdt_totalsize(fit);

    if (fit_size < 40 || fit_size > capacity ||
        !all_ff(fit + fit_size, capacity - fit_size) ||
        (capacity - fit_size >= LEB_SIZE)) {
        payload_error("invalid FIT size or padding");
        goto out;
    }

    cfgs = fdt_path_offset(fit, "/configurations");
    images = fdt_path_offset(fit, "/images");

    if (cfgs < 0 || images < 0 ||
        !prop_string(fit, cfgs, "default",
                     "config@al02-c4")) {
        payload_error("wrong FIT default configuration");
        goto out;
    }

    if (!check_child_count(fit, 0, 2) ||
        !check_child_count(fit, cfgs, 1) ||
        !check_child_count(fit, images, 2)) {
        payload_error("unexpected FIT node layout");
        goto out;
    }

    cfg = fdt_subnode_offset(fit, cfgs, "config@al02-c4");

    if (cfg < 0 ||
        !prop_string(fit, cfg, "kernel", "kernel-1") ||
        !prop_string(fit, cfg, "fdt", "fdt-1")) {
        payload_error("wrong FIT configuration references");
        goto out;
    }

    kernel = fdt_subnode_offset(fit, images, "kernel-1");
    fdt = fdt_subnode_offset(fit, images, "fdt-1");

    if (kernel < 0 || fdt < 0) {
        payload_error("missing FIT components");
        goto out;
    }

    if (!prop_string(fit, kernel, "type", "kernel") ||
        !prop_string(fit, kernel, "arch", "arm64") ||
        !prop_string(fit, kernel, "os", "linux") ||
        !prop_string(fit, kernel, "compression", "gzip") ||
        !prop_u32(fit, kernel, "load", 0x41000000) ||
        !prop_u32(fit, kernel, "entry", 0x41000000)) {
        payload_error("incompatible FIT kernel properties");
        goto out;
    }

    if (!prop_string(fit, fdt, "type", "flat_dt") ||
        !prop_string(fit, fdt, "arch", "arm64") ||
        !prop_string(fit, fdt, "compression", "none")) {
        payload_error("incompatible FIT DTB properties");
        goto out;
    }

    kernel_data = fdt_getprop(fit, kernel, "data",
                              &kernel_len);

    fdt_data = fdt_getprop(fit, fdt, "data", &fdt_len);

    if (!kernel_data || kernel_len < 18 ||
        !fdt_data || fdt_len < 40 ||
        kernel_data[0] != 0x1f ||
        kernel_data[1] != 0x8b ||
        kernel_data[2] != 8) {
        payload_error("invalid FIT component data");
        goto out;
    }

    if (check_fit_hashes(fit, kernel, kernel_data,
                         (size_t)kernel_len) ||
        check_fit_hashes(fit, fdt, fdt_data,
                         (size_t)fdt_len))
        goto out;

    dtb = malloc((size_t)fdt_len);

    if (!dtb)
        goto out;

    memcpy(dtb, fdt_data, (size_t)fdt_len);

    if (fdt_check_full(dtb, (size_t)fdt_len) ||
        fdt_totalsize(dtb) != (uint32_t)fdt_len) {
        payload_error("invalid embedded DTB");
        goto out;
    }

    if (fdt_node_check_compatible(dtb, 0,
                                  "xiaomi,be10000") ||
        fdt_node_check_compatible(dtb, 0,
                                  "qcom,ipq9574") ||
        !prop_string(dtb, 0, "model", "Xiaomi BE10000")) {
        payload_error("DTB is not Xiaomi BE10000");
        goto out;
    }

    printf("FIT_BYTES=%u\n", fit_size);
    printf("FIT_KERNEL_BYTES=%d\n", kernel_len);
    printf("FIT_DTB_BYTES=%d\n", fdt_len);

    puts("FIT_STRUCTURE=PASS");
    puts("FIT_CONFIGURATION=PASS");
    puts("FIT_COMPONENT_HASHES=PASS");
    puts("DTB_COMPATIBILITY=PASS");

    rc = 0;

out:
    free(dtb);
    return rc;
}

static int check_fit(struct image *im)
{
    size_t capacity = 0;
    uint8_t *fit = read_volume(im, 0, &capacity);
    if (!fit)
        return payload_error("cannot read kernel volume");
    int rc = check_fit_data(fit, capacity);
    free(fit);
    return rc;
}

static int check_squashfs_data(uint8_t *root, size_t capacity)
{
    uint64_t bytes;
    uint64_t table;
    uint32_t block;
    int rc = -1;

    if (capacity < 96 ||
        le32(root) != UINT32_C(0x73717368) ||
        le16(root + 28) != 4 ||
        le16(root + 30) != 0) {
        payload_error("invalid SquashFS superblock");
        goto out;
    }

    block = le32(root + 12);
    bytes = le64(root + 40);

    if (le16(root + 20) != 4 ||
        block != 262144 ||
        le16(root + 22) != 18 ||
        le32(root + 4) == 0 ||
        le16(root + 26) == 0) {
        payload_error("unexpected SquashFS properties");
        goto out;
    }

    if (bytes < 96 || bytes > capacity ||
        capacity - bytes >= LEB_SIZE ||
        !all_ff(root + bytes, capacity - bytes)) {
        payload_error("invalid SquashFS size or padding");
        goto out;
    }

    for (unsigned int off = 48; off < 96; off += 8) {
        table = le64(root + off);

        if (table != UINT64_MAX &&
            (table < 96 || table >= bytes)) {
            payload_error("SquashFS table outside filesystem");
            goto out;
        }
    }

    /* Required ID, inode and directory tables. */

    if (le64(root + 48) == UINT64_MAX ||
        le64(root + 64) == UINT64_MAX ||
        le64(root + 72) == UINT64_MAX) {
        payload_error("required SquashFS table missing");
        goto out;
    }

    printf("SQUASHFS_BYTES=%llu\n",
           (unsigned long long)bytes);

    printf("SQUASHFS_BLOCK_SIZE=%u\n", block);
    puts("SQUASHFS_SUPERBLOCK=PASS");

    rc = 0;

out:
    return rc;
}

static int check_squashfs(struct image *im)
{
    size_t capacity = 0;
    uint8_t *root = read_volume(im, 1, &capacity);
    if (!root)
        return payload_error("cannot read rootfs volume");
    int rc = check_squashfs_data(root, capacity);
    free(root);
    return rc;
}

static int check_payload(struct image *im)
{
    if (check_fit(im) || check_squashfs(im))
        return -1;

    puts("PAYLOAD_COMPATIBILITY=PASS");
    return 0;
}

#include "sysupgrade-parser.h"
#include "fallback-verify.h"

int main(int argc, char **argv)
{
    struct image im = {0};
    struct image raw = {0};
    int rc = EXIT_FAILURE;
    int readback;

    if (argc == 3 && !strcmp(argv[1], "check-fallback"))
        return check_fallback(argv[2]);

    if (argc == 3 && !strcmp(argv[1], "check-sysupgrade"))
        return check_sysupgrade(argv[2]);

    if (argc == 4 && !strcmp(argv[1], "compare")) {
        im.path = argv[2];
        raw.path = argv[3];

        puts("===== FACTORY IMAGE =====");

        if (inspect(&im, 0) ||
            check_payload(&im))
            goto out;

        puts("===== NAND READBACK =====");

        if (inspect(&raw, 1) ||
            check_payload(&raw))
            goto out;

        if (compare_images(&im, &raw))
            goto out;

        rc = EXIT_SUCCESS;
        goto out;
    }

    if (argc != 3 ||
        (strcmp(argv[1], "inspect") &&
         strcmp(argv[1], "inspect-readback") &&
         strcmp(argv[1], "check"))) {
        fprintf(stderr,
                "Usage: %s inspect|inspect-readback|check FILE\n"
                "       %s compare FACTORY READBACK\n"
                "       %s check-sysupgrade FILE\n",
                argv[0], argv[0], argv[0]);

        goto out;
    }

    readback = !strcmp(argv[1], "inspect-readback");
    im.path = argv[2];

    if (inspect(&im, readback))
        goto out;

    puts("UBI_STRUCTURE=PASS");

    if (!strcmp(argv[1], "check")) {
        if (check_payload(&im))
            goto out;

        puts("IMAGE_CHECK=PASS");
    }

    rc = EXIT_SUCCESS;

out:
    if (im.fp)
        fclose(im.fp);

    if (raw.fp)
        fclose(raw.fp);

    return rc;
}
