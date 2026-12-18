/**************************************************************************/
/*  world_pages.h                                                         */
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

#ifndef WORLD_PAGES_H
#define WORLD_PAGES_H

// Warps, event identities and map settings are always available to the atlas,
// saves and evolution checks. The heavy rows only live in three map pages.
enum { PAGE_COUNT = 3,
	MAX_PAGE = 256 * 256 * 4 + MAX_EVENTS * (40 + 4096) + 128 * 20 };
typedef struct {
	uint64_t offset;
	unsigned bytes;
	uint8_t *data;
	bool modern;
} MapPage;
static MapPage pages[MAX_MAPS];

static bool map_directory(int id, bool modern) {
	Map *m = &maps[id];
	MapPage *p = &pages[id];
	m->n = bounded(0, MAX_EVENTS);
	m->ne = bounded(0, 128);
	for (int i = 0; i < m->n; i++) {
		unsigned code = word();
		int kind = code & 255;
		unsigned ref = code >> 8;
		if (kind > STORAGE || ref >= MAX_TRAINERS || (kind == WARP && ref >= (unsigned)num_maps) ||
				(kind == TRAINER && ref >= (unsigned)num_trainers) || (kind == PICKUP && ref >= (unsigned)num_items)) {
			return false;
		}
		m->events[i].kind = kind;
		m->events[i].ref = ref;
	}
	p->modern = modern;
	p->bytes = bounded(m->w * m->h * 4 + m->n * 48 + m->ne * (modern ? 20 : 16), MAX_PAGE);
	p->offset = stream_range(p->bytes);
	return !failures;
}

static bool read_page(Map *m, bool modern) {
	m->cells = take(m->w * m->h * sizeof(Cell));
	if (!m->cells) {
		return 0;
	}
	for (int j = 0; j < m->w * m->h; j++) {
		const Cell *c = m->cells + j;
		bool track = rail(c->detail) || slope(c->detail);
		if (track && (c->wall || c->reserved || c->ground == 5 || !(m->flags & BIKE_OK) || j == m->y * m->w + m->x)) {
			return 0;
		}
		if (c->ground < 1 || c->ground > 6 || (!track && c->detail && (c->detail < 7 || c->detail > 11))) {
			return 0;
		}
	}
	if (!paged_world) {
		m->n = bounded(0, MAX_EVENTS);
	}
	for (int j = 0; j < m->n; j++) {
		Event *v = m->events + j;
		int expected_kind = v->kind, expected_ref = v->ref;
		v->kind = bounded(TALK, STORAGE);
		v->x = bounded(0, m->w - 1);
		v->y = bounded(0, m->h - 1);
		v->ref = bounded(0, MAX_TRAINERS - 1);
		if (paged_world && (v->kind != expected_kind || v->ref != expected_ref)) {
			return 0;
		}
		v->dx = bounded(0, 999999);
		v->dy = bounded(0, 255);
		v->art = bounded(0, art_count);
		v->sx = bounded(-1, 1);
		v->sy = bounded(-1, 1);
		v->range = bounded(0, 256);
		v->name = text();
		v->text = text();
		if (failures || cell(m, v->x, v->y)->detail >= SLIP_E || (v->kind == WARP && paged_world && !in_map(v->ref, v->dx, v->dy))) {
			return 0;
		}
		if ((v->kind == TRAINER && v->ref >= num_trainers) || (v->kind == PICKUP && v->ref >= num_items)) {
			return 0;
		}
	}
	if (!paged_world) {
		m->ne = bounded(0, 128);
	}
	m->wild = take(m->ne * sizeof(Encounter));
	m->methods = modern ? take(m->ne * sizeof(int)) : NULL;
	if (!m->wild || (modern && !m->methods)) {
		return 0;
	}
	for (int j = 0; j < m->ne; j++) {
		const Encounter *e = m->wild + j;
		if (!valid_habitat(m, j, advanced) || e->id < 0 || e->id >= num_species || e->weight < 1 || e->weight > 9999 || e->lo < 1 || e->hi > 100 || e->hi < e->lo) {
			return 0;
		}
	}
	return !failures;
}

static void release_map(int id) {
	MapPage *p = &pages[id];
	if (!p->data) {
		return;
	}
	Map *m = &maps[id];
	m->cells = NULL;
	m->wild = NULL;
	m->methods = NULL;
	for (int i = 0; i < m->n; i++) {
		m->events[i].name = m->events[i].text = NULL;
	}
	free(p->data);
	p->data = NULL;
}

static bool fetch_map(int id) {
	if (id < 0 || id >= num_maps) {
		return false;
	}
	MapPage *p = &pages[id];
	if (!paged_world || p->data) {
		return true;
	}
	int loaded = 0, victim = -1;
	for (int i = 0; i < num_maps; i++) {
		if (pages[i].data) {
			loaded++;
			if (i != game.map) {
				victim = i;
			}
		}
	}
	if (loaded >= PAGE_COUNT && victim >= 0) {
		release_map(victim);
	}
	p->data = malloc(p->bytes);
	if (!p->data || !stream_read(p->offset, p->data, p->bytes)) {
		stream_error = true;
		release_map(id);
		return false;
	}
	const uint8_t *saved = cursor, *stop = end_data;
	cursor = p->data;
	end_data = cursor + p->bytes;
	bool ok = read_page(maps + id, p->modern) && cursor == end_data;
	cursor = saved;
	end_data = stop;
	if (!ok) {
		stream_error = true;
		release_map(id);
	}
	return ok;
}

static bool activate_region(int id) {
	if (!paged_world) {
		return true;
	}
	// Prefer outgoing destinations in authored order, skipping duplicate doors.
	// Any other door, fly destination or restored save uses the demand path.
	bool keep[MAX_MAPS] = { false };
	keep[id] = true;
	int count = 1;
	Map *m = maps + id;
	for (int i = 0; i < m->n && count < PAGE_COUNT; i++) {
		const Event *e = m->events + i;
		if (e->kind == WARP && !keep[e->ref]) {
			keep[e->ref] = true;
			count++;
		}
	}
	for (int i = 0; i < num_maps; i++) {
		if (!keep[i]) {
			release_map(i);
		}
	}
	if (!fetch_map(id)) {
		return false;
	}
	for (int i = 0; i < num_maps; i++) {
		if (keep[i] && !fetch_map(i)) {
			return false;
		}
	}
	for (int i = 0; i < m->n; i++) {
		const Event *e = m->events + i;
		if (e->kind == WARP && keep[e->ref]) {
			const Cell *c = cell(maps + e->ref, e->dx, e->dy);
			if (c->wall || c->detail >= SLIP_E) {
				stream_error = true;
				return false;
			}
		}
	}
	return true;
}
#endif // WORLD_PAGES_H
