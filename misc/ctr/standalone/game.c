/**************************************************************************/
/*  game.c                                                                */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

// Native standalone games use the existing dual_runtime initialization and both LCDs.
#include "runtime.h"
#include <3ds/services/fs.h>
#include <3ds/services/hid.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_MAPS 64
#define MAX_ITEMS 128
#define MAX_TRAINERS 512
#define MAX_SPECIES 512
#define MAX_MOVES 1024
#define MAX_EVENTS 256
#define TILE_W 32
#define TILE_H 24
#define MAGIC 0x3245544d
typedef uint16_t Pixel;
typedef const char *Text;
typedef struct {
	int16_t x, y, z;
	uint16_t u, v;
} Vertex;
typedef struct {
	Vertex vertices[3];
	uint16_t light;
} Face;
typedef struct {
	int w, h, count;
	const Pixel *pixels;
	const Face *faces;
} Art;
typedef struct {
	Text name;
	int power, accuracy, pp, special;
} Move;
typedef struct {
	uint32_t level, move;
} Technique;
typedef struct {
	Text name, types, ability;
	int art, hp, atk, def, spa, spd, speed, catch_rate, n;
	const Technique *learn;
} Species;
typedef struct {
	Text name, description;
	int effect, price, count;
} Item;
typedef struct {
	int id, level;
} Member;
typedef struct {
	Text name, before, after;
	int reward, n;
	Member party[6];
} Trainer;
enum { TALK,
	HEAL,
	PICKUP,
	WARP,
	TRAINER,
	SHOP,
	STORAGE };
typedef struct {
	int kind, x, y, ref, dx, dy, art, sx, sy, range;
	Text name, text;
} Event;
typedef struct {
	int id, weight, lo, hi;
} Encounter;
typedef struct {
	uint8_t ground, detail, wall, reserved;
} Cell;
typedef struct {
	Text name;
	int w, h, x, y, n, ne;
	const Cell *cells;
	Event events[MAX_EVENTS];
	const Encounter *wild;
} Map;
typedef struct {
	uint32_t magic, uid, project;
	int map, x, y, id, level, hp, coins, xp;
	int stock[MAX_ITEMS], seen[MAX_SPECIES], won[MAX_TRAINERS];
	uint32_t pickups[MAX_MAPS][MAX_EVENTS / 32];
	uint32_t check;
} Progress;
static Map maps[MAX_MAPS];
static Art art[256];
static Trainer trainers[MAX_TRAINERS];
static Move moves[MAX_MOVES];
static Species species[MAX_SPECIES];
static Item items[MAX_ITEMS];
static int art_count, num_maps, num_items, num_species, num_trainers, num_moves, home, player, cover;
static Text title, player_name, intro;
static Progress game;
static int failures;
static const uint8_t *cursor, *end_data;
static const void *take(size_t n) {
	if (failures || n > (size_t)(end_data - cursor)) {
		failures = 1;
		return NULL;
	}
	const void *start = cursor;
	cursor += n;
	return start;
}
static uint32_t word(void) {
	uint32_t value = 0;
	const void *p = take(4);
	if (p) {
		memcpy(&value, p, 4);
	}
	return value;
}
static int bounded(int low, int high) {
	int value = (int)word();
	if (value < low || value > high) {
		failures = 1;
		return low;
	}
	return value;
}
static Text text(void) {
	if (failures) {
		return "";
	}
	const uint8_t *stop = memchr(cursor, 0, end_data - cursor);
	if (!stop || stop - cursor > 2047) {
		failures = 1;
		return "";
	}
	Text str = take(((size_t)(stop - cursor) + 4) & ~(size_t)3);
	return str ? str : "";
}
static int read_all(Handle h, uint32_t offset, void *buf, uint32_t size) {
	while (size) {
		uint32_t n = size > 0x40000 ? 0x40000 : size, got = 0;
		if (FSFILE_Read(h, &got, offset, buf, n) < 0 || got != n) {
			return 0;
		}
		size -= n;
		offset += n;
		buf = (uint8_t *)buf + n;
	}
	return 1;
}
static int open_world(void) {
	// makerom places the sole file at the level-3 data offset. Its file record
	// includes a 64-bit offset relative to that data, and a 64-bit length.
	Handle h;
	uint8_t path[12] = { 0 };
	if (FSUSER_OpenFileDirectly(&h, ARCHIVE_ROMFS, (FS_Path){ PATH_EMPTY, 1, "" }, (FS_Path){ PATH_BINARY, 12, path }, FS_OPEN_READ, 0) < 0) {
		return 0;
	}
	uint32_t header[10], record[6];
	int ok = read_all(h, 0, header, sizeof(header)) && header[0] == 40 && header[7] < 4096 && header[9] < 4096 &&
			read_all(h, header[7], record, sizeof(record)) && !record[2] && !record[3] && !record[5] &&
			record[4] > 32 && record[4] <= 12 * 1024 * 1024;
	if (ok) {
		void *data = malloc(record[4]);
		ok = data && read_all(h, header[9], data, record[4]);
		if (ok) {
			cursor = data;
			end_data = cursor + record[4];
		} else {
			free(data);
		}
	}
	FSFILE_Close(h);
	return ok;
}
static int in_map(int id, int x, int y) {
	return id >= 0 && id < num_maps && x >= 0 && y >= 0 && x < maps[id].w && y < maps[id].h;
}
static const Cell *cell(const Map *m, int x, int y) {
	return m->cells + y * m->w + x;
}
static int load_world(void) {
	if (!open_world() || word() != MAGIC) {
		return 0;
	}
	game.magic = MAGIC;
	game.uid = bounded(0xe0000, 0xeffff);
	game.project = word();
	title = text();
	player_name = text();
	intro = text();
	art_count = bounded(11, 255);
	for (int i = 1; i <= art_count && !failures; i++) {
		Art *a = art + i;
		a->w = bounded(1, 512);
		a->h = bounded(1, 512);
		a->count = bounded(0, 8192);
		a->pixels = take((a->w * a->h * 2 + 3) & ~3);
		a->faces = take(a->count * sizeof(Face));
	}
	player = bounded(0, art_count);
	cover = bounded(0, art_count);
	game.coins = bounded(0, 9999999);
	game.id = bounded(0, MAX_SPECIES - 1);
	home = bounded(0, MAX_MAPS - 1);
	num_moves = bounded(1, MAX_MOVES);
	for (int i = 0; i < num_moves; i++) {
		Move *m = moves + i;
		m->name = text();
		m->power = bounded(0, 999);
		m->accuracy = bounded(1, 100);
		m->pp = bounded(1, 100);
		m->special = bounded(0, 1);
	}
	num_species = bounded(1, MAX_SPECIES);
	if (game.id >= num_species) {
		return 0;
	}
	for (int i = 0; i < num_species && !failures; i++) {
		Species *s = species + i;
		s->name = text();
		s->types = text();
		s->ability = text();
		s->art = bounded(0, art_count);
		s->hp = bounded(1, 255);
		s->atk = bounded(1, 255);
		s->def = bounded(1, 255);
		s->spa = bounded(1, 255);
		s->spd = bounded(1, 255);
		s->speed = bounded(1, 255);
		s->catch_rate = bounded(1, 255);
		s->n = bounded(1, 64);
		s->learn = take(s->n * sizeof(Technique));
		if (!s->learn) {
			return 0;
		}
		for (int j = 0; j < s->n; j++) {
			if (s->learn[j].move >= (uint32_t)num_moves) {
				return 0;
			}
		}
	}
	num_items = bounded(1, MAX_ITEMS);
	for (int i = 0; i < num_items; i++) {
		Item *item = items + i;
		item->name = text();
		item->description = text();
		item->effect = bounded(0, 2);
		item->price = bounded(0, 999999);
		game.stock[i] = item->count = bounded(0, 9999);
	}
	num_trainers = bounded(1, MAX_TRAINERS);
	for (int i = 0; i < num_trainers; i++) {
		Trainer *t = trainers + i;
		t->name = text();
		t->before = text();
		t->after = text();
		t->reward = bounded(0, 999999);
		t->n = bounded(1, 6);
		for (int j = 0; j < t->n; j++) {
			t->party[j].id = bounded(0, num_species - 1);
			t->party[j].level = bounded(1, 100);
		}
	}
	num_maps = bounded(1, MAX_MAPS);
	if (home >= num_maps) {
		return 0;
	}
	for (int i = 0; i < num_maps && !failures; i++) {
		Map *m = maps + i;
		m->name = text();
		m->w = bounded(1, 256);
		m->h = bounded(1, 256);
		m->x = bounded(0, m->w - 1);
		m->y = bounded(0, m->h - 1);
		m->cells = take(m->w * m->h * sizeof(Cell));
		if (!m->cells) {
			return 0;
		}
		for (int j = 0; j < m->w * m->h; j++) {
			const Cell *c = m->cells + j;
			if (c->ground < 1 || c->ground > 6 || c->detail > 11) {
				return 0;
			}
		}
		m->n = bounded(0, MAX_EVENTS);
		for (int j = 0; j < m->n; j++) {
			Event *v = m->events + j;
			v->kind = bounded(TALK, STORAGE);
			v->x = bounded(0, m->w - 1);
			v->y = bounded(0, m->h - 1);
			v->ref = bounded(0, MAX_TRAINERS - 1);
			v->dx = bounded(0, 999999);
			v->dy = bounded(0, 255);
			v->art = bounded(0, art_count);
			v->sx = bounded(-1, 1);
			v->sy = bounded(-1, 1);
			v->range = bounded(0, 256);
			v->name = text();
			v->text = text();
			if ((v->kind == TRAINER && v->ref >= num_trainers) || (v->kind == PICKUP && v->ref >= num_items)) {
				return 0;
			}
		}
		m->ne = bounded(0, 128);
		m->wild = take(m->ne * sizeof(Encounter));
		if (!m->wild) {
			return 0;
		}
		for (int j = 0; j < m->ne; j++) {
			const Encounter *e = m->wild + j;
			if (e->id < 0 || e->id >= num_species || e->weight < 1 || e->weight > 9999 || e->lo < 1 || e->hi > 100 || e->hi < e->lo) {
				return 0;
			}
		}
	}
	if (failures || cursor != end_data) {
		return 0;
	}
	for (int i = 0; i < num_maps; i++) {
		for (int j = 0; j < maps[i].n; j++) {
			Event *v = maps[i].events + j;
			if (v->kind == WARP && (!in_map(v->ref, v->dx, v->dy) || cell(maps + v->ref, v->dx, v->dy)->wall)) {
				return 0;
			}
		}
	}
	game.map = home;
	game.x = maps[home].x;
	game.y = maps[home].y;
	game.level = game.seen[game.id] = 5;
	return 1;
}

