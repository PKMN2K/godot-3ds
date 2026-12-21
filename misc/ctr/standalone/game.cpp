/**************************************************************************/
/*  game.cpp                                                              */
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
extern "C" {
#include "runtime.h"
}
#include "ultra_rules.h"
#include <3ds.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define LEGACY_MAPS 64
#define MAX_MAPS 4096
#define MAX_ITEMS 128
#define MAX_TRAINERS 512
#define MAX_SPECIES 512
#define MAX_MOVES 1024
#define LEGACY_EVENTS 256
#define MAX_EVENTS 1024
#define MAX_OBJECTS 4096
#define MAP_MODELS 256
#define FPS40_MAGIC 0x3034544d
static bool limit_fps;
#define ULTRA_MAGIC 0x3753544d // MTS7
#define GEN7_MAGIC 0x3747544d // MTG7
#define Z_MAGIC 0x315a544d // MTZ1
static bool ultra_rules;
#define OBJECT_MAGIC 0x4f45544d
static bool object_format;
static int event_stride(void) {
	return object_format ? MAX_EVENTS : LEGACY_EVENTS;
}
#define WORLD_MAGIC 0x3645544d
#define RULES_MAGIC 0x3745544d
#define SURF_MAGIC 0x4345544d
#define CAMERA_MAGIC 0x4245544d
#define MULTI_MAGIC 0x4145544d
#define FIELD_MAGIC 0x3945544d
#define MOTION_MAGIC 0x3845544d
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
// The 512-pixel atlas needs nine bits per UV. A painted GLB uses
// the high seven bits of each word for an octahedral normal.
enum { ART_PAINTED = 5,
	TEXEL_MASK = 511 };
typedef struct {
	int w, h, count, custom;
	const Pixel *pixels;
	const Face *faces;
} Art;
typedef struct {
	Text name;
	int skill, power, accuracy, pp, category, type, priority;
	int routine, serial, flinch, crit, hits, ailment, flags, aim, sure, changes;
	int extra[3][3];
	int condition, chance, stage, change, self, recoil, drain, contact;
	int z_power, z_bonus;
	bool z_attack, z_status;
} Move;
typedef struct {
	uint32_t level, move;
} Technique;
typedef struct {
	Text name;
	int up, down;
} Nature;
enum { NO_EFFECT,
	TYPE_BOOST,
	LOW_HP_BOOST,
	TYPE_IMMUNITY,
	TYPE_RESIST,
	STAT_BOOST,
	STATUS_GUARD,
	CRIT_GUARD };
typedef struct {
	Text name;
	int effect, argument, percent, count, sun;
	const void *rules;
} Ability;
typedef struct {
	Text name, types, category, entry;
	int number, growth, yield[6], wild[3], battle_size, surf_pace;
	int mega, song_form, stone, key_stone, mega_move, weight, egg_count;
	int z_signature, z_base, z_result;
	int call_rate, sos_mode, sos_ally, sos_rare, ultra_form, ability_form;
	const int *egg;
	int nature, slot, abilities[3];
	int art, hp, atk, def, spa, spd, speed, catch_rate, types_id[2], reward, n;
	const Technique *learn;
} Species;
typedef struct {
	Text name, description;
	int effect, price, count, param, element, z_signature;
} Item;
typedef struct {
	int id, level, held;
} Member;
typedef struct {
	Text name, before, after;
	int reward, n, pairs, ai, bag[4];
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
enum { INDOORS = 1,
	BIKE_OK = 2,
	SURF_OK = 4,
	RUN_OK = 8,
	FLY_OUT = 16,
	FLY_IN = 32,
	ROPE_OK = 64 };
typedef struct {
	uint32_t descriptor; // 12-bit model, width-1, depth-1, solid.
	float scale;
} ObjectBrush;
typedef struct {
	Text name, group, greeting, farewell;
	int flags, lighting, camera, backdrop, pin_x, pin_y, chance, entry, exit, return_map;
	int w, h, x, y, n, ne;
	bool adaptive;
	uint8_t curves[3], horde_rate;
	const Cell *cells;
	int model_count, placement_count;
	int max_depth;
	const ObjectBrush *palette;
	const uint32_t *placements; // row, column, palette index

	const uint32_t *event_index;
	Event *events;
	const Encounter *wild;
	const int *methods;
} Map;
_Static_assert(sizeof(Event) == 48, "Keep the editor cache estimate in sync");
// This word is part of the resident directory. Unpaged worlds predate it.
static unsigned event_key(const Map *m, int i) {
	if (m->event_index) {
		return m->event_index[i];
	}
	return m->events[i].kind | ((unsigned)m->events[i].ref << 8);
}
typedef struct {
	uint32_t magic, uid, project;
	int map, x, y, id, level, hp, coins, xp;
	int stock[MAX_ITEMS], seen[MAX_SPECIES], won[MAX_TRAINERS];
	uint32_t pickups[LEGACY_MAPS][LEGACY_EVENTS / 32];
	uint32_t check;
} Progress;
static Map maps[MAX_MAPS];
#define ART_SLOTS (256 + MAX_SPECIES)
// Only the current map's models need GPU slots. The library is independent
// of the fixed field graphics and the partner animation tables.
#define GRAPHICS_SLOTS (ART_SLOTS + MAP_MODELS)
static Art art[GRAPHICS_SLOTS];
typedef struct {
	uint64_t start;
	uint16_t w, h, faces, material;
} ObjectAsset;
static int object_count;
static ObjectAsset object_assets[MAX_OBJECTS];
// A cell's ground byte is an art ID. Keep movement and minimap colors
// independent of the larger library. Zero marks non-terrain art.
static uint8_t ground_kind[256];
static int last_art;
static int impact_art[2];
static Trainer trainers[MAX_TRAINERS];
static Move moves[MAX_MOVES];
enum { MAX_TYPES = 64,
	MAX_NATURES = 256,
	MAX_ABILITIES = 2048 };
static int num_types, num_natures, num_abilities;
static Text elements[MAX_TYPES];
static const uint8_t *matchup[MAX_TYPES];
static Nature natures[MAX_NATURES];
static Ability abilities[MAX_ABILITIES];
static Species species[MAX_SPECIES];
static Item items[MAX_ITEMS];
static int art_count, num_maps, num_items, num_species, num_trainers, num_moves, home, player, cover;
static Text title, player_name, intro;
static int ride_wear[2];
static Progress game;
// Tag 4 means a complete field and battle set. Both card families use these slots.
static bool ruby_terrain;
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
	const uint8_t *stop = static_cast<const uint8_t *>(memchr(cursor, 0, end_data - cursor));
	if (!stop || stop - cursor > 2047) {
		failures = 1;
		return "";
	}
	Text str = static_cast<Text>(take(((size_t)(stop - cursor) + 4) & ~(size_t)3));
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
#include "asset_stream.h"
#include "sound.h"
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
			record[4] > 32 && record[4] <= INLINE_LIMIT + WORLD_LIMIT;
	uint32_t intro_words[9];
	if (ok && !read_all(h, header[9], intro_words, sizeof intro_words)) {
		ok = 0;
	}
	bool zones = ok && intro_words[0] == ZONE_MAGIC;
	if (zones && !intro_words[8]) {
		if (intro_words[7] < sizeof intro_words || intro_words[7] >= record[4]) {
			ok = 0;
		} else {
			inline_base = header[9] + intro_words[7];
			inline_length = record[4] - intro_words[7];
			inline_file = h;
			record[4] = intro_words[7];
		}
	}
	uint32_t footer[2];
	if (ok && !zones && read_all(h, header[9] + record[4] - 8, footer, 8) && footer[1] == AUDIO_MAGIC) {
		if (footer[0] < 32 || footer[0] > record[4] - 8) {
			ok = 0;
		} else {
			sound_base = header[9] + footer[0];
			sound_size = record[4] - footer[0] - 8;
			sound_file = h;
			record[4] = footer[0];
		}
	}
	ok = ok && record[4] <= WORLD_LIMIT;
	if (ok) {
		void *data = malloc(record[4]);
		ok = data && read_all(h, header[9], data, record[4]);
		if (ok) {
			cursor = static_cast<const uint8_t *>(data);
			end_data = cursor + record[4];
		} else {
			free(data);
		}
	}
	if (!ok || (!sound_file && !inline_file)) {
		FSFILE_Close(h);
		inline_file = 0;
		sound_file = 0;
	}
	return ok;
}
static int in_map(int id, int x, int y) {
	return id >= 0 && id < num_maps && x >= 0 && y >= 0 && x < maps[id].w && y < maps[id].h;
}
static bool fetch_map(int id);
static const Cell *cell(const Map *m, int x, int y) {
	// Save validation can query a map outside the current neighborhood.
	static const Cell blocked = { 1, 0, 1, 0 };
	if (!m->cells && !fetch_map((int)(m - maps))) {
		return &blocked;
	}
	return m->cells + y * m->w + x;
}
// These are movement attributes, never art indices. Arrows in the editor
// indicate the climb. The field direction stored on the tile is downhill.
enum { SLIP_E = 0x69,
	SLIP_W,
	SLIP_N,
	SLIP_S,
	RAIL_NS,
	RAIL_EW };
static bool rail(int tag) {
	return tag == RAIL_NS || tag == RAIL_EW;
}
static bool slope(int tag) {
	return tag >= SLIP_E && tag <= SLIP_S;
}
static int terrain_at(int x, int y) {
	return in_map(game.map, x, y) ? cell(maps + game.map, x, y)->detail : 0;
}
static int terrain_here(void) {
	return terrain_at(game.x, game.y);
}
#include "ability_data.h"
#include "evolution_data.h"
#include "field_data.h"
#include "trainer_data.h"
static bool advanced;
enum { AI_BASIC = 1,
	AI_STRONG = 2,
	AI_EXPERT = 4,
	AI_DOUBLE = 128,
	AI_LENIENT = 256,
	AI_LAYOUT = 65536 };
