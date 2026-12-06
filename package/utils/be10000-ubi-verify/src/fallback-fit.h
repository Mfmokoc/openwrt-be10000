/* SPDX-License-Identifier: GPL-2.0-only */

static int fallback_check_fit(
    struct image *im,
    struct fallback_map *map,
    struct fallback_table *table,
    enum fallback_profile *profile)
{
    size_t capacity = 0;
    uint8_t *fit = read_volume(im, 0, &capacity);
    uint8_t *dtb = NULL;
    const uint8_t *data, *fdt_data, *p;
    const char *model, *compatible;
    uint32_t size, load, entry;
    int cfgs, cfg, images, kernel, fdt;
    int len, kernel_len, fdt_len;
    int rc = -1;

    if (!fit)
        goto out;

    if (map->type[0] == 2) {
        if (!map->kernel_bytes || map->kernel_bytes > capacity)
            goto out;
        capacity = map->kernel_bytes;
    }

    if (capacity < 40 || fdt_check_full(fit, capacity))
        goto out;

    size = fdt_totalsize(fit);

    if (size < 40 || size > capacity)
        goto out;

    if (map->type[0] == 2) {
        if (size != capacity)
            goto out;
    } else {
        if (capacity - size >= LEB_SIZE ||
            !all_ff(fit + size, capacity - size))
            goto out;
    }

    cfgs = fdt_path_offset(fit, "/configurations");
    images = fdt_path_offset(fit, "/images");

    if (cfgs < 0 || images < 0 ||
        !prop_string(fit, cfgs, "default", "config@al02-c4"))
        goto out;

    if (!check_child_count(fit, 0, 2) ||
        !check_child_count(fit, cfgs, 1) ||
        !check_child_count(fit, images, 2))
        goto out;

    cfg = fdt_subnode_offset(fit, cfgs, "config@al02-c4");
    if (cfg < 0)
        goto out;

    if (map->type[0] == 1) {
        kernel = fdt_subnode_offset(fit, images, "kernel-1");
    } else {
        kernel = fdt_subnode_offset(fit, images, "kernel@1");
    }

    if (kernel < 0)
        goto out;

    p = fdt_getprop(fit, kernel, "load", &len);
    if (!p || len != 4)
        goto out;
    load = be32(p);

    p = fdt_getprop(fit, kernel, "entry", &len);
    if (!p || len != 4)
        goto out;
    entry = be32(p);

    *profile = fallback_classify(
        map->type[0], table->root_name, load, entry);

    if (*profile == FALLBACK_UNKNOWN)
        goto out;

    if (*profile == FALLBACK_NATIVE) {
        rc = check_fit_data(fit, capacity);
        goto out;
    }

    if (!prop_string(fit, cfg, "kernel", "kernel@1") ||
        !prop_string(fit, cfg, "fdt", "fdt@al02-c4"))
        goto out;

    fdt = fdt_subnode_offset(fit, images, "fdt@al02-c4");
    if (fdt < 0)
        goto out;

    if (!prop_string(fit, kernel, "type", "kernel") ||
        !prop_string(fit, kernel, "arch", "arm64") ||
        !prop_string(fit, kernel, "os", "linux") ||
        !prop_string(fit, kernel, "compression", "gzip") ||
        !prop_string(fit, fdt, "type", "flat_dt") ||
        !prop_string(fit, fdt, "arch", "arm64") ||
        !prop_string(fit, fdt, "compression", "none"))
        goto out;

    data = fdt_getprop(fit, kernel, "data", &kernel_len);
    fdt_data = fdt_getprop(fit, fdt, "data", &fdt_len);

    if (!data || kernel_len < 18 ||
        !fdt_data || fdt_len < 40 ||
        data[0] != 0x1f || data[1] != 0x8b || data[2] != 8)
        goto out;

    if (check_fit_hashes(fit, kernel, data, (size_t)kernel_len) ||
        check_fit_hashes(fit, fdt, fdt_data, (size_t)fdt_len))
        goto out;

    dtb = malloc((size_t)fdt_len);
    if (!dtb)
        goto out;

    memcpy(dtb, fdt_data, (size_t)fdt_len);

    if (fdt_check_full(dtb, (size_t)fdt_len) ||
        fdt_totalsize(dtb) != (uint32_t)fdt_len)
        goto out;

    if (*profile == FALLBACK_STOCK) {
        model = "Qualcomm Technologies, Inc. IPQ9574/AP-AL02-C4";
        compatible = "qcom,ipq9574-ap-al02-c4";

        if (fdt_node_check_compatible(dtb, 0, "qcom,ipq9574-al02"))
            goto out;
    } else {
        model = "Xiaomi BE10000";
        compatible = "xiaomi,be10000";
    }

    if (!prop_string(dtb, 0, "model", model) ||
        fdt_node_check_compatible(dtb, 0, compatible) ||
        fdt_node_check_compatible(dtb, 0, "qcom,ipq9574"))
        goto out;

    puts("FALLBACK_FIT_HASHES=PASS");
    puts("FALLBACK_DTB_COMPATIBILITY=PASS");
    rc = 0;

out:
    free(dtb);
    free(fit);

    if (rc)
        fprintf(stderr, "Fallback FIT rejected\n");

    return rc;
}
