// SPDX-License-Identifier: GPL-2.0-only

#define _POSIX_C_SOURCE 200809L

#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/stat.h>

#define BLOCK 512
#define MAX_FSTAB (1024U * 1024U)
#define MAX_NAME 4096

#define TARGET "etc/config/fstab"
#define SAVED "etc/config/fstab.be10000-pre-sysupgrade"
#define SAVED_PREFIX "etc/be10000-fstab-"

static int error(const char *message)
{
    fprintf(stderr, "BE10000 TAR: %s\n", message);
    return -1;
}

static int zero_block(const unsigned char *p, size_t n)
{
    size_t i;

    for (i = 0; i < n; i++)
        if (p[i])
            return 0;

    return 1;
}

static int octal(const unsigned char *p, size_t n,
                 uint64_t *value)
{
    uint64_t v = 0;
    size_t i = 0;
    int digits = 0;

    while (i < n && p[i] == ' ')
        i++;

    while (i < n && p[i] >= '0' && p[i] <= '7') {
        unsigned d = p[i++] - '0';

        if (v > (UINT64_MAX - d) / 8)
            return -1;

        v = v * 8 + d;
        digits = 1;
    }

    while (i < n) {
        if (p[i] != '\0' && p[i] != ' ')
            return -1;
        i++;
    }

    if (!digits)
        return -1;

    *value = v;

    return 0;
}

static unsigned checksum(const unsigned char *h)
{
    unsigned sum = 0;
    size_t i;

    for (i = 0; i < BLOCK; i++)
        sum += i >= 148 && i < 156 ? ' ' : h[i];

    return sum;
}

static int write_bytes(FILE *out, const void *p, size_t n)
{
    if (!out)
        return 0;

    return fwrite(p, 1, n, out) == n ? 0 : -1;
}

static int copy_bytes(FILE *in, FILE *out, uint64_t n)
{
    unsigned char buf[16384];

    while (n) {
        size_t chunk = n > sizeof(buf) ?
                       sizeof(buf) : (size_t)n;

        if (fread(buf, 1, chunk, in) != chunk)
            return -1;

        if (write_bytes(out, buf, chunk))
            return -1;

        n -= chunk;
    }

    return 0;
}

static int field(char *dst, size_t cap,
                 const unsigned char *src, size_t n)
{
    size_t len = strnlen((const char *)src, n);

    if (len >= cap)
        return -1;

    memcpy(dst, src, len);
    dst[len] = '\0';

    return 0;
}

static int normalize(const char *src, char *out, size_t cap)
{
    const char *p = src;
    size_t used = 0;

    if (*p == '/')
        return -1;

    while (*p) {
        const char *start;
        size_t len;

        while (*p == '/')
            p++;

        if (!*p)
            break;

        start = p;

        while (*p && *p != '/')
            p++;

        len = (size_t)(p - start);

        if (len == 1 && start[0] == '.')
            continue;

        if (len == 2 && !memcmp(start, "..", 2))
            return -1;

        if (used + len + 2 > cap)
            return -1;

        if (used)
            out[used++] = '/';

        memcpy(out + used, start, len);
        used += len;
    }

    out[used] = '\0';

    return used ? 0 : -1;
}

static int protected_path(const char *name, const char *path)
{
    size_t n = strlen(path);

    return !strcmp(name, path) ||
           (!strncmp(name, path, n) && name[n] == '/');
}

static int load_file(const char *path,
                     unsigned char **data, size_t *size)
{
    struct stat st;
    FILE *f;
    int fd;

    fd = open(path, O_RDONLY | O_NOFOLLOW);

    if (fd < 0)
        return -1;

    if (fstat(fd, &st) ||
        !S_ISREG(st.st_mode) ||
        st.st_size < 0 ||
        st.st_size > MAX_FSTAB) {
        close(fd);
        return -1;
    }

    f = fdopen(fd, "rb");

    if (!f) {
        close(fd);
        return -1;
    }

    *size = (size_t)st.st_size;
    *data = malloc(*size ? *size : 1);

    if (!*data ||
        fread(*data, 1, *size, f) != *size ||
        fgetc(f) != EOF ||
        ferror(f)) {
        fclose(f);
        return -1;
    }

    return fclose(f) ? -1 : 0;
}