static int max_hp(int who, int level) {
	return 12 + (species[who].hp + 50) * level / 50;
}
static uint32_t checksum(const Progress *p) {
	uint32_t sum = 2166136261u;
	const uint8_t *b = (const uint8_t *)p;
	for (unsigned i = 0; i < sizeof(*p) - 4; i++) {
		sum = (sum ^ b[i]) * 16777619u;
	}
	return sum;
}
static int persist(int write) {
	// Names are derived only from internal numeric IDs, never from a supplied path.
	char path[48];
	snprintf(path, sizeof path, "/mte-%05lx-%08lx.save", (unsigned long)game.uid, (unsigned long)game.project);
	Handle h;
	if (FSUSER_OpenFileDirectly(&h, ARCHIVE_SDMC, (FS_Path){ PATH_EMPTY, 1, "" }, (FS_Path){ PATH_ASCII, strlen(path) + 1, path },
				write ? FS_OPEN_CREATE | FS_OPEN_WRITE : FS_OPEN_READ, 0) < 0) {
		return 0;
	}
	Progress temp;
	uint32_t done = 0;
	int ok;
	if (write) {
		game.check = checksum(&game);
		ok = FSFILE_Write(h, &done, 0, &game, sizeof game, FS_WRITE_FLUSH) >= 0 && done == sizeof game;
	} else {
		ok = read_all(h, 0, &temp, sizeof temp) && temp.magic == MAGIC && temp.project == game.project && temp.uid == game.uid &&
				temp.check == checksum(&temp) && in_map(temp.map, temp.x, temp.y) && !cell(maps + temp.map, temp.x, temp.y)->wall &&
				temp.id >= 0 && temp.id < num_species && temp.level > 0 && temp.level <= 100 && temp.hp > 0 && temp.hp <= max_hp(temp.id, temp.level);
		if (ok) {
			game = temp;
		}
	}
	FSFILE_Close(h);
	return ok;
}

