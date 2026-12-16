// Twin Tides. Touch the chart to steer or use the D-pad and Circle Pad.
#include "runtime.h"
#include <3ds/types.h>
#include <3ds/services/hid.h>
#include <stdlib.h>

typedef uint16_t Pixel;
typedef struct { uint16_t x, y, night, tag; } Boat;
static Boat boat = {160, 122, 0, 0x5454};
static Pixel *lcd;
static int width;
static unsigned frame;
const char save_path[] = "/twin-tides.sav";

static int clamp(int value, int lo, int hi) {
    return value < lo ? lo : value > hi ? hi : value;
}

static void rect(int x, int y, int w, int h, Pixel color) {
    int bottom = clamp(y + h, 0, 240), right = clamp(x + w, 0, width);
    y = clamp(y, 0, 240);
    for (int i = clamp(x, 0, width); i < right; i++)
        for (int j = y; j < bottom; j++) lcd[lcd_index(i, j)] = color;
}

static void disk(int x, int y, int radius, Pixel color) {
    for (int i = -radius; i <= radius; i++)
        for (int j = -radius; j <= radius; j++)
            if (i*i + j*j <= radius*radius) rect(x+i, y+j, 1, 1, color);
}

// Uppercase 3 by 5 bitmap font.
static void label(int x, int y, const char *text, int scale, Pixel ink) {
    static const uint16_t letters[] = {
        0x2bed,0x6bae,0x3923,0x6b6e,0x79e7,0x79e4,0x39ab,0x5bed,0x7497,
        0x124a,0x5bad,0x4927,0x5fed,0x5fed,0x2b6a,0x6ba4,0x2b7b,0x6bad,
        0x388e,0x7492,0x5b6f,0x5b6a,0x5bfd,0x5aad,0x5a92,0x72a7
    };
    for (; *text; text++, x += scale * 4) {
        if (*text < 'A' || *text > 'Z') continue;
        uint16_t code = letters[*text - 'A'];
        for (int i = 0; i < 15; i++)
            if (code & (0x4000 >> i))
                rect(x + i%3*scale, y + i/3*scale, scale, scale, ink);
    }
}

static void coast(void) {
    int dark = boat.night;
    rect(0, 0, 400, 114, dark ? 0x1170 : 0x561e);
    rect(0, 73, 400, 41, dark ? 0x4256 : 0x869f);
    rect(0, 97, 400, 17, dark ? 0x735a : 0xb77f);
    disk(304, 52, 26, dark ? 0xefff : 0xff06);
    if (dark) {
        disk(294, 43, 21, 0x1170);
        for (int i = 0; i < 32; i++) rect(i*61%400, 8 + i*41%60, 2, 2, 0xfffd);
    } else {
        for (int i = 0; i < 4; i++) {
            int x = (frame/5 + i*143) % 520 - 68, y = 32 + i%2*29;
            disk(x, y, 11, 0xffff);
            disk(x+13, y-4, 15, 0xffff);
            disk(x+28, y, 10, 0xffff);
            rect(x-9, y, 48, 11, 0xffff);
        }
    }
    for (int i = 0; i < 7; i++) {
        disk(14+i*25, 124, 57-i*6, dark ? 0x1270 : 0x2d55);
        disk(399-i*16, 129, 49-i*5, dark ? 0x11cd : 0x1c52);
    }
    rect(0, 114, 400, 126, dark ? 0x096d : 0x0c77);
    rect(0, 114, 400, 27, dark ? 0x1a50 : 0x1558);
    unsigned seed = 23;
    for (int i = 0; i < 95; i++) {
        seed = seed * 1664525 + 1013904223;
        int x = (int)(((seed >> 16) + frame/(i%4 + 2)) % 410) - 10;
        int y = 116 + (seed & 0xffff)%124;
        rect(x, y, 5 + i%11, 2, abs(x-304) < 31 ? 0xff78 : dark ? 0x226f : 0x3619);
    }
    int x = 31 + (boat.x-16)*337/287;
    int y = 143 + (boat.y-36)*74/164 + (int)(frame/18%2);
    rect(x-29, y+1, 58, 4, dark ? 0x092b : 0x0292);
    rect(x-1, y-59, 3, 53, 0x116d);
    for (int i = 0; i < 41; i++) {
        int w = i*3/5;
        rect(x-3-w, y-53+i, w, 1, 0xffff);
        rect(x+4, y-53+i, w*4/5, 1, 0xff2a);
    }
    for (int i = 0; i < 10; i++) rect(x-30+i, y-9+i, 60-2*i, 1, i < 3 ? 0xffff : 0xfaa9);
    rect(x-1, y-59, 14, 6, 0xfa89);
}

