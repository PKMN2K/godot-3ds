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
	MAX_PAGE = 256 * 256 * 8 + 8 + MAP_MODELS * 8 + MAX_EVENTS * (40 + 4096) + 128 * 20 };
typedef struct {
	uint64_t offset;
	unsigned bytes;
	uint8_t *data;
	bool modern;
} MapPage;
static MapPage pages[MAX_MAPS];
static int live_pages[PAGE_COUNT], live_count;

static int page_slot(const int *ids, int count, int id) {
	for (int i = 0; i < count; i++) {
		if (ids[i] == id) {
			return i;
		}
	}
	return -1;
}

static bool map_directory(int id, bool modern) {
	Map *m = &maps[id];
	MapPage *p = &pages[id];
	m->n = bounded(0, event_stride());
	m->ne = bounded(0, 128);
	m->event_index = static_cast<const uint32_t *>(take(m->n * sizeof(uint32_t)));
	if (!m->event_index) {
		return false;
	}
	for (int i = 0; i < m->n; i++) {
		unsigned code = m->event_index[i];
		int kind = code & 255;
		unsigned ref = code >> 8;
		if (kind > STORAGE || ref >= (unsigned)(kind == WARP ? num_maps : MAX_TRAINERS) ||
				(kind == TRAINER && ref >= (unsigned)num_trainers) || (kind == PICKUP && ref >= (unsigned)num_items)) {
			return false;
		}
	}
	p->modern = modern;
	p->bytes = bounded(m->w * m->h * 4 + m->n * 48 + m->ne * (modern ? 20 : 16), MAX_PAGE);
	p->offset = stream_range(p->bytes);
	return !failures;
}

// The original 4-bit dimensions stay in place for old MTEO pages.
enum { SOLID_FOOTPRINT = 1u << 20,
	MASKED_FOOTPRINT = 1u << 25 };
static int object_width(unsigned descriptor) {
	return 1 + ((descriptor >> 12) & 15) + (((descriptor >> 21) & 3) << 4);
}
static int object_depth(unsigned descriptor) {
	return 1 + ((descriptor >> 16) & 15) + (((descriptor >> 23) & 3) << 4);
}
static bool extended_object(unsigned descriptor) {
	return (descriptor & MASKED_FOOTPRINT) || object_width(descriptor) > 16 || object_depth(descriptor) > 16;
}
static bool read_objects(Map *m) {
	m->model_count = bounded(0, MAP_MODELS);
	m->placement_count = bounded(0, m->w * m->h);
	m->palette = static_cast<const ObjectBrush *>(take(m->model_count * sizeof(ObjectBrush)));
	m->placements = static_cast<const uint32_t *>(take(m->placement_count * sizeof(uint32_t)));
	if (!m->palette || !m->placements || failures || m->model_count > m->placement_count) {
		return false;
	}
	m->max_depth = 1;
	for (int i = 0; i < m->model_count; i++) {
		const ObjectBrush *b = m->palette + i;
		unsigned d = b->descriptor;
		if (object_depth(d) > m->max_depth) {
			m->max_depth = object_depth(d);
		}
		if ((d & 4095) >= (unsigned)object_count || d >> 26 || ((d & MASKED_FOOTPRINT) && (d & SOLID_FOOTPRINT)) || !(b->scale > 0 && b->scale <= 64)) {
			return false;
		}
	}
	// Validate row order, footprints, and the compiled collision mask.
	static uint32_t occupied[256 * 256 / 32];
	memset(occupied, 0, ((m->w * m->h + 31) / 32) * sizeof(*occupied));
	for (int i = 0; i < m->placement_count; i++) {
		unsigned v = m->placements[i];
		int x = (v >> 8) & 255, y = v >> 16, slot = v & 255;
		if (slot >= m->model_count || y >= m->h || (i && v <= m->placements[i - 1])) {
			return false;
		}
		unsigned d = m->palette[slot].descriptor;
		int right = x + object_width(d), bottom = y + object_depth(d);
		if (right > m->w || bottom > m->h) {
			return false;
		}
		for (int row = y; row < bottom; row++) {
			for (int col = x; col < right; col++) {
				int at = row * m->w + col;
				uint32_t bit = 1u << (at % 32);
				const Cell *cell_at = m->cells + at;
				if ((occupied[at / 32] & bit) || ((d & SOLID_FOOTPRINT) && (!cell_at->wall || cell_at->reserved))) {
					return false;
				}
				occupied[at / 32] |= bit;
			}
		}
	}
	return true;
}

