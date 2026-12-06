/* SPDX-License-Identifier: GPL-2.0-only */

#include "fallback-profile.h"
#include "fallback-peb.h"
#include "fallback-vtbl.h"
#include "fallback-fit.h"
#include "fallback-squashfs.h"

static int check_fallback(const char *path)
{
    struct image im = {0};
    struct fallback_map map = {0};
    struct fallback_table table = {0};
    enum fallback_profile profile = FALLBACK_UNKNOWN;
    struct stat st;
    uint8_t *buf = NULL;
    const char *name;
    int fd;
    int rc = EXIT_FAILURE;

    im.path = path;
    fd = open(path, O_RDONLY | O_CLOEXEC |
                   O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0)
        return EXIT_FAILURE;

    if (fstat(fd, &st) || !S_ISREG(st.st_mode) ||
        st.st_size != (off_t)MAX_PEBS * PEB_SIZE) {
        close(fd);
        return EXIT_FAILURE;
    }

    im.fp = fdopen(fd, "rb");
    if (!im.fp) {
        close(fd);
        return EXIT_FAILURE;
    }

    im.pebs = MAX_PEBS;

    for (unsigned int v = 0; v < 4; v++)
        for (unsigned int l = 0; l < MAX_PEBS; l++)
            im.leb[v][l] = -1;

    buf = malloc(PEB_SIZE);
    if (!buf)
        goto out;

    for (unsigned int p = 0; p < im.pebs; p++) {
        if (read_peb(&im, p, buf) ||
            fallback_scan_peb(&im, &map, p, buf))
            goto out;
    }

    puts("FALLBACK_PEB_SCAN=PASS");

    if (fallback_check_vtbl(&im, &map, &table) ||
        fallback_check_fit(&im, &map, &table, &profile) ||
        fallback_check_squashfs(&im, profile))
        goto out;

    switch (profile) {
    case FALLBACK_STOCK:
        name = "stock-layout";
        break;
    case FALLBACK_LEGACY:
        name = "legacy-openwrt";
        break;
    case FALLBACK_NATIVE:
        name = "native-openwrt";
        break;
    default:
        goto out;
    }

    printf("FALLBACK_PROFILE=%s\n", name);
    puts("FALLBACK_STRUCTURE=PASS");
    puts("FALLBACK_BOOTABILITY=NOT_PROVEN");
    rc = EXIT_SUCCESS;

out:
    free(buf);
    fclose(im.fp);

    if (rc)
        fprintf(stderr, "Fallback validation failed\n");

    return rc;
}
