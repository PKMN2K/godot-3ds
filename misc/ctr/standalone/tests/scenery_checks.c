/**************************************************************************/
/*  scenery_checks.c                                                      */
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

// Run only with a disposable emulator profile and a full scenery test project.
// This variant also writes a save to check both ends of the event flag range.
#define SCENERY_TEST
#include "stream_checks.c"

static int max_models, max_events;
static bool checked_save, finished;

extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int result = stream_play(upper, lower, held, tx, ty);
	if (frame < 2 || finished || first_error || stream_error) {
		return result;
	}
	Map *map = maps + game.map;
	max_models = max2(max_models, map->model_count);
	max_events = max2(max_events, map->n);
	if (!checked_save && map->n == MAX_EVENTS) {
		int id = game.map;
		checked_save = true;
		*event_word(id, 255, false) = 0x1234;
		*event_word(id, 256, true) = 1;
		*event_word(id, 1023, false) = 1u << 31;
		CHECK(persist(1));
		*event_word(id, 255, false) = *event_word(id, 256, true) = *event_word(id, 1023, false) = 0;
		CHECK(persist(0));
		CHECK(game.map == id && *event_word(id, 255, false) == 0x1234);
		CHECK(*event_word(id, 256, true) == 1 && !*event_word(id, 256, false));
		CHECK(*event_word(id, 1023, false) == (1u << 31) && !*event_word(id, 1023, true));
	}
	if (visits > num_maps * 2) {
		CHECK(object_count == MAX_OBJECTS && max_models == MAP_MODELS && checked_save);
	}
	if (first_error || visits > num_maps * 2) {
		finished = true;
		char line[128];
		if (first_error) {
			snprintf(line, sizeof line, "Failed at line %d on map %d.", first_error, game.map);
		} else {
			snprintf(line, sizeof line, "%d models, %d per map. %d events. Save OK. %d visits.", object_count, max_models, max_events, visits - 1);
		}
		say(first_error ? "Scenery failed" : "Scenery passed", line, FIELD);
	}
	return result;
}