#define RGB(x) ((((x) >> 8) & 0xf800) | (((x) >> 5) & 0x7e0) | (((x) >> 3) & 31))
#define INK RGB(0x143248)
#define NIGHT RGB(0x0d263a)
#define WHITE RGB(0xf6faef)
#define MINT RGB(0x75e2b9)
#define CYAN RGB(0x8dcbd8)
#define GOLD RGB(0xffd37b)
#define PEACH RGB(0xf78a62)
static Pixel *top, *bottom;
static int frame;
static inline int min2(int a, int b) {
	return a < b ? a : b;
}
static inline int max2(int a, int b) {
	return a > b ? a : b;
}
static inline int bound(int x, int a, int b) {
	return min2(b, max2(a, x));
}
static void rect(Pixel *dst, int x, int y, int w, int h, Pixel c) {
	int r = min2(dst == top ? 400 : 320, x + w), b = min2(240, y + h);
	y = max2(0, y);
	for (int i = max2(x, 0); i < r; i++) {
		for (int j = y; j < b; j++) {
			dst[lcd_index(i, j)] = c;
		}
	}
}
static void panel(Pixel *dst, int x, int y, int w, int h, Pixel c) {
	rect(dst, x + 3, y, w - 6, h, c);
	rect(dst, x, y + 3, w, h - 6, c);
	rect(dst, x + 1, y + 1, w - 2, h - 2, c);
}
static void oval(Pixel *dst, int x, int y, int w, int h, Pixel c) {
	for (int i = -h; i <= h; i++) {
		int span = (int)(w * sqrtf(1.f - (float)(i * i) / (h * h)));
		rect(dst, x - span, y + i, 2 * span + 1, 1, c);
	}
}
// Each glyph is five vertical strokes, least significant pixel at the top.
static const uint8_t glyphs[][5] = {
	{ 0 }, { 0, 0, 95, 0, 0 }, { 0, 7, 0, 7, 0 }, { 20, 127, 20, 127, 20 }, { 36, 42, 127, 42, 18 }, { 35, 19, 8, 100, 98 }, { 54, 73, 85, 34, 80 }, { 0, 0, 7, 0, 0 },
	{ 0, 28, 34, 65, 0 }, { 0, 65, 34, 28, 0 }, { 20, 8, 62, 8, 20 }, { 8, 8, 62, 8, 8 }, { 0, 64, 48, 0, 0 }, { 8, 8, 8, 8, 8 }, { 0, 96, 96, 0, 0 }, { 32, 16, 8, 4, 2 },
	{ 62, 81, 73, 69, 62 }, { 0, 66, 127, 64, 0 }, { 98, 81, 73, 73, 70 }, { 34, 65, 73, 73, 54 }, { 24, 20, 18, 127, 16 }, { 39, 69, 69, 69, 57 }, { 60, 74, 73, 73, 49 }, { 1, 113, 9, 5, 3 },
	{ 54, 73, 73, 73, 54 }, { 70, 73, 73, 41, 30 }, { 0, 54, 54, 0, 0 }, { 0, 86, 54, 0, 0 }, { 8, 20, 34, 65, 0 }, { 20, 20, 20, 20, 20 }, { 0, 65, 34, 20, 8 }, { 2, 1, 81, 9, 6 },
	{ 62, 65, 93, 85, 30 }, { 126, 9, 9, 9, 126 }, { 127, 73, 73, 73, 54 }, { 62, 65, 65, 65, 34 }, { 127, 65, 65, 34, 28 }, { 127, 73, 73, 73, 65 }, { 127, 9, 9, 9, 1 }, { 62, 65, 73, 73, 122 },
	{ 127, 8, 8, 8, 127 }, { 0, 65, 127, 65, 0 }, { 32, 64, 65, 63, 1 }, { 127, 8, 20, 34, 65 }, { 127, 64, 64, 64, 64 }, { 127, 2, 12, 2, 127 }, { 127, 4, 8, 16, 127 }, { 62, 65, 65, 65, 62 },
	{ 127, 9, 9, 9, 6 }, { 62, 65, 81, 33, 94 }, { 127, 9, 25, 41, 70 }, { 38, 73, 73, 73, 50 }, { 1, 1, 127, 1, 1 }, { 63, 64, 64, 64, 63 }, { 31, 32, 64, 32, 31 }, { 127, 32, 24, 32, 127 },
	{ 99, 20, 8, 20, 99 }, { 7, 8, 112, 8, 7 }, { 97, 81, 73, 69, 67 }, { 0, 127, 65, 65, 0 }, { 2, 4, 8, 16, 32 }, { 0, 65, 65, 127, 0 }, { 4, 2, 1, 2, 4 }, { 64, 64, 64, 64, 64 },
	{ 0, 1, 2, 4, 0 }, { 32, 84, 84, 84, 120 }, { 127, 68, 68, 68, 56 }, { 56, 68, 68, 68, 40 }, { 56, 68, 68, 68, 127 }, { 56, 84, 84, 84, 24 }, { 8, 126, 9, 1, 2 }, { 12, 82, 82, 82, 62 },
	{ 127, 8, 4, 4, 120 }, { 0, 68, 125, 64, 0 }, { 32, 64, 68, 61, 0 }, { 127, 16, 40, 68, 0 }, { 0, 65, 127, 64, 0 }, { 124, 4, 24, 4, 120 }, { 124, 8, 4, 4, 120 }, { 56, 68, 68, 68, 56 },
	{ 124, 20, 20, 20, 8 }, { 8, 20, 20, 20, 124 }, { 124, 8, 4, 4, 8 }, { 72, 84, 84, 84, 36 }, { 4, 63, 68, 64, 32 }, { 60, 64, 64, 32, 124 }, { 28, 32, 64, 32, 28 }, { 60, 64, 48, 64, 60 },
	{ 68, 40, 16, 40, 68 }, { 12, 80, 80, 80, 60 }, { 68, 100, 84, 76, 68 }, { 8, 54, 65, 0, 0 }, { 0, 0, 127, 0, 0 }, { 0, 65, 54, 8, 0 }, { 8, 4, 8, 16, 8 }
};
static void label(Pixel *dst, int x, int y, Text str, int size, Pixel c, int limit) {
	if (!str) {
		return;
	}
	for (int i = 0; *str && i < limit; str++) {
		unsigned char ch = *str;
		if ((ch & 192) == 128) {
			continue;
		}
		if (ch < 32 || ch > 126) {
			ch = '?';
		}
		for (int a = 0; a < 5; a++) {
			for (int b = 0; b < 7; b++) {
				if (glyphs[ch - 32][a] & (1 << b)) {
					rect(dst, x + a * size, y + b * size, size, size, c);
				}
			}
		}
		x += 6 * size;
		i++;
	}
}
static void center(Pixel *dst, int x, int y, Text str, int size, Pixel c, int limit) {
	label(dst, x - 3 * size * min2(strlen(str), limit), y, str, size, c, limit);
}
static void blit(Pixel *dst, int id, int x, int y, int w, int h) {
	const Art *a = art + id;
	if (!id || w <= 0 || h <= 0) {
		return;
	}
	int x0 = max2(0, -x), x1 = min2(w, (dst == top ? 400 : 320) - x);
	int y0 = max2(0, -y), y1 = min2(h, 240 - y);
	int du = (a->w << 16) / w, dv = (a->h << 16) / h;
	for (int i = x0; i < x1; i++) {
		int u = (i * du) >> 16;
		for (int j = y0; j < y1; j++) {
			Pixel p = a->pixels[((j * dv) >> 16) * a->w + u];
			if (p) {
				dst[lcd_index(x + i, y + j)] = p;
			}
		}
	}
}
static float depth[400 * 240];
static void rasterize(Pixel *dst, int id, int x, int y, int scale, int dir) {
	if (!id) {
		return;
	}
	const Art *a = art + id;
	if (!a->count) {
		int w = scale * a->w / max2(a->w, a->h), h = scale * a->h / max2(a->w, a->h);
		blit(dst, id, x - w / 2, y - h, w, h);
		return;
	}
	// Orthographic camera, textured triangles and an independent local depth test.
	int wide = dst == bottom ? 320 : 400;
	int x0 = max2(0, x - scale), x1 = min2(wide, x + scale + 1);
	int y0 = max2(0, y - scale * 2), y1 = min2(240, y + scale);
	if (x1 <= x0 || y1 <= y0) {
		return;
	}
	for (int py = y0; py < y1; py++) {
		for (int px = x0; px < x1; px++) {
			depth[py * 400 + px] = -9999;
		}
	}
	float f = scale / 1024.f;
	for (int i = 0; i < a->count; i++) {
		const Face *face = a->faces + i;
		float xx[3], yy[3], zz[3];
		const Vertex *v = face->vertices;
		for (int j = 0; j < 3; j++) {
			float X = v[j].x * f, Y = v[j].y * f, Z = v[j].z * f;
			for (int k = 0; k < dir; k++) {
				float t = X;
				X = Z;
				Z = -t;
			}
			xx[j] = x + X;
			yy[j] = y + Z * .6f - Y * .8f;
			zz[j] = Z * .8f + Y * .6f;
		}
		float ax = xx[1] - xx[0], ay = yy[1] - yy[0], bx = xx[2] - xx[0], by = yy[2] - yy[0];
		float det = ax * by - ay * bx;
		if (fabsf(det) < .001f) {
			continue;
		}
		float inv = 1 / det;
		int left = x1, right = x0, up = y1, down = y0;
		for (int j = 0; j < 3; j++) {
			left = min2(left, (int)xx[j]);
			right = max2(right, (int)xx[j]);
			up = min2(up, (int)yy[j]);
			down = max2(down, (int)yy[j]);
		}
		for (int py = max2(up, y0); py <= min2(down, y1 - 1); py++) {
			for (int px = max2(left, x0); px <= min2(right, x1 - 1); px++) {
				float dx = px + .5f - xx[0], dy = py + .5f - yy[0];
				float b = (dx * by - dy * bx) * inv, c = (dy * ax - dx * ay) * inv, l = 1.f - b - c;
				if (b < -.0001f || c < -.0001f || l < -.0001f) {
					continue;
				}
				float height = zz[0] * l + zz[1] * b + zz[2] * c;
				if (height < depth[py * 400 + px]) {
					continue;
				}
				int u = bound((int)(v[0].u * l + v[1].u * b + v[2].u * c + .5f), 0, a->w - 1);
				int t = bound((int)(v[0].v * l + v[1].v * b + v[2].v * c + .5f), 0, a->h - 1);
				int pixel = a->pixels[t * a->w + u], light = min2(face->light, 256);
				if (!pixel) {
					continue;
				}
				depth[py * 400 + px] = height;
				dst[lcd_index(px, py)] = (((pixel & 0xf800) * light >> 8) & 0xf800) | (((pixel & 0x7e0) * light >> 8) & 0x7e0) | ((pixel & 31) * light >> 8);
			}
		}
	}
}
// With a fixed camera and static meshes, a pose only needs to be rasterized
// once. Bound cache memory independently of the number of species in a game.
typedef struct {
	int id, scale, dir;
	Pixel pixels[124 * 180];
} Pose;
static Pose poses[16];
static Pixel scratch[400 * 240];
static unsigned next_pose;
static void model(Pixel *dst, int id, int x, int y, int scale, int dir) {
	if (!art[id].count || scale > 118) {
		rasterize(dst, id, x, y, scale, dir);
		return;
	}
	int pivot = scale / 2 + 2, base = scale * 11 / 10 + 2, w = 2 * pivot + 1, h = base + scale * 3 / 10 + 3;
	Pose *pose = NULL;
	for (int n = 0; n < 16; n++) {
		if (poses[n].id == id && poses[n].scale == scale && poses[n].dir == dir) {
			pose = poses + n;
			break;
		}
	}
	if (!pose) {
		pose = poses + (next_pose++ % 16);
		pose->id = id;
		pose->scale = scale;
		pose->dir = dir;
		memset(scratch, 0, w * 240 * sizeof(Pixel));
		rasterize(scratch, id, pivot, base, scale, dir);
		for (int i = 0; i < w; i++) {
			for (int j = 0; j < h; j++) {
				pose->pixels[i * h + j] = scratch[lcd_index(i, j)];
			}
		}
	}
	x -= pivot;
	y -= base;
	int right = min2(w, (dst == top ? 400 : 320) - x), end = min2(h, 240 - y);
	for (int i = max2(0, -x); i < right; i++) {
		for (int j = max2(0, -y); j < end; j++) {
			Pixel color = pose->pixels[i * h + j];
			if (color) {
				dst[lcd_index(x + i, y + j)] = color;
			}
		}
	}
}
static void actor(int id, int x, int y, int direction, int hero, int walk) {
	oval(top, x, y, 11, 4, RGB(0x52845d));
	if (id) {
		model(top, id, x, y - (walk ? 2 : 0), 42, direction);
		return;
	}
	Pixel coat = hero ? RGB(0x14678a) : RGB(0xb65350);
	Pixel hair = RGB(0x503739), face = RGB(0xffc997);
	int step = walk ? 2 : 0;
	rect(top, x - 6, y - 10, 5, 10 - step, INK);
	rect(top, x + 1, y - 10, 5, 9 + step, INK);
	y -= step;
	panel(top, x - 8, y - 21, 16, 13, coat);
	rect(top, x - 10, y - 17, 3, 7, face);
	rect(top, x + 7, y - 17, 3, 7, face);
	rect(top, x - 6, y - 20, 12, 3, GOLD);
	oval(top, x, y - 26, 10, 9, hair);
	if (direction != 2) {
		int shift = direction == 1 ? 3 : (direction == 3 ? -3 : 0);
		oval(top, x + shift, y - 24, 8, 6, face);
		rect(top, x + shift - 4, y - 25, 2, 3, INK);
		rect(top, x + shift + 3, y - 25, 2, 3, INK);
	}
	if (hero) {
		oval(top, x, y - 32, 10, 6, RGB(0xf8b649));
		panel(top, x - 12, y - 32, 24, 4, PEACH);
		rect(top, x - 4, y - 36, 8, 3, WHITE);
	}
}
static void creature(Pixel *dst, int id, int x, int y, int size) {
	if (species[id].art) {
		model(dst, species[id].art, x, y, size, 0);
		return;
	}
	int u = max2(1, size / 16);
	Pixel fill = id % 2 ? MINT : RGB(0x78b9f4);
	oval(dst, x - 4 * u, y - 9 * u, 2 * u, 4 * u, fill);
	oval(dst, x + 4 * u, y - 9 * u, 2 * u, 4 * u, fill);
	oval(dst, x, y - 5 * u, 6 * u, 5 * u, fill);
	oval(dst, x, y - 3 * u, 4 * u, 2 * u, WHITE);
	for (int k = -1; k < 2; k += 2) {
		oval(dst, x + k * 3 * u, y - 6 * u, u, 2 * u, INK);
		rect(dst, x + k * 3 * u, y - 7 * u, u, u, WHITE);
		oval(dst, x + k * 3 * u, y, u * 2, u, fill);
	}
}

