/**************************************************************************/
/*  field_access.h                                                        */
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

#ifndef FIELD_ACCESS_H
#define FIELD_ACCESS_H
// One gate for direct interactions, map controls, shortcuts and event travel.
// Rule values are an item index plus one, a trainer victory, locked, or a
// deliberate bypass. Never infer progress from the presence of a habitat.
enum { USE_SURF,
	USE_FLY,
	USE_CUT,
	USE_SMASH,
	USE_STRENGTH,
	USE_FALLS,
	USE_DIVE,
	USE_MACH,
	USE_ACRO,
	USE_OLD,
	USE_GOOD,
	USE_SUPER,
	USE_ROPE,
	ACTION_COUNT };
static const int field_move[] = { 57, 19, 15, 249, 70, 127, 291 };
static const char *const action_name[] = { "Surf", "Fly", "Cut", "Rock Smash", "Strength", "Waterfall", "Dive", "Mach Bike", "Acro Bike", "Old Rod", "Good Rod", "Super Rod", "Escape Rope" };
static int access_rules[ACTION_COUNT];
typedef struct {
	int art, pose, fish, seat, size;
} Mount;
static Mount mounts[MAX_SPECIES];
static const Mount generic_mount = { 0, 0, 1, 160, 1000 };
static const Mount *mount_for(int id) {
	return id >= 0 && mounts[id].size ? mounts + id : &generic_mount;
}
enum { TREE,
	ROCK,
	BOULDER,
	FALLS,
	DEEP,
	RETURN_SURFACE,
	ROUGH_GROUND,
	FISHING_SPOT,
	JET_ROCK,
	HIDDEN_ITEM };
