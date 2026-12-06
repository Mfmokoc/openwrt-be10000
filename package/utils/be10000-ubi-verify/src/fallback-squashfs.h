static int fallback_squashfs_data(uint8_t *root, size_t capacity, enum fallback_profile profile)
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

    if (bytes < 96 || bytes > capacity) {
        payload_error("invalid SquashFS size or padding");
        goto out;
    }

    if (profile == FALLBACK_STOCK) {
        size_t markers = 0;
        size_t pos = (size_t)bytes;

        if (capacity - pos >= 2 * LEB_SIZE)
            goto out;

        while (pos < capacity) {
            if (root[pos] == 0xff) {
                pos++;
                continue;
            }

            if (capacity - pos < 4 ||
                be32(root + pos) != UINT32_C(0xdeadc0de) ||
                ++markers > 4)
                goto out;

            pos += 4;
        }
    } else {
        if (capacity - bytes >= LEB_SIZE ||
            !all_ff(root + bytes, capacity - bytes))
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


static int fallback_check_squashfs(
    struct image *im, enum fallback_profile profile)
{
    size_t capacity = 0;
    uint8_t *root = read_volume(im, 1, &capacity);
    int rc;

    if (!root)
        return -1;

    rc = fallback_squashfs_data(root, capacity, profile);
    free(root);
    return rc;
}
