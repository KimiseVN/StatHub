/* What StatHub needs of PocketBook's libinkview. It is loaded while running, so
 * that building needs neither the PocketBook SDK nor a copy of the library. */
#ifndef STATHUB_INKVIEW_H
#define STATHUB_INKVIEW_H

#include <dlfcn.h>
#include <stdio.h>

enum {
    EVT_INIT = 21, EVT_EXIT = 22, EVT_SHOW = 23, EVT_KEYPRESS = 25,
    EVT_POINTERUP = 29, EVT_POINTERDOWN = 30, EVT_POINTERLONG = 34,
    EVT_FOREGROUND = 151, EVT_BACKGROUND = 152
};
enum { NET_CONNECTED = 0x0f00 };
enum { IV_KEY_PREV = 24, IV_KEY_NEXT = 25 };
enum { ALIGN_LEFT = 1, ALIGN_CENTER = 2, ALIGN_RIGHT = 4, VALIGN_MIDDLE = 32 };

typedef int (*iv_handler)(int type, int first, int second);
typedef struct {
    int width, height, scanline, depth;
    int clipx1, clipx2, clipy1, clipy2;
    unsigned char *addr;
} icanvas;

#define INKVIEW(X) \
    X(void, InkViewMain, (iv_handler)) \
    X(void, CloseApp, (void)) \
    X(int, ScreenWidth, (void)) \
    X(int, ScreenHeight, (void)) \
    X(void, ClearScreen, (void)) \
    X(void, SetPanelType, (int)) \
    X(void, FillArea, (int, int, int, int, int)) \
    X(void, FullUpdate, (void)) \
    X(void, PartialUpdate, (int, int, int, int)) \
    X(void *, OpenFont, (const char *, int, int)) \
    X(void, SetFont, (const void *, int)) \
    X(char *, DrawTextRect, (int, int, int, int, const char *, int)) \
    X(int, StringWidth, (const char *)) \
    X(void, SetWeakTimer, (const char *, void (*)(void), int)) \
    X(int, GetBatteryPower, (void)) \
    X(int, IsCharging, (void)) \
    X(void, BanSleep, (int)) \
    X(void, SetAutoPowerOff, (int)) \
    X(int, QueryNetwork, (void)) \
    X(int, NetConnect, (const char *)) \
    X(int, GetCurrentTask, (void)) \
    X(icanvas *, GetTaskFramebuffer, (int))

#define DECLARE(ret, name, args) static ret (*name) args;
INKVIEW(DECLARE)
#undef DECLARE

/* Returns 0 when the library and everything used of it are there. */
static int inkview_load(void)
{
    void *library = dlopen("libinkview.so", RTLD_NOW | RTLD_GLOBAL);
    if (!library) {
        fprintf(stderr, "StatHub: %s\n", dlerror());
        return -1;
    }
#define RESOLVE(ret, name, args) \
    if (!(*(void **)&name = dlsym(library, #name))) { \
        fprintf(stderr, "StatHub: no %s\n", #name); \
        return -1; \
    }
    INKVIEW(RESOLVE)
#undef RESOLVE
    return 0;
}

#endif