typedef struct {
	int kind, x, y, to, dx, dy;
} Feature;
typedef struct {
	const Feature *objects;
	int count;
	bool underwater;
} Area;
static Area areas[MAX_MAPS];
static Feature active_objects[128];
static bool strength_on;
static void reset_features(void) {
	const Area *area = &areas[game.map];
	if (area->count) {
		memcpy(active_objects, area->objects, area->count * sizeof(Feature));
	}
	strength_on = false;
}
static bool puzzle_active(void) {
	return areas[game.map].count > 0;
}
static uint32_t layout_id(const Area *area) {
	return checksum(area->objects, area->count * sizeof(Feature));
}
static void save_puzzle(PuzzleSave *p) {
	const Area *area = areas + game.map;
	memset(p, 0, sizeof *p);
	p->layout = layout_id(area);
	p->strength = strength_on;
	for (int i = 0; i < area->count; i++) {
		const Feature *f = active_objects + i;
		if (f->kind < 0) {
			p->removed[i / 32] |= 1u << (i % 32);
		}
		if (f->kind == BOULDER) {
			p->positions[i] = f->x | (f->y << 8);
		}
	}
}
static bool check_puzzle(const PuzzleSave *p, int map) {
	if ((unsigned)map >= (unsigned)num_maps || p->strength > 1) {
		return false;
	}
	const Area *a = areas + map;
	// Edited puzzles restart. Old positions may now be outside the map.
	if (!a->count || p->layout != layout_id(a)) {
		return true;
	}
	for (int i = 0; i < a->count; i++) {
		if (a->objects[i].kind == BOULDER && !in_map(map, p->positions[i] & 255, p->positions[i] >> 8)) {
			return false;
		}
	}
	return true;
}
static void restore_puzzle(const PuzzleSave *p) {
	const Area *a = areas + game.map;
	if (!a->count || p->layout != layout_id(a)) {
		return;
	}
	strength_on = p->strength;
	for (int i = 0; i < a->count; i++) {
		Feature *f = active_objects + i;
		if (f->kind == BOULDER) {
			f->x = p->positions[i] & 255;
			f->y = p->positions[i] >> 8;
		} else if ((f->kind < BOULDER || f->kind == JET_ROCK) && (p->removed[i / 32] & (1u << (i % 32)))) {
			f->kind = -1;
		}
	}
}
static bool read_field_actions(void) {
	memset(access_rules, 0, sizeof access_rules);
	memset(rides, 0, sizeof rides);
	pager = {};
	memset(areas, 0, sizeof areas);
	memset(mounts, 0, sizeof mounts);
	// Optional extension precedes the audio table. Older worlds have no
	// field inventory bindings and therefore no implicit action grants.
	uint32_t tag;
	if (end_data - cursor < 4) {
		return true;
	}
	memcpy(&tag, cursor, 4);
	if (tag == 0x37444952) {
		if (!ultra_rules) {
			return false;
		}
		word();
		for (int i = 1; i < RIDE_COUNT; ++i) {
			RideProfile &r = rides[i];
			r.gate = bounded(-1, 255 + num_trainers);
			if (r.gate > num_items && r.gate < 256) {
				return false;
			}
			r.art = bounded(0, min2(255, art_count));
			r.seat = bounded(0, 4000);
			r.size = bounded(100, 6000);
			r.paired = bounded(0, 1);
			r.forward = bounded(-4000, 4000);
			r.lift = bounded(-4000, 4000);
		}
		if (failures || end_data - cursor < 4) {
			return false;
		}
		memcpy(&tag, cursor, 4);
		if (tag != 0x3141464d) {
			return false;
		}
	}
	if (tag != 0x3141464d) {
		return true;
	}
	word();
	for (int i = 0; i < ACTION_COUNT; i++) {
		int code = bounded(-1, 256 + num_trainers);
		if (code > num_items && (code < 256 || code >= 256 + num_trainers)) {
			return false;
		}
		access_rules[i] = ultra_rules && i != USE_ROPE && i != USE_OLD ? 0 : code;
	}
	int count = bounded(0, num_species);
	while (count--) {
		Mount *p = &mounts[bounded(0, num_species - 1)];
		if (p->size) {
			return false;
		}
		p->art = bounded(0, min2(255, art_count));
		p->pose = bounded(0, 4);
		p->fish = bounded(0, 1);
		p->seat = bounded(0, 4000);
		p->size = bounded(100, 6000);
	}
	count = bounded(0, num_maps);
	while (count--) {
		int id = bounded(0, num_maps - 1);
		Area *p = areas + id;
		p->underwater = bounded(0, 1);
		p->count = bounded(0, 128);
		p->objects = static_cast<const Feature *>(take(p->count * sizeof(Feature)));
		if (!p->objects) {
			return false;
		}
		for (int j = 0; j < p->count; j++) {
			const Feature *f = p->objects + j;
			if ((unsigned)f->kind > (ultra_rules ? HIDDEN_ITEM : RETURN_SURFACE) || !in_map(id, f->x, f->y)) {
				return false;
			}
			if (f->kind == FALLS && (f->to < 0 || f->to >= f->y)) {
				return false;
			}
			if ((f->kind == DEEP || f->kind == RETURN_SURFACE) && !in_map(f->to, f->dx, f->dy)) {
				return false;
			}
		}
	}
	return !failures;
}
static bool unlocked(int action) {
	return (!ultra_rules || action == USE_ROPE || action == USE_OLD) && condition_met(access_rules[action]);
}
static bool protected_move(int serial) {
	if (!ultra_rules && policy.enabled(HM_GUARD)) {
		for (int id : field_move) {
			if (serial == id) {
				return true;
			}
		}
	}
	return false;
}
static bool eligible(int action, int slot) {
	if (slot < 0 || slot >= team_size() || !unlocked(action)) {
		return false;
	}
	if (access_rules[action] == -1 || action >= USE_MACH) {
		return true;
	}
	const Partner *p = roster.team + slot;
	for (int i = 0; i < slots(p); i++) {
		if (technique(p, i)->serial == field_move[action]) {
			return true;
		}
	}
	return false;
}
static int field_user(int action, int from, int delta) {
	int n = team_size();
	for (int i = 1; i <= n; i++) {
		int slot = (from + delta * i + n) % n;
		if (eligible(action, slot)) {
			return slot;
		}
	}
	return -1;
}
static int item_action(int item) {
	for (int i = 0; i < ACTION_COUNT; i++) {
		if ((!ultra_rules || i == USE_ROPE || i == USE_OLD) && access_rules[i] == item + 1) {
			return i;
		}
	}
	return -1;
}
static Feature *object_at(int x, int y) {
	for (int i = 0; i < areas[game.map].count; i++) {
		Feature *f = active_objects + i;
		if (f->kind >= 0 && f->x == x && (f->y == y || (f->kind == FALLS && y >= f->to && y <= f->y))) {
			return f;
		}
	}
	return NULL;
}
static bool feature_at(int x, int y, int kind) {
	const Feature *f = object_at(x, y);
	return f && f->kind == kind;
}
static bool hidden_pickup(const Event *v) {
	return ultra_rules && v->kind == PICKUP && feature_at(v->x, v->y, HIDDEN_ITEM);
}
static bool deck_axis(const Cell *at, int dx, int dy) {
	return at->reserved == 2 ? !dy : at->reserved == 3 ? !dx
													   : true;
}
static bool bridge_path(const Cell *from, const Cell *to, int dx, int dy, bool afloat) {
	if (afloat) {
		return from->reserved <= 1 || to->reserved;
	}
	return deck_axis(from, dx, dy) && deck_axis(to, dx, dy);
}
#endif // FIELD_ACCESS_H