static int write_record(FILE *out,
                        const unsigned char *original,
                        const unsigned char *data,
                        size_t size,
                        const char *name,
                        int private)
{
    unsigned char h[BLOCK];
    unsigned char zeros[BLOCK] = {0};
    char number[32];
    size_t padding = (BLOCK - size % BLOCK) % BLOCK;

    memcpy(h, original, BLOCK);

    if (name) {
        if (strlen(name) >= 100)
            return -1;

        memset(h, 0, 100);
        memcpy(h, name, strlen(name));

        memset(h + 345, 0, 155);
    }

    if (private)
        memcpy(h + 100, "0000600", 8);

    if (snprintf(number, sizeof(number),
                 "%011zo", size) != 11)
        return -1;

    memcpy(h + 124, number, 12);

    memset(h + 148, ' ', 8);

    snprintf(number, sizeof(number),
             "%06o", checksum(h));

    memcpy(h + 148, number, 6);
    h[154] = '\0';
    h[155] = ' ';

    return write_bytes(out, h, BLOCK) ||
           write_bytes(out, data, size) ||
           write_bytes(out, zeros, padding) ? -1 : 0;
}

static int transform(FILE *in, FILE *out,
                     const unsigned char *original,
                     size_t original_size,
                     const unsigned char *replacement,
                     size_t replacement_size,
                     const char *saved_path)
{
    unsigned char h[BLOCK];
    unsigned char extension[MAX_NAME + BLOCK];
    unsigned char current[MAX_FSTAB];
    char long_name[MAX_NAME] = {0};
    char long_link[MAX_NAME] = {0};

    const int check_only = out == NULL;
    unsigned found = 0;
    unsigned zero_count = 0;
    int upstream_padding_allowed = 0;

    for (;;) {
        uint64_t size, stored, padded;
        char name[MAX_NAME];
        char raw_name[MAX_NAME];
        char link[MAX_NAME];
        char raw_link[MAX_NAME];
        char type;
        int extended;

        size_t got = fread(h, 1, BLOCK, in);

        if (!got && feof(in))
            break;

        if (got != BLOCK)
            return error("truncated TAR record");

        if (zero_block(h, BLOCK)) {
            if (long_name[0] || long_link[0])
                return error("dangling GNU extension");

            if (zero_count < 2)
                zero_count++;

            if (write_bytes(out, h, BLOCK))
                return error("output write failed");

            continue;
        }

        if (zero_count) {
            if (zero_count != 1 ||
                !upstream_padding_allowed)
                return error("nonzero data after TAR terminator");

            zero_count = 0;
        }

        upstream_padding_allowed = 0;

        if (memcmp(h + 257, "ustar", 5))
            return error("unsupported TAR header");

        if (octal(h + 148, 8, &stored) ||
            stored != checksum(h))
            return error("header checksum mismatch");

        if (octal(h + 124, 12, &size) ||
            size > UINT64_MAX - BLOCK)
            return error("invalid member size");

        padded = (size + BLOCK - 1) /
                 BLOCK * BLOCK;

        type = h[156];

        if (type == 'L' || type == 'K') {
            char *dst = type == 'L' ?
                        long_name : long_link;

            if (!size || size >= MAX_NAME ||
                padded > sizeof(extension) ||
                dst[0])
                return error("invalid GNU extension");

            if (fread(extension, 1,
                      (size_t)padded, in) != padded)
                return error("truncated GNU extension");

            if (extension[size - 1] ||
                strnlen((char *)extension,
                        (size_t)size) != size - 1)
                return error("invalid GNU extension string");

            memcpy(dst, extension, (size_t)size);

            if (write_bytes(out, h, BLOCK) ||
                write_bytes(out, extension,
                            (size_t)padded))
                return error("extension write failed");

            continue;
        }

        if (type != '0' && type != '\0' &&
            type != '1' && type != '2' &&
            type != '5')
            return error("unsupported TAR member type");

        extended = long_name[0] || long_link[0];

        if (long_name[0]) {
            strcpy(raw_name, long_name);
        } else {
            char prefix[156];
            char short_name[101];

            if (field(short_name, sizeof(short_name),
                      h, 100))
                return error("invalid member name");

            if (!memcmp(h + 257, "ustar\0", 6)) {
                if (field(prefix, sizeof(prefix),
                          h + 345, 155))
                    return error("invalid prefix");
            } else {
                prefix[0] = '\0';
            }

            if (prefix[0])
                snprintf(raw_name, sizeof(raw_name),
                         "%s/%s", prefix, short_name);
            else
                strcpy(raw_name, short_name);
        }

        if (normalize(raw_name, name, sizeof(name)))
            return error("unsafe member path");

        if ((!strcmp(name, "etc") ||
             !strcmp(name, "etc/config")) &&
            type != '5')
            return error("unsafe fstab ancestor");

        if (!check_only && protected_path(name, saved_path))
            return error("backup destination already present");

        if (protected_path(name, TARGET) &&
            strcmp(name, TARGET))
            return error("invalid fstab descendant");

        if (type == '1') {
            if (long_link[0])
                strcpy(raw_link, long_link);
            else if (field(raw_link, sizeof(raw_link),
                           h + 157, 100))
                return error("invalid hardlink");

            if (normalize(raw_link, link, sizeof(link)))
                return error("unsafe hardlink path");

            if (protected_path(link, TARGET) ||
                (!check_only &&
                 protected_path(link, saved_path)))
                return error("hardlink to protected member");
        }

        long_name[0] = '\0';
        long_link[0] = '\0';

        if (!extended &&
            (type == '0' || type == '\0') &&
            size % BLOCK == 0 &&
            (!strcmp(name,
                "etc/uci-defaults/10_disable_services") ||
             !strcmp(name,
                "etc/backup/installed_packages.txt")))
            upstream_padding_allowed = 1;

        if (!strcmp(name, TARGET)) {
            unsigned char discard[BLOCK];

            if (++found != 1)
                return error("duplicate fstab");

            if (extended ||
                (type != '0' && type != '\0'))
                return error("unsupported fstab record");

            if (check_only) {
                if (size > MAX_FSTAB ||
                    copy_bytes(in, NULL, padded))
                    return error("invalid fstab payload");

                continue;
            }

            if (size != original_size ||
                size > MAX_FSTAB)
                return error("original fstab size mismatch");

            if (fread(current, 1,
                      (size_t)size, in) != size ||
                memcmp(current, original,
                       original_size))
                return error("original fstab mismatch");

            if (fread(discard, 1,
                      (size_t)(padded - size), in)
                != padded - size)
                return error("truncated fstab padding");

            if (write_record(out, h,
                             replacement,
                             replacement_size,
                             NULL, 0) ||
                write_record(out, h,
                             original,
                             original_size,
                             saved_path, 1))
                return error("fstab replacement failed");

        } else {
            if (write_bytes(out, h, BLOCK) ||
                copy_bytes(in, out, padded))
                return error("member copy failed");
        }
    }

    if (ferror(in))
        return error("input read failed");

    if (zero_count < 2)
        return error("missing TAR terminator");

    if (!check_only && found != 1)
        return error("missing fstab");

    return 0;
}

