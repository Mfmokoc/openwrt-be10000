// SPDX-License-Identifier: GPL-2.0-only

#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define PART_SIZE 524288U
#define ENV_SIZE   65536U
#define HEADER_SIZE 4U
#define MAX_ENTRIES ((ENV_SIZE - HEADER_SIZE) / 3U)

struct entry {
    const unsigned char *name;
    size_t name_len;
    const unsigned char *value;
    size_t value_len;
};

static const char *const keys[] = {
    "flag_boot_rootfs",
    "flag_last_success",
    "flag_boot_success",
    "flag_ota_reboot",
    "flag_try_sys1_failed",
    "flag_try_sys2_failed"
};

static int fail(const char *message)
{
    fprintf(stderr, "BE10000 ENV VERIFY: %s\n", message);
    return 1;
}

static uint32_t crc32_standard(
    const unsigned char *p, size_t n)
{
    uint32_t crc = UINT32_MAX;

    while (n--) {
        crc ^= *p++;

        for (unsigned int i = 0; i < 8; i++)
            crc = (crc >> 1) ^
                ((crc & 1U) ? UINT32_C(0xedb88320) : 0U);
    }

    return crc ^ UINT32_MAX;
}

static int entry_compare(const void *a, const void *b)
{
    const struct entry *x = a;
    const struct entry *y = b;

    size_t n = x->name_len < y->name_len ?
        x->name_len : y->name_len;

    int rc = memcmp(x->name, y->name, n);

    if (rc)
        return rc;

    return (x->name_len > y->name_len) -
        (x->name_len < y->name_len);
}

static int valid_flag(unsigned int index, char value)
{
    if (index < 4)
        return value == '0' || value == '1';

    return value >= '0' && value <= '6';
}

static int read_snapshot(
    const char *path, unsigned char *data)
{
    struct stat before, after;
    size_t pos = 0;
    int fd;

    fd = open(path,
        O_RDONLY | O_CLOEXEC |
        O_NOFOLLOW | O_NONBLOCK);

    if (fd < 0)
        return fail("cannot open snapshot");

    if (fstat(fd, &before) ||
        !S_ISREG(before.st_mode) ||
        before.st_size != PART_SIZE) {
        close(fd);
        return fail("invalid snapshot type or size");
    }

    while (pos < PART_SIZE) {
        ssize_t n = read(fd, data + pos, PART_SIZE - pos);

        if (n < 0 && errno == EINTR)
            continue;

        if (n <= 0) {
            close(fd);
            return fail("incomplete snapshot read");
        }

        pos += (size_t)n;
    }

    if (fstat(fd, &after) ||
        before.st_dev != after.st_dev ||
        before.st_ino != after.st_ino ||
        before.st_size != after.st_size ||
        before.st_mtim.tv_sec != after.st_mtim.tv_sec ||
        before.st_mtim.tv_nsec != after.st_mtim.tv_nsec ||
        before.st_ctim.tv_sec != after.st_ctim.tv_sec ||
        before.st_ctim.tv_nsec != after.st_ctim.tv_nsec) {
        close(fd);
        return fail("snapshot changed during read");
    }

    if (close(fd))
        return fail("snapshot close failed");

    return 0;
}

