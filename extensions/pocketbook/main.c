/* StatHub on a PocketBook, without KOReader: the cards of ui.h, read again each
 * minute. The close button or a key leaves; with several pages the sides of the
 * screen, or the page keys, turn them. The reader stays awake while it is open. */
#include <pthread.h>
#include <signal.h>
#include "inkview.h"
#include "fetch.h"
#include "ui.h"

#define DIRECTORY "/mnt/ext1/applications/stathub"
#define FULL_REFRESH_EVERY 10 /* clears the ghosting of e-ink */
/* The ban on sleep is asked again before it runs out, so that it ends by itself
 * soon after the app, even one that stopped without a word. */
#define AWAKE_EVERY 30
#define AWAKE_FOR 90

static config settings;
static char incoming[BODY_LIMIT], shown[BODY_LIMIT];
static json_doc document;
static ui_state ui;
static int pages = 1, drawn;
static int holding; /* the reader is kept from sleeping and powering off */
static time_t held_at;

/* The fonts used so far, one for each size and weight. */
static struct { int size, bold; void *font; } fonts[24];

static void use_font(int size, int bold, int color)
{
    int i;
    for (i = 0; i < 24 && fonts[i].font; i++)
        if (fonts[i].size == size && fonts[i].bold == bold) break;
    if (i == 24) i = 23;
    if (!fonts[i].font || fonts[i].size != size || fonts[i].bold != bold) {
        fonts[i].font = OpenFont(bold ? "LiberationSans-Bold" : "LiberationSans", size, 1);
        fonts[i].size = size;
        fonts[i].bold = bold;
    }
    SetFont(fonts[i].font, color);
}

static void screen_fill(int x, int y, int w, int h, int color)
{
    if (w > 0 && h > 0) FillArea(x, y, w, h, color);
}

static void screen_text(int x, int y, const char *text, int size, int bold, int color)
{
    use_font(size, bold, color);
    DrawTextRect(x, y, ScreenWidth() - x, size * 13 / 10, text, ALIGN_LEFT | VALIGN_MIDDLE);
}

static int screen_width_of(const char *text, int size, int bold)
{
    use_font(size, bold, BLACK);
    return StringWidth(text);
}

static const char *say(const char *vi, const char *en)
{
    return word(&ui, vi, en);
}

/* The reading runs beside the screen, which stays free for taps. Only the
 * worker writes incoming and result while state is BUSY. */
enum { IDLE, BUSY, DONE };
static volatile int state = IDLE;
static int result = -1;
static time_t read_at;

static void *reading(void *unused)
{
    (void)unused;
    result = fetch(&settings, incoming);
    __sync_synchronize();
    state = DONE;
    return NULL;
}

static void draw(int full)
{
    static char note[200];
    ui.note = NULL;
    if (result > FETCH_OK) {
        const char *why = result == FETCH_DENIED ? say("Máy tính không nhận khoá", "The computer refused the key")
            : result == FETCH_OFF ? say("StatHub chưa bật cho máy đọc", "StatHub is not set up for a reader")
            : say("Không kết nối được máy tính", "Cannot reach the computer");
        const char *since = j_text(ui.data, "time");
        if (*since) snprintf(note, sizeof note, "%s · %s %s", why, say("số liệu lúc", "readings from"), since);
        else snprintf(note, sizeof note, "%s", why);
        ui.note = note;
    }
    ui.width = ScreenWidth();
    ui.height = ScreenHeight();
    ui.battery = GetBatteryPower();
    ui.charging = IsCharging() > 0;
    pages = ui_draw(&ui);
    if (full || drawn++ % FULL_REFRESH_EVERY == 0) FullUpdate();
    else PartialUpdate(0, 0, ui.width, ui.height);
}

static void turn(int step)
{
    ui.page = (ui.page + step + pages) % pages;
    draw(1);
}

static void read_now(void)
{
    pthread_t worker;
    if (state != IDLE) return;
    /* Brings Wi-Fi up when the reader switched it off. */
    if (!(QueryNetwork() & NET_CONNECTED)) NetConnect(NULL);
    state = BUSY;
    if (pthread_create(&worker, NULL, reading, NULL)) state = IDLE;
    else pthread_detach(worker);
}

/* The reader has two timers of its own: one to sleep and one to power off. The
 * second stays off until it is switched back on here. */
static void stay_awake(void)
{
    if (!holding || time(NULL) - held_at < AWAKE_EVERY) return;
    BanSleep(AWAKE_FOR);
    held_at = time(NULL);
}

static void hold(int on)
{
    if (holding == on) return;
    holding = on;
    held_at = 0;
    SetAutoPowerOff(!on);
    if (on) stay_awake(); /* off: the ban runs out by itself */
}

static void leave(void)
{
    hold(0);
    CloseApp();
}

static void tick(void)
{
    stay_awake();
    if (state == DONE) {
        __sync_synchronize();
        printf("StatHub: reading %d\n", result);
        fflush(stdout);
        if (result == FETCH_OK) {
            /* The tree points into the text it came from, so it is kept. */
            memcpy(shown, incoming, sizeof shown);
            ui.data = json_parse(&document, shown);
            if (!ui.data) result = FETCH_BAD;
        }
        read_at = time(NULL);
        state = IDLE;
        draw(0);
    } else if (state == IDLE && time(NULL) - read_at >= 60) {
        read_now();
    }
    SetWeakTimer("stathub", tick, 500);
}

static int handle(int type, int first, int second)
{
    switch (type) {
    case EVT_INIT:
        /* No status bar of the reader: the page has the whole screen. */
        SetPanelType(0);
        break;
    case EVT_SHOW:
        hold(1);
        draw(1);
        tick();
        break;
    case EVT_POINTERUP:
        if (ui_on_close(&ui, first, second)) leave();
        else if (pages > 1 && first < ScreenWidth() / 3) turn(-1);
        else if (pages > 1 && first > ScreenWidth() * 2 / 3) turn(1);
        break;
    case EVT_KEYPRESS:
        if (pages > 1 && first == IV_KEY_PREV) turn(-1);
        else if (pages > 1 && first == IV_KEY_NEXT) turn(1);
        else leave();
        break;
    /* Another app in front may let the reader sleep as usual. */
    case EVT_BACKGROUND:
    case EVT_EXIT:
        hold(0);
        break;
    case EVT_FOREGROUND:
        hold(1);
        break;
    }
    return 0;
}

int main(void)
{
    signal(SIGPIPE, SIG_IGN);
    if (config_read(DIRECTORY "/config.txt", &settings)) {
        fprintf(stderr, "StatHub: no config.txt\n");
        return 1;
    }
    ui.english = !strcmp(settings.language, "en");
    if (inkview_load()) return 1;
    InkViewMain(handle);
    return 0;
}
