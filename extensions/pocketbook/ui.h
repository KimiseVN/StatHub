/* The cards of StatHub. Everything is drawn from three things a screen offers:
 * a filled rectangle, a line of text and the width of a text. main.c gives them
 * on the reader, preview.c on the PC. */
#ifndef STATHUB_UI_H
#define STATHUB_UI_H

#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include "json.h"

/* The screen. Colours are 0xRRGGBB. */
static void screen_fill(int x, int y, int w, int h, int color);
static void screen_text(int x, int y, const char *text, int size, int bold, int color);
static int screen_width_of(const char *text, int size, int bold);

#define BLACK 0x000000
#define WHITE 0xffffff
#define GREY 0x555555
#define EDGE 0x999999
#define TRACK 0xd6d6d6
#define GOOD 0x1f6fb2
#define WARN 0xc07000
#define BAD 0xb02020
#define SUN 0xf2a900

typedef struct {
    const json *data;      /* NULL until the first reading */
    int english, width, height, page;
    int battery, charging; /* battery -1 when unknown */
    const char *note;      /* at the foot, or NULL */
    int close_x, close_y, close_side; /* the close button, as last drawn */
} ui_state;

static int ui_screen = 600; /* the width S() scales from */
static int S(int points) { return (points * ui_screen + 300) / 600; }
static int ui_scale = 100; /* of the text, as chosen on the PC */
static int T(int points) { return S(points) * ui_scale / 100; }

static const char *word(const ui_state *u, const char *vi, const char *en) { return u->english ? en : vi; }

/* ---------- shapes ---------- */

static void rounded(int x, int y, int w, int h, int r, int color)
{
    int i;
    if (w <= 0 || h <= 0) return;
    if (r > h / 2) r = h / 2;
    if (r > w / 2) r = w / 2;
    for (i = 0; i < r; i++) {
        int inset = r - (int)(sqrt((double)r * r - (double)(r - i - 0.5) * (r - i - 0.5)) + 0.5);
        screen_fill(x + inset, y + i, w - 2 * inset, 1, color);
        screen_fill(x + inset, y + h - 1 - i, w - 2 * inset, 1, color);
    }
    screen_fill(x, y + r, w, h - 2 * r, color);
}

static void disc(int cx, int cy, int r, int color) { rounded(cx - r, cy - r, 2 * r, 2 * r, r, color); }

static void line(int x0, int y0, int x1, int y1, int thick, int color)
{
    int steps = abs(x1 - x0) > abs(y1 - y0) ? abs(x1 - x0) : abs(y1 - y0), i;
    for (i = 0; i <= steps; i++) {
        int x = x0 + (steps ? (x1 - x0) * i / steps : 0), y = y0 + (steps ? (y1 - y0) * i / steps : 0);
        disc(x, y, (thick + 1) / 2, color);
    }
}

static void polygon(const int *xy, int points, int color)
{
    int y, top = xy[1], bottom = xy[1], i;
    for (i = 1; i < points; i++) {
        if (xy[2 * i + 1] < top) top = xy[2 * i + 1];
        if (xy[2 * i + 1] > bottom) bottom = xy[2 * i + 1];
    }
    for (y = top; y < bottom; y++) {
        int cut[16], cuts = 0, a, b;
        for (i = 0; i < points && cuts < 16; i++) {
            int x0 = xy[2 * i], y0 = xy[2 * i + 1], x1 = xy[2 * ((i + 1) % points)], y1 = xy[2 * ((i + 1) % points) + 1];
            if ((y0 <= y) != (y1 <= y)) cut[cuts++] = x0 + (x1 - x0) * (y - y0) / (y1 - y0);
        }
        for (a = 1; a < cuts; a++)
            for (b = a; b && cut[b - 1] > cut[b]; b--) { int t = cut[b]; cut[b] = cut[b - 1]; cut[b - 1] = t; }
        for (a = 0; a + 1 < cuts; a += 2) screen_fill(cut[a], y, cut[a + 1] - cut[a], 1, color);
    }
}

/* A ring that fills clockwise from the top. */
static void ring(int x, int y, int size, int thick, int value, int color)
{
    double outer = size / 2.0, inner = outer - thick;
    int row, column;
    for (row = 0; row < size; row++) {
        int start = 0, last = -1;
        for (column = 0; column <= size; column++) {
            int now = -1;
            if (column < size) {
                double dx = column + 0.5 - outer, dy = row + 0.5 - outer, d = sqrt(dx * dx + dy * dy);
                if (d <= outer && d >= inner) {
                    double turn = atan2(dx, -dy) / 6.283185307179586;
                    if (turn < 0) turn += 1;
                    now = turn * 100 < value ? color : TRACK;
                }
            }
            if (now != last) {
                if (last >= 0) screen_fill(x + start, y + row, column - start, 1, last);
                start = column;
                last = now;
            }
        }
    }
}

static void bolt(int x, int y, int side)
{
    int xy[] = { 58, 0, 18, 56, 45, 56, 34, 100, 82, 38, 53, 38, 68, 0 }, i;
    for (i = 0; i < 14; i += 2) {
        xy[i] = x + xy[i] * side / 100;
        xy[i + 1] = y + xy[i + 1] * side / 100;
    }
    polygon(xy, 7, SUN);
}

/* The weather icons are laid out on a square of 64. */
#define U(v) ((v) * side / 64)

static void cloud(int x, int y, int side, int inside)
{
    int edge, color;
    for (edge = U(2) + 1, color = BLACK; ; edge = 0, color = inside) {
        disc(x + U(17), y + U(36), U(11) + edge, color);
        disc(x + U(31), y + U(28), U(15) + edge, color);
        disc(x + U(48), y + U(36), U(11) + edge, color);
        rounded(x + U(17) - edge, y + U(34) - edge, U(31) + 2 * edge, U(13) + 2 * edge, 0, color);
        if (!edge) break;
    }
}