enum { TITLE,
	FIELD,
	MESSAGE,
	BATTLE,
	BAG,
	MARKET,
	BOX,
	PARTY };
static int mode = TITLE, follow = FIELD, choice, face, step, stepx, stepy;
static int foe, foe_level, foe_hp, trainer_id = -1, party_index, move_index;
static uint32_t prior, rng = 1453;
static char note[2048], heading[128], feedback[100];
static int page;
static int roll(int limit) {
	rng = rng * 1664525u + 1013904223u;
	return (int)((rng >> 8) % (uint32_t)limit);
}
static void say(Text who, Text line, int next) {
	snprintf(heading, sizeof heading, "%s", who);
	snprintf(note, sizeof note, "%s", line);
	page = 0;
	mode = MESSAGE;
	follow = next;
}
static void feedback_line(Text line) {
	snprintf(feedback, sizeof feedback, "%s", line);
}
static int first_item(int effect) {
	for (int i = 0; i < num_items; i++) {
		if (items[i].effect == effect && game.stock[i]) {
			return i;
		}
	}
	return -1;
}
static int picked(int i) {
	return (game.pickups[game.map][i / 32] >> (i % 32)) & 1;
}
static int can_walk(int x, int y) {
	if (!in_map(game.map, x, y)) {
		return 0;
	}
	const Map *m = maps + game.map;
	if (cell(m, x, y)->wall) {
		return 0;
	}
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		if (v->x == x && v->y == y && v->kind != WARP && !(v->kind == PICKUP && picked(j))) {
			return 0;
		}
	}
	return 1;
}
static int usable(int id, int level) {
	int n = 0;
	for (int i = 0; i < species[id].n; i++) {
		if (species[id].learn[i].level <= (uint32_t)level) {
			n++;
		}
	}
	return max2(1, n);
}
static int move_for(int id, int level, int i) {
	int n = usable(id, level);
	return species[id].learn[max2(0, n - 4) + i % min2(n, 4)].move;
}
static void challenge(int idx, int level) {
	foe = idx;
	foe_level = level;
	foe_hp = max_hp(idx, level);
	mode = BATTLE;
	move_index = 0;
	feedback_line("Choose a move.");
}
static void next_trainer(void) {
	Member m = trainers[trainer_id].party[party_index];
	challenge(m.id, m.level);
}
static void start_trainer(int idx) {
	if (game.won[idx]) {
		say(trainers[idx].name, trainers[idx].after, FIELD);
		return;
	}
	trainer_id = idx;
	party_index = 0;
	next_trainer();
	say(trainers[idx].name, trainers[idx].before, BATTLE);
}
static void interact(void) {
	const Map *m = maps + game.map;
	int best = -1, distance = 999;
	const int dx[] = { 0, 1, 0, -1 }, dy[] = { 1, 0, -1, 0 };
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		if (v->kind == WARP || (v->kind == PICKUP && picked(j))) {
			continue;
		}
		int x = v->x - game.x, y = v->y - game.y;
		int d = x * x + y * y;
		if (d > 2) {
			continue;
		}
		if (x == dx[face] && y == dy[face]) {
			d = -1;
		}
		if (d < distance) {
			best = j;
			distance = d;
		}
	}
	if (best < 0) {
		say(m->name, "Move beside a character or an object to interact.", FIELD);
		return;
	}
	const Event *v = m->events + best;
	char line[124];
	switch (v->kind) {
		case TALK:
			say(v->name, v->text, FIELD);
			break;
		case TRAINER:
			start_trainer(v->ref);
			break;
		case HEAL:
			game.hp = max_hp(game.id, game.level);
			say(v->name, v->text, FIELD);
			break;
		case PICKUP:
			game.pickups[game.map][best / 32] |= 1u << (best % 32);
			game.stock[v->ref] = min2(9999, game.stock[v->ref] + v->dx);
			snprintf(line, sizeof line, "Received %d x %s.", v->dx, items[v->ref].name);
			say(player_name, line, FIELD);
			break;
		case SHOP:
			choice = 0;
			mode = MARKET;
			break;
		case STORAGE:
			choice = game.id;
			mode = BOX;
			break;
		default:
			break;
	}
}
static void arrive(void) {
	const Map *m = maps + game.map;
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		int x = game.x - v->x, y = game.y - v->y;
		if (!x && !y && v->kind == WARP) {
			game.map = v->ref;
			game.x = v->dx;
			game.y = v->dy;
			step = 0;
			return;
		}
		if (v->kind == TRAINER && !game.won[v->ref] && v->range) {
			int d = x * v->sx + y * v->sy;
			if (d > 0 && d <= v->range && x == v->sx * d && y == v->sy * d) {
				start_trainer(v->ref);
				return;
			}
		}
	}
	if (m->ne && cell(m, game.x, game.y)->detail == 11 && roll(5) == 0) {
		int total = 0;
		for (int i = 0; i < m->ne; i++) {
			total += m->wild[i].weight;
		}
		int value = roll(total);
		for (int i = 0; i < m->ne; i++) {
			const Encounter *w = m->wild + i;
			value -= w->weight;
			if (value < 0) {
				trainer_id = -1;
				challenge(w->id, w->lo + roll(w->hi - w->lo + 1));
				return;
			}
		}
	}
}
static int damage(int a, int b, int level, const Move *m) {
	const Species *s = species + a, *t = species + b;
	int atk = m->special ? s->spa : s->atk, def = m->special ? t->spd : t->def;
	if (roll(100) >= m->accuracy) {
		return 0;
	}
	return 2 + ((level * 2 / 5 + 2) * m->power * atk / def) / 50;
}
static void fight(uint32_t pressed) {
	int count = min2(4, usable(game.id, game.level));
	if (pressed & KEY_LEFT) {
		move_index = (move_index + count - 1) % count;
	}
	if (pressed & KEY_RIGHT) {
		move_index = (move_index + 1) % count;
	}
	if (pressed & KEY_B) {
		if (trainer_id < 0) {
			mode = FIELD;
		} else {
			feedback_line("Finish the trainer battle first.");
		}
		return;
	}
	if (pressed & KEY_X) {
		int item = first_item(1);
		if (trainer_id >= 0 || item < 0) {
			feedback_line("No capture available.");
			return;
		}
		game.stock[item]--;
		int chance = species[foe].catch_rate * (3 * max_hp(foe, foe_level) - 2 * foe_hp) / (3 * max_hp(foe, foe_level));
		if (roll(256) < chance) {
			game.seen[foe] = max2(foe_level, game.seen[foe]);
			say(species[foe].name, "Joined your collection. Visit a storage terminal to switch partners.", FIELD);
			return;
		}
		feedback_line("It broke free!");
	} else if (pressed & KEY_Y) {
		int item = first_item(0);
		if (item < 0) {
			feedback_line("No healing items left.");
			return;
		}
		game.stock[item]--;
		game.hp = min2(game.hp + 20, max_hp(game.id, game.level));
		feedback_line("Restored health.");
	} else if (pressed & KEY_A) {
		const Move *move = moves + move_for(game.id, game.level, move_index);
		int hit = damage(game.id, foe, game.level, move);
		foe_hp = max2(0, foe_hp - hit);
		snprintf(feedback, sizeof feedback, "%s   -%d HP", move->name, hit);
		if (!foe_hp) {
			if (++game.xp >= 3 && game.level < 100) {
				game.xp = 0;
				game.seen[game.id] = ++game.level;
				game.hp = max_hp(game.id, game.level);
			}
			if (trainer_id >= 0) {
				if (++party_index < trainers[trainer_id].n) {
					next_trainer();
					return;
				}
				game.won[trainer_id] = 1;
				game.coins = min2(99999999, game.coins + trainers[trainer_id].reward);
				say(trainers[trainer_id].name, trainers[trainer_id].after, FIELD);
			} else {
				say(species[game.id].name, "You won the encounter!", FIELD);
			}
			return;
		}
	} else {
		return;
	}
	int index = move_for(foe, foe_level, roll(min2(4, usable(foe, foe_level))));
	game.hp -= damage(foe, game.id, foe_level, moves + index);
	if (game.hp <= 0) {
		game.map = home;
		game.x = maps[home].x;
		game.y = maps[home].y;
		game.hp = max_hp(game.id, game.level);
		say("Rested", "Your partner needed a rest. You returned home.", FIELD);
	}
}
static void choose_item(uint32_t pressed) {
	int n = mode == BOX ? num_species : num_items;
	if (pressed & KEY_B) {
		mode = FIELD;
		return;
	}
	if (pressed & KEY_UP) {
		choice = (choice + n - 1) % n;
	}
	if (pressed & KEY_DOWN) {
		choice = (choice + 1) % n;
	}
	if (!(pressed & KEY_A)) {
		return;
	}
	if (mode == BOX) {
		if (game.seen[choice]) {
			game.id = choice;
			game.level = game.seen[choice];
			game.hp = max_hp(game.id, game.level);
			game.xp = 0;
			say(species[choice].name, "Selected as your active partner.", FIELD);
		} else {
			say("Collection", "You have not caught this species yet.", BOX);
		}
	} else if (mode == MARKET) {
		if (game.coins >= items[choice].price && game.stock[choice] < 9999) {
			game.coins -= items[choice].price;
			game.stock[choice]++;
			say("Purchase", items[choice].name, MARKET);
		} else {
			say("Shop", "Check your funds and bag space.", MARKET);
		}
	} else if (game.stock[choice] && items[choice].effect != 1 && game.hp < max_hp(game.id, game.level)) {
		game.stock[choice]--;
		game.hp = min2(game.hp + (items[choice].effect ? 10 : 20), max_hp(game.id, game.level));
		say(items[choice].name, "Your partner recovered health.", FIELD);
	} else {
		say(items[choice].name, items[choice].description, BAG);
	}
}
static int line_end(int start, int length) {
	int end = start;
	while (note[end] && note[end] != '\n' && end - start < length) {
		end++;
	}
	if (end - start == length && note[end] && note[end] != ' ') {
		int pos = end;
		while (pos > start && note[pos] != ' ') {
			pos--;
		}
		if (pos > start) {
			end = pos;
		}
	}
	return end;
}
static int lines(int draw) {
	int p = page;
	for (int i = 0; i < 3 && note[p]; i++) {
		int end = line_end(p, 29);
		if (draw) {
			label(top, 18, 177 + i * 18, note + p, 2, INK, end - p);
		}
		p = end;
		if (note[p] == '\n' || note[p] == ' ') {
			p++;
		}
	}
	return p;
}
static void input(uint32_t held, int tx, int ty) {
	uint32_t down = held & ~prior;
	prior = held;
	if ((down & KEY_TOUCH) && tx >= 0 && ty >= 0) {
		if (mode == FIELD && ty >= 190) {
			down |= (uint32_t[]){ KEY_L, KEY_R, KEY_X, KEY_Y }[min2(tx / 80, 3)];
		} else if (mode == BATTLE && ty >= 190) {
			down |= (uint32_t[]){ KEY_A, KEY_X, KEY_Y, KEY_B }[min2(tx / 80, 3)];
		} else if (mode == TITLE && ty >= 165) {
			down |= tx < 160 ? KEY_A : KEY_Y;
		} else {
			down |= KEY_A;
		}
	}
	if (mode == MESSAGE) {
		if (down & (KEY_A | KEY_B)) {
			page = lines(0);
			if (!note[page]) {
				mode = follow;
			}
		}
		return;
	}
	if (mode == TITLE) {
		if (down & KEY_Y) {
			if (persist(0)) {
				mode = FIELD;
			} else {
				say("Continue", "No matching save was found for this project.", TITLE);
			}
		} else if (down & (KEY_A | KEY_START)) {
			if (*intro) {
				say(player_name, intro, FIELD);
			} else {
				mode = FIELD;
			}
		}
		return;
	}
	if (mode == BATTLE) {
		fight(down);
		return;
	}
	if (mode == PARTY) {
		if (down & (KEY_B | KEY_L | KEY_A)) {
			mode = FIELD;
		}
		return;
	}
	if (mode != FIELD) {
		choose_item(down);
		return;
	}
	if (step) {
		if (--step == 0) {
			arrive();
		}
		return;
	}
	if (down & KEY_X) {
		say("Save", persist(1) ? "Progress saved." : "Could not write the save.", FIELD);
		return;
	}
	if (down & KEY_Y) {
		say("Load", persist(0) ? "Progress restored." : "No matching save found.", FIELD);
		return;
	}
	if (down & KEY_L) {
		mode = PARTY;
		return;
	}
	if (down & KEY_R) {
		mode = BAG;
		choice = 0;
		return;
	}
	if (down & KEY_A) {
		interact();
		return;
	}
	int dx = !!(held & KEY_RIGHT) - !!(held & KEY_LEFT), dy = dx ? 0 : !!(held & KEY_DOWN) - !!(held & KEY_UP);
	if (!dx && !dy) {
		return;
	}
	face = dy > 0 ? 0 : dx > 0 ? 1
			: dy < 0		   ? 2
							   : 3;
	if (!can_walk(game.x + dx, game.y + dy)) {
		return;
	}
	stepx = dx;
	stepy = dy;
	game.x += dx;
	game.y += dy;
	step = 9;
}

