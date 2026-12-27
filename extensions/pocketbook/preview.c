/* Draws the cards on the PC, to look at them before they go to the reader:
 * preview <answer.json> <out.svg> [page]. Text widths are only estimated. */
#include <stdio.h>
#include <stdlib.h>
#include "ui.h"

static FILE *out;

static void screen_fill(int x, int y, int w, int h, int color)
{
    if (w > 0 && h > 0) fprintf(out, "<path fill='#%06x' d='M%d %dh%dv%dh-%dz'/>\n", color, x, y, w, h, w);
}

static int screen_width_of(const char *text, int size, int bold)
{
    int length = 0;
    for (; *text; text++) length += ((unsigned char)*text & 0xc0) != 0x80;
    return length * size * (bold ? 57 : 52) / 100;
}

static void screen_text(int x, int y, const char *text, int size, int bold, int color)
{
    fprintf(out, "<text x='%d' y='%d' font-size='%d' fill='#%06x' textLength='%d' lengthAdjust='spacingAndGlyphs'%s>",
            x, y + size, size, color, screen_width_of(text, size, bold), bold ? " font-weight='bold'" : "");
    for (; *text; text++) {
        if (*text == '<') fputs("&lt;", out);
        else if (*text == '&') fputs("&amp;", out);
        else fputc(*text, out);
    }
    fputs("</text>\n", out);
}

int main(int argc, char **argv)
{
    static char text[128 * 1024];
    static json_doc document;
    ui_state ui = { 0 };
    FILE *in;
    size_t length;
    if (argc < 3 || !(in = fopen(argv[1], "rb"))) return 2;
    length = fread(text, 1, sizeof text - 1, in);
    text[length] = 0;
    fclose(in);
    if (!(ui.data = json_parse(&document, text)) || !(out = fopen(argv[2], "wb"))) return 1;
    ui.width = 1072;
    ui.height = 1448;
    ui.battery = 87;
    ui.charging = 1;
    ui.page = argc > 3 ? atoi(argv[3]) : 0;
    fputs("<svg xmlns='http://www.w3.org/2000/svg' width='1072' height='1448' viewBox='0 0 1072 1448' "
          "font-family='Liberation Sans, Arial' shape-rendering='crispEdges' style='white-space:pre'>\n", out);
    printf("pages: %d\n", ui_draw(&ui));
    fputs("</svg>\n", out);
    fclose(out);
    return 0;
}