static void sun(int cx, int cy, int r, int side)
{
    static const int ray[8][2] = { { 10, 0 }, { 7, 7 }, { 0, 10 }, { -7, 7 }, { -10, 0 }, { -7, -7 }, { 0, -10 }, { 7, -7 } };
    int i;
    for (i = 0; i < 8; i++)
        line(cx + ray[i][0] * r * 14 / 100, cy + ray[i][1] * r * 14 / 100,
             cx + ray[i][0] * r * 19 / 100, cy + ray[i][1] * r * 19 / 100, U(3), BLACK);
    disc(cx, cy, r + U(2), BLACK);
    disc(cx, cy, r, SUN);
}

/* WMO weather codes, as Open-Meteo reports them. */
static void weather_icon(int x, int y, int side, int code)
{
    int i;
    if (code <= 0) {
        sun(x + U(32), y + U(32), U(13), side);
    } else if (code <= 2) {
        sun(x + U(41), y + U(21), U(10), side);
        cloud(x - U(4), y + U(10), side, WHITE);
    } else if (code == 45 || code == 48) {
        for (i = 0; i < 4; i++) rounded(x + U(i % 2 ? 12 : 6), y + U(16 + 10 * i), U(46), U(4), U(2), GREY);
    } else if (code < 45) {
        cloud(x, y + U(2), side, TRACK);
    } else {
        cloud(x, y - U(6), side, code >= 95 ? TRACK : WHITE);
        if (code >= 95) {
            bolt(x + U(20), y + U(36), U(28));
        } else if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
            for (i = 0; i < 3; i++) disc(x + U(19 + 13 * i), y + U(i == 1 ? 57 : 50), U(3), GOOD);
        } else {
            for (i = 0; i < 3; i++)
                line(x + U(22 + 13 * i), y + U(46), x + U(18 + 13 * i), y + U(code <= 57 ? 50 : 59), U(3), GOOD);
        }
    }
}

#undef U

static const char *sky(const ui_state *u, int code)
{
    static const struct { int to; const char *vi, *en; } rows[] = {
        { 0, "Trời quang", "Clear" }, { 2, "Ít mây", "Partly cloudy" }, { 3, "Nhiều mây", "Cloudy" },
        { 48, "Sương mù", "Fog" }, { 57, "Mưa phùn", "Drizzle" }, { 67, "Mưa", "Rain" }, { 77, "Tuyết", "Snow" },
        { 82, "Mưa rào", "Showers" }, { 86, "Mưa tuyết", "Snow showers" }, { 99, "Dông", "Thunderstorm" },
    };
    int i;
    for (i = 0; i < 10; i++)
        if (code <= rows[i].to) return word(u, rows[i].vi, rows[i].en);
    return "";
}

static const char *weekday(const ui_state *u, int day, int brief)
{
    static const char *const vi[] = { "Chủ nhật", "Thứ hai", "Thứ ba", "Thứ tư", "Thứ năm", "Thứ sáu", "Thứ bảy" };
    static const char *const en[] = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" };
    static const char *const vs[] = { "CN", "T2", "T3", "T4", "T5", "T6", "T7" };
    static const char *const es[] = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };
    if (day < 0 || day > 6) return "";
    return brief ? (u->english ? es[day] : vs[day]) : (u->english ? en[day] : vi[day]);
}

/* ---------- text ---------- */

/* Cuts a text that is too wide at a whole character and ends it with "…". */
static const char *fitted(const char *text, int size, int bold, int width, char *out, size_t room)
{
    size_t length = strlen(text);
    if (screen_width_of(text, size, bold) <= width) return text;
    if (length > room - 4) length = room - 4;
    for (;;) {
        while (length && ((unsigned char)text[length] & 0xc0) == 0x80) length--;
        memcpy(out, text, length);
        strcpy(out + length, "…");
        if (!length || screen_width_of(out, size, bold) <= width) return out;
        length--;
    }
}

/* One line inside width; align -1 left, 0 centre, 1 right. */
static void put(int x, int y, int width, const char *text, int size, int bold, int color, int align)
{
    char cut[256];
    text = fitted(text, T(size), bold, width, cut, sizeof cut);
    if (align >= 0) x += (width - screen_width_of(text, T(size), bold)) / (align ? 1 : 2);
    screen_text(x, y, text, T(size), bold, color);
}

static int line_height(int size) { return T(size) * 13 / 10; }

/* ---------- the rows of the cards ---------- */

enum { R_TEXT, R_PAIR, R_BAR, R_RINGS, R_WEATHER, R_FORECAST, R_COUNT, R_GAP, R_ACTIVITY, R_TOKENS };

typedef struct {
    int kind, size, bold, value, color, count, largest, starts, degrees; /* degrees: 'C', 'F' or 0 */
    int fan;                                  /* RPM, shown after the rings; 0 for none */
    int remaining;                            /* rings of what is left, not of what is used */
    const char *left, *right;
    const char *label[4];
    int percent[4];
    const json *json;
} row;

#define ROWS 600
static row rows[ROWS];
static int row_count, unit_starts;
static char pool[24576];
static size_t pool_used;

static const char *keep(const char *format, ...)
{
    va_list arguments;
    char *at = pool + pool_used;
    size_t room = sizeof pool - pool_used;
    int length;
    if (room < 2) return "";
    va_start(arguments, format);
    length = vsnprintf(at, room, format, arguments);
    va_end(arguments);
    if (length < 0) return "";
    pool_used += (size_t)length < room ? (size_t)length + 1 : room;
    return at;
}

static row *add(int kind)
{
    static row spare;
    row *r = row_count < ROWS ? &rows[row_count++] : &spare;
    memset(r, 0, sizeof *r);
    r->kind = kind;
    r->starts = unit_starts;
    unit_starts = 0;
    return r;
}

