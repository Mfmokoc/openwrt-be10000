/* SPDX-License-Identifier: GPL-2.0-only */

struct fallback_map {
    unsigned int type[4];
    unsigned int used[4];
    unsigned int sequence_seen;
    uint32_t sequence;
    size_t kernel_bytes;
};

static int fallback_scan_peb(
    struct image *im, struct fallback_map *map,
    unsigned int peb, const uint8_t *buf)
{
    const uint8_t *ec = buf;
    const uint8_t *vid = buf + VID_OFFSET;
    uint32_t seq, id, lnum, size, used, pad, crc;
    unsigned int type, copy;
    int v;

    if (all_ff(buf, PEB_SIZE)) {
        im->empty++;
        return 0;
    }

    if (be32(ec) != EC_MAGIC || ec[4] != 1 ||
        ubi_crc32(ec, 60) != be32(ec + 60) ||
        be32(ec + 16) != VID_OFFSET ||
        be32(ec + 20) != DATA_OFFSET ||
        be64(ec + 8) > EC_MAX ||
        !all_zero(ec + 5, 3) ||
        !all_zero(ec + 28, 32) ||
        (!all_ff(buf + HDR_SIZE, VID_OFFSET - HDR_SIZE) &&
         !all_zero(buf + HDR_SIZE, VID_OFFSET - HDR_SIZE)))
        return fail(im, peb, "fallback EC header");

    seq = be32(ec + 24);

    if (seq) {
        if (map->sequence_seen && seq != map->sequence)
            return fail(im, peb, "fallback image sequence");

        map->sequence = seq;
        map->sequence_seen = 1;
    }

    if (all_ff(vid, HDR_SIZE)) {
        if (!all_ff(vid, PEB_SIZE - VID_OFFSET))
            return fail(im, peb, "fallback dirty empty PEB");

        im->empty++;
        return 0;
    }

    if (be32(vid) != VID_MAGIC || vid[4] != 1 ||
        ubi_crc32(vid, 60) != be32(vid + 60) ||
        !all_zero(vid + 16, 4) ||
        !all_zero(vid + 36, 4) ||
        !all_zero(vid + 48, 12) ||
        (!all_ff(vid + HDR_SIZE, DATA_OFFSET - VID_OFFSET - HDR_SIZE) &&
         !all_zero(vid + HDR_SIZE, DATA_OFFSET - VID_OFFSET - HDR_SIZE)))
        return fail(im, peb, "fallback VID header");

    id = be32(vid + 8);
    lnum = be32(vid + 12);
    v = volume_index(id);

    if (v < 0 || lnum >= MAX_PEBS)
        return fail(im, peb, "fallback volume identity");

    type = vid[5];
    copy = vid[6];

    if ((type != 1 && type != 2) ||
        copy > 1 || vid[7] != (v == 3 ? 5 : 0))
        return fail(im, peb, "fallback VID attributes");

    if (v != 0 && type != 1)
        return fail(im, peb, "unexpected static volume");

    size = be32(vid + 20);
    used = be32(vid + 24);
    pad = be32(vid + 28);
    crc = be32(vid + 32);

    if (pad)
        return fail(im, peb, "fallback data padding");

    if (type == 2) {
        if (!size || size > LEB_SIZE ||
            !used || used > MAX_PEBS || lnum >= used ||
            (lnum + 1 < used && size != LEB_SIZE))
            return fail(im, peb, "static volume bounds");

        if (map->used[v] && map->used[v] != used)
            return fail(im, peb, "static used_ebs mismatch");

        map->used[v] = used;
        map->kernel_bytes += size;

    } else {
        if (used || (!copy && (size || crc)))
            return fail(im, peb, "dynamic volume fields");
    }

    if (type == 2 || copy) {
        if (!size || size > LEB_SIZE ||
            ubi_crc32(buf + DATA_OFFSET, size) != crc)
            return fail(im, peb, "fallback payload CRC");
    }

    if (map->type[v] && map->type[v] != type)
        return fail(im, peb, "mixed volume types");

    if (im->leb[v][lnum] >= 0)
        return fail(im, peb, "duplicate fallback LEB");

    map->type[v] = type;
    im->leb[v][lnum] = (int)peb;
    im->count[v]++;

    return 0;
}