int main(int argc, char **argv)
{
    unsigned char *original = NULL;
    unsigned char *replacement = NULL;

    size_t original_size = 0;
    size_t replacement_size = 0;

    FILE *in = NULL;
    FILE *out = NULL;

    int rc = 1;
    int fd;
    int created = 0;
    char saved_path[100] = SAVED;

    if (argc == 3 && !strcmp(argv[1], "check")) {
        int result;

        in = fopen(argv[2], "rb");

        if (!in)
            return 1;

        result = transform(in, NULL,
                           NULL, 0,
                           NULL, 0,
                           SAVED);

        if (fclose(in))
            result = -1;

        if (result)
            return 1;

        puts("TAR_STRUCTURE=PASS");
        return 0;
    }

    if (argc != 5 && argc != 6) {
        fprintf(stderr,
            "Usage: %s INPUT ORIGINAL REPLACEMENT OUTPUT [SHA256]\n",
            argv[0]);
        return 2;
    }

    if (argc == 6) {
        const char *digest = argv[5];

        if (strlen(digest) != 64 ||
            strspn(digest, "0123456789abcdef") != 64) {
            error("invalid backup identifier");
            goto done;
        }

        if (snprintf(saved_path, sizeof(saved_path),
                     SAVED_PREFIX "%s", digest)
                     >= (int)sizeof(saved_path)) {
            error("backup path too long");
            goto done;
        }
    }

    if (load_file(argv[2], &original, &original_size) ||
        load_file(argv[3], &replacement, &replacement_size)) {
        error("cannot load fstab files");
        goto done;
    }

    if (original_size == replacement_size &&
        !memcmp(original, replacement, original_size)) {
        error("unchanged replacement");
        goto done;
    }

    in = fopen(argv[1], "rb");

    if (!in) {
        error("cannot open input");
        goto done;
    }

    fd = open(argv[4],
              O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW,
              0600);

    if (fd < 0) {
        error("cannot create output");
        goto done;
    }

    created = 1;

    out = fdopen(fd, "wb");

    if (!out) {
        close(fd);
        goto done;
    }

    if (transform(in, out,
                  original, original_size,
                  replacement, replacement_size, saved_path))
        goto done;

    if (fflush(out) || fsync(fileno(out)))
        goto done;

    if (fclose(out)) {
        out = NULL;
        goto done;
    }

    out = NULL;
    rc = 0;

done:
    if (in)
        fclose(in);

    if (out)
        fclose(out);

    if (rc && created)
        unlink(argv[4]);

    free(original);
    free(replacement);

    if (!rc)
        puts("TAR_TRANSFORMATION=PASS");

    return rc;
}