/* The next row begins a part that is not split between two columns. */
static void unit(void) { unit_starts = 1; }

static void add_text(const char *text, int size, int bold)
{
    row *r;
    if (!*text) return;
    r = add(R_TEXT);
    r->left = text;
    r->size = size;
    r->bold = bold;
}

static void add_pair(const char *left, const char *right, int size)
{
    row *r = add(R_PAIR);
    r->left = left;
    r->right = right;
    r->size = size;
}

static int left_color(int value) { return value < 15 ? BAD : value < 30 ? WARN : GOOD; }
static int load_color(int value) { return value >= 90 ? BAD : value >= 75 ? WARN : GOOD; }

static int clamp(int value) { return value < 0 ? 0 : value > 100 ? 100 : value; }

static void add_ring(row *r, const char *label, const json *from, const char *key)
{
    int value;
    if (r->count < 4 && j_int(from, key, &value)) {
        r->label[r->count] = label;
        r->percent[r->count++] = clamp(value);
    }
}

/* Whether a list of the layout, such as "hideAI", names this. */
static int hidden(const ui_state *u, const char *list, const char *id)
{
    const json *item;
    for (item = j_first(j_get(u->data, "layout"), list); item; item = item->next)
        if (item->type == J_STRING && !strcmp(item->text, id)) return 1;
    return 0;
}

/* "name value" for a value that is there. */
static void join(char *out, size_t room, const char *name, const char *value)
{
    size_t used = strlen(out);
    if (!*value) return;
    snprintf(out + used, room - used, "%s%s%s%s", used ? "   " : "", name, *name ? " " : "", value);
}

/* The side of the rings in a card this wide. */
static int ring_side(const row *r, int w)
{
    int used = r->count + (r->fan > 0), cells = used > 3 ? used : 3, size = w / cells - S(8);
    return size > T(r->largest) ? T(r->largest) : size;
}

static int row_height(const row *r, int w)
{
    switch (r->kind) {
    case R_TEXT: return line_height(r->size);
    case R_PAIR: return line_height(r->size);
    case R_BAR: return line_height(16) + S(14);
    case R_RINGS: return ring_side(r, w) + line_height(14) + S(4);
    case R_WEATHER: return T(92);
    case R_FORECAST: return line_height(12) + T(34) + line_height(16) + line_height(14) + S(4);
    case R_COUNT: return line_height(30);
    case R_ACTIVITY: return T(80) + line_height(14) + S(8);
    case R_TOKENS: return line_height(14) + T(40) + line_height(12) + S(8);
    default: return S(6);
    }
}

/* How far a meter fills for a speed such as "1.2 MB/s": each tenfold from
 * 1 kB/s to 100 MB/s takes a fifth of it. */
static int speed_level(const char *speed)
{
    double bytes = atof(speed), level;
    if (strstr(speed, "MB")) bytes *= 1e6;
    else if (strstr(speed, "kB")) bytes *= 1e3;
    if (bytes <= 0) return 0;
    level = (log10(bytes) - 3) * 20;
    return level < 2 ? 2 : level > 100 ? 100 : (int)level;
}

static void arrow(int x, int y, int side, int up, int color)
{
    int xy[] = { 35, 0, 65, 0, 65, 50, 100, 50, 50, 100, 0, 50, 35, 50 }, i;
    for (i = 0; i < 14; i += 2) {
        xy[i] = x + xy[i] * side / 100;
        xy[i + 1] = y + (up ? 100 - xy[i + 1] : xy[i + 1]) * side / 100;
    }
    polygon(xy, 7, color);
}

/* One direction of the network: an arrow, the speed and its meter. */
static void meter(int x, int y, int w, const char *speed, int up)
{
    int color = up ? WARN : GOOD, filled = speed_level(speed), i, step = w / 10;
    if (!*speed) return;
    arrow(x, y + S(3), S(14), up, color);
    put(x + S(20), y, w - S(20), speed, 16, 1, BLACK, -1);
    for (i = 0; i < 10; i++)
        rounded(x + i * step, y + line_height(16) + S(2), step - S(3), S(8), S(2), i * 10 < filled ? color : TRACK);
}

/* How long the PC has been up, as a ring of 24 hours, beside its network. */
static void activity(const ui_state *u, const json *host, int x, int y, int w)
{
    int hours, size = T(80), left = 0;
    int network = !hidden(u, "hideComputer", "network");
    if (!hidden(u, "hideComputer", "uptime") && j_int(host, "uptimeHours", &hours)) {
        ring(x, y, size, size / 9, (hours % 24) * 100 / 24, GOOD);
        put(x, y + size / 2 - line_height(15), size, keep("%d %s", hours / 24, word(u, "ngày", "d")), 15, 1, BLACK, 0);
        put(x, y + size / 2, size, keep("%d %s", hours % 24, word(u, "giờ", "h")), 13, 0, BLACK, 0);
        put(x, y + size + S(2), size, word(u, "Đã bật", "Up"), 14, 0, BLACK, 0);
        left = size + S(18);
    }
    if (!network) return;
    meter(x + left, y + S(4), w - left, j_text(host, "down"), 0);
    meter(x + left, y + T(48), w - left, j_text(host, "up"), 1);
}

/* Three blades around a hub. */
static void blades(int cx, int cy, int radius, int color)
{
    static const int shape[] = { 0, 0, 14, -62, 46, -96, 74, -66, 56, -26 };
    int i, turn, xy[10];
    for (turn = 0; turn < 3; turn++) {
        double angle = turn * 2.0943951023931953, c = cos(angle), sn = sin(angle);
        for (i = 0; i < 5; i++) {
            double px = shape[2 * i] * radius / 100.0, py = shape[2 * i + 1] * radius / 100.0;
            xy[2 * i] = cx + (int)lround(px * c - py * sn);
            xy[2 * i + 1] = cy + (int)lround(px * sn + py * c);
        }
        polygon(xy, 5, color);
    }
    disc(cx, cy, radius / 5 + 1, BLACK);
}