static int verify_snapshot(
    const unsigned char *data,
    struct entry *entries,
    char flags[12],
    unsigned int *entry_count)
{
    unsigned int seen[6] = {0};
    unsigned int count = 0;
    size_t pos = HEADER_SIZE;

    uint32_t stored =
        (uint32_t)data[0] |
        ((uint32_t)data[1] << 8) |
        ((uint32_t)data[2] << 16) |
        ((uint32_t)data[3] << 24);

    uint32_t calculated = crc32_standard(
        data + HEADER_SIZE,
        ENV_SIZE - HEADER_SIZE);

    if (stored != calculated)
        return fail("ENV CRC32 mismatch");

    for (size_t i = ENV_SIZE; i < PART_SIZE; i++)
        if (data[i] != 0xff)
            return fail("unexpected data outside ENV region");

    while (pos < ENV_SIZE && data[pos] != 0) {
        const unsigned char *start = data + pos;

        const unsigned char *end = memchr(
            start, 0, ENV_SIZE - pos);

        if (!end)
            return fail("unterminated ENV entry");

        const unsigned char *eq = memchr(
            start, '=', (size_t)(end - start));

        if (!eq || eq == start)
            return fail("invalid ENV entry");

        if (count >= MAX_ENTRIES)
            return fail("too many ENV entries");

        entries[count].name = start;
        entries[count].name_len = (size_t)(eq - start);
        entries[count].value = eq + 1;
        entries[count].value_len = (size_t)(end - eq - 1);
        count++;

        for (unsigned int i = 0; i < 6; i++) {
            size_t len = strlen(keys[i]);

            if ((size_t)(eq - start) != len ||
                memcmp(start, keys[i], len))
                continue;

            if (++seen[i] != 1)
                return fail("duplicate boot flag");

            if (end - eq != 2 ||
                !valid_flag(i, (char)eq[1]))
                return fail("invalid boot flag value");

            flags[i * 2] = (char)eq[1];
        }

        pos = (size_t)(end - data) + 1;
    }

    if (!count || pos >= ENV_SIZE ||
        data[pos] != 0 || data[pos - 1] != 0)
        return fail("missing ENV double terminator");

    qsort(entries, count, sizeof(*entries), entry_compare);

    for (unsigned int i = 1; i < count; i++)
        if (entry_compare(&entries[i-1], &entries[i]) == 0)
            return fail("duplicate ENV variable");

    for (unsigned int i = 0; i < 6; i++) {
        if (seen[i] != 1)
            return fail("required boot flag missing");

        if (i < 5)
            flags[i * 2 + 1] = ' ';
    }

    flags[11] = '\0';

    printf("ENV_PARTITION_SIZE=%u\n", PART_SIZE);
    printf("ENV_REGION_SIZE=%u\n", ENV_SIZE);
    printf("ENV_CRC32=%08x\n", (unsigned int)stored);
    printf("ENV_VARIABLE_COUNT=%u\n", count);
    printf("ENV_FLAGS=%s\n", flags);
    puts("ENV_STRUCTURE=PASS");

    *entry_count = count;

    return 0;
}


