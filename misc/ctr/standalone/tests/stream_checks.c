/**************************************************************************/
/*  stream_checks.c                                                       */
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

#define play application_play
#include "../game.c"
#undef play

// Build this separate ARM image against a saved project. Visit every map in
// both orders, including destinations which have no door from the last map.
static int visits, first_error, cache_peak, bytes_peak;
#define CHECK(condition)                  \
	do {                                  \
		if (!(condition) && !first_error) \
			first_error = __LINE__;       \
	} while (0)

static void check_area(int id) {
	Map *map = maps + id;
	CHECK(game.map == id && visible_map == id && paged_world && !stream_error);
	if (!map->cells || !paged_world) {
		CHECK(false);
		return;
	}
	bool expected[MAX_MAPS] = { false };
	bool art_needed[256] = { false };
	art_needed[5] = art_needed[player] = true;
	art_needed[impact_art[0]] = art_needed[impact_art[1]] = true;
	expected[id] = true;
	int count = 1;
	for (int i = 0; i < map->n; i++) {
		Event *event = map->events + i;
		CHECK(event->name && event->text);
		art_needed[event->art] = true;
		if (event->kind == WARP && !expected[event->ref] && count < 3) {
			expected[event->ref] = true;
			count++;
		}
	}
	int bytes = 0;
	for (int i = 0; i < num_maps; i++) {
		CHECK(!!pages[i].data == expected[i] && !!maps[i].cells == expected[i]);
		if (pages[i].data) {
			bytes += pages[i].bytes;
		} else {
			CHECK(!maps[i].wild && !maps[i].methods);
			for (int k = 0; k < maps[i].n; k++) {
				CHECK(!maps[i].events[k].name && !maps[i].events[k].text);
			}
		}
	}
	cache_peak = max2(cache_peak, count);
	bytes_peak = max2(bytes_peak, bytes);
	for (int i = 0; i < map->w * map->h; i++) {
		const Cell *c = map->cells + i;
		art_needed[c->ground] = true;
		if (c->detail >= 7 && c->detail <= 11) {
			art_needed[c->detail] = true;
		}
	}
	int vertices = 0;
	for (int i = 1; i <= art_count; i++) {
		CHECK(!!meshes[i].tex == art_needed[i] && !!texture[i].data == art_needed[i]);
		CHECK(!!motions[i].weights == (art_needed[i] && motions[i].bones));
		if (art_needed[i]) {
			CHECK(meshes[i].n == 3 * art[i].count);
			vertices += meshes[i].n;
		}
	}
	CHECK(vertices == staticEnd);
}

int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame < 2 || frame % 2 || stream_error || first_error || visits > num_maps * 2) {
		return r;
	}
	if (visits) {
		check_area(visits <= num_maps ? visits - 1 : num_maps * 2 - visits);
	}
	if (first_error || visits == num_maps * 2) {
		char line[96];
		if (first_error) {
			snprintf(line, sizeof line, "Failed at line %d on map %d.", first_error, game.map);
		} else {
			snprintf(line, sizeof line, "%d visits. Peak %d pages, %d bytes.", visits, cache_peak, bytes_peak);
		}
		say(first_error ? "Streaming failed" : "Streaming passed", line, FIELD);
	} else {
		int id = visits < num_maps ? visits : num_maps * 2 - 1 - visits;
		enter_map(id, maps[id].x, maps[id].y, true);
	}
	visits++;
	return r;
}