/* A count written briefly by the PC, such as "1.2M", as a number. */
static double count_of(const char *text)
{
    double value = atof(text);
    if (strchr(text, 'B')) return value * 1e9;
    if (strchr(text, 'M')) return value * 1e6;
    if (strchr(text, 'k')) return value * 1e3;
    return value;
}

/* The tokens of the session, the day and the week as columns, each against the
 * largest of them, and the requests beside them. */
static void tokens(const ui_state *u, const json *ai, int x, int y, int w)
{
    static const char *const keys[] = { "session", "today", "weekTokens" }, *const ids[] = { "session", "today", "tokens" };
    static const char *const vi[] = { "Phiên", "Hôm nay", "Tuần này" }, *const en[] = { "Session", "Today", "Week" };
    const char *requests = j_text(ai, "requests");
    int bubbles = !hidden(u, "hideStats", "requests");
    int shown = bubbles, cell, tall = T(40), top = y + line_height(14), wide, column = 0, i;
    double most = 0;
    for (i = 0; i < 3; i++) {
        if (!hidden(u, "hideStats", ids[i])) shown++;
        if (count_of(j_text(ai, keys[i])) > most) most = count_of(j_text(ai, keys[i]));
    }
    cell = w / (shown > 3 ? shown : 3);
    wide = cell * 2 / 3 < S(30) ? cell * 2 / 3 : S(30);
    for (i = 0; i < 3; i++) {
        const char *text = j_text(ai, keys[i]);
        int at = x + column * cell, high = most > 0 ? (int)(tall * count_of(text) / most) : 0;
        if (hidden(u, "hideStats", ids[i])) continue;
        column++;
        if (*text && high < S(3)) high = S(3);
        put(at, y, cell, *text ? text : "–", 14, 1, BLACK, 0);
        rounded(at + (cell - wide) / 2, top, wide, tall, S(4), TRACK);
        if (high) rounded(at + (cell - wide) / 2, top + tall - high, wide, high, S(4), GOOD);
        put(at, top + tall + S(3), cell, u->english ? en[i] : vi[i], 12, 0, BLACK, 0);
    }
    /* A speech bubble for the requests, which are not tokens. */
    if (bubbles) {
        int at = x + column * cell, bubble = cell - S(8) < S(60) ? cell - S(8) : S(60), left = at + (cell - bubble) / 2, body = tall * 3 / 4, tail[6];
        tail[0] = left + S(10); tail[1] = top + body - S(2);
        tail[2] = left + S(24); tail[3] = top + body - S(2);
        tail[4] = left + S(10); tail[5] = top + tall;
        polygon(tail, 3, WARN);
        rounded(left, top, bubble, body, S(9), WARN);
        put(left, top + (body - line_height(14)) / 2, bubble, *requests ? requests : "–", 14, 1, WHITE, 0);
        put(at, top + tall + S(3), cell, word(u, "Yêu cầu", "Requests"), 12, 0, BLACK, 0);
    }
}

