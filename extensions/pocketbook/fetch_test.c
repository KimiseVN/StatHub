/* Run on the PC: fetch_test <config file> prints what one reading gave. */
#include <stdio.h>
#include "fetch.h"
#include "json.h"

#define CHECK(x) do { if (!(x)) { printf("failed: line %d\n", __LINE__); return 1; } } while (0)

static json_doc doc;
static char body[BODY_LIMIT];

static int parses(const char *text)
{
    snprintf(body, sizeof body, "%s", text);
    return json_parse(&doc, body) != NULL;
}

int main(int argc, char **argv)
{
    config c;
    const json *root, *row;
    int n = 0, result;

    snprintf(body, sizeof body,
             "{\"a\":\"Gi\\u1edd \\\"x\\\"\\n\\ud83d\\ude00\",\"n\":-2.6,\"l\":[{\"t\":\"1\"},{}],\"b\":true,\"z\":null}\n");
    CHECK((root = json_parse(&doc, body)));
    CHECK(!strcmp(j_text(root, "a"), "Gi\xe1\xbb\x9d \"x\" \xf0\x9f\x98\x80"));
    CHECK(j_int(root, "n", &n) && n == -3);
    CHECK((row = j_first(root, "l")) && !strcmp(j_text(row, "t"), "1") && row->next && !row->next->next);
    CHECK(!j_int(root, "z", &n) && !j_int(root, "missing", &n) && !*j_text(NULL, "a") && !j_first(root, "a"));
    CHECK(!parses("{\"a\":1") && !parses("[1,]") && !parses("\"x") && !parses("{} x") && !parses(""));
    CHECK(!parses("[[[[[[[[[[[[[[[[[[[[]]]]]]]]]]]]]]]]]]]]") && !parses("\"\\q\"") && parses("[]"));
    puts("json: ok");

    if (argc < 2) return 0;
#ifdef _WIN32
    { WSADATA data; WSAStartup(MAKEWORD(2, 2), &data); }
#endif
    CHECK(!config_read(argv[1], &c));
    result = fetch(&c, body);
    printf("fetch: %d\n", result);
    if (result != FETCH_OK) return 0;
    CHECK((root = json_parse(&doc, body)));
    for (row = root->child, printf("fields:"); row; row = row->next) printf(" %s", row->key);
    printf("\nnodes used: %d\n", doc.used);
    return 0;
}
