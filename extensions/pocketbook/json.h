/* A small JSON reader for the answer of StatHub. It works inside the text it
 * reads: strings are unescaped in place and point into it. */
#ifndef STATHUB_JSON_H
#define STATHUB_JSON_H

#include <stdlib.h>
#include <string.h>

enum { J_NULL, J_BOOL, J_NUMBER, J_STRING, J_ARRAY, J_OBJECT };
#define J_NODES 4096
#define J_DEPTH 16

typedef struct json {
    int type;
    const char *key;      /* in an object */
    const char *text;     /* J_STRING */
    double number;        /* J_NUMBER, and 0 or 1 for J_BOOL */
    struct json *child, *next;
} json;

typedef struct {
    json nodes[J_NODES];
    int used;
    char *at;
} json_doc;

static void j_space(json_doc *d)
{
    while (*d->at == ' ' || *d->at == '\t' || *d->at == '\r' || *d->at == '\n') d->at++;
}

static int j_hex(const char *s, unsigned *out)
{
    int i;
    *out = 0;
    for (i = 0; i < 4; i++) {
        int c = s[i];
        if (c >= '0' && c <= '9') c -= '0';
        else if (c >= 'a' && c <= 'f') c -= 'a' - 10;
        else if (c >= 'A' && c <= 'F') c -= 'A' - 10;
        else return -1;
        *out = *out * 16 + (unsigned)c;
    }
    return 0;
}

/* Reads the string that starts at the quote; the unescaped text is never longer
 * than what it came from, so it is written over it. */
static char *j_string(json_doc *d)
{
    char *in, *out, *start;
    if (*d->at != '"') return NULL;
    start = out = in = d->at + 1;
    while (*in != '"') {
        unsigned code, low;
        if ((unsigned char)*in < 0x20) return NULL;
        if (*in != '\\') { *out++ = *in++; continue; }
        in++;
        switch (*in++) {
        case '"': *out++ = '"'; break;
        case '\\': *out++ = '\\'; break;
        case '/': *out++ = '/'; break;
        case 'b': case 'f': case 'n': case 'r': case 't': *out++ = ' '; break;
        case 'u':
            if (j_hex(in, &code)) return NULL;
            in += 4;
            if (code >= 0xd800 && code < 0xdc00 && in[0] == '\\' && in[1] == 'u' &&
                !j_hex(in + 2, &low) && low >= 0xdc00 && low < 0xe000) {
                code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00);
                in += 6;
            }
            if (code < 0x80) {
                *out++ = (char)(code ? code : ' ');
            } else if (code < 0x800) {
                *out++ = (char)(0xc0 | code >> 6);
                *out++ = (char)(0x80 | (code & 0x3f));
            } else if (code < 0x10000) {
                *out++ = (char)(0xe0 | code >> 12);
                *out++ = (char)(0x80 | (code >> 6 & 0x3f));
                *out++ = (char)(0x80 | (code & 0x3f));
            } else {
                *out++ = (char)(0xf0 | code >> 18);
                *out++ = (char)(0x80 | (code >> 12 & 0x3f));
                *out++ = (char)(0x80 | (code >> 6 & 0x3f));
                *out++ = (char)(0x80 | (code & 0x3f));
            }
            break;
        default: return NULL;
        }
    }
    *out = 0;
    d->at = in + 1;
    return start;
}

static json *j_value(json_doc *d, int depth)
{
    json *node, **tail;
    if (depth > J_DEPTH || d->used == J_NODES) return NULL;
    node = &d->nodes[d->used++];
    memset(node, 0, sizeof *node);
    j_space(d);
    if (*d->at == '{' || *d->at == '[') {
        char end = *d->at == '{' ? '}' : ']';
        node->type = end == '}' ? J_OBJECT : J_ARRAY;
        tail = &node->child;
        d->at++;
        j_space(d);
        if (*d->at == end) { d->at++; return node; }
        for (;;) {
            const char *key = NULL;
            json *item;
            if (node->type == J_OBJECT) {
                j_space(d);
                if (!(key = j_string(d))) return NULL;
                j_space(d);
                if (*d->at++ != ':') return NULL;
            }
            if (!(item = j_value(d, depth + 1))) return NULL;
            item->key = key;
            *tail = item;
            tail = &item->next;
            j_space(d);
            if (*d->at == ',') { d->at++; continue; }
            if (*d->at++ != end) return NULL;
            return node;
        }
    }
    if (*d->at == '"') {
        node->type = J_STRING;
        return (node->text = j_string(d)) ? node : NULL;
    }
    if (!strncmp(d->at, "true", 4)) { node->type = J_BOOL; node->number = 1; d->at += 4; return node; }
    if (!strncmp(d->at, "false", 5)) { node->type = J_BOOL; d->at += 5; return node; }
    if (!strncmp(d->at, "null", 4)) { d->at += 4; return node; }
    if (*d->at == '-' || (*d->at >= '0' && *d->at <= '9')) {
        char *end;
        node->type = J_NUMBER;
        node->number = strtod(d->at, &end);
        if (end == d->at) return NULL;
        d->at = end;
        return node;
    }
    return NULL;
}

/* The root of the text, or NULL when it is not whole and well formed. */
static json *json_parse(json_doc *d, char *text)
{
    json *root;
    d->used = 0;
    d->at = text;
    root = j_value(d, 0);
    if (root) j_space(d);
    return root && !*d->at ? root : NULL;
}

/* The readers below take NULL, so that what is missing needs no checks. */
static const json *j_get(const json *object, const char *key)
{
    const json *item;
    if (!object || object->type != J_OBJECT) return NULL;
    for (item = object->child; item; item = item->next)
        if (!strcmp(item->key, key)) return item;
    return NULL;
}

static const char *j_text(const json *object, const char *key)
{
    const json *item = j_get(object, key);
    return item && item->type == J_STRING ? item->text : "";
}

/* Whether there is such a number; it is rounded into out. */
static int j_int(const json *object, const char *key, int *out)
{
    const json *item = j_get(object, key);
    if (!item || item->type != J_NUMBER || item->number < -1e9 || item->number > 1e9) return 0;
    *out = (int)(item->number < 0 ? item->number - 0.5 : item->number + 0.5);
    return 1;
}

static const json *j_first(const json *object, const char *key)
{
    const json *item = j_get(object, key);
    return item && item->type == J_ARRAY ? item->child : NULL;
}

#endif