static void row_draw(const ui_state *u, const row *r, int x, int y, int w)
{
    int i, value;
    switch (r->kind) {
    case R_TEXT:
        put(x, y, w, r->left, r->size, r->bold, BLACK, -1);
        break;
    case R_PAIR: {
        int right = screen_width_of(r->right, T(r->size), 1);
        if (right > w * 65 / 100) right = w * 65 / 100;
        put(x, y, w - right - S(8), r->left, r->size, 0, BLACK, -1);
        put(x + w - right, y, right, r->right, r->size, 1, BLACK, 1);
        break;
    }
    case R_BAR:
        put(x, y, w * 70 / 100, r->left, 16, 0, BLACK, -1);
        put(x + w * 70 / 100, y, w - w * 70 / 100, keep("%d%%", r->value), 16, 1, BLACK, 1);
        rounded(x, y + line_height(16), w, S(9), S(4), TRACK);
        if (r->value > 0) rounded(x, y + line_height(16), w * r->value / 100, S(9), S(4), r->color);
        break;
    case R_RINGS: {
        int used = r->count + (r->fan > 0), cells = used > 3 ? used : 3, cell = w / cells, size = ring_side(r, w);
        for (i = 0; i < r->count; i++) {
            int at = x + i * cell, text = size * 100 / T(100) / (r->count > 3 ? 6 : 5);
            /* A temperature fills the ring from 0 to 100 C; below 0 it is unknown. */
            int number = r->percent[i], level = r->degrees == 'F' ? (number - 32) * 5 / 9 : number;
            ring(at + (cell - size) / 2, y, size, size / 9, number < 0 ? 0 : clamp(level), r->remaining ? left_color(number) : load_color(level));
            put(at, y + (size - line_height(text)) / 2, cell,
                number < 0 ? "–" : keep(r->degrees ? "%d°" : "%d%%", number), text, 1, BLACK, 0);
            put(at, y + size + S(2), cell, r->label[i], 14, 0, BLACK, 0);
        }
        if (r->fan > 0) {
            /* The ring is full at 3000 RPM. */
            int at = x + r->count * cell;
            ring(at + (cell - size) / 2, y, size, size / 9, clamp(r->fan / 30), GOOD);
            blades(at + cell / 2, y + size / 2, size * 30 / 100, GREY);
            put(at, y + size + S(2), cell, keep("%d rpm", r->fan), 14, 0, BLACK, 0);
        }
        break;
    }
    case R_WEATHER: {
        int side = S(76), at = x + side + S(12), width = w - side - S(12), top = y, code = -1, high, low;
        const char *place = hidden(u, "hideWeather", "place") ? "" : j_text(r->json, "place");
        char text[128] = "";
        j_int(r->json, "code", &code);
        if (code >= 0) weather_icon(x, y + S(6), side, code);
        if (j_int(r->json, "temperature", &value)) put(at, top, width, keep("%d°%s", value, r->left), 34, 1, BLACK, -1);
        top += line_height(34);
        if (j_int(r->json, "high", &high) && j_int(r->json, "low", &low))
            snprintf(text, sizeof text, "%s%s%d–%d°", code >= 0 ? sky(u, code) : "", code >= 0 ? " · " : "", low, high);
        else if (code >= 0)
            snprintf(text, sizeof text, "%s", sky(u, code));
        put(at, top, width, text, 16, 0, BLACK, -1);
        put(at, top + line_height(16), width, place, 14, 0, GREY, -1);
        break;
    }
    case R_FORECAST: {
        const json *day;
        int days = 0, cell, column = 0;
        for (day = r->json; day; day = day->next) days++;
        cell = w / (days > 4 ? days : 4);
        for (day = r->json; day; day = day->next, column++) {
            int at = x + column * cell, top = y, code = -1, number = -1;
            j_int(day, "weekday", &number);
            put(at, top, cell, keep("%s %s", weekday(u, number, 1), j_text(day, "date")), 12, 0, BLACK, 0);
            top += line_height(12);
            if (j_int(day, "code", &code)) weather_icon(at + (cell - T(34)) / 2, top, T(34), code);
            top += T(34);
            if (j_int(day, "high", &value)) put(at, top, cell, keep("%d°", value), 16, 1, BLACK, 0);
            if (j_int(day, "low", &value)) put(at, top + line_height(16), cell, keep("%d°", value), 14, 0, GREY, 0);
        }
        break;
    }
    case R_TOKENS:
        tokens(u, r->json, x, y + S(3), w);
        break;
    case R_ACTIVITY:
        activity(u, r->json, x, y + S(4), w);
        break;
    case R_COUNT: {
        const char *days = keep("%d", r->value), *unit_name = word(u, "ngày", "d");
        int wide = screen_width_of(days, T(30), 1), after = screen_width_of(unit_name, T(14), 0);
        put(x, y, wide, days, 30, 1, BLACK, -1);
        screen_text(x + wide + S(4), y + line_height(30) - line_height(14) - S(3), unit_name, T(14), 0, GREY);
        put(x + wide + after + S(18), y + (line_height(30) - line_height(16)) / 2,
            w - wide - after - S(18), r->left, 16, 0, BLACK, -1);
        break;
    }
    }
}

/* ---------- the sections ---------- */

static const char *build_weather(const ui_state *u)
{
    const json *w = j_get(u->data, "weather");
    char more[160] = "";
    int value;
    row *r;
    if (!w) return NULL;
    unit();
    r = add(R_WEATHER);
    r->json = w;
    r->left = *j_text(u->data, "unit") ? j_text(u->data, "unit") : "C";
    if (j_int(w, "humidity", &value)) join(more, sizeof more, word(u, "Ẩm", "Humidity"), keep("%d%%", value));
    if (j_int(w, "wind", &value)) join(more, sizeof more, word(u, "Gió", "Wind"), keep("%d km/h", value));
    if (j_int(w, "uv", &value)) join(more, sizeof more, "UV", keep("%d", value));
    unit();
    if (!hidden(u, "hideWeather", "details")) add_text(keep("%s", more), 15, 0);
    return word(u, "Thời tiết", "Weather");
}

static void quotas(const ui_state *u, const json *ai)
{
    static const char *const keys[] = { "fiveHours", "week" }, *const resets[] = { "fiveHoursReset", "weekReset" };
    static const char *const ids[] = { "short", "week" };
    int rings = !strcmp(j_text(j_get(u->data, "layout"), "aiStyle"), "ring"), i, value;
    row *circle = NULL;
    for (i = 0; i < 2; i++) {
        const char *label = i ? word(u, "Tuần", "Week") : word(u, "5 giờ", "5 hours");
        const char *reset = j_text(ai, resets[i]);
        row *r;
        if (hidden(u, "hideStats", ids[i]) || !j_int(ai, keys[i], &value)) continue;
        if (rings) {
            if (!circle) {
                circle = add(R_RINGS);
                circle->largest = 70;
                circle->remaining = 1;
            }
            circle->label[circle->count] = *reset ? keep("%s · %s", label, reset) : label;
            circle->percent[circle->count++] = clamp(value);
            continue;
        }
        r = add(R_BAR);
        r->left = *reset ? keep("%s · %s", label, reset) : label;
        r->value = clamp(value);
        r->color = left_color(value);
    }
}

static const char *ai_name(const ui_state *u, const json *ai)
{
    char name[200] = "";
    const json *stale = j_get(ai, "stale");
    snprintf(name, sizeof name, "%s", j_text(ai, "name"));
    if (*j_text(ai, "plan")) snprintf(name + strlen(name), sizeof name - strlen(name), " · %s", j_text(ai, "plan"));
    if (stale && stale->number) snprintf(name + strlen(name), sizeof name - strlen(name), " · %s", word(u, "(số liệu cũ)", "(old)"));
    return keep("%s", name);
}