static int compare_transition(
    const char *before_path,
    const char *after_path,
    const char *active, int fallback)
{
    unsigned char *before = NULL;
    unsigned char *after = NULL;

    struct entry *old_entries = NULL;
    struct entry *new_entries = NULL;

    unsigned int old_count = 0;
    unsigned int new_count = 0;
    unsigned int changes = 0;

    char old_flags[12] = {0};
    char new_flags[12] = {0};

    char expected_before[] = "0 0 1 0 0 0";
    char expected_after[] = "0 0 1 1 0 0";

    int rc = 1;

    if (strcmp(active, "0") && strcmp(active, "1"))
        return fail("invalid active slot");

    expected_before[0] = active[0];
    expected_before[2] = active[0];

    expected_after[0] = active[0];
    expected_after[2] = active[0];

    if (fallback) {
        expected_after[0] = active[0] == '0' ? '1' : '0';
        expected_after[2] = expected_after[0];
        expected_after[6] = '0';
    }

    before = malloc(PART_SIZE);
    after = malloc(PART_SIZE);

    old_entries = calloc(MAX_ENTRIES, sizeof(*old_entries));
    new_entries = calloc(MAX_ENTRIES, sizeof(*new_entries));

    if (!before || !after || !old_entries || !new_entries) {
        fail("comparison allocation failed");
        goto out;
    }

    if (read_snapshot(before_path, before) ||
        read_snapshot(after_path, after))
        goto out;

    puts("===== ENV BEFORE =====");

    if (verify_snapshot(before, old_entries,
                        old_flags, &old_count))
        goto out;

    puts("===== ENV AFTER =====");

    if (verify_snapshot(after, new_entries,
                        new_flags, &new_count))
        goto out;

    if (strcmp(old_flags, expected_before)) {
        fail("before ENV is not confirmed");
        goto out;
    }

    if (strcmp(new_flags, expected_after)) {
        fail("after ENV is not expected transition state");
        goto out;
    }

    if (old_count != new_count) {
        fail("ENV variable count changed");
        goto out;
    }

    for (unsigned int i = 0; i < old_count; i++) {
        const struct entry *a = &old_entries[i];
        const struct entry *b = &new_entries[i];

        if (entry_compare(a, b)) {
            fail("ENV variable set changed");
            goto out;
        }

        if (a->value_len == b->value_len &&
            !memcmp(a->value, b->value, a->value_len))
            continue;

        if (fallback) {
            if (!((a->name_len == strlen(keys[0]) &&
                   !memcmp(a->name, keys[0], a->name_len)) ||
                  (a->name_len == strlen(keys[1]) &&
                   !memcmp(a->name, keys[1], a->name_len)))) {
                fail("unrelated ENV variable changed");
                goto out;
            }
            if (a->value_len != 1 || b->value_len != 1 ||
                a->value[0] != active[0] ||
                b->value[0] != expected_after[0]) {
                fail("invalid fallback flag transition");
                goto out;
            }
        } else {
            if (a->name_len != strlen("flag_ota_reboot") ||
                memcmp(a->name, "flag_ota_reboot", a->name_len)) {
                fail("unrelated ENV variable changed");
                goto out;
            }

            if (a->value_len != 1 || b->value_len != 1 ||
                a->value[0] != '0' || b->value[0] != '1') {
                fail("invalid activation flag transition");
                goto out;
            }

        }

        changes++;
    }

    if (changes != (fallback ? 2U : 1U)) {
        fail("unexpected number of ENV changes");
        goto out;
    }

    printf("ENV_COMPARED_VARIABLES=%u\n", old_count);
    printf("ENV_CHANGED_VARIABLES=%u\n", changes);

    if (fallback) {
        printf("ENV_ALLOWED_CHANGE=flag_boot_rootfs:%c->%c\n",
               active[0], expected_after[0]);
        printf("ENV_ALLOWED_CHANGE=flag_last_success:%c->%c\n",
               active[0], expected_after[0]);
    } else {
        puts("ENV_ALLOWED_CHANGE=flag_ota_reboot:0->1");
    }
    puts("ENV_UNRELATED_VARIABLES_UNCHANGED=PASS");
    puts(fallback ? "ENV_FALLBACK_COMPARE=PASS" :
                    "ENV_ACTIVATION_COMPARE=PASS");

    rc = 0;

out:
    free(old_entries);
    free(new_entries);
    free(before);
    free(after);

    return rc;
}

int main(int argc, char **argv)
{
    unsigned char *data = NULL;
    struct entry *entries = NULL;
    char flags[12] = {0};
    unsigned int entry_count = 0;
    int rc = 1;

    if (argc == 5 && !strcmp(argv[1], "compare-activation"))
        return compare_transition(argv[2], argv[3], argv[4], 0);
    if (argc == 5 && !strcmp(argv[1], "compare-fallback"))
        return compare_transition(argv[2], argv[3], argv[4], 1);

    if (!((argc == 3 && !strcmp(argv[1], "inspect")) ||
          (argc == 4 && !strcmp(argv[1], "check"))))
        return fail(
            "usage: inspect FILE | check FILE FLAGS | "
            "compare-activation BEFORE AFTER ACTIVE_SLOT | "
            "compare-fallback BEFORE AFTER ACTIVE_SLOT");

    if (argc == 4) {
        if (strlen(argv[3]) != 11)
            return fail("invalid expected flags");

        for (unsigned int i = 0; i < 6; i++) {
            if (!valid_flag(i, argv[3][i * 2]))
                return fail("invalid expected flag value");

            if (i < 5 && argv[3][i * 2 + 1] != ' ')
                return fail("invalid expected flag separator");
        }
    }

    data = malloc(PART_SIZE);
    entries = calloc(MAX_ENTRIES, sizeof(*entries));

    if (!data || !entries) {
        fail("memory allocation failed");
        goto out;
    }

    if (read_snapshot(argv[2], data))
        goto out;

    if (verify_snapshot(data, entries, flags, &entry_count))
        goto out;

    if (argc == 4 && strcmp(flags, argv[3])) {
        fail("persistent boot flags mismatch");
        goto out;
    }

    if (argc == 4)
        puts("PERSISTENT_ENV_FLAGS=PASS");

    puts("ENV_CHECK=PASS");
    rc = 0;

out:
    free(entries);
    free(data);
    return rc;
}