static const Pixel colors[] = { NIGHT, RGB(0x87c873), RGB(0xffce86), RGB(0xf5dfa1), RGB(0xa1b5be), RGB(0x4dadd2), RGB(0xba7b4a) };
static void field(void) {
	const Map *m = maps + game.map;
	int rx = stepx * step * TILE_W / 9, ry = stepy * step * TILE_H / 9;
	rect(top, 0, 0, 400, 240, colors[5]);
	for (int y = game.y - 6; y <= game.y + 6; y++) {
		for (int x = game.x - 8; x <= game.x + 8; x++) {
			int px = 184 + (x - game.x) * TILE_W + rx, py = 111 + (y - game.y) * TILE_H + ry;
			if (px >= 400 || py >= 240 || px + TILE_W <= 0 || py + TILE_H <= 0) {
				continue;
			}
			const Cell *c = in_map(game.map, x, y) ? cell(m, x, y) : NULL;
			int ground = c ? c->ground : 5;
			blit(top, ground, px, py, TILE_W, TILE_H);
			if (ground == 5 && ((x * 19 + y * 17 + frame / 10) & 7) == 0) {
				rect(top, px + 10, py + 8, 8, 1, RGB(0xb3f2ef));
			}
			if (c && c->detail >= 10 && !art[c->detail].count) {
				blit(top, c->detail, px, py, TILE_W, TILE_H);
			}
		}
	}
	for (int y = game.y - 7; y <= game.y + 8; y++) {
		int py = 123 + (y - game.y) * TILE_H + ry;
		if (y < 0 || y >= m->h) {
			continue;
		}
		for (int x = max2(0, game.x - 8); x <= min2(m->w - 1, game.x + 8); x++) {
			const Cell *c = cell(m, x, y);
			int px = 200 + (x - game.x) * TILE_W + rx;
			if (c->detail >= 7 && c->detail <= 9) {
				int id = c->detail;
				int scale = id == 7 ? 52 : id == 8 ? 32
												   : (art[id].count ? 64 : 34);
				oval(top, px, py + 3, 14, 5, RGB(0x649760));
				model(top, id, px, py + 6, scale, 0);
			} else if (c->detail >= 10 && art[c->detail].count) {
				model(top, c->detail, px, py + 6, 19, 0);
			}
		}
		for (int j = 0; j < m->n; j++) {
			const Event *v = m->events + j;
			if (v->y != y || abs(v->x - game.x) > 8) {
				continue;
			}
			int px = 200 + (v->x - game.x) * TILE_W + rx;
			if (v->kind == WARP) {
				oval(top, px, py + 1, 11, 5, INK);
				oval(top, px, py + 1, 9, 3, MINT);
				rect(top, px - 1, py - 5 + frame / 20 % 2, 3, 7, WHITE);
			} else if (v->kind == PICKUP) {
				if (!picked(j)) {
					panel(top, px - 7, py - 12, 14, 13, INK);
					panel(top, px - 6, py - 11, 12, 10, GOLD);
					rect(top, px - 1, py - 11, 2, 10, WHITE);
				}
			} else {
				actor(v->art, px, py + 3, 0, 0, 0);
			}
		}
		if (y == game.y) {
			actor(player, 200, 126, face, 1, step > 2 && step < 7);
		}
	}
	if (mode == TITLE) {
		return;
	}
	int width = min2(320, (int)strlen(m->name) * 12 + 26);
	panel(top, 9, 9, width, 26, NIGHT);
	rect(top, 15, 15, 3, 14, MINT);
	label(top, 23, 15, m->name, 2, WHITE, 24);
}
static void meter(Pixel *dst, int x, int y, int w, int hp, int max) {
	rect(dst, x, y, w, 5, RGB(0x325265));
	rect(dst, x, y, w * hp / max, 5, hp * 3 < max ? PEACH : MINT);
}
static void button(int i, Text name, Pixel bg) {
	panel(bottom, 5 + i * 79, 194, 73, 38, bg);
	center(bottom, 41 + i * 79, 210, name, 1, bg == INK ? WHITE : NIGHT, 11);
}
static void nav(void) {
	const Map *m = maps + game.map;
	char s[64];
	rect(bottom, 0, 0, 320, 240, NIGHT);
	label(bottom, 12, 12, "FIELD GUIDE", 1, MINT, 20);
	snprintf(s, sizeof s, "%s   /   %d", player_name, game.coins);
	label(bottom, 155, 12, s, 1, WHITE, 26);
	panel(bottom, 7, 30, 149, 151, INK);
	int mag = bound(min2(132 / m->w, 115 / m->h), 1, 10);
	int mw = min2(132, m->w * mag), mh = min2(115, m->h * mag);
	int start_x = bound(game.x * mag - mw / 2, 0, m->w * mag - mw);
	int start_y = bound(game.y * mag - mh / 2, 0, m->h * mag - mh);
	int left = 81 - mw / 2, up = 98 - mh / 2;
	for (int y = 0; y < mh; y++) {
		for (int x = 0; x < mw; x++) {
			const Cell *c = cell(m, (start_x + x) / mag, (start_y + y) / mag);
			bottom[lcd_index(left + x, up + y)] = c->wall && c->ground != 5 ? RGB(0x427a60) : colors[c->ground];
		}
	}
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		int x = v->x * mag + mag / 2 - start_x, y = v->y * mag + mag / 2 - start_y;
		if (x < 0 || y < 0 || x >= mw || y >= mh || (v->kind == PICKUP && picked(j))) {
			continue;
		}
		rect(bottom, left + x - 1, up + y - 1, 3, 3, v->kind == WARP ? WHITE : NIGHT);
	}
	int px = left + game.x * mag + mag / 2 - start_x, py = up + game.y * mag + mag / 2 - start_y;
	oval(bottom, px, py, 4, 4, WHITE);
	oval(bottom, px, py, 3, 3, RGB(0xef574b));
	center(bottom, 81, 164, m->name, 1, WHITE, 22);
	const Species *smon = species + game.id;
	panel(bottom, 164, 30, 149, 151, INK);
	center(bottom, 239, 42, "PARTNER", 1, CYAN, 19);
	creature(bottom, game.id, 239, 103, 52);
	center(bottom, 239, 115, smon->name, 2, WHITE, 11);
	snprintf(s, sizeof s, "Lv %d    %d / %d HP", game.level, game.hp, max_hp(game.id, game.level));
	center(bottom, 239, 143, s, 1, GOLD, 22);
	meter(bottom, 180, 161, 117, game.hp, max_hp(game.id, game.level));
	button(0, "L Partner", MINT);
	button(1, "R Bag", GOLD);
	button(2, "X Save", INK);
	button(3, "Y Load", INK);
}
static void landing(void) {
	if (cover) {
		rect(top, 0, 0, 400, 240, NIGHT);
		blit(top, cover, 0, 0, 400, 240);
	} else {
		field();
	}
	panel(top, 26, 64, 348, 105, NIGHT);
	rect(top, 168, 78, 64, 3, MINT);
	int size = strlen(title) <= 17 ? 3 : (strlen(title) <= 26 ? 2 : 1);
	center(top, 200, 99, title, size, WHITE, 56);
	center(top, 200, 140, maps[home].name, 1, CYAN, 48);
	rect(bottom, 0, 0, 320, 240, NIGHT);
	center(bottom, 160, 24, "YOUR FIRST PARTNER", 1, MINT, 36);
	creature(bottom, game.id, 160, 115, 82);
	center(bottom, 160, 132, species[game.id].name, 2, WHITE, 24);
	panel(bottom, 14, 171, 140, 46, MINT);
	panel(bottom, 166, 171, 140, 46, INK);
	center(bottom, 84, 187, "A  Start", 2, INK, 10);
	center(bottom, 236, 187, "Y  Load", 2, WHITE, 10);
}
static void battle(void) {
	rect(top, 0, 0, 400, 110, RGB(0x9ed5db));
	rect(top, 0, 110, 400, 130, RGB(0x94c878));
	oval(top, 306, 109, 86, 24, RGB(0x78af6c));
	oval(top, 91, 207, 94, 29, RGB(0x72aa68));
	creature(top, foe, 306, 103, 91);
	creature(top, game.id, 91, 197, 118);
	panel(top, 12, 22, 190, 56, NIGHT);
	panel(top, 200, 162, 188, 56, NIGHT);
	label(top, 24, 32, species[foe].name, 2, WHITE, 14);
	label(top, 211, 173, species[game.id].name, 2, WHITE, 14);
	meter(top, 24, 57, 163, foe_hp, max_hp(foe, foe_level));
	meter(top, 211, 198, 163, game.hp, max_hp(game.id, game.level));
	rect(bottom, 0, 0, 320, 240, NIGHT);
	center(bottom, 160, 14, trainer_id < 0 ? "Wild encounter" : trainers[trainer_id].name, 2, GOLD, 24);
	center(bottom, 160, 48, feedback, 1, WHITE, 48);
	int n = min2(4, usable(game.id, game.level));
	for (int i = 0; i < n; i++) {
		panel(bottom, 10, 66 + i * 28, 300, 24, i == move_index ? MINT : INK);
		int id = move_for(game.id, game.level, i);
		label(bottom, 21, 74 + i * 28, moves[id].name, 1, i == move_index ? NIGHT : WHITE, 33);
		char s[32];
		snprintf(s, sizeof s, "Power %d", moves[id].power);
		label(bottom, 241, 74 + i * 28, s, 1, i == move_index ? NIGHT : WHITE, 11);
	}
	button(0, "A Fight", MINT);
	button(1, "X Catch", GOLD);
	button(2, "Y Heal", INK);
	button(3, "B Run", INK);
}
static void inventory(void) {
	char s[96];
	rect(bottom, 0, 0, 320, 240, NIGHT);
	if (mode == PARTY) {
		const Species *mon = species + game.id;
		center(bottom, 160, 24, mon->name, 2, MINT, 24);
		center(bottom, 160, 56, mon->types, 1, WHITE, 48);
		center(bottom, 160, 79, mon->ability, 1, GOLD, 48);
		snprintf(s, sizeof s, "HP %d   ATK %d   DEF %d", mon->hp, mon->atk, mon->def);
		center(bottom, 160, 118, s, 1, WHITE, 45);
		snprintf(s, sizeof s, "SP. ATK %d   SP. DEF %d   SPEED %d", mon->spa, mon->spd, mon->speed);
		center(bottom, 160, 142, s, 1, WHITE, 45);
		center(bottom, 160, 210, "B  Back", 1, CYAN, 30);
		return;
	}
	int n = mode == BOX ? num_species : num_items;
	center(bottom, 160, 18, mode == BOX ? "Storage" : mode == BAG ? "Bag"
																  : "Shop",
			2, GOLD, 20);
	int start = bound(choice - 3, 0, max2(0, n - 6));
	for (int i = start; i < min2(start + 6, n); i++) {
		int y = 46 + (i - start) * 25;
		if (mode == BOX) {
			snprintf(s, sizeof s, "%s    Lv %d", species[i].name, game.seen[i]);
		} else {
			snprintf(s, sizeof s, "%s   %s %d", items[i].name, mode == MARKET ? "Cost" : "x", mode == MARKET ? items[i].price : game.stock[i]);
		}
		panel(bottom, 12, y, 296, 22, i == choice ? MINT : INK);
		label(bottom, 24, y + 7, s, 1, i == choice ? NIGHT : WHITE, 45);
	}
	center(bottom, 160, 211, "Up / Down    A Select    B Close", 1, WHITE, 48);
}
int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	static int loaded;
	top = upper;
	bottom = lower;
	if (!loaded) {
		loaded = load_world() ? 1 : -1;
		if (loaded > 0) {
			game.hp = max_hp(game.id, game.level);
		}
	}
	if (loaded < 0) {
		rect(top, 0, 0, 400, 240, NIGHT);
		rect(bottom, 0, 0, 320, 240, NIGHT);
		center(top, 200, 110, "Invalid project data", 2, WHITE, 31);
		center(bottom, 160, 110, "Rebuild with the matching editor.", 1, GOLD, 48);
		return !!(held & KEY_START);
	}
	frame++;
	rng += held;
	if (mode == BATTLE && ty >= 66 && ty < 178 && (held & KEY_TOUCH) && !(prior & KEY_TOUCH)) {
		int i = (ty - 66) / 28;
		if (i < min2(4, usable(game.id, game.level))) {
			move_index = i;
		}
		prior = held;
	} else {
		input(held, tx, ty);
	}
	if (mode == TITLE) {
		landing();
	} else if (mode == BATTLE) {
		battle();
	} else {
		field();
		nav();
		if (mode == MESSAGE) {
			panel(top, 6, 143, 388, 94, NIGHT);
			label(top, 19, 151, heading, 2, GOLD, 29);
			panel(top, 11, 170, 378, 62, WHITE);
			lines(1);
			label(top, 372, 215, "A", 1, INK, 1);
		} else if (mode != FIELD) {
			inventory();
		}
	}
	return !!(held & KEY_START) && !!(held & KEY_SELECT);
}