static const char *build_ai(const ui_state *u)
{
    const json *ai;
    for (ai = j_first(u->data, "ai"); ai; ai = ai->next) {
        const char *name = j_text(ai, "name");
        int any = !hidden(u, "hideStats", "session") || !hidden(u, "hideStats", "today") ||
                  !hidden(u, "hideStats", "tokens") || !hidden(u, "hideStats", "requests");
        if (hidden(u, "hideAI", !strcmp(name, "Claude") ? "claude" : !strcmp(name, "Codex") ? "codex" : "antigravity"))
            continue;
        unit();
        add_text(ai_name(u, ai), 17, 1);
        quotas(u, ai);
        if (any && (*j_text(ai, "session") || *j_text(ai, "today") || *j_text(ai, "weekTokens") || *j_text(ai, "requests")))
            add(R_TOKENS)->json = ai;
        add(R_GAP);
    }
    return word(u, "Hạn mức AI còn lại", "AI quota left");
}

static const char *build_extra(const ui_state *u)
{
    const json *ai;
    for (ai = j_first(u->data, "extraAI"); ai; ai = ai->next) {
        char first[200] = "", second[200] = "";
        unit();
        add_text(ai_name(u, ai), 17, 1);
        quotas(u, ai);
        join(first, sizeof first, word(u, "Đã chi hôm nay", "Spent today"), j_text(ai, "spentToday"));
        join(first, sizeof first, word(u, "Đã chi tuần này", "Spent week"), j_text(ai, "spentWeek"));
        join(second, sizeof second, word(u, "Còn", "Left"), j_text(ai, "balance"));
        join(second, sizeof second, "Token", j_text(ai, "today"));
        add_text(keep("%s", first), 14, 0);
        add_text(keep("%s", second), 14, 0);
        add(R_GAP);
    }
    return word(u, "AI khác", "Other AI");
}

static const char *build_computer(const ui_state *u)
{
    static const char *const ids[] = { "cpu", "ram", "disk", "gpu" }, *const keys[] = { "cpu", "memory", "disk", "gpu" };
    const json *host = j_get(u->data, "host");
    const char *names[4], *name = j_text(u->data, "name");
    int cpu = -1, gpu = -1, fan = 0, value, i;
    row *r;
    if (!host) return NULL;
    names[0] = "CPU"; names[1] = "RAM"; names[2] = word(u, "Ổ đĩa", "Disk"); names[3] = "GPU";
    unit();
    r = add(R_RINGS);
    r->largest = 84;
    for (i = 0; i < 4; i++)
        if (!hidden(u, "hideComputer", ids[i])) add_ring(r, names[i], host, keys[i]);
    if (!r->count) row_count--;
    if (!hidden(u, "hideComputer", "cputemp") && strcmp(j_text(host, "temperatureSource"), "gpu"))
        j_int(host, "temperature", &cpu);
    if (!hidden(u, "hideComputer", "gputemp")) j_int(host, "gpuTemperature", &gpu);
    if (!hidden(u, "hideComputer", "fan")) j_int(host, "fan", &fan);
    if (cpu >= 0 || gpu >= 0 || fan > 0) {
        r = add(R_RINGS);
        r->largest = 70;
        r->degrees = strcmp(j_text(u->data, "unit"), "F") ? 'C' : 'F';
        r->fan = fan;
        if (!hidden(u, "hideComputer", "cputemp")) {
            r->label[r->count] = word(u, "Nhiệt CPU", "CPU temp");
            r->percent[r->count++] = cpu;
        }
        if (!hidden(u, "hideComputer", "gputemp")) {
            r->label[r->count] = word(u, "Nhiệt GPU", "GPU temp");
            r->percent[r->count++] = gpu;
        }
    }
    if ((!hidden(u, "hideComputer", "uptime") && j_int(host, "uptimeHours", &value)) ||
        (!hidden(u, "hideComputer", "network") && (*j_text(host, "down") || *j_text(host, "up"))))
        add(R_ACTIVITY)->json = host;
    return *name ? name : word(u, "Máy tính", "Computer");
}

static const char *list_of(const json *server, const char *key)
{
    char out[160] = "";
    const json *item;
    for (item = j_first(server, key); item; item = item->next)
        if (item->type == J_STRING)
            snprintf(out + strlen(out), sizeof out - strlen(out), "%s%s", *out ? ", " : "", item->text);
    return keep("%s", out);
}

static const char *build_servers(const ui_state *u)
{
    const json *server;
    for (server = j_first(u->data, "servers"); server; server = server->next) {
        const json *offline = j_get(server, "offline");
        char first[200] = "", second[200] = "";
        int value;
        unit();
        add_text(j_text(server, "name"), 17, 1);
        if (offline && offline->number) {
            add_text(word(u, "mất kết nối", "offline"), 14, 0);
        } else {
            row *r = add(R_RINGS);
            r->largest = 62;
            add_ring(r, "CPU", server, "cpu");
            add_ring(r, "RAM", server, "memory");
            add_ring(r, word(u, "Ổ đĩa", "Disk"), server, "disk");
            if (!r->count) r->largest = 0;
            join(first, sizeof first, "RAM", j_text(server, "memorySize"));
            join(first, sizeof first, word(u, "Ổ", "Disk"), j_text(server, "diskSize"));
            add_text(keep("%s", first), 14, 0);
            join(second, sizeof second, "↓", j_text(server, "down"));
            join(second, sizeof second, "↑", j_text(server, "up"));
            if (j_int(server, "ping", &value)) join(second, sizeof second, "Ping", keep("%d ms", value));
            add_text(keep("%s", second), 14, 0);
            first[0] = 0;
            join(first, sizeof first, word(u, "Tải", "Load"), j_text(server, "load"));
            if (j_int(server, "uptimeDays", &value))
                join(first, sizeof first, word(u, "Đã bật", "Up"), keep("%d %s", value, word(u, "ngày", "d")));
            add_text(keep("%s", first), 14, 0);
            second[0] = 0;
            if (j_int(server, "sslDays", &value))
                join(second, sizeof second, "SSL", keep("%d %s", value, word(u, "ngày", "d")));
            add_text(keep("%s", second), 14, 0);
            second[0] = 0;
            join(second, sizeof second, word(u, "Ngừng", "Down"), list_of(server, "stopped"));
            add_text(keep("%s", second), 14, 1);
        }
        add(R_GAP);
    }
    return word(u, "Máy chủ", "Servers");
}