static bool read_tactics(Trainer *t, uint32_t layout) {
	t->pairs = layout & 1;
	t->ai = AI_BASIC | AI_STRONG | AI_EXPERT;
	memset(t->bag, 0, sizeof t->bag);
	if (layout > 1) {
		if (!(layout & AI_LAYOUT) || (layout & ~(AI_LAYOUT | 1 | ((AI_BASIC | AI_STRONG | AI_EXPERT | AI_LENIENT) << 1)))) {
			return false;
		}
		t->ai = (layout & ~AI_LAYOUT) >> 1;
		if (!(t->ai & AI_BASIC) && (t->ai & (AI_STRONG | AI_EXPERT))) {
			return false;
		}
		if ((t->ai & AI_LENIENT) && (t->ai & (AI_STRONG | AI_EXPERT))) {
			return false;
		}
		for (int j = 0; j < 4; j++) {
			int id = bounded(0, num_items);
			if (failures || (id && items[id - 1].effect != MEDICINE && items[id - 1].effect != CURE)) {
				return false;
			}
			t->bag[j] = id;
		}
	}
	if (t->pairs) {
		t->ai |= AI_DOUBLE;
	}
	return !failures && (!t->pairs || t->n >= 2);
}
#include "ui_slots.h"
#include "world_pages.h"
static bool read_field_actions(void);
static const uint8_t *ui_pixels[UI_COUNT];
static uint8_t ui_ink[UI_COUNT];
static bool read_ui(void) {
	int n = bounded(1, UI_COUNT);
	for (int i = 0; i < n; i++) {
		int id = bounded(0, UI_COUNT - 1);
		int w = bounded(1, 1024), h = bounded(1, 1024);
		ui_ink[id] = bounded(0, 3);
		if (failures || ui_pixels[id] || ui_size[id][0] != w || ui_size[id][1] != h) {
			return false;
		}
		ui_pixels[id] = static_cast<const uint8_t *>(take(w * h * 4));
		if (!ui_pixels[id]) {
			return false;
		}
	}
	return true;
}
static bool read_defaults();
static int load_world(void) {
	uint32_t format = open_world() ? word() : 0;
	paged_world = format == ZONE_MAGIC;
	large_build = paged_world || format == LARGE_MAGIC;
	pcm_sound = large_build;
	if (large_build) {
		if (sound_file) {
			return 0;
		}
		stream_key[0] = word();
		stream_key[1] = word();
		stream_size = wide_word();
		sound_size = wide_word();
		if (stream_size > STREAM_LIMIT || sound_size > stream_size) {
			return 0;
		}
		if (paged_world) {
			unsigned resident = word();
			pcm_sound = bounded(0, 1);
			if (resident != (unsigned)(end_data - cursor) + 36 || pcm_sound == !!inline_file ||
					(inline_file && stream_size != inline_length)) {
				return 0;
			}
		}
		format = word();
	}
	// MT40 precedes the optional UI block and leaves legacy worlds unchanged.
	limit_fps = format == FPS40_MAGIC;
	if (limit_fps) {
		format = word();
	}
	ultra_rules = format == ULTRA_MAGIC;
	if (ultra_rules) {
		format = word();
	}
	bool z_profiles = ultra_rules && format == Z_MAGIC;
	if (z_profiles) {
		format = word();
	}
	bool sun_profiles = ultra_rules && format == GEN7_MAGIC;
	if (sun_profiles) {
		format = word();
	}
	memset(ui_pixels, 0, sizeof ui_pixels);
	memset(ui_ink, 0, sizeof ui_ink);
	if (format == 0x3149554d) {
		if (!read_ui()) {
			return 0;
		}
		format = word();
	}
	object_format = format == OBJECT_MAGIC;
	if (object_format) {
		if (!paged_world) {
			return 0;
		}
		format = word();
	}
	bool surf_paces = format == SURF_MAGIC;
	if (surf_paces) {
		format = word();
	}
	bool camera_sizes = format == CAMERA_MAGIC;
	if (camera_sizes) {
		format = word();
	}
	advanced = format == MULTI_MAGIC;
	if (ultra_rules && !advanced) {
		return 0;
	}
	bool modern = advanced || format == FIELD_MAGIC;
	if (!modern && format != WORLD_MAGIC && format != RULES_MAGIC && format != MOTION_MAGIC) {
		return 0;
	}
	game.magic = MAGIC;
	game.uid = bounded(0xe0000, 0xeffff);
	game.project = word();
	title = text();
	player_name = text();
	intro = text();
	art_count = bounded(11, 255);
	memset(ground_kind, 0, sizeof ground_kind);
	memset(impact_art, 0, sizeof impact_art);
	for (int i = 1; i <= art_count && !failures; i++) {
		Art *a = art + i;
		a->w = bounded(1, 512);
		a->h = bounded(1, 512);
		a->count = bounded(0, 8192);
		// Ruby brushes use the existing RGB565 layout. The entire fixed
		// terrain range must opt in together, including on streamed maps.
		int tag = bounded(0, ART_PAINTED + 6);
		if (i <= 6) {
			ground_kind[i] = i;
		}
		if (tag > ART_PAINTED) {
			if (i <= 11 || !a->count) {
				return 0;
			}
			ground_kind[i] = tag - ART_PAINTED;
			tag = 1;
		}
		if (i == 1) {
			ruby_terrain = tag == 4;
		}
		if ((tag == 4) != (ruby_terrain && i <= 11) || (tag == 4 && !a->count)) {
			return 0;
		}
		a->custom = tag == 4 ? 1 : tag;
		if (tag == ART_PAINTED) {
			if (i <= 11 || !a->count) {
				return 0;
			}
		} else if (a->custom >= 2) {
			int category = a->custom - 2;
			if (a->count || i <= 11 || impact_art[category]) {
				return 0;
			}
			impact_art[category] = i;
		}
		if (paged_world) {
			continue;
		}
		a->pixels = static_cast<const Pixel *>(take((a->w * a->h * 2 + 3) & ~3));
		a->faces = static_cast<const Face *>(take(a->count * sizeof(Face)));
	}
	last_art = art_count;
	if (large_build && !read_partners()) {
		return 0;
	}
	object_count = object_format ? bounded(0, MAX_OBJECTS) : 0;
	for (int i = 0; i < object_count; i++) {
		ObjectAsset *model = object_assets + i;
		model->w = bounded(1, 512);
		model->h = bounded(1, 512);
		model->faces = bounded(1, 8192);
		model->material = bounded(0, i);
		const ObjectAsset *source = object_assets + model->material;
		if (failures || source->material != model->material || source->w != model->w || source->h != model->h) {
			return 0;
		}
	}
	memset(ride_wear, 0, sizeof ride_wear);
	if (ultra_rules && end_data - cursor >= 4) {
		uint32_t marker;
		memcpy(&marker, cursor, 4);
		if (marker == 0x3751454d) {
			word();
			for (int &id : ride_wear) {
				id = bounded(0, art_count);
				if (ground_kind[id]) {
					return 0;
				}
			}
		}
	}
	player = bounded(0, art_count);
	cover = bounded(0, art_count);
	if (ground_kind[cover] || ground_kind[player]) {
		return 0;
	}
	game.coins = bounded(0, 9999999);
	if (paged_world) {
		for (int i = 1; i <= art_count; i++) {
			partner_data[i].start = stream_range(pixel_bytes(art + i) + art[i].count * sizeof(Face));
		}
	}
	for (int i = 0; i < object_count; i++) {
		ObjectAsset *model = object_assets + i;
		if (model->material == i) {
			stream_range((model->w * model->h * 2 + 3) & ~3);
		}
		model->start = stream_range(model->faces * sizeof(Face));
	}
	game.id = bounded(0, MAX_SPECIES - 1);
	home = bounded(0, MAX_MAPS - 1);
	num_types = bounded(18, MAX_TYPES);
	for (int i = 0; i < num_types; i++) {
		elements[i] = text();
		matchup[i] = static_cast<const uint8_t *>(take((num_types + 3) & ~3));
		if (!matchup[i]) {
			return 0;
		}
		for (int j = 0; j < num_types; j++) {
			unsigned v = matchup[i][j];
			if (v != 0 && v != 1 && v != 2 && v != 4) {
				return 0;
			}
		}
	}
	num_moves = bounded(1, MAX_MOVES);
	for (int i = 0; i < num_moves; i++) {
		Move *m = moves + i;
		m->name = text();
		m->skill = modern ? bounded(REGULAR, HAIL) : REGULAR;
		m->power = bounded(0, 999);
		m->accuracy = bounded(1, 100);
		m->pp = bounded(1, 100);
		m->category = bounded(0, 2);
		m->type = bounded(0, num_types - 1);
		m->priority = bounded(-7, 7);
		m->condition = bounded(0, 5);
		m->chance = bounded(1, 100);
		m->stage = bounded(0, modern ? 7 : 5);
		m->change = bounded(-6, 6);
		m->self = bounded(0, 1);
		m->recoil = bounded(0, 4096);
		m->drain = bounded(0, 4096);
		m->contact = format != WORLD_MAGIC ? bounded(0, 1) : 0;
		if (advanced) {
			m->routine = bounded(0, 419);
			m->serial = bounded(0, 728);
			m->flinch = bounded(0, 100);
			m->crit = bounded(0, 6);
			m->hits = bounded(0, 102);
			m->ailment = bounded(0, 255);
			m->flags = bounded(0, 65535);
			m->aim = bounded(0, 13);
			m->sure = bounded(0, 1);
			m->changes = bounded(0, 3);
			for (int k = 0; k < m->changes; k++) {
				m->extra[k][0] = bounded(1, 8);
				m->extra[k][1] = bounded(-6, 6);
				m->extra[k][2] = bounded(1, 100);
			}
		}
		m->z_power = ultra_rules ? bounded(0, 255) : 0;
		m->z_bonus = z_profiles ? bounded(0, 31) - 1 : -1;
		if (m->z_bonus >= 0 && m->category != 2) {
			return 0;
		}
		m->z_attack = m->z_status = false;
	}
	num_natures = bounded(25, MAX_NATURES);
	for (int i = 0; i < num_natures; i++) {
		Nature *n = natures + i;
		n->name = text();
		n->up = bounded(0, 5);
		n->down = bounded(0, 5);
		if ((n->up || n->down) && (!n->up || !n->down || n->up == n->down)) {
			return 0;
		}
	}
	num_abilities = bounded(1, MAX_ABILITIES);
	for (int i = 0; i < num_abilities; i++) {
		Ability *a = abilities + i;
		a->name = text();
		a->effect = bounded(NO_EFFECT, CRIT_GUARD);
		a->sun = sun_profiles ? bounded(0, UltraRules::Neuroforce) : 0;
		if (a->sun && (a->sun < UltraRules::Stamina || a->effect != NO_EFFECT)) {
			return 0;
		}
		if (a->effect == STAT_BOOST || a->effect == STATUS_GUARD) {
			a->argument = bounded(1, 5);
		} else if (a->effect == NO_EFFECT || a->effect == CRIT_GUARD) {
			a->argument = bounded(0, 0);
		} else {
			a->argument = bounded(0, num_types - 1);
		}
		a->percent = bounded(1, 100);
		if (format != WORLD_MAGIC && !read_rules(a)) {
			return 0;
		}
	}
	num_species = bounded(1, MAX_SPECIES);
	if (game.id >= num_species) {
		return 0;
	}
	for (int i = 0; i < num_species && !failures; i++) {
		Species *s = species + i;
		s->name = text();
		s->surf_pace = surf_paces ? bounded(0, 3) : 0;
		s->battle_size = camera_sizes ? bounded(0, 2) : 0;
		s->weight = 100;
		if (advanced) {
			s->mega = bounded(0, num_species);
			s->song_form = bounded(0, num_species);
			if (s->song_form == i + 1) {
				return 0;
			}
			s->stone = bounded(0, MAX_ITEMS);
			s->key_stone = bounded(0, MAX_ITEMS);
			s->mega_move = bounded(0, num_moves);
			s->z_signature = z_profiles ? bounded(0, 959) : 0;
			if (s->z_signature) {
				s->z_base = bounded(1, 728);
				s->z_result = bounded(1, num_moves);
				if (!s->z_result || !UltraRules::exclusive(moves[s->z_result - 1].serial)) {
					return 0;
				}
			}
			if (sun_profiles) {
				s->call_rate = bounded(0, 255);
				s->sos_mode = bounded(0, 2);
				s->sos_ally = bounded(0, num_species);
				s->sos_rare = bounded(0, num_species);
				s->ultra_form = bounded(0, num_species);
				s->ability_form = bounded(0, num_species);
				if (s->ultra_form == i + 1 || s->ability_form == i + 1) {
					return 0;
				}
			}
			if (s->mega && (s->mega == i + 1 || (!s->mega_move && !s->stone))) {
				return 0;
			}
			s->weight = bounded(1, 65535);
			s->egg_count = bounded(0, 64);
			s->egg = static_cast<const int *>(take(sizeof(int) * s->egg_count));
			if (!s->egg) {
				return 0;
			}
			for (int k = 0; k < s->egg_count; k++) {
				if ((unsigned)s->egg[k] >= (unsigned)num_moves) {
					return 0;
				}
			}
		}
		if (modern) {
			s->growth = bounded(0, 5);
			for (int k = 0; k < 6; k++) {
				s->yield[k] = bounded(0, 3);
			}
			for (int k = 0; k < 3; k++) {
				s->wild[k] = bounded(0, MAX_ITEMS);
			}
			s->number = bounded(0, 9999);
			s->category = text();
			s->entry = text();
		} else {
			s->category = s->entry = "";
		}
		s->types = text();
		s->nature = bounded(-1, num_natures - 1);
		s->slot = bounded(0, 3);
		for (int j = 0; j < 3; j++) {
			s->abilities[j] = bounded(j == 0 || j == s->slot ? 0 : -1, num_abilities - 1);
		}
		s->art = bounded(0, last_art);
		if (large_build && s->art && s->art <= art_count) {
			return 0;
		}
		s->hp = bounded(1, 255);
		s->atk = bounded(1, 255);
		s->def = bounded(1, 255);
		s->spa = bounded(1, 255);
		s->spd = bounded(1, 255);
		s->speed = bounded(1, 255);
		s->catch_rate = bounded(1, 255);
		s->types_id[0] = bounded(0, num_types - 1);
		s->types_id[1] = bounded(-1, num_types - 1);
		s->reward = bounded(1, 9999);
		s->n = bounded(1, 64);
		s->learn = static_cast<const Technique *>(take(s->n * sizeof(Technique)));
		if (!s->learn) {
			return 0;
		}
		for (int j = 0; j < s->n; j++) {
			if (s->learn[j].move >= (uint32_t)num_moves || s->learn[j].level > 100 || (j ? s->learn[j].level < s->learn[j - 1].level : s->learn[j].level != 1)) {
				return 0;
			}
		}
	}
	num_items = bounded(1, MAX_ITEMS);
	for (int i = 0; i < num_items; i++) {
		Item *item = items + i;
		item->name = text();
		item->description = text();
		item->effect = bounded(MEDICINE, sun_profiles ? ADRENALINE : modern ? REPEL
																			: HOLD);
		item->param = modern ? bounded(0, 999) : (item->effect == MEDICINE ? 20 : 0);
		if (!item_valid(item)) {
			return 0;
		}
		item->element = advanced ? bounded(0, num_types) : 0;
		item->z_signature = z_profiles ? bounded(0, 959) : 0;
		if (item->effect == HOLD && item->param == MEMORY_DISC && (!sun_profiles || !item->element)) {
			return 0;
		}
		if (item->z_signature && (item->effect != HOLD || item->param != Z_CRYSTAL || item->element)) {
			return 0;
		}
		if (item->effect == HOLD && item->param == Z_CRYSTAL && (!ultra_rules || (!item->element && !item->z_signature))) {
			return 0;
		}
		item->price = bounded(0, 999999);
		game.stock[i] = item->count = bounded(0, 9999);
	}
	for (int i = 0; i < num_species; i++) {
		for (int j = 0; j < 3; j++) {
			if (species[i].stone > num_items || species[i].key_stone > num_items || species[i].wild[j] > num_items) {
				return 0;
			}
		}
	}
	num_trainers = bounded(1, MAX_TRAINERS);
	for (int i = 0; i < num_trainers; i++) {
		Trainer *t = trainers + i;
		t->name = text();
		t->before = text();
		t->after = text();
		t->reward = bounded(0, 999999);
		t->n = bounded(1, 6);
		if (!read_tactics(t, advanced ? word() : 0)) {
			return 0;
		}
		for (int j = 0; j < t->n; j++) {
			t->party[j].id = bounded(0, num_species - 1);
			t->party[j].level = bounded(1, 100);
			t->party[j].held = advanced ? bounded(0, num_items) : 0;
		}
	}
	num_maps = bounded(1, paged_world ? MAX_MAPS : LEGACY_MAPS);
	if (home >= num_maps) {
		return 0;
	}
	for (int i = 0; i < num_maps && !failures; i++) {
		Map *m = maps + i;
		m->flags = bounded(0, 127);
		m->lighting = bounded(0, 4);
		m->camera = bounded(0, 3);
		m->backdrop = bounded(0, 4);
		m->pin_x = bounded(0, 100);
		m->pin_y = bounded(0, 100);
		if (!read_pacing(m, word())) {
			return 0;
		}
		m->entry = bounded(0, 3);
		m->exit = bounded(0, 3);
		m->return_map = bounded(0, num_maps - 1);
		m->group = text();
		m->greeting = text();
		m->farewell = text();
		m->name = text();
		m->w = bounded(1, 256);
		m->h = bounded(1, 256);
		m->x = bounded(0, m->w - 1);
		m->y = bounded(0, m->h - 1);
		if (paged_world) {
			if (!map_directory(i, modern)) {
				return 0;
			}
		} else if (!read_page(m, modern)) {
			return 0;
		}
	}
	if (failures || !read_evolutions() || ((format == MOTION_MAGIC || (modern && bounded(0, 1))) && !read_motions()) || !read_field_actions() || !read_defaults() || !read_audio() || cursor != end_data) {
		return 0;
	}
	if (large_build) {
		uint8_t last;
		if (stream_position != stream_size || (stream_size && (!stream_read(0, &last, 1) || !stream_read(stream_size - 1, &last, 1)))) {
			return 0;
		}
	}
	for (int i = 0; !paged_world && i < num_maps; i++) {
		for (int j = 0; j < maps[i].n; j++) {
			Event *v = maps[i].events + j;
			if (v->kind == WARP && (!in_map(v->ref, v->dx, v->dy) || cell(maps + v->ref, v->dx, v->dy)->wall || cell(maps + v->ref, v->dx, v->dy)->detail >= SLIP_E)) {
				return 0;
			}
		}
	}
	game.map = home;
	if (!activate_region(home)) {
		return 0;
	}
	game.x = maps[home].x;
	game.y = maps[home].y;
	game.level = game.seen[game.id] = 5;
	return 1;
}

