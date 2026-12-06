/* SPDX-License-Identifier: GPL-2.0-only */

struct fallback_table {
    unsigned int reserved[3];
    unsigned int type[3];
    unsigned int flags[3];
    char root_name[129];
};

static int fallback_check_vtbl(
    struct image *im, struct fallback_map *map,
    struct fallback_table *table)
{
    uint8_t *a = malloc(PEB_SIZE);
    uint8_t *b = malloc(PEB_SIZE);
    uint64_t total = 0;
    int rc = -1;

    if (!a || !b)
        goto out;

    if (im->count[3] != 2 ||
        im->leb[3][0] < 0 ||
        im->leb[3][1] < 0 ||
        map->type[3] != 1)
        goto out;

    if (read_peb(im, im->leb[3][0], a) ||
        read_peb(im, im->leb[3][1], b))
        goto out;

    if (memcmp(a + DATA_OFFSET, b + DATA_OFFSET, LEB_SIZE))
        goto out;

    for (unsigned int i = 0; i < VTBL_RECORDS; i++) {
        const uint8_t *r =
            a + DATA_OFFSET + i * VTBL_RECORD_SIZE;

        if (ubi_crc32(r, VTBL_RECORD_SIZE - 4) !=
            be32(r + VTBL_RECORD_SIZE - 4))
            goto out;

        if (all_zero(r, VTBL_RECORD_SIZE - 4)) {
            if (i < 2)
                goto out;
            continue;
        }

        if (i >= 3)
            goto out;

        uint32_t reserved = be32(r);
        uint16_t len = be16(r + 14);

        if (!reserved || reserved > MAX_PEBS ||
            be32(r + 4) != 1 ||
            be32(r + 8) != 0 ||
            (r[12] != 1 && r[12] != 2) ||
            r[13] != 0 ||
            !len || len > 127 ||
            !all_zero(r + 16 + len, 128 - len) ||
            !all_zero(r + 145, 23))
            goto out;

        if (i == 0) {
            if (len != 6 || memcmp(r + 16, "kernel", 6))
                goto out;
        } else if (i == 1) {
            if (!((len == 6 &&
                   !memcmp(r + 16, "rootfs", 6)) ||
                  (len == 10 &&
                   !memcmp(r + 16, "ubi_rootfs", 10))))
                goto out;

            memcpy(table->root_name, r + 16, len);
            table->root_name[len] = '\0';
        } else {
            if (len != 11 ||
                memcmp(r + 16, "rootfs_data", 11))
                goto out;
        }

        if ((i != 0 && r[12] != 1) ||
            (i < 2 && r[144] != 0) ||
            (i == 2 && r[144] > 1))
            goto out;

        table->reserved[i] = reserved;
        table->type[i] = r[12];
        table->flags[i] = r[144];
        total += reserved;
    }

    if (total > 436 ||
        !table->reserved[0] ||
        !table->reserved[1])
        goto out;

    if (!all_ff(a + DATA_OFFSET + VTBL_SIZE,
                LEB_SIZE - VTBL_SIZE))
        goto out;

    if (!strcmp(table->root_name, "rootfs")) {
        if (table->type[0] != 1 ||
            table->reserved[2] < 9)
            goto out;
    } else {
        if (table->type[0] != 2 ||
            table->flags[2] != 0)
            goto out;
    }

    for (unsigned int v = 0; v < 3; v++) {
        if (im->count[v] > table->reserved[v])
            goto out;

        if (im->count[v] &&
            map->type[v] != table->type[v])
            goto out;

        for (unsigned int l = table->reserved[v];
             l < MAX_PEBS; l++) {
            if (im->leb[v][l] >= 0)
                goto out;
        }

        if (v == 2)
            continue;

        if (!im->count[v])
            goto out;

        for (unsigned int l = 0; l < im->count[v]; l++) {
            if (im->leb[v][l] < 0)
                goto out;
        }

        if (table->type[v] == 2) {
            if (map->used[v] != im->count[v])
                goto out;
        } else if (im->count[v] != table->reserved[v]) {
            goto out;
        }
    }

    puts("FALLBACK_VOLUME_TABLE=PASS");
    puts("FALLBACK_VOLUME_MAP=PASS");
    rc = 0;

out:
    free(a);
    free(b);

    if (rc)
        fprintf(stderr, "Fallback volume table rejected\n");

    return rc;
}