static void items(const ui_state *u, const char *key)
{
    const json *item;
    for (item = j_first(u->data, key); item; item = item->next) {
        const char *title = j_text(item, "title");
        unit();
        add_pair(*title ? title : word(u, "(đã ẩn)", "(hidden)"), j_text(item, "when"), 16);
        add_text(j_text(item, "place"), 13, 0);
    }
}

static const char *build_countdowns(const ui_state *u)
{
    const json *item;
    for (item = j_first(u->data, "countdowns"); item; item = item->next) {
        const char *title = j_text(item, "title");
        row *r;
        unit();
        r = add(R_COUNT);
        r->left = *title ? title : word(u, "(đã ẩn)", "(hidden)");
        j_int(item, "days", &r->value);
    }
    return word(u, "Đếm ngược", "Countdowns");
}

#define SECTIONS 10
static const char *build(const ui_state *u, int section)
{
    switch (section) {
    case 0: return build_weather(u);
    case 1: return build_ai(u);
    case 2: return build_computer(u);
    case 3: items(u, "events"); return word(u, "Hôm nay", "Today");
    case 4: items(u, "reminders"); return word(u, "Nhắc việc", "Reminders");
    case 5: {
        const json *days = j_first(j_get(u->data, "weather"), "forecast");
        if (days) { row *r; unit(); r = add(R_FORECAST); r->json = days; }
        return word(u, "Dự báo", "Forecast");
    }
    case 6: items(u, "later"); return word(u, "Sắp tới", "Coming up");
    case 7: return build_countdowns(u);
    case 8: return build_servers(u);
    default: return build_extra(u);
    }
}

/* ---------- the page ---------- */

static void card(int x, int y, int w, int h)
{
    rounded(x, y, w, h, S(10), EDGE);
    rounded(x + S(1), y + S(1), w - 2 * S(1), h - 2 * S(1), S(9), WHITE);
}

/* A square with a cross, the only thing on the page that closes it by touch. */
static void close_button(ui_state *u, int x, int y, int side)
{
    int inset = side * 30 / 100;
    u->close_x = x;
    u->close_y = y;
    u->close_side = side;
    rounded(x, y, side, side, S(10), BLACK);
    rounded(x + S(2), y + S(2), side - 2 * S(2), side - 2 * S(2), S(8), WHITE);
    line(x + inset, y + S(13), x + side - inset, y + side - S(25), S(4), BLACK);
    line(x + side - inset, y + S(13), x + inset, y + side - S(25), S(4), BLACK);
    put(x, y + side - line_height(12) - S(3), side, word(u, "Đóng", "Close"), 12, 1, BLACK, 0);
}

/* Whether a touch is on the close button, with some room around it. */
static int ui_on_close(const ui_state *u, int x, int y)
{
    int room = S(10);
    return u->close_side && x >= u->close_x - room && x <= u->close_x + u->close_side + room &&
           y >= u->close_y - room && y <= u->close_y + u->close_side + room;
}

/* The clock stands across the top of every page. Returns its height. */
static int draw_clock(ui_state *u, int x, int y, int w)
{
    int around = S(10), height = T(68) + 2 * around, side, date_width, day = -1;
    const char *time = j_text(u->data, "time"), *lunar = j_text(u->data, "lunar");
    int time_width = screen_width_of(time, T(50), 1);
    const json *leap = j_get(u->data, "lunarLeap");

    card(x, y, w, height);
    x += around;
    y += around;
    w -= 2 * around;
    close_button(u, x + w - S(66), y + 1, S(66));
    w -= S(66) + S(12);
    screen_text(x, y + (T(68) - line_height(50)) / 2, time, T(50), 1, BLACK);
    side = x + time_width + S(14);
    date_width = w - time_width - S(14) - (u->battery >= 0 ? S(62) + S(14) : 0);
    j_int(u->data, "weekday", &day);
    put(side, y, date_width, weekday(u, day, 0), 18, 1, BLACK, -1);
    put(side, y + line_height(18), date_width, j_text(u->data, "date"), 17, 0, BLACK, -1);
    if (*lunar)
        put(side, y + line_height(18) + line_height(17), date_width,
            keep("%s %s%s", word(u, "Âm lịch", "Lunar"), lunar, leap && leap->number ? word(u, " (nhuận)", " (leap)") : ""),
            14, 0, GREY, -1);
    if (u->battery >= 0) {
        int size = S(66), at = x + w - size, top = y + 1;
        ring(at, top, size, size / 9, clamp(u->battery), left_color(u->battery));
        if (u->charging) {
            bolt(at + (size - S(18)) / 2, top + S(12), S(18));
            put(at, top + S(32), size, keep("%d%%", u->battery), 13, 1, BLACK, 0);
        } else {
            put(at, top + (size - line_height(14)) / 2, size, keep("%d%%", u->battery), 14, 1, BLACK, 0);
        }
    }
    return height;
}

/* A card and its place: a column and row of the grid under the clock. */
typedef struct { int section, page, x, y, w, h, scale; } placed;

#define COLUMNS 6
#define LINES 12
#define PAGES 3

static const char *const section_ids[SECTIONS] = { "weather", "ai", "computer", "events", "reminders",
    "forecast", "later", "countdowns", "servers", "extraAI" };