static bool read_page(Map *m, bool modern) {
	m->cells = static_cast<const Cell *>(take(m->w * m->h * sizeof(Cell)));
	if (!m->cells) {
		return 0;
	}
	for (int j = 0; j < m->w * m->h; j++) {
		const Cell *c = m->cells + j;
		bool track = rail(c->detail) || slope(c->detail);
		if (c->reserved > 3 || (c->reserved > 1 && (ground_kind[c->ground] != 5 || c->wall))) {
			return false;
		}
		if (track && (c->wall || c->reserved || ground_kind[c->ground] == 5 || !(m->flags & BIKE_OK) || j == m->y * m->w + m->x)) {
			return 0;
		}
		if (!ground_kind[c->ground] || (!track && c->detail && (c->detail < 7 || c->detail > 12))) {
			return 0;
		}
	}
	if (object_format && !read_objects(m)) {
		return false;
	}
	if (!paged_world) {
		m->n = bounded(0, event_stride());
		if (m->n && !(m->events = static_cast<Event *>(calloc(m->n, sizeof(Event))))) {
			return false;
		}
	}
	for (int j = 0; j < m->n; j++) {
		Event *v = m->events + j;

		v->kind = bounded(TALK, STORAGE);
		v->x = bounded(0, m->w - 1);
		v->y = bounded(0, m->h - 1);
		v->ref = bounded(0, (v->kind == WARP ? num_maps : MAX_TRAINERS) - 1);
		if (paged_world && m->event_index[j] != ((unsigned)v->kind | ((unsigned)v->ref << 8))) {
			return 0;
		}
		v->dx = bounded(0, 999999);
		v->dy = bounded(0, 255);
		v->art = bounded(0, art_count);
		v->sx = bounded(-1, v->kind == WARP ? 65535 : 1);
		v->sy = bounded(-1, v->kind == WARP ? 65535 : 1);
		v->range = bounded(0, 8191);
		if ((v->range & 1023) > (v->kind == WARP ? 257 : 768) || ((v->range & 4096) && v->kind != HEAL)) {
			return false;
		}
		if (v->kind == WARP && (v->range & 1023) == 257 && ((v->sx & 255) > (v->sx >> 8) || (v->sy & 255) > (v->sy >> 8) || v->sx >> 8 >= m->w || v->sy >> 8 >= m->h)) {
			return false;
		}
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
	m->wild = static_cast<const Encounter *>(take(m->ne * sizeof(Encounter)));
	m->methods = modern ? static_cast<const int *>(take(m->ne * sizeof(int))) : NULL;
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
	m->palette = NULL;
	m->placements = NULL;
	m->model_count = m->placement_count = 0;
	m->wild = NULL;
	m->methods = NULL;
	m->events = NULL;
	int slot = page_slot(live_pages, live_count, id);
	if (slot >= 0) {
		live_pages[slot] = live_pages[--live_count];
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
	if (live_count == PAGE_COUNT) {
		// A save check or a non-prefetched door must not evict the active map.
		int slot = live_pages[0] == game.map ? 1 : 0;
		release_map(live_pages[slot]);
	}
	Map *m = maps + id;
	if (p->bytes % 4) {
		stream_error = true;
		return false;
	}
	// Keep decoded records and the data they point into in one allocation.
	p->data = static_cast<uint8_t *>(malloc(p->bytes + m->n * sizeof(Event)));
	if (!p->data || !stream_read(p->offset, p->data, p->bytes)) {
		stream_error = true;
		release_map(id);
		return false;
	}
	live_pages[live_count++] = id;
	m->events = (Event *)(p->data + p->bytes);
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
	int keep[PAGE_COUNT] = { id };
	int count = 1;
	Map *m = maps + id;
	for (int i = 0; i < m->n && count < PAGE_COUNT; i++) {
		unsigned key = event_key(m, i);
		int to = key >> 8;
		if ((key & 255) == WARP && page_slot(keep, count, to) < 0) {
			keep[count++] = to;
		}
	}
	for (int i = live_count - 1; i >= 0; i--) {
		if (page_slot(keep, count, live_pages[i]) < 0) {
			release_map(live_pages[i]);
		}
	}
	for (int i = 0; i < count; i++) {
		if (!fetch_map(keep[i])) {
			return false;
		}
	}
	for (int i = 0; i < m->n; i++) {
		const Event *e = m->events + i;
		if (e->kind == WARP && page_slot(keep, count, e->ref) >= 0) {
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
