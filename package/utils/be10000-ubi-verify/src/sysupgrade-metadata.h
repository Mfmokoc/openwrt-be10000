/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef BE10000_SYSUPGRADE_METADATA_H
#define BE10000_SYSUPGRADE_METADATA_H

#include <stdio.h>
#include <json-c/json.h>

#define BE_META_MAX_BYTES       (30U * 1024U)
#define BE_META_MAX_DEPTH       16U
#define BE_META_MAX_KEYS        128U
#define BE_META_MAX_KEY_BYTES   128U
#define BE_META_MAX_DEVICES     64U

#define BE_META_VERSION         "1.1"
#define BE_META_DEVICE          "xiaomi,be10000"
#define BE_META_TARGET          "qualcommbe/ipq95xx"
#define BE_META_BOARD           "xiaomi_be10000"


#include "sysupgrade-metadata-lex.h"

static struct json_object *meta_parse_strict(const uint8_t *p, size_t n)
{
    struct json_tokener *t;
    struct json_object *o;

    t = json_tokener_new_ex(BE_META_MAX_DEPTH + 1);
    if (!t) return NULL;
    json_tokener_set_flags(t, JSON_TOKENER_STRICT);
    o = json_tokener_parse_ex(t, (const char *)p, (int)n);
    if (json_tokener_get_error(t) != json_tokener_success ||
        json_tokener_get_parse_end(t) != n ||
        !o || !json_object_is_type(o, json_type_object)) {
        if (o) json_object_put(o);
        o = NULL;
    }
    json_tokener_free(t);
    return o;
}


static const char *meta_get_string(struct json_object *o,
                                   const char *key)
{
    struct json_object *v;
    if (!json_object_object_get_ex(o,key,&v) ||
        !json_object_is_type(v,json_type_string)) return NULL;
    const char *str = json_object_get_string(v);
    if (!str || !*str ||
        strlen(str) != (size_t)json_object_get_string_len(v))
        return NULL;
    return str;
}

static int meta_check_compat(const char *v)
{
    size_t i = 0;
    if (!v) return -1;
    for (unsigned int part = 0; part < 2; part++) {
        size_t start = i;
        while (meta_digit(v[i])) i++;
        if (i == start || i-start > 9 ||
            (i-start > 1 && v[start] == '0')) return -1;
        if (part == 0 && v[i++] != '.') return -1;
    }
    return v[i] ? -1 : 0;
}

static int meta_check_devices(struct json_object *o,
                              const char *key, int require_board)
{
    struct json_object *a;
    int found = 0;
    if (!json_object_object_get_ex(o,key,&a) ||
        !json_object_is_type(a,json_type_array)) return -1;
    size_t n = json_object_array_length(a);
    if (!n || n > BE_META_MAX_DEVICES) return -1;
    for (size_t i = 0; i < n; i++) {
        struct json_object *v = json_object_array_get_idx(a,i);
        if (!json_object_is_type(v,json_type_string)) return -1;
        const char *str = json_object_get_string(v);
        if (!str || !*str ||
            strlen(str) != (size_t)json_object_get_string_len(v))
            return -1;
        if (!strcmp(str,BE_META_DEVICE)) found = 1;
    }
    return require_board && !found ? -1 : 0;
}


static int meta_check_schema(struct json_object *o)
{
    struct json_object *v, *extra;
    const char *mv = meta_get_string(o,"metadata_version");
    const char *cv = meta_get_string(o,"compat_version");

    if (!mv || strcmp(mv,BE_META_VERSION)) return -1;
    if (meta_check_compat(cv)) return -1;
    if (meta_check_devices(o,"supported_devices",
                           !strcmp(cv,"1.0"))) return -1;
    if (strcmp(cv,"1.0")) {
        if (meta_check_devices(o,"new_supported_devices",1))
            return -1;
    } else if (json_object_object_get_ex(o,"new_supported_devices",&extra))
        return -1;
    if (!json_object_object_get_ex(o,"version",&v) ||
        !json_object_is_type(v,json_type_object)) return -1;
    const char *target = meta_get_string(v,"target");
    const char *board = meta_get_string(v,"board");
    if (!target || strcmp(target,BE_META_TARGET) ||
        !board || strcmp(board,BE_META_BOARD)) return -1;
    if (!meta_get_string(v,"dist") ||
        !meta_get_string(v,"version") ||
        !meta_get_string(v,"revision")) return -1;
    if (json_object_object_get_ex(o,"compat_message",&extra) &&
        !json_object_is_type(extra,json_type_string)) return -1;
    return 0;
}


static int meta_validate(const uint8_t *p, size_t n)
{
    struct json_object *o;
    if (meta_lex_validate(p,n)) {
        fprintf(stderr,"invalid sysupgrade metadata lexical structure\n");
        return -1;
    }
    o = meta_parse_strict(p,n);
    if (!o) {
        fprintf(stderr,"invalid sysupgrade metadata JSON\n");
        return -1;
    }
    int rc = meta_check_schema(o);
    json_object_put(o);
    if (rc) {
        fprintf(stderr,"invalid sysupgrade metadata schema\n");
        return -1;
    }
    puts("SYSUPGRADE_METADATA_SCHEMA=PASS");
    return 0;
}

#endif