/* The layout of a PC that sends none, the same as its first one. */
static const placed first_layout[SECTIONS] = {
    { 0, 0, 0, 0, 3, 3, 0 }, { 1, 0, 0, 3, 3, 9, 0 }, { 2, 0, 3, 0, 3, 7, 0 }, { 3, 0, 3, 7, 3, 3, 0 },
    { 4, 0, 3, 10, 3, 2, 0 }, { 5, 1, 0, 0, 3, 3, 0 }, { 7, 1, 0, 3, 3, 3, 0 }, { 9, 1, 0, 6, 3, 6, 0 },
    { 6, 1, 3, 0, 3, 4, 0 }, { 8, 1, 3, 4, 3, 8, 0 },
};

static int chosen(const ui_state *u, placed *out)
{
    const json *item = j_first(j_get(u->data, "layout"), "widgets");
    int count = 0, i;
    if (!item) {
        memcpy(out, first_layout, sizeof first_layout);
        return SECTIONS;
    }
    for (; item && count < SECTIONS; item = item->next) {
        const char *id = j_text(item, "id"), *size = j_text(item, "size");
        const json *gone = j_get(item, "hidden");
        placed p = { 0, 0, 0, 0, 0, 0, 0 };
        for (i = 0; i < SECTIONS && strcmp(section_ids[i], id); i++) {}
        if (i == SECTIONS || (gone && gone->number)) continue;
        p.section = i;
        j_int(item, "page", &p.page);
        j_int(item, "x", &p.x);
        j_int(item, "y", &p.y);
        j_int(item, "w", &p.w);
        j_int(item, "h", &p.h);
        p.scale = !strcmp(size, "small") ? 85 : !strcmp(size, "medium") ? 100 : !strcmp(size, "large") ? 120 : 0;
        if (p.page >= 0 && p.page < PAGES && p.x >= 0 && p.y >= 0 && p.w > 0 && p.h > 0 &&
            p.x + p.w <= COLUMNS && p.y + p.h <= LINES)
            out[count++] = p;
    }
    return count;
}

/* Fills the rows of a section. Returns its title, or NULL with nothing to say. */
static const char *rows_of(const ui_state *u, int section)
{
    const char *title;
    row_count = 0;
    pool_used = 0;
    unit_starts = 1;
    title = build(u, section);
    if (!row_count) {
        unit_starts = 1;
        add_text(word(u, "Chưa có dữ liệu", "Nothing yet"), 14, 0);
    }
    if (!title)
        title = section == 0 ? word(u, "Thời tiết", "Weather") : word(u, "Máy tính", "Computer");
    return title;
}

/* One card in its box. Text shrinks, at most twice, so that everything fits;
 * what still does not is left out from the end. */
static void draw_card(const ui_state *u, const placed *p, int x, int y, int w, int h, int base)
{
    int around = S(10), inner = w - 2 * around, shrink, i, total, head, at;
    const char *title;
    for (shrink = 0; ; shrink++) {
        ui_scale = (p->scale ? p->scale : base) * (100 - 15 * shrink) / 100;
        title = rows_of(u, p->section);
        head = line_height(17) + S(5);
        for (i = 0, total = 2 * around + head; i < row_count; i++) total += row_height(&rows[i], inner);
        if (total <= h || shrink == 2) break;
    }
    card(x, y, w, h);
    put(x + around, y + around, inner, title, 17, 1, BLACK, -1);
    at = y + around + head;
    for (i = 0; i < row_count; i++) {
        int height = row_height(&rows[i], inner);
        if (at + height > y + h - S(4)) break;
        row_draw(u, &rows[i], x + around, at, inner);
        at += height;
    }
}

/* Draws one page and returns how many pages there are. u->page is kept inside.
 * A page without a shown card is left out. */
static int ui_draw(ui_state *u)
{
    int padding, inner, top, foot, gap, base, count, pages = 0, i, used[PAGES] = { 0 }, order[PAGES];
    placed cards[SECTIONS];
    const char *size = j_text(j_get(u->data, "layout"), "size");
    ui_screen = u->width;
    base = !strcmp(size, "small") ? 85 : !strcmp(size, "large") ? 120 : 100;
    ui_scale = base;
    padding = S(10);
    gap = S(6);
    inner = u->width - 2 * padding;
    foot = u->height - padding - line_height(14);
    pool_used = 0;
    screen_fill(0, 0, u->width, u->height, WHITE);
    if (!u->data) {
        put(padding, u->height / 2 - S(20), inner,
            u->note ? u->note : word(u, "Đang đọc từ máy tính…", "Reading from the computer…"), 18, 0, BLACK, 0);
        close_button(u, u->width - padding - S(66), padding, S(66));
        return 1;
    }
    top = padding + draw_clock(u, padding, padding, inner) + gap;
    count = chosen(u, cards);
    for (i = 0; i < count; i++) used[cards[i].page] = 1;
    for (i = 0; i < PAGES; i++)
        if (used[i]) order[pages++] = i;
    if (!pages) order[pages++] = 0;
    u->page = u->page < 0 ? 0 : u->page >= pages ? pages - 1 : u->page;
    for (i = 0; i < count; i++) {
        const placed *p = &cards[i];
        /* Each edge is worked out from the grid, so that cards line up. */
        int height = foot - top - gap, x, y;
        if (p->page != order[u->page]) continue;
        x = padding + p->x * (inner + gap) / COLUMNS;
        y = top + p->y * (height + gap) / LINES;
        draw_card(u, p, x, y, padding + (p->x + p->w) * (inner + gap) / COLUMNS - gap - x,
                  top + (p->y + p->h) * (height + gap) / LINES - gap - y, base);
    }
    ui_scale = base;
    pool_used = 0;
    {
        const char *tail = u->note ? u->note
            : pages > 1 ? word(u, "Chạm trái/phải để lật trang", "Tap left or right to turn") : "";
        if (pages > 1) tail = keep("%s %d/%d · %s", word(u, "Trang", "Page"), u->page + 1, pages, tail);
        put(padding, foot, inner, tail, 14, 0, GREY, -1);
    }
    return pages;
}

#endif
