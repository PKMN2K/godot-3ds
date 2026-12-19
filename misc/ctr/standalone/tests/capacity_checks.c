/**************************************************************************/
/*  capacity_checks.c                                                     */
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
#include "../game.cpp"
#undef play

// Use the linked standalone fixture produced by world_capacity_test.gd.
// Advance through real warp events in batches so the test fits an emulator run.
static int first_error, checked, peak, countpeak, finished;
#define VERIFY(a)                   \
	do {                            \
		if (!(a) && !first_error)   \
			first_error = __LINE__; \
	} while (0)
static void count_pages(void) {
	int count = 0, size = 0;
	for (int i = 0; i < num_maps; i++) {
		if (pages[i].data) {
			count++;
			size += pages[i].bytes + maps[i].n * sizeof(Event);
			VERIFY(maps[i].events && maps[i].cells);
		} else {
			VERIFY(!maps[i].events && !maps[i].cells);
		}
	}
	VERIFY(count <= 3 && pages[game.map].data);
	peak = max2(peak, size);
	countpeak = max2(countpeak, count);
}
extern "C" int play(Pixel *toplcd, Pixel *bottomlcd, uint32_t held, int tx, int ty) {
	int result = application_play(toplcd, bottomlcd, 0, -1, -1);
	if (frame < 3 || finished || stream_error) {
		return result;
	}
	VERIFY(num_maps == MAX_MAPS && paged_world);
	if (!checked) {
		enter_map(home, maps[home].x, maps[home].y, true);
		VERIFY(game.map == 0);
		count_pages();
		checked = 1;
		if (first_error) {
			say("Capacity failed", "Expected a full linked world starting on map 1.", FIELD);
			finished = 1;
			return result;
		}
	}
	if (checked == num_maps) {
		int last = num_maps - 1;
		VERIFY(visible_map == last && game.map == last);
		record_location(&lead);
		story_flags(last)[5] = 347;
		pickup_flags(last)[4] = 55;
		VERIFY(persist(1));
		enter_map(home, maps[home].x, maps[home].y, false);
		VERIFY(!pages[last].data);
		memset(visited, 0, sizeof visited);
		pickup_flags(last)[4] = 0;
		story_flags(last)[5] = 0;
		record_location(&lead);
		VERIFY(persist(0));
		locate();
		VERIFY(game.map == last && pickup_flags(last)[4] == 55 && story_flags(last)[5] == 347 && met_location(&lead) == num_maps);
		for (int k = 0; k < num_maps; k++) {
			VERIFY(map_visited(k));
		}
		open_atlas();
		atlas_input(KEY_DOWN, 0, 0);
		VERIFY(destination == ATLAS_PAGE - 1);
		atlas_input(KEY_TOUCH, 20, 12);
		VERIFY(destination == last);
		atlas_input(KEY_SELECT, 0, 0);
		VERIFY(fly_only && destination == last);
		atlas_input(KEY_RIGHT, 0, 0);
		VERIFY(destination == home);
		atlas_input(KEY_A, 0, 0);
		VERIFY(game.map == home);
		open_atlas();
		atlas_input(KEY_LEFT, 0, 0);
		VERIFY(destination == last);
		atlas_input(KEY_A, 0, 0);
		VERIFY(game.map == last);
		count_pages();
		finished = 1;
	} else {
		for (int j = 0; j < 32 && checked < num_maps && !first_error && !stream_error; j++) {
			Map *m = &maps[game.map];
			int k = 0;
			while (k < m->n && !(m->events[k].kind == WARP && m->events[k].ref == checked)) {
				k++;
			}
			VERIFY(k < m->n);
			if (k == m->n) {
				break;
			}
			game.x = m->events[k].x;
			game.y = m->events[k].y;
			arrive();
			VERIFY(game.map == checked && !stream_error && mode == FIELD && map_visited(checked));
			if (checked == 63 || checked == 64 || checked == 254 || checked == 255 || checked == 256 || checked == 511) {
				record_location(&lead);
				VERIFY(met_location(&lead) == checked + 1);
			}
			count_pages();
			checked++;
		}
	}
	if (first_error || finished) {
		finished = 1;
		char msg[200];
		extern char *fake_heap_end;
		extern void *_sbrk(ptrdiff_t n);
		unsigned left = (uintptr_t)fake_heap_end - (uintptr_t)_sbrk(0);
		if (first_error) {
			snprintf(msg, sizeof msg, "Error %d at %d after %d maps.", first_error, game.map, checked);
		} else {
			snprintf(msg, sizeof msg, "%d maps. %d pages, %d B. Save+Fly OK. Heap left %u KiB.", checked, countpeak, peak, left / 1024);
		}
		say(first_error ? "Capacity failed" : "Capacity passed", msg, FIELD);
	}
	return result;
}