static void chart(const char *title, const char *message) {
    rect(0, 0, 320, 240, 0x092a);
    label(14, 10, title, 3, 0xffff);
    label(183, 13, message, 2, 0x6ff8);
    rect(8, 30, 304, 178, 0x1310);
    for (int x = 16; x < 312; x += 24) rect(x, 30, 1, 178, 0x1bb2);
    for (int y = 42; y < 208; y += 24) rect(8, y, 304, 1, 0x1bb2);
    for (int i = 0; i < 5; i++) {
        disk(31 + 14*i, 55, 17-i*2, 0x4eb4);
        disk(286 - 12*i, 184, 16-i*2, 0x4eb4);
    }
    rect(boat.x, 30, 1, 178, 0x771a);
    rect(8, boat.y, 304, 1, 0x771a);
    disk(boat.x, boat.y, 8, 0xffff);
    disk(boat.x, boat.y, 6, 0xfaa9);
    rect(6, 212, 70, 24, 0x21ee);
    rect(80, 212, 63, 24, 0x21ee);
    rect(147, 212, 67, 24, 0x21ee);
    rect(218, 212, 96, 24, 0x21ee);
    label(12, 219, "A LIGHT", 2, 0xff2a);
    label(88, 219, "X SAVE", 2, 0xfffe);
    label(154, 219, "Y LOAD", 2, 0xfffe);
    label(227, 219, "START QUIT", 2, 0xfffe);
}

int play(Pixel *top, Pixel *bottom, uint32_t held, int tx, int ty) {
    static char title[13] = "NO SCENE";
    static const char *message;
    static unsigned previous, timer;
    if (!message) {
        int size;
        char *text = asset_load(&size);
        if (text) {
            int i = 0;
            while (i < size && i < 12 && text[i] != '\n') { title[i] = text[i]; i++; }
            title[i] = 0;
            free(text);
        }
        message = "TOUCH TO SAIL";
    }
    if (ty >= 212 && ty < 236 && tx >= 6 && tx < 314) {
        if (tx < 76) held |= KEY_A;
        if (tx >= 80 && tx < 143) held |= KEY_X;
        if (tx >= 147 && tx < 214) held |= KEY_Y;
        if (tx >= 218) held |= KEY_START;
    }
    unsigned press = held & ~previous;
    previous = held;
    if (press & KEY_START) return 1;
    if (press & KEY_A) boat.night ^= 1;
    int move_x = !!(held & KEY_DRIGHT) - !!(held & KEY_DLEFT);
    int move_y = !!(held & KEY_DDOWN) - !!(held & KEY_DUP);
    int chart_touch = tx >= 8 && tx < 312 && ty >= 30 && ty < 208;
    boat.x = clamp(chart_touch ? tx : boat.x + 2*move_x, 16, 303);
    boat.y = clamp(chart_touch ? ty : boat.y + 2*move_y, 36, 200);
    if (press & KEY_X) {
        message = save_data(&boat, sizeof boat, 1) ? "SAVED" : "SAVE ERROR";
        timer = 90;
    }
    if (press & KEY_Y) {
        Boat saved;
        if (save_data(&saved, sizeof saved, 0) && saved.tag == boat.tag && saved.night <= 1 &&
                saved.x >= 16 && saved.x <= 303 && saved.y >= 36 && saved.y <= 200) {
            boat = saved;
            message = "LOADED";
        } else {
            message = "NO SAVE";
        }
        timer = 90;
    }
    if (timer && !--timer) message = "TOUCH TO SAIL";
    lcd = top;
    width = 400;
    coast();
    lcd = bottom;
    width = 320;
    chart(title, message);
    frame++;
    return 0;
}