static inline int min2(int a, int b) {
	return a < b ? a : b;
}
static inline int max2(int a, int b) {
	return a > b ? a : b;
}
static inline int bound(int x, int a, int b) {
	return min2(b, max2(a, x));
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
static int roll(int limit);
static int face;
#include "field_defaults.h"
#include "ride_pager.h"

#include "party.h"

// Access checks use the current party and its save layout.
#include "field_access.h"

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
#include "ui_art.h"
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
	if (!id || (id > art_count && !load_art(id))) {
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
			// A small three-quarter turn keeps flat tails and fins visible
			// in menu portraits. Directional field poses still use quarter turns.
			if (dir == -1) {
				float t = X;
				X = .8660254f * X - .5f * Z;
				Z = .5f * t + .8660254f * Z;
			}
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
				int u = bound((int)((v[0].u & TEXEL_MASK) * l + (v[1].u & TEXEL_MASK) * b + (v[2].u & TEXEL_MASK) * c + .5f), 0, a->w - 1);
				int t = bound((int)((v[0].v & TEXEL_MASK) * l + (v[1].v & TEXEL_MASK) * b + (v[2].v & TEXEL_MASK) * c + .5f), 0, a->h - 1);
				int pixel = a->pixels[t * a->w + u], light = min2(face->light, 256);
				if (!pixel) {
					continue;
				}
				depth[py * 400 + px] = height;
				dst[lcd_index(px, py)] = (((pixel & 0xf800) * light >> 8) & 0xf800) | (((pixel & 0x7e0) * light >> 8) & 0x7e0) | ((pixel & 31) * light >> 8);
			}
		}
	}
	// Draw only on the outside of opaque portrait pixels. This also
	// covers cutouts and the cached three-quarter views on the touch screen.
	if (a->custom == ART_PAINTED) {
		for (int py = y0; py < y1; py++) {
			for (int px = x0; px < x1; px++) {
				const float *z = depth + py * 400 + px;
				if (*z == -9999 && ((px > x0 && z[-1] != -9999) || (px + 1 < x1 && z[1] != -9999) || (py > y0 && z[-400] != -9999) || (py + 1 < y1 && z[400] != -9999))) {
					dst[lcd_index(px, py)] = 0x10e4;
				}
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
static void creature(Pixel *dst, int id, int x, int y, int size) {
	if (species[id].art) {
		model(dst, species[id].art, x, y, size, -1);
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
	PARTY,
	ATLAS,
	RIDE_PAGER,
	GLIDE,
	SHORE,
	RODS,
	FISHING,
	SCANNER,
	JOURNAL,
	FIELD_MENU,
	QUICK_MENU,
	PARTY_ACTIONS,
	SAVE_CONFIRM,
	REPEL_CONFIRM,
	LOAD_CONFIRM,
	ESCAPE_CONFIRM,
	USE_CONFIRM,
	APPROACH,
	CASCADE,
	TREAT };
static int strikeFrame = -100;
static int mode = TITLE, follow = FIELD, choice, step, stepTicks = 7;
static int trainer_id = -1, party_index, move_index;
static int speaker_event = -1, opponent_actor, arrival_samples;
// Scale once per update. A sample is SYSCLOCK_ARM11 units regardless of render rate.
static uint64_t motion_clock, speaker_start, arrival_start;
static bool running;
static uint32_t clock_ms;
static uint32_t prior, rng = 1453;
static char note[2048], heading[128], feedback[100];
static int page, guide_page, guide_pages;
static bool party_details, trainer_card;
static int viewPreset, heldOrbit, destination;
static float orbit;
static bool intro_arrival;
static int roll(int limit) {
	rng = rng * 1664525u + 1013904223u;
	return (int)((rng >> 8) % (uint32_t)limit);
}
// Sample a complete set of equal buckets from the existing 24-bit draw.
// Discard the incomplete last bucket (one value for a three-way draw).
static int field_draw(int limit) {
	constexpr int domain = 1 << 24;
	int ticket;
	do {
		ticket = roll(domain);
	} while (ticket >= domain - domain % limit);
	return ticket % limit;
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
// Default to the layer at the anchor, including for wide doors.
static int event_layer(const Event *v) {
	int layer = (v->range >> 10) & 3;
	if (layer) {
		return layer;
	}
	int water = cell(&maps[game.map], v->x, v->y)->reserved;
	return water > 1 ? 1 : water ? 2
								 : 0;
}
static bool same_level(const Event *v, bool afloat) {
	int layer = event_layer(v);
	if (layer) {
		return layer == 3 || (layer == 2) == afloat;
	}
	// Ordinary bank events remain accessible from open water.
	return !afloat || cell(&maps[game.map], game.x, game.y)->reserved < 2;
}
static int picked(int i) {
	return (*event_word(game.map, i, false) >> (i % 32)) & 1;
}
static bool warp_at(const Event *v, int x, int y) {
	return v->kind == WARP && same_level(v, travel == 4) && ((v->range & 1023) == 257 ? x >= (v->sx & 255) && x <= (v->sx >> 8) && y >= (v->sy & 255) && y <= (v->sy >> 8) : x == v->x && y == v->y);
}
static int can_enter(int x, int y, bool afloat) {
	if (!in_map(game.map, x, y)) {
		return 0;
	}
	const Map *m = maps + game.map;
	int tag = cell(m, x, y)->detail;
	if ((rail(tag) && (travel != 3 || !acro_bike)) || (afloat && (rail(tag) || slope(tag)))) {
		return 0;
	}
	const Cell *to = cell(m, x, y);
	const Cell *from = cell(m, game.x, game.y);
	if (!bridge_path(from, to, x - game.x, y - game.y, afloat)) {
		return 0;
	}
	Feature *ob = object_at(x, y);
	if (ob && (ob->kind < FALLS || ob->kind == JET_ROCK || (ob->kind == ROUGH_GROUND && pager.active != MUDSDALE) || (ob->kind == FALLS && y < ob->y && y > ob->to))) {
		return 0;
	}
	if (to->reserved ? (afloat ? !(m->flags & SURF_OK) : to->reserved == 1) : to->wall || (afloat && areas[game.map].underwater)) {
		return 0;
	}
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		if (v->x == x && v->y == y && same_level(v, afloat) && v->kind != WARP && !hidden_pickup(v) && !(v->kind == PICKUP && picked(j))) {
			return 0;
		}
	}
	return 1;
}
static int can_walk(int x, int y) {
	return can_enter(x, y, travel == 4);
}
static void tick_signal();
#include "field_motion.h"
enum { COMMAND,
	MOVES,
	BATTLE_BAG,
	SWITCH,
	REPLACE,
	TREAT_TEAM,
	LEARN,
	OFFER,
	FREE_SWITCH,
	AIM,
	PIVOT };
static int menu, option, escapes, stages[2][8], enemyFirst;
static int ability_event(int side, int event, const Move *move, int match, bool critical, int value);
static void trigger_ability(int side, int event);
static void open_battle(bool first);
static void battle_intro(bool first);
static void reset_search(bool chain);
static void observed(int id);
#include "wild_generation.h"
static void prepare_opponent(const WildPlan *plan);
static bool arena_active;
static void start_arena(int idx, int level, const WildPlan *plan);
static void challenge(int idx, int level, const WildPlan *plan) {
	if (advanced) {
		start_arena(idx, level, plan);
		return;
	}
	if (trainer_id < 0 || !party_index) {
		for (int i = 0; i < team_size(); i++) {
			journey.partners[i].pending = 0;
		}
	}
	strikeFrame = -100;
	enemy = new_member(idx, level);
	mode = BATTLE;
	move_index = option = escapes = 0;
	menu = COMMAND;
	memset(stages[1], 0, sizeof stages[1]);
	if (trainer_id < 0 || party_index == 0) {
		memset(stages[0], 0, sizeof stages[0]);
	}
	feedback_line("Choose a command.");
	if (trainer_id < 0) {
		observed(idx);
	} else {
		sight(idx);
	}
	battle_intro(trainer_id < 0 || party_index == 0);
	prepare_opponent(plan);
	open_battle(trainer_id < 0 || party_index == 0);
}
static void next_trainer(void) {
	Member m = trainers[trainer_id].party[party_index];
	challenge(m.id, m.level, NULL);
}
static void break_cast_chain(void);
static void start_trainer(int idx, int event) {
	speaker_event = event;
	speaker_start = motion_clock;
	opponent_actor = maps[game.map].events[event].art;
	if (game.won[idx]) {
		say(trainers[idx].name, trainers[idx].after, FIELD);
		return;
	}
	reset_search(true);
	break_cast_chain();
	trainer_id = idx;
	party_index = 0;
	next_trainer();
	if (match[idx][0]) {
		play_clip(&music, match[idx][0], clips[match[idx][0]].fade > 0);
	}
	say(trainers[idx].name, trainers[idx].before, BATTLE);
}
static unsigned evolution_pending;
#include "encounters.h"

#include "dexnav.h"
#include "field_events.h"
static void interact(void) {
	const Map *m = maps + game.map;
	int best = -1, distance = 999;
	const int dx[] = { 0, 1, 0, -1 }, dy[] = { 1, 0, -1, 0 };
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		if (!same_level(v, travel == 4) || v->kind == WARP || (v->kind == PICKUP && picked(j))) {
			continue;
		}
		int x = v->x - game.x, y = v->y - game.y;
		int d = x * x + y * y;
		if (d > 2) {
			continue;
		}
		if ((x == dx[face] && y == dy[face]) || (!d && hidden_pickup(v))) {
			d = -1;
		} else if (!(v->range & 512)) {
			continue;
		}
		if (d < distance) {
			best = j;
			distance = d;
		}
	}
	if (best < 0 || distance >= 0) {
		if (ask_field_move()) {
			return;
		}
		if (ultra_rules && cast_line()) {
			return;
		}
		if (can_board()) {
			if (ultra_rules) {
				open_pager(has_ride(LAPRAS) ? LAPRAS : SHARPEDO);
				return;
			}
			shore_slot = next_surfer(-1, 1);
			mode = SHORE;
			return;
		}
		if (!ultra_rules && cast_line()) {
			return;
		}
	}
	if (best < 0) {
		say(m->name, "Face a character or object to interact.", FIELD);
		return;
	}
	const Event *v = m->events + best;
	speaker_event = best;
	speaker_start = motion_clock;
	event_audio(best);
	char line[124];
	switch (v->kind) {
		case TALK:
			*event_word(game.map, best, true) |= 1u << (best % 32);
			evolution_pending = 1u << EVO_EVENT;
			say(v->name, v->text, FIELD);
			break;
		case TRAINER:
			start_trainer(v->ref, best);
			break;
		case HEAL:
			if (!(v->range & 4096) && !areas[game.map].underwater) {
				checkpoint = game.map;
			}
			rest_team();
			say(v->name, v->text, FIELD);
			break;
		case PICKUP:
			evolution_pending = 1u << EVO_EVENT;
			*event_word(game.map, best, false) |= 1u << (best % 32);
			game.stock[v->ref] = min2(9999, game.stock[v->ref] + v->dx);
			share_available();
			snprintf(line, sizeof line, "Received %d x %s.", v->dx, items[v->ref].name);
			say(player_name, line, FIELD);
			break;
		case SHOP:
			choice = 0;
			mode = MARKET;
			break;
		case STORAGE:
			choice = 0;
			mode = BOX;
			break;
		default:
			break;
	}
}
static void locate(void) {
	if (!activate_region(game.map)) {
		return;
	}
	break_cast_chain();
	reset_pace();
	const Map *m = &maps[game.map];
	if (m->adaptive) {
		grace_steps = 0;
	}
	visited[game.map / 32] |= 1u << (game.map % 32);
	viewPreset = m->camera;
	orbit = 0;
	locate_walker();
	if ((cell(m, game.x, game.y)->reserved == 1 || (cell(m, game.x, game.y)->reserved > 1 && travel == 4)) && (m->flags & SURF_OK)) {
		travel = 4;
	} else if (travel != 3 || !(m->flags & BIKE_OK)) {
		travel = 0;
	}
	if (ultra_rules && travel != 4 && (water_ride(pager.active) || !(m->flags & BIKE_OK))) {
		pager.active = ON_FOOT;
		pager.action = false;
	}
	if (travel != 4) {
		surf_rider = -1;
	}
}
static void enter_map(int id, int x, int y, bool first) {
	if (!in_map(id, x, y) || !fetch_map(id) || (cell(maps + id, x, y)->wall && !(travel == 4 && cell(maps + id, x, y)->reserved && (maps[id].flags & SURF_OK))) || cell(maps + id, x, y)->detail >= SLIP_E) {
		stream_error = true;
		return;
	}
	reset_search(true);
	const Map *from = &maps[game.map], *to = &maps[id];
	if (first || !from->group[0] || strcmp(from->group, to->group) != 0) {
		illuminated = false;
	}
	game.map = id;
	reset_features();
	game.x = x;
	game.y = y;
	step = 0;
	mode = FIELD;
	locate();
	int exit_action = first ? 0 : from->exit;
	if ((exit_action | to->entry) & 2) {
		rest_team();
	}
	trigger_ability(0, AE_MAP);
	if ((exit_action | to->entry) & 1) {
		char messages[512];
		snprintf(messages, sizeof messages, "%s%s%s", (exit_action & 1) ? from->farewell : "",
				(exit_action & to->entry & 1) ? "  " : "", (to->entry & 1) ? to->greeting : "");
		say(to->name, messages, FIELD);
	}
	map_music(!first);
}
static int pin_x(int id) {
	return 16 + maps[id].pin_x * 287 / 100;
}
static int pin_y(int id) {
	return 44 + maps[id].pin_y * 106 / 100;
}
// Keep pins and map order stable between Studio and the lower screen.
enum { ATLAS_PAGE = 64 };
static bool fly_only;
static bool atlas_stop(int id) {
	return !fly_only || ((maps[id].flags & FLY_IN) && map_visited(id));
}
static void open_atlas(void) {
	destination = game.map;
	fly_only = false;
	mode = ATLAS;
}
static int atlas_next(int start, int step) {
	int id = start;
	for (int k = 0; k < num_maps; k++) {
		if (atlas_stop(id)) {
			return id;
		}
		id = (id + step + num_maps) % num_maps;
	}
	return -1;
}
#include "ride_menu.h"
static void atlas_input(uint32_t down, int tx, int ty) {
	const Map *m = maps + game.map;
	int first = destination / ATLAS_PAGE * ATLAS_PAGE;
	bool paged = num_maps > ATLAS_PAGE;
	if (down & KEY_TOUCH) {
		if (ty >= 196) {
			if (ultra_rules) {
				down |= tx < 106 ? KEY_A : tx < 213 ? KEY_X
													: KEY_B;
			} else {
				down |= (uint32_t[]){ KEY_A, KEY_X, KEY_Y, KEY_R, KEY_L, KEY_B }[bound(tx * 6 / 320, 0, 5)];
			}
		} else if (paged && ty < 31) {
			down |= tx < 58 ? KEY_UP : tx >= 262 ? KEY_DOWN
												 : KEY_SELECT;
		} else {
			int best = 225;
			for (int i = first; i < min2(first + ATLAS_PAGE, num_maps); i++) {
				if (!atlas_stop(i)) {
					continue;
				}
				int x = tx - pin_x(i), y = ty - pin_y(i);
				if (x * x + y * y < best) {
					destination = i;
					best = x * x + y * y;
				}
			}
		}
	}
	if (down & (KEY_B | KEY_START)) {
		mode = FIELD;
	} else if (paged && (down & KEY_SELECT)) {
		fly_only = !fly_only;
		int stop = atlas_next(destination, 1);
		if (stop < 0) {
			fly_only = false;
			say("World Map", "Visit a landing site first.", ATLAS);
		} else {
			destination = stop;
		}
	} else if (paged && (down & (KEY_UP | KEY_DOWN))) {
		int step = (down & KEY_UP) ? -1 : 1;
		int sheets = (num_maps + ATLAS_PAGE - 1) / ATLAS_PAGE;
		int next = ((first / ATLAS_PAGE + step + sheets) % sheets) * ATLAS_PAGE;
		int id = min2(next + destination % ATLAS_PAGE, num_maps - 1);
		if (fly_only) {
			id = atlas_next(step < 0 ? min2(next + ATLAS_PAGE, num_maps) - 1 : next, step);
		}
		if (id >= 0) {
			destination = id;
		}
	} else if (down & (KEY_UP | KEY_LEFT | KEY_RIGHT | KEY_DOWN)) {
		int step = down & (KEY_UP | KEY_LEFT) ? -1 : 1;
		int id = atlas_next((destination + num_maps + step) % num_maps, step);
		if (id >= 0) {
			destination = id;
		}
	} else if (down & (KEY_A | KEY_X)) {
		int to = down & KEY_X ? m->return_map : destination;
		if ((down & KEY_X) ? !(m->flags & ROPE_OK) : !(m->flags & FLY_OUT)) {
			say(m->name, down & KEY_X ? "Escape Rope is disabled here." : "You cannot fly from here.", ATLAS);
		} else if ((down & KEY_X) ? !unlocked(USE_ROPE) : ultra_rules ? !has_ride(CHARIZARD)
																	  : field_user(USE_FLY, -1, 1) < 0) {
			say(m->name, (down & KEY_X) ? "You need an Escape Rope." : ultra_rules ? "Unlock Charizard Glide first."
																				   : "Unlock Fly and bring a partner that knows it.",
					ATLAS);
		} else if (!(down & KEY_X) && (!(maps[to].flags & FLY_IN) || !map_visited(to))) {
			say(maps[to].name, "Choose a visited landing site.", ATLAS);
		} else if (to == game.map) {
			say(m->name, "You are already here.", ATLAS);
		} else if (down & KEY_X) {
			mode = ESCAPE_CONFIRM;
		} else if (ultra_rules && rides[CHARIZARD].art) {
			glide_start = clock_ms;
			pager.action = false;
			mode = GLIDE;
		} else {
			set_travel(0, false);
			enter_map(to, maps[to].x, maps[to].y, false);
		}
	} else if (!ultra_rules && (down & (KEY_Y | KEY_R | KEY_L))) {
		bool surf = down & KEY_L, acro = down & KEY_R;
		if (rail(terrain_here())) {
			say(m->name, "Ride off the rail before changing travel.", ATLAS);
		} else if (travel == 4) {
			say(m->name, "Ride onto the shore to get off.", ATLAS);
		} else if (!(m->flags & (surf ? SURF_OK : BIKE_OK))) {
			say(m->name, surf ? "Surf is disabled here." : "Cycling is disabled here.", ATLAS);
		} else if (!surf && !unlocked(acro ? USE_ACRO : USE_MACH)) {
			say(m->name, "You need that bike in your Bag.", ATLAS);
		} else if (surf && next_surfer(-1, 1) < 0) {
			say("Surf", "Unlock Surf and bring a partner that knows it.", ATLAS);
		} else if (surf && !can_board()) {
			say(m->name, "Face open water at the shore to use Surf.", ATLAS);
		} else {
			mode = FIELD;
			if (surf) {
				board(next_surfer(-1, 1));
			} else {
				set_travel(travel == 3 && acro_bike == acro ? 0 : 3, acro);
			}
		}
	}
}
static void shore_input(uint32_t down, int tx, int ty) {
	bool fish = available_rods() != 0;
	if ((down & KEY_TOUCH) && ty >= 105 && ty < 148 && tx >= 16 && tx < 304) {
		down |= fish ? (uint32_t[]){ KEY_A, KEY_X, KEY_B }[(tx - 16) / 96] : tx < 160 ? KEY_A
																					  : KEY_B;
	}
	if ((down & KEY_TOUCH) && ty >= 69 && ty < 102 && tx >= 16 && tx < 304) {
		down |= tx < 160 ? KEY_LEFT : KEY_RIGHT;
	}
	if (down & KEY_B) {
		mode = FIELD;
	} else if (down & (KEY_LEFT | KEY_RIGHT)) {
		shore_slot = next_surfer(shore_slot, down & KEY_LEFT ? -1 : 1);
	} else if (down & KEY_A) {
		mode = FIELD;
		board(shore_slot);
	} else if (fish && (down & KEY_X)) {
		cast_line();
	}
}

static bool expired_repel;
static void repel_prompt() {
	expired_repel = false;
	if (policy.enabled(REPROMPT) && repel_item >= 0 && game.stock[repel_item] && items[repel_item].effect == REPEL) {
		mode = REPEL_CONFIRM;
	} else {
		say("Repel", "The effect wore off.", FIELD);
	}
}
static void arrive(void) {
	break_cast_chain();
	bool repelling = field_log.repel > 0;
	if (repelling) {
		field_log.repel--;
	}
	bool grace = grace_steps > 0;
	if (grace) {
		grace_steps--;
	}
	trigger_ability(0, AE_STEP);
	if (slope(terrain_here())) {
		// Finish the forced move before trainer, wild or menu transitions.
		walk.repel_expired |= repelling && !field_log.repel;
		return;
	}
	bool expired = walk.repel_expired || (repelling && !field_log.repel);
	walk.repel_expired = false;
	expired_repel |= expired;
	const Map *m = maps + game.map;
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		int x = game.x - v->x, y = game.y - v->y;
		if (warp_at(v, game.x, game.y)) {
			event_audio(j);
			enter_map(v->ref, v->dx, v->dy, false);
			return;
		}
		if (v->kind == TRAINER && !game.won[v->ref] && (v->range & 511) && same_level(v, travel == 4)) {
			int d = x * v->sx + y * v->sy;
			if (d > 0 && d <= (v->range & 511) && x == v->sx * d && y == v->sy * d) {
				bool clear = true;
				for (int j = 1; j < d; j++) {
					if (!can_enter(v->x + j * v->sx, v->y + j * v->sy, travel == 4)) {
						clear = false;
						break;
					}
				}
				if (clear) {
					alert_trainer(j, d);
					return;
				}
			}
		}
	}
	const bool due = cadence.step(search.active);
	if (track_step()) {
		return;
	}
	if (!grace && !expired && !spontaneous_search(due)) {
		check_wild(repelling);
	}
	if (mode == FIELD && expired) {
		repel_prompt();
	}
}
#include "battle.h"
static void prepare_opponent(const WildPlan *plan) {
	if (trainer_id >= 0) {
		return;
	}
	if (search.hidden) {
		enemy = search.pending;
		enemy_held = search.held;
		enemy_gender = search.gender;
		hp_start[1] = enemy.hp;
		return;
	}
	wild_member(&enemy, plan, 0, &enemy_held, &enemy_gender);
	if (wild_kind == FISH) {
		fishing_rolls(&enemy);
	}
}
#include "field_menu.h"
static void toggle_share(int back) {
	if (!share_available()) {
		say("Exp. Share", "Obtain the Exp. Share first.", back);
		return;
	}
	field_log.share = !field_log.share;
	say("Exp. Share", field_log.share ? "Team experience is on." : "Team experience is off.", back);
}
static void choose_item(uint32_t pressed) {
	int n = mode == BOX ? roster.count : num_items;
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
	int action = item_action(choice);
	if (mode == BAG && choice + 1 == policy.share) {
		if (pressed & KEY_A) {
			toggle_share(BAG);
		} else if (pressed & (KEY_X | KEY_Y)) {
			say("Exp. Share", "This is a key item.", BAG);
		}
		return;
	}
	if (mode == BAG && (pressed & KEY_Y)) {
		register_gear(action);
		return;
	}
	if (mode == BAG && action >= 0) {
		if (pressed & KEY_X) {
			say("Bag", "Field items cannot be held.", BAG);
		} else if (pressed & KEY_A) {
			if (action >= USE_MACH) {
				use_gear(action);
			} else {
				say(items[choice].name, items[choice].description, BAG);
			}
		}
		return;
	}
	if (mode == BAG && (pressed & KEY_X)) {
		History *h = journey.partners;
		int old = (int)h->held - 1;
		if (old >= 0 && game.stock[old] >= 9999) {
			say("Bag", "Make room in the bag first.", BAG);
		} else if (old == choice) {
			game.stock[old]++;
			h->held = 0;
			say("Held item", "Item returned to your bag.", BAG);
		} else if (game.stock[choice]) {
			if (old >= 0) {
				game.stock[old]++;
			}
			game.stock[choice]--;
			h->held = choice + 1;
			say("Now holding", items[choice].name, BAG);
		}
		return;
	}
	if (!(pressed & KEY_A)) {
		return;
	}
	if (mode == BOX) {
		if (roster.team[choice].hp) {
			swap_partner(choice);
			say(species[lead.id].name, "Now leading the party.", FIELD);
		} else {
			say("Storage", "That companion needs to rest.", BOX);
		}
	} else if (mode == MARKET) {
		if (choice + 1 == policy.share || (action >= 0 && action != USE_ROPE)) {
			say("Shop", "That item is not for sale.", MARKET);
		} else if (game.coins >= items[choice].price && game.stock[choice] < 9999) {
			game.coins -= items[choice].price;
			game.stock[choice]++;
			say("Purchase", items[choice].name, MARKET);
		} else {
			say("Shop", "Check your funds and bag space.", MARKET);
		}
	} else if (evolve(1u << EVO_ITEM, choice)) {
		return;
	} else if (game.stock[choice] && items[choice].effect == REPEL) {
		if (field_log.repel) {
			say("Repel", "A Repel is still active.", BAG);
		} else {
			repel_item = choice;
			field_log.repel = items[choice].param;
			game.stock[choice]--;
			say("Repel", "Weaker wild creatures will stay away.", FIELD);
		}
	} else if (game.stock[choice] && is_medicine(choice)) {
		medicine = choice;
		choice = 0;
		mode = TREAT;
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
			label(top, 18, 177 + i * 18, note + p, 2, ui_text(UI_TEXT_0, INK), end - p);
		}
		p = end;
		if (note[p] == '\n' || note[p] == ' ') {
			p++;
		}
	}
	return p;
}
static void input(uint32_t held, int tx, int ty) {
	// A shoulder used in the World Map must be released before it can
	// rotate the field camera or open the party on a short tap.
	static uint32_t consumed = 0;
	consumed &= held;
	held &= ~consumed;
	uint32_t down = held & ~prior;
	if (mode == FIELD) {
		unsigned shoulders = held & (KEY_L | KEY_R);
		down &= ~(KEY_L | KEY_R);
		if (shoulders) {
			if (++heldOrbit > 5) {
				orbit += 0.035f * (!!(held & KEY_R) - !!(held & KEY_L));
			}
			if (shoulders == (KEY_L | KEY_R)) {
				orbit = 0;
				heldOrbit = 6;
			}
		} else {
			if (heldOrbit > 0 && heldOrbit <= 5) {
				down |= prior & (KEY_L | KEY_R);
			}
			heldOrbit = 0;
		}
		if (!ultra_rules && !step && !slope(terrain_here()) && maps[game.map].ne && ((down & KEY_SELECT) || ((down & KEY_TOUCH) && ty >= 0 && ty < 30 && tx >= 150))) {
			prior = held;
			open_scanner();
			return;
		}
		if (ultra_rules && (down & KEY_TOUCH) && ty >= 0 && ty < 30 && tx >= 150) {
			down = (down & ~KEY_TOUCH) | KEY_SELECT;
		}
		if (down & KEY_SELECT) {
			viewPreset = (viewPreset + 1) % 4;
		}
		if (orbit > 3.14159265f) {
			orbit -= 6.28318531f;
		}
		if (orbit < -3.14159265f) {
			orbit += 6.28318531f;
		}
	} else {
		heldOrbit = 0;
		if (travel == 3 && acro_bike) {
			// Closing a menu with B must not start a hop on the next frame.
			consumed |= held & KEY_B;
		}
	}
	prior = held;
	if (mode >= FIELD_MENU && mode <= CASCADE) {
		menu_input(down, tx, ty);
		return;
	}
	static int dragX = -1;
	if (mode == FIELD && tx >= 0 && ty >= 30 && ty < 182) {
		if (tx < 158) {
			if ((held & KEY_TOUCH) && dragX >= 0) {
				orbit = remainderf(orbit + (tx - dragX) * .021f, 6.28318531f);
			}
			dragX = tx;
		} else if (down & KEY_TOUCH) {
			viewPreset = (viewPreset + 1) % 4;
		}
		down &= ~KEY_TOUCH;
	} else {
		dragX = -1;
	}
	if (mode == GLIDE) {
		if ((down & (KEY_A | KEY_TOUCH)) || clock_ms - glide_start >= 1200) {
			finish_glide();
		}
		return;
	}
	if (mode == RIDE_PAGER) {
		consumed |= held & pager_pad;
		pager_input(down, tx, ty);
		return;
	}
	if (mode == SCANNER) {
		scanner_input(down, tx, ty);
		return;
	}
	if (mode == RODS) {
		rod_input(down, tx, ty);
		return;
	}
	if (mode == FISHING) {
		if ((down & KEY_TOUCH) && !fishing.bite && ty >= 183 && ty < 227 && tx >= 12 && tx < 308) {
			down |= KEY_B;
		}
		reel(down);
		return;
	}
	if (mode == BATTLE) {
		if (arrival_samples) {
			// Keep the opening ability messages visible once commands appear.
			for (int i = 0; i < 2; i++) {
				if (ability_until[i] >= frame) {
					ability_until[i]++;
				}
			}
			if (motion_clock - arrival_start >= (uint64_t)(arrival_samples - 1) * SYSCLOCK_ARM11 || (down & (KEY_A | KEY_B | KEY_TOUCH))) {
				arrival_samples = 0;
				beat_start = clock_ms;
			}
			return;
		}
		if (arena_active) {
			arena_commands(down, tx, ty);
		} else {
			commands(down, tx, ty);
		}
		return;
	}
	if (mode == SHORE) {
		shore_input(down, tx, ty);
		return;
	}
	if (mode == ATLAS) {
		consumed |= held & (KEY_L | KEY_R);
		atlas_input(down, tx, ty);
		return;
	}
	if (mode == PARTY && (trainer_card || (down & KEY_SELECT))) {
		if (down & KEY_SELECT) {
			trainer_card = !trainer_card;
		} else if (down & (KEY_B | KEY_TOUCH)) {
			trainer_card = false;
		}
		return;
	}
	if ((down & KEY_TOUCH) && tx >= 0 && ty >= 0) {
		if (mode == FIELD && ty >= 190) {
			down |= (uint32_t[]){ KEY_L, KEY_R, KEY_X, KEY_Y }[min2(tx / 80, 3)];
		} else if (mode == PARTY) {
			if (ty >= 201 && ty < 221) {
				down |= tx < 160 ? KEY_X : KEY_Y;
			} else if (ty >= 221) {
				down |= tx < 130 ? KEY_R : tx < 240 ? KEY_A
													: KEY_B;
			} else {
				down |= tx < 160 ? KEY_LEFT : KEY_RIGHT;
			}
		} else if (mode == TITLE && ty >= 165) {
			down |= tx < 160 ? KEY_A : KEY_Y;
		} else if (mode != TREAT && mode != JOURNAL) {
			down |= KEY_A;
		}
	}
	if (mode == MESSAGE) {
		if (down & (KEY_A | KEY_B)) {
			page = lines(0);
			if (!note[page]) {
				mode = follow;
				speaker_event = -1;
				alert_event = -1;
				if (mode == FIELD && intro_arrival) {
					intro_arrival = false;
					enter_map(game.map, game.x, game.y, true);
				}
				if (mode == FIELD) {
					pending_evolutions();
				}
			}
		}
		return;
	}
	if (mode == TITLE) {
		if (down & KEY_Y) {
			if (persist(0)) {
				locate();
				mode = FIELD;
			} else {
				say("Continue", "No matching save was found for this project.", TITLE);
			}
		} else if (down & (KEY_A | KEY_START)) {
			if (*intro) {
				intro_arrival = true;
				say(player_name, intro, FIELD);
			} else {
				enter_map(game.map, game.x, game.y, true);
			}
		}
		return;
	}
	if (mode == JOURNAL) {
		if (down & KEY_TOUCH) {
			down |= ty >= 200 ? KEY_B : tx < 95 ? KEY_LEFT
					: tx > 225					? KEY_RIGHT
												: KEY_A;
		}
		if (down & KEY_A) {
			guide_page = (guide_page + 1) % max2(1, guide_pages);
		} else if (down & (KEY_B | KEY_Y)) {
			mode = PARTY;
			choice = 0;
		} else if (down & (KEY_UP | KEY_LEFT | KEY_DOWN | KEY_RIGHT)) {
			int dir = down & (KEY_UP | KEY_LEFT) ? -1 : 1;
			do {
				choice = (choice + dir + num_species) % num_species;
			} while (!sighted(choice));
			guide_page = 0;
		}
		return;
	}
	if (mode == TREAT) {
		if (down & KEY_TOUCH) {
			if (ty >= 209) {
				down |= KEY_B;
			} else if (ty >= 42 && ty < 42 + 27 * team_size()) {
				choice = (ty - 42) / 27;
				down |= KEY_A;
			}
		}
		if (down & KEY_B) {
			mode = BAG;
			choice = medicine;
		} else if (down & (KEY_UP | KEY_DOWN)) {
			choice = (choice + team_size() + ((down & KEY_UP) ? -1 : 1)) % team_size();
		} else if (down & KEY_A) {
			bool applied = use_medicine(medicine, choice);
			choice = medicine;
			say(items[medicine].name, applied ? feedback : "It would have no effect.", BAG);
		}
		return;
	}
	if (mode == PARTY) {
		if (down & KEY_R) {
			party_details = !party_details;
			return;
		}
		if (down & KEY_X) {
			toggle_share(PARTY);
			return;
		}
		if (down & KEY_Y) {
			mode = JOURNAL;
			guide_page = 0;
			choice = roster.team[choice].id;
			return;
		}
		if (down & (KEY_UP | KEY_LEFT)) {
			choice = (choice + team_size() - 1) % team_size();
		}
		if (down & (KEY_DOWN | KEY_RIGHT)) {
			choice = (choice + 1) % team_size();
		}
		if (down & KEY_A) {
			open_partner_actions();
		} else if (down & (KEY_B | KEY_L)) {
			mode = FIELD;
		}
		return;
	}
	if (mode != FIELD) {
		choose_item(down);
		return;
	}
	circlePosition pad;
	hidCircleRead(&pad);
	if (step || walk.align || slope(terrain_here())) {
		walk_input(held, pad);
		return;
	}
	if ((down & KEY_START) || ((down & KEY_TOUCH) && ty >= 0 && ty < 30)) {
		open_atlas();
		return;
	}
	if (down & KEY_X) {
		menu_cursor = 0;
		mode = FIELD_MENU;
		return;
	}
	if (down & KEY_Y) {
		if (ultra_rules) {
			open_pager();
		} else {
			open_shortcuts();
		}
		return;
	}
	if (ultra_rules) {
		for (int i = 0; i < 4; i++) {
			if ((down & pager_keys[i]) && pager.keys[i]) {
				consumed |= held & pager_pad;
				use_ride(pager.keys[i]);
				return;
			}
		}
	}
	if (!ultra_rules && (down & KEY_B) && areas[game.map].underwater && ask_field_move()) {
		return;
	}
	if (down & KEY_L) {
		choice = 0;
		party_details = false;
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
	walk_input(held, pad);
}

static const Pixel colors[] = { NIGHT, RGB(0x87c873), RGB(0xffce86), RGB(0xf5dfa1), RGB(0xa1b5be), RGB(0x4dadd2), RGB(0xba7b4a) };
static void start_arrival(void) {
	arrival_start = motion_clock;
	int a = motions[player].slot[4].samples;
	int b = trainer_id < 0 ? 0 : motions[opponent_actor].slot[3].samples;
	arrival_samples = max2(a, b);
}
#include "scene.h"
static void field(void) {
	const Map *m = maps + game.map;
	world_view();
	int climate = weather[game.map];
	bool particles = climate == 1 || climate == 3 || climate == 4 || climate == 5;
	if (particles && mode != TITLE) {
		for (int i = 0; i < 56; i++) {
			int x = (i * 143 + (climate == 4 ? frame * 5 : frame / 2)) % 400;
			int y = (i * 97 + (climate == 1 ? frame * 4 : frame / 2)) % 240;
			if (climate == 5) {
				rect(top, x, y, 29, 1, RGB(0xc5dfdf));
			} else {
				rect(top, x, y, climate == 1 ? 1 : 2, climate == 1 ? 6 : 2, climate == 4 ? GOLD : WHITE);
			}
		}
	}
	if (mode == TITLE) {
		return;
	}
	static int lastMap = -1, entered;
	if (lastMap != game.map) {
		lastMap = game.map;
		entered = frame;
	}
	if (frame - entered > 57) {
		showHud = mode == MESSAGE || particles;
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
	panel(bottom, 5 + i * 79, 192, 73, 44, bg);
	if (ui_put(bottom, UI_ICON_PARTY + i, 26 + i * 79, 194)) {
		center(bottom, 41 + i * 79, 226, name, 1, bg == INK ? WHITE : NIGHT, 11);
		return;
	}
	center(bottom, 41 + i * 79, 210, name, 1, bg == INK ? WHITE : NIGHT, 11);
}
#include "dexnav_ui.h"
static void field_menu_page(void) {
	panel(bottom, 0, 0, 320, 240, NIGHT);
	if (mode == APPROACH || mode == CASCADE) {
		center(bottom, 160, 110, mode == APPROACH ? "A Trainer spotted you!" : "Waterfall", 2, GOLD, 24);
		return;
	}
	if (mode >= SAVE_CONFIRM) {
		char use[48];
		snprintf(use, sizeof use, "Use %s?", mode == USE_CONFIRM && pending_object->kind == RETURN_SURFACE ? "Dive to surface" : action_name[pending_action]);
		if (mode == REPEL_CONFIRM) {
			snprintf(use, sizeof use, "Use another %.28s?", items[repel_item].name);
		}
		Text caption = mode == SAVE_CONFIRM ? "Save and replace any old save?" : mode == LOAD_CONFIRM ? "Load and lose unsaved progress?"
				: mode == ESCAPE_CONFIRM															  ? "Use one Escape Rope?"
																									  : use;
		center(bottom, 160, 72, caption, 1, GOLD, 46);
		panel(bottom, 12, 122, 142, 44, INK);
		center(bottom, 83, 140, "B Cancel", 1, WHITE, 18);
		panel(bottom, 166, 122, 142, 44, MINT);
		center(bottom, 237, 140, "A Confirm", 1, NIGHT, 18);
		return;
	}
	center(bottom, 160, 12, mode == PARTY_ACTIONS ? species[roster.team[choice].id].name : mode == FIELD_MENU ? "Menu"
																											  : "Registered items",
			2, MINT, 22);
	int n = menu_length();
	for (int i = 0; i < n; i++) {
		int y = 34 + i * 28;
		panel(bottom, 12, y, 296, 25, menu_cursor == i ? MINT : INK);
		center(bottom, 160, y + 9, mode == PARTY_ACTIONS ? member_options[i].name : mode == FIELD_MENU ? (ultra_rules && i == 3 ? "Ride Pager" : field_options[i])
																									   : action_name[shortcuts[i]],
				1, menu_cursor == i ? NIGHT : WHITE, 40);
	}
	center(bottom, 160, 216, "A Select     B Back", 1, WHITE, 36);
}
static void nav(void) {
	const Map *m = maps + game.map;
	char s[64];
	rect(bottom, 0, 0, 320, 240, NIGHT);
	ui_put(bottom, UI_FIELD, 0, 0);
	ui_put(bottom, UI_HEADER, 0, 0);
	ui_draw(bottom, UI_HEADER, 160, 0, 160, 30, true);
	label(bottom, 12, 12, "START  WORLD MAP", 1, MINT, 20);
	snprintf(s, sizeof s, "%s   /   %d", player_name, game.coins);
	label(bottom, 155, 12, ultra_rules ? "SELECT   CAMERA" : m->ne ? "SELECT   DEXNAV"
																   : s,
			1, (ultra_rules || m->ne) ? GOLD : WHITE, 26);
	if (ui_pixels[UI_FIELD]) {
		rect(bottom, 154, 30, 12, 151, NIGHT);
	}
	panel(bottom, 7, 30, 149, 151, INK);
	int mag = bound(min2(132 / m->w, 115 / m->h), 1, 10);
	int mw = min2(132, m->w * mag), mh = min2(115, m->h * mag);
	int start_x = bound(game.x * mag - mw / 2, 0, m->w * mag - mw);
	int start_y = bound(game.y * mag - mh / 2, 0, m->h * mag - mh);
	int left = 81 - mw / 2, up = 98 - mh / 2;
	for (int y = 0; y < mh; y++) {
		for (int x = 0; x < mw; x++) {
			const Cell *c = cell(m, (start_x + x) / mag, (start_y + y) / mag);
			bottom[lcd_index(left + x, up + y)] = rail(c->detail) ? RGB(0x3f536e) : slope(c->detail) ? RGB(0xc47239)
					: c->detail == 11																 ? RGB(0x299460)
					: c->wall && ground_kind[c->ground] != 5										 ? RGB(0x427a60)
																									 : colors[ground_kind[c->ground]];
		}
	}
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		int x = v->x * mag + mag / 2 - start_x, y = v->y * mag + mag / 2 - start_y;
		if (!same_level(v, travel == 4) || x < 0 || y < 0 || x >= mw || y >= mh || hidden_pickup(v) || (v->kind == PICKUP && picked(j))) {
			continue;
		}
		rect(bottom, left + x - 1, up + y - 1, 3, 3, v->kind == WARP ? WHITE : NIGHT);
	}
	int px = left + game.x * mag + mag / 2 - start_x, py = up + game.y * mag + mag / 2 - start_y;
	oval(bottom, px, py, 4, 4, WHITE);
	oval(bottom, px, py, 3, 3, RGB(0xef574b));
	if (search.active) {
		scanner_marker(mag, left, up, start_x, start_y, mw, mh);
	} else if (field_log.repel) {
		snprintf(s, sizeof s, "Repel   %d steps", field_log.repel);
		center(bottom, 81, 164, s, 1, GOLD, 22);
	} else {
		center(bottom, 81, 164, m->name, 1, WHITE, 22);
	}
	const Species *smon = species + lead.id;
	panel(bottom, 164, 30, 149, 151, INK);
	const char *status = riding() ? ride_names[pager.active] : rail(terrain_here()) ? "ACRO RAIL"
			: slope(terrain_here())													? (walk.slipping ? "SLIDING" : "CLIMBING")
			: travel == 4															? (areas[game.map].underwater ? "DIVE" : "SURF")
			: travel == 3															? (acro_bike ? "ACRO BIKE" : "MACH BIKE")
																					: "PARTNER";
	center(bottom, 239, 42, frame < field_until ? ability_of(&lead)->name : status, 1, CYAN, 19);
	creature(bottom, lead.id, 239, 103, 52);
	center(bottom, 239, 115, smon->name, 2, WHITE, 11);
	snprintf(s, sizeof s, "Lv %d    %d / %d HP", lead.level, lead.hp, ceiling_hp(&lead));
	center(bottom, 239, 143, s, 1, GOLD, 22);
	meter(bottom, 180, 161, 117, lead.hp, ceiling_hp(&lead));
	if (search.active) {
		tracking_panel();
	}
	button(0, "L Party", MINT);
	button(1, "R Bag", GOLD);
	button(2, "X Menu", INK);
	if (ultra_rules && pager.active == STOUTLAND && pager.action) {
		scent_panel();
	}
	button(3, ultra_rules ? "Y Rides" : "Y Items", INK);
}
static void atlas(void) {
	const Map *m = maps + destination;
	rect(bottom, 0, 0, 320, 240, NIGHT);
	int first = destination / ATLAS_PAGE * ATLAS_PAGE;
	int end = min2(first + ATLAS_PAGE, num_maps);
	if (num_maps > ATLAS_PAGE) {
		char title_line[52];
		snprintf(title_line, sizeof title_line, "%s   %d/%d", fly_only ? (ultra_rules ? "GLIDE STOPS" : "FLY STOPS") : "WORLD MAP", first / ATLAS_PAGE + 1, (num_maps + ATLAS_PAGE - 1) / ATLAS_PAGE);
		panel(bottom, 5, 3, 51, 24, INK);
		panel(bottom, 264, 3, 51, 24, INK);
		center(bottom, 30, 11, "< Prev", 1, MINT, 8);
		center(bottom, 290, 11, "Next >", 1, MINT, 8);
		center(bottom, 160, 4, title_line, 1, WHITE, 32);
		center(bottom, 160, 17, fly_only ? "Select  Show all" : ultra_rules ? "Select  Glide stops"
																			: "Select  Fly stops",
				1, CYAN, 32);
	} else {
		center(bottom, 160, 8, "WORLD MAP", 2, WHITE, 18);
	}
	panel(bottom, 6, 31, 308, 132, INK);
	for (int i = first; !fly_only && i < end; i++) {
		for (int j = 0; j < maps[i].n; j++) {
			unsigned key = event_key(maps + i, j);
			int to = key >> 8;
			if ((key & 255) != WARP || to < first || to >= end) {
				continue;
			}
			int x = pin_x(i), y = pin_y(i);
			int dx = pin_x(to) - x, dy = pin_y(to) - y;
			int n = max2(abs(dx), abs(dy));
			for (int k = 1; k < n; k++) {
				rect(bottom, x + dx * k / n, y + dy * k / n, 2, 2, RGB(0x446886));
			}
		}
	}
	for (int j = first; j < end; j++) {
		if (!atlas_stop(j)) {
			continue;
		}
		int x = pin_x(j), y = pin_y(j);
		if (j == destination) {
			oval(bottom, x, y, 8, 8, GOLD);
		}
		oval(bottom, x, y, 5, 5, j == game.map ? MINT : map_visited(j) ? WHITE
																	   : RGB(0x8099b0));
		if (maps[j].flags & FLY_IN) {
			oval(bottom, x, y, 2, 2, INK);
		}
	}
	if (num_maps > ATLAS_PAGE) {
		char place[80];
		snprintf(place, sizeof place, "#%d  %.39s", destination + 1, m->name);
		center(bottom, 160, 168, place, 1, WHITE, 48);
	} else {
		center(bottom, 160, 168, m->name, 1, WHITE, 48);
	}
	center(bottom, 160, 181, *m->group ? m->group : (num_maps > ATLAS_PAGE ? "Up / Down  Pages    Left / Right  Maps" : "D-pad or tap a pin"), 1, CYAN, 48);
	if (ultra_rules) {
		const char *commands[] = { "A  Glide", "X  Rope", "B  Back" };
		for (int i = 0; i < 3; i++) {
			panel(bottom, i * 106 + 3, 198, 101, 37, i == 2 ? MINT : INK);
			center(bottom, 53 + i * 106, 213, commands[i], 1, i == 2 ? NIGHT : WHITE, 14);
		}
		return;
	}
	const char *buttons[] = { "A Fly", "X Rope", travel == 3 && !acro_bike ? "Y Walk" : "Y Mach", travel == 3 && acro_bike ? "R Walk" : "R Acro", "L Surf", "B Back" };
	for (int i = 0; i < 6; i++) {
		int x = i * 320 / 6;
		panel(bottom, x + 2, 198, 49, 37, i == 5 ? MINT : INK);
		center(bottom, x + 26, 213, buttons[i], 1, i == 5 ? NIGHT : WHITE, 8);
	}
}
static void rod_menu(void) {
	int mask = available_rods();
	rect(bottom, 0, 0, 320, 240, NIGHT);
	label(bottom, 17, 17, "FISHING", 2, WHITE, 12);
	char line[32];
	if (ultra_rules) {
		snprintf(line, sizeof line, "%s", riding() ? "Lapras" : "Shore");
	} else {
		snprintf(line, sizeof line, "Chain  %d", fishing.chain);
	}
	label(bottom, 217, 21, line, 1, MINT, 16);
	for (int i = 0; i < 3; ++i) {
		bool active = mask & (1 << i), chosen = fishing.rod == FISH + i;
		int y = 49 + i * 44;
		panel(bottom, 12, y, 296, 40, chosen ? MINT : INK);
		label(bottom, 28, y + 13, rod_name(FISH + i), 2, chosen ? NIGHT : active ? WHITE
																				 : CYAN,
				13);
		if (!active) {
			label(bottom, 195, y + 16, "Unavailable", 1, CYAN, 16);
		} else if (chosen) {
			label(bottom, 260, y + 14, ">", 2, NIGHT, 1);
		}
	}
	panel(bottom, 12, 190, 103, 42, INK);
	panel(bottom, 119, 190, 189, 42, GOLD);
	center(bottom, 63, 207, "B Back", 1, WHITE, 12);
	center(bottom, 214, 207, "A   Cast line", 1, NIGHT, 19);
}
static void fishing_panel(void) {
	int ticks = fishing_ticks();
	bool bite = fishing.bite, casting = !bite && ticks < CAST_TICKS;
	char line[48];
	rect(bottom, 0, 0, 320, 240, NIGHT);
	label(bottom, 16, 14, rod_name(fishing.rod), 2, WHITE, 12);
	if (ultra_rules) {
		snprintf(line, sizeof line, "%s", riding() ? "Lapras" : "Shore");
	} else {
		snprintf(line, sizeof line, "Chain  %d", fishing.chain);
	}
	label(bottom, 217, 18, line, 1, MINT, 16);
	panel(bottom, 12, 45, 296, 122, INK);
	center(bottom, 160, 76, bite ? "A bite!" : casting ? "Casting..."
													   : "Waiting...",
			2, bite ? GOLD : WHITE, 20);
	if (bite) {
		rect(bottom, 44, 113, 232, 9, NIGHT);
		rect(bottom, 44, 113, 232 * max2(0, fishing.window - ticks) / fishing.window, 9, GOLD);
	} else {
		for (int i = 0; i < 3; i++) {
			oval(bottom, 137 + i * 23, 117, 4, 4, (ticks / 9) % 3 == i ? MINT : NIGHT);
		}
	}
	center(bottom, 160, 142, bite ? "A or tap to reel in!" : "Wait for the float to dip.", 1, WHITE, 42);
	panel(bottom, 12, 183, 296, 44, bite ? GOLD : INK);
	center(bottom, 160, 199, bite ? "A   Reel in" : "B   Cancel", 2, bite ? NIGHT : CYAN, 20);
}
static void shore_menu(void) {
	bool fish = available_rods() != 0;
	int w = fish ? 96 : 144;
	panel(bottom, 8, 36, 304, 120, NIGHT);
	center(bottom, 160, 48, "At the shore", 2, WHITE, 22);
	panel(bottom, 18, 70, 284, 31, INK);
	center(bottom, 160, 82, species[roster.team[shore_slot].id].name, 1, GOLD, 32);
	if (next_surfer(shore_slot, 1) != shore_slot) {
		center(bottom, 41, 80, "<", 2, CYAN, 1);
		center(bottom, 279, 80, ">", 2, CYAN, 1);
	}
	for (int x = 16; x < 304; x += w) {
		panel(bottom, x + 2, 105, w - 4, 43, x == 16 ? MINT : INK);
		center(bottom, x + w / 2, 123, x == 16 ? "A  Surf" : x + w == 304 ? "B  Back"
																		  : "X  Fish",
				1, x == 16 ? NIGHT : WHITE, 14);
	}
}

static void landing(void) {
	if (cover) {
		rect(top, 0, 0, 400, 240, NIGHT);
		if (!paged_world || load_art(cover)) {
			blit(top, cover, 0, 0, 400, 240);
		}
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
	creature(bottom, lead.id, 160, 115, 82);
	center(bottom, 160, 132, species[lead.id].name, 2, WHITE, 24);
	if (!ui_put(bottom, UI_START, 0, 179)) {
		panel(bottom, 14, 171, 140, 46, MINT);
	}
	if (!ui_put(bottom, UI_LOAD, 160, 179)) {
		panel(bottom, 166, 171, 140, 46, INK);
	}
	if (ui_ink[UI_START] != 3) {
		center(bottom, 84, 187, "A  Start", 2, ui_text(UI_START, INK), 10);
	}
	if (ui_ink[UI_LOAD] != 3) {
		center(bottom, 236, 187, "Y  Load", 2, ui_text(UI_LOAD, WHITE), 10);
	}
}
#include "battle_ui.h"
static void show_trainer_card(void) {
	char line[80];
	ui_tile(bottom, UI_CARD, 0, 0, 320, 240);
	if (ui_pixels[UI_CARD]) {
		panel(bottom, 8, 4, 304, 56, NIGHT);
		panel(bottom, 8, 210, 304, 24, NIGHT);
	}
	center(bottom, 160, 12, "TRAINER CARD", 2, MINT, 20);
	center(bottom, 160, 35, player_name, 1, WHITE, 38);
	int wins = 0;
	for (int i = 0; i < num_trainers; ++i) {
		wins += !!game.won[i];
	}
	snprintf(line, sizeof line, "Trainers defeated %d     Funds %d", wins, game.coins);
	center(bottom, 160, 49, line, 1, GOLD, 44);
	for (int i = 0; i < 8; i++) {
		int id = UI_BADGE1 + i, x = 49 + 74 * (i % 4), y = 98 + 73 * (i / 4);
		panel(bottom, x - 33, y - 33, 66, 66, INK);
		if (!ui_put(bottom, id, x - ui_size[id][0] / 2, y - ui_size[id][1] / 2)) {
			oval(bottom, x, y, 13, 13, NIGHT);
		}
	}
	center(bottom, 160, 219, "B   Back to party", 1, WHITE, 36);
}
static void inventory(void) {
	if (mode == JOURNAL || mode == TREAT) {
		field_pages();
		return;
	}
	char s[96];
	rect(bottom, 0, 0, 320, 240, NIGHT);
	if (mode == PARTY) {
		if (trainer_card) {
			show_trainer_card();
			return;
		}
		const Partner *p = roster.team + choice;
		const Species *mon = species + p->id;
		if (ui_put(top, UI_PARTY_TOP, 0, 0)) {
			showHud = true;
			creature(top, p->id, 200, 141, 118);
			panel(top, 32, 190, 336, 34, NIGHT);
			snprintf(s, sizeof s, "%.18s   Lv %d", mon->name, p->level);
			center(top, 200, 200, s, 2, WHITE, 27);
		}
		if (ui_put(bottom, UI_PARTY_BG, 0, 0)) {
			panel(bottom, 7, 3, 306, 48, NIGHT);
			panel(bottom, 7, 54, 306, 149, INK);
			panel(bottom, 7, 205, 306, 32, NIGHT);
		}
		snprintf(s, sizeof s, "PARTY  %d / %d     SELECT  Card", choice + 1, team_size());
		center(bottom, 160, 10, s, 1, CYAN, 40);
		center(bottom, 160, 33, mon->name, 2, p->training.shiny ? GOLD : MINT, 24);
		if (party_details) {
			move_summary(p);
		} else {
			center(bottom, 160, 58, mon->types, 1, WHITE, 48);
			center(bottom, 160, 72, ability_of(p)->name, 1, GOLD, 46);
			snprintf(s, sizeof s, "%s nature", natures[p->nature].name);
			center(bottom, 160, 85, s, 1, CYAN, 46);
			snprintf(s, sizeof s, "Lv %d    HP %d/%d    %s", p->level, p->hp, ceiling_hp(p), conditions[p->condition]);
			center(bottom, 160, 99, s, 1, WHITE, 44);
			if (ui_put(bottom, UI_HP, 120, 111)) {
				int hp = p->hp, maximum = ceiling_hp(p);
				rect(bottom, 134, 115, hp ? max2(1, 64 * hp / maximum) : 0, 3, hp * 5 <= maximum ? PEACH : hp * 2 <= maximum ? GOLD
																															 : MINT);
			} else {
				meter(bottom, 66, 115, 188, p->hp, ceiling_hp(p));
			}
			snprintf(s, sizeof s, "ATK %d    DEF %d    SPEED %d", stat_value(p, 1, 0), stat_value(p, 2, 0), stat_value(p, 5, 0));
			center(bottom, 160, 135, s, 1, WHITE, 45);
			snprintf(s, sizeof s, "SP. ATK %d    SP. DEF %d", stat_value(p, 3, 0), stat_value(p, 4, 0));
			center(bottom, 160, 152, s, 1, WHITE, 45);
			if (p->level < 100 && ui_put(bottom, UI_XP, 110, 163)) {
				rect(bottom, 128, 167, 80 * p->xp / growth(p), 3, MINT);
			}
			snprintf(s, sizeof s, "XP %d / %d", p->xp, growth(p));
			center(bottom, 160, 176, p->level == 100 ? "MAX LEVEL" : s, 1, MINT, 45);
			const History *h = &journey.partners[choice];
			snprintf(s, sizeof s, "Wins %u   Friends %u   Rep %d   %s", h->wins, h->friendship, reputation(), h->held ? items[h->held - 1].name : "");
			center(bottom, 160, 193, s, 1, WHITE, 48);
		}
		snprintf(s, sizeof s, "X  Exp. Share %s    Y  Field guide", !share_available() ? "LOCKED" : field_log.share ? "ON"
																													: "OFF");
		center(bottom, 160, 208, s, 1, MINT, 48);
		center(bottom, 160, 225, party_details ? "R  Stats       A  Actions     B  Back" : "R  Moves       A  Actions     B  Back", 1, CYAN, 46);
		return;
	}
	int n = mode == BOX ? roster.count : num_items;
	if (mode == BAG) {
		int id = items[choice].effect == CAPSULE ? UI_BALL : (is_medicine(choice) ? UI_MEDICINE : UI_KEY);
		if (ui_put(top, UI_BAG_TOP, 0, 0)) {
			showHud = true;
			panel(top, 45, 115, 316, 46, NIGHT);
			ui_put(top, id, 54, 122);
			label(top, 94, 124, items[choice].name, 2, WHITE, 21);
			snprintf(s, sizeof s, "In bag   %d", game.stock[choice]);
			label(top, 94, 145, s, 1, MINT, 38);
		}
		if (ui_put(bottom, UI_BAG_BG, 0, 30)) {
			panel(bottom, 8, 197, 304, 39, NIGHT);
		}
		ui_put(bottom, id, 16, 6);
	} else if (mode == BOX) {
		ui_tile(bottom, UI_WALL, 0, 0, 320, 240);
		ui_put(bottom, UI_BOX_TITLE, 70, 10);
		if (ui_pixels[UI_WALL]) {
			panel(bottom, 8, 215, 304, 21, NIGHT);
		}
	}
	center(bottom, 160, 18, mode == BOX ? "Storage" : mode == BAG ? "Bag"
																  : "Shop",
			2, GOLD, 20);
	int start = bound(choice - 3, 0, max2(0, n - 6));
	for (int i = start; i < min2(start + 6, n); i++) {
		int y = 46 + (i - start) * 25;
		if (mode == BOX) {
			snprintf(s, sizeof s, "%s    Lv %d", species[roster.team[i].id].name, roster.team[i].level);
		} else {
			snprintf(s, sizeof s, "%s   %s %d", items[i].name, mode == MARKET ? "Cost" : "x", mode == MARKET ? items[i].price : game.stock[i]);
		}
		int row = ui_variant(UI_ROW, choice == i);
		if (mode != BAG || !ui_draw(bottom, row, 12, y, 296, 22, false)) {
			panel(bottom, 12, y, 296, 22, i == choice ? MINT : INK);
		}
		if (mode == BOX && choice == i) {
			ui_put(bottom, UI_HAND, 1, y - 4);
		}
		Pixel fg = i == choice ? NIGHT : WHITE;
		label(bottom, 24, y + 7, s, 1, mode == BAG ? ui_text(row, fg) : fg, 45);
	}
	if (mode == BAG) {
		int held = journey.partners[0].held;
		snprintf(s, sizeof s, "Holding  %s", held ? items[held - 1].name : "Nothing");
		center(bottom, 160, 203, s, 1, GOLD, 48);
	}
	center(bottom, 160, 222, mode == BAG ? (ultra_rules ? "A Use   X Hold   B Close" : "A Use   X Hold   Y Register   B Close") : "Up / Down    A Select    B Close", 1, WHITE, 48);
}
int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	static int loaded;
	if (!upper || !lower || upper == lower) {
		return 1;
	}
	top = upper;
	bottom = lower;
	if (!loaded) {
		loaded = load_world() && graphics_init() ? 1 : -1;
		if (loaded > 0) {
			rng ^= (uint32_t)osGetTime();
			start_party();
			audio_start();
			if (limit_fps) {
				C3D_FrameRate(40.0f);
			}
		}
	}
	if (loaded < 0 || stream_error) {
		rect(top, 0, 0, 400, 240, NIGHT);
		rect(bottom, 0, 0, 320, 240, NIGHT);
		center(top, 200, 110, stream_error ? "Missing game data" : "Invalid project data", 2, WHITE, 31);
		center(bottom, 160, 110, stream_error ? "Reinstall the complete CIA." : "Rebuild with the matching editor.", 1, GOLD, 48);
		if (held & KEY_START) {
			audio_finish();
			return 1;
		}
		return 0;
	}
	frame++;
	motion_clock = svcGetSystemTick() * 30;
	clock_ms = motion_clock / (30ull * SYSCLOCK_ARM11 / 1000);
	rng += held;
	int previous_mode = mode;
	if (mode == FIELD && expired_repel && !step) {
		repel_prompt();
		prior = held;
	} else {
		input(held, tx, ty);
	}
	if (stream_error) {
		return 0;
	}
	if (mode != BATTLE || phase != READY || menu != COMMAND || held) {
		command_start = clock_ms;
	}
	if (mode != FIELD || previous_mode != FIELD) {
		walk.stamp = motion_clock;
		walk.moving = false;
		walk.turn = 0;
		walk.speed = walk.lean = 0;
	}
	if (mode == BATTLE && previous_mode != BATTLE && (trainer_id < 0 || party_index == 0)) {
		beat_start = clock_ms;
		start_arrival();
	}
	if (sound_state == 1 && mode != TITLE) {
		if (mode == BATTLE && previous_mode != BATTLE) {
			if (!sound_battle) {
				int id = trainer_id < 0 ? themes[game.map][5] : match[trainer_id][1];
				if (id) {
					play_clip(&music, id, clips[id].fade > 0);
				}
				sound_battle = 1;
				play_clip(&call, cry[enemy.id], false);
				pending_cry = cry[lead.id];
			} else if (enemy.hp && previous_mode == MESSAGE) {
				play_clip(&call, cry[enemy.id], false);
			}
		}
		if (mode == FIELD && (sound_battle || game.map != sound_map || (previous_mode == FIELD && (held & KEY_Y)))) {
			bool entering = !sound_battle;
			sound_battle = 0;
			map_music(entering);
		}
		pump_sound();
	}
	if ((held & KEY_START) && (held & KEY_SELECT)) {
		audio_finish();
		return 1;
	}
	// Citro3D advances its presentation counter twice per three VBlanks
	// at 40 FPS. Keep input, clocks and audio running on held refreshes.
	if (limit_fps) {
		static uint32_t last_present;
		uint32_t present = C3D_FrameCounter(0);
		if (frame != 1 && present == last_present) {
			return PLAY_HOLD;
		}
		last_present = present;
	}
	begin_scene();
	if (stream_error) {
		C3D_FrameEnd(0);
		return 0;
	}
	if (mode == TITLE) {
		landing();
		if (sound_state < 0) {
			center(bottom, 160, 222, "Audio off - check /3ds/dspfirm.cdc", 1, GOLD, 48);
		}
	} else if (mode == BATTLE) {
		battle();
	} else {
		field();
		nav();
		if (mode >= FIELD_MENU && mode <= CASCADE) {
			field_menu_page();
		} else if (mode == GLIDE) {
			flight_page();
		} else if (mode == RIDE_PAGER) {
			pager_page();
		} else if (mode == SCANNER) {
			scanner_page();
		} else if (mode == SHORE) {
			shore_menu();
		} else if (mode == RODS) {
			rod_menu();
		} else if (mode == FISHING) {
			fishing_panel();
		} else if (mode == MESSAGE) {
			panel(top, 6, 143, 388, 94, NIGHT);
			panel(top, 11, 170, 378, 62, WHITE);
			ui_dialogue();
			label(top, ui_pixels[UI_TALK] ? 32 : 19, 151, heading, 2, GOLD, 29);
			lines(1);
			if (!ui_put(top, UI_NEXT, 366, 210)) {
				label(top, 372, 215, "A", 1, INK, 1);
			}
		} else if (mode == ATLAS) {
			atlas();
		} else if (mode != FIELD) {
			inventory();
		}
	}
	end_scene(upper);
	return 0;
}
