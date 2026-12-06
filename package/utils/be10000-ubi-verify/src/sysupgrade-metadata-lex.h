/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef BE10000_SYSUPGRADE_METADATA_LEX_H
#define BE10000_SYSUPGRADE_METADATA_LEX_H

#include <stdint.h>
#include <stddef.h>
#include <string.h>

static int meta_hex(unsigned char c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int meta_hex4(const uint8_t *p, size_t n)
{
    int v = 0;
    if (n < 4) return -1;
    for (size_t i = 0; i < 4; i++) {
        int h = meta_hex(p[i]);
        if (h < 0) return -1;
        v = (v << 4) | h;
    }
    return v;
}

static int meta_key_char(uint8_t c)
{
    return (c >= 'a' && c <= 'z') ||
           (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '_';
}


static int meta_scan_string(const uint8_t *p, size_t n,
                            size_t *pos, int key)
{
    size_t i = *pos, start;
    if (i >= n || p[i++] != '"') return -1;
    start = i;
    while (i < n) {
        uint8_t c = p[i++];
        if (c == '"') {
            if (key && (i-start-1 == 0 ||
                i-start-1 > BE_META_MAX_KEY_BYTES)) return -1;
            *pos = i;
            return 0;
        }
        if (c < 0x20) return -1;
        if (key) {
            if (!meta_key_char(c)) return -1;
            continue;
        }
        if (c != '\\') continue;
        if (i >= n) return -1;
        c = p[i++];
        if (c == 'u') {
            int v = meta_hex4(p+i, n-i);
            if (v <= 0) return -1;
            i += 4;
            if (v >= 0xd800 && v <= 0xdbff) {
                if (n-i < 6 || p[i] != '\\' ||
                    p[i+1] != 'u') return -1;
                v = meta_hex4(p+i+2, n-i-2);
                if (v < 0xdc00 || v > 0xdfff) return -1;
                i += 6;
            } else if (v >= 0xdc00 && v <= 0xdfff) return -1;
        } else if (!c || !strchr("\"\\/bfnrt", c)) return -1;
    }
    return -1;
}


struct meta_key_ref {
    size_t offset;
    size_t length;
    unsigned int object_id;
};

struct meta_lex_state {
    struct meta_key_ref keys[BE_META_MAX_KEYS];
    size_t key_count;
    unsigned int next_object_id;
};

static int meta_register_key(struct meta_lex_state *s,
                             const uint8_t *p, size_t offset,
                             size_t length, unsigned int object_id)
{
    if (!length || length > BE_META_MAX_KEY_BYTES ||
        s->key_count >= BE_META_MAX_KEYS) return -1;

    for (size_t i = 0; i < s->key_count; i++) {
        const struct meta_key_ref *k = &s->keys[i];
        if (k->object_id == object_id && k->length == length &&
            !memcmp(p+k->offset, p+offset, length))
            return -1;
    }

    s->keys[s->key_count++] = (struct meta_key_ref) {
        .offset = offset,
        .length = length,
        .object_id = object_id
    };
    return 0;
}


static int meta_space(uint8_t c)
{
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

struct meta_frame {
    uint8_t type;
    unsigned int object_id;
};

static int meta_scan_literal(const uint8_t *p, size_t n,
                             size_t *pos)
{
    static const char *const literals[] = {
        "true", "false", "null"
    };
    for (size_t j = 0; j < 3; j++) {
        size_t len = strlen(literals[j]);
        if (n-*pos >= len &&
            !memcmp(p+*pos, literals[j], len)) {
            *pos += len;
            return 0;
        }
    }
    return -1;
}


static int meta_digit(uint8_t c)
{
    return c >= '0' && c <= '9';
}

static int meta_scan_number(const uint8_t *p, size_t n,
                            size_t *pos)
{
    size_t i = *pos;
    if (i < n && p[i] == '-') i++;
    if (i >= n || !meta_digit(p[i])) return -1;
    if (p[i] == '0') i++;
    else while (i < n && meta_digit(p[i])) i++;
    if (i < n && p[i] == '.') {
        i++;
        if (i >= n || !meta_digit(p[i])) return -1;
        while (i < n && meta_digit(p[i])) i++;
    }
    if (i < n && (p[i] == 'e' || p[i] == 'E')) {
        i++;
        if (i < n && (p[i] == '+' || p[i] == '-')) i++;
        if (i >= n || !meta_digit(p[i])) return -1;
        while (i < n && meta_digit(p[i])) i++;
    }
    if (i < n && !meta_space(p[i]) &&
        p[i] != ',' && p[i] != ']' && p[i] != '}')
        return -1;
    *pos = i;
    return 0;
}



static int meta_utf8_validate(const uint8_t *p, size_t n)
{
    size_t i = 0;
    while (i < n) {
        uint8_t c = p[i++];
        size_t extra;
        uint32_t cp, minimum;
        if (c < 0x80) continue;
        if (c >= 0xc2 && c <= 0xdf) {
            extra = 1; cp = c & 0x1f; minimum = 0x80;
        } else if (c >= 0xe0 && c <= 0xef) {
            extra = 2; cp = c & 0x0f; minimum = 0x800;
        } else if (c >= 0xf0 && c <= 0xf4) {
            extra = 3; cp = c & 0x07; minimum = 0x10000;
        } else return -1;
        if (n-i < extra) return -1;
        while (extra--) {
            c = p[i++];
            if ((c & 0xc0) != 0x80) return -1;
            cp = (cp << 6) | (c & 0x3f);
        }
        if (cp < minimum || cp > 0x10ffff ||
            (cp >= 0xd800 && cp <= 0xdfff))
            return -1;
    }
    return 0;
}

static int meta_lex_validate(const uint8_t *p, size_t n)
{
    struct meta_lex_state s = {0};
    struct meta_frame stack[BE_META_MAX_DEPTH];
    size_t i = 0, depth = 0;
    if (!p || !n || n > BE_META_MAX_BYTES ||
        memchr(p, 0, n) || meta_utf8_validate(p, n))
        return -1;
    while (i < n) {
        uint8_t c = p[i];
        if (meta_space(c)) { i++; continue; }
        if (c == '{' || c == '[') {
            if (depth >= BE_META_MAX_DEPTH) return -1;
            stack[depth++] = (struct meta_frame){c, ++s.next_object_id};
            i++;
        } else if (c == '}' || c == ']') {
            if (!depth || stack[depth-1].type !=
                (c == '}' ? '{' : '[')) return -1;
            depth--; i++;
        } else if (c == '"') {
            size_t start = i, begin = i, end, j;
            if (meta_scan_string(p,n,&i,0)) return -1;
            end = i; j = i;
            while (j < n && meta_space(p[j])) j++;
            if (j < n && p[j] == ':') {
                if (!depth || stack[depth-1].type != '{') return -1;
                if (meta_scan_string(p,n,&start,1)) return -1;
                if (meta_register_key(&s,p,begin+1,end-begin-2,
                    stack[depth-1].object_id)) return -1;
            }
        } else if (c == ':' || c == ',') i++;
        else if (c == '-' || meta_digit(c)) {
            if (meta_scan_number(p,n,&i)) return -1;
        } else if (meta_scan_literal(p,n,&i)) return -1;
    }
    return depth ? -1 : 0;
}

#endif
