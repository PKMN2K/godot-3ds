/**************************************************************************/
/*  dexnav_ui.h                                                           */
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

#ifndef DEXNAV_UI_H
#define DEXNAV_UI_H

static void scanner_page(void) {
	const Map *m = maps + game.map;
	char line[80];
	static const Text places[] = { "Grass", "Cave", "Surf", "Old Rod", "Good", "Super", "Seaweed", "Rock", "Sand" };
	rect(bottom, 0, 0, 320, 240, NIGHT);
	label(bottom, 12, 12, "DEXNAV", 2, MINT, 12);
	snprintf(line, sizeof line, "Chain %d   %d/%d", search.chain, search.selected + 1, search.count);
	label(bottom, 170, 15, line, 1, GOLD, 24);
	for (int i = 0; i < 5; i++) {
		int at = search.selected / 5 * 5 + i;
		if (at >= search.count) {
			break;
		}
		int k = search.row[at], id = m->wild[k].id;
		bool selected = at == search.selected;
		int y = 35 + 30 * i;
		Pixel fg = selected ? NIGHT : WHITE;
		panel(bottom, 8, y, 304, 27, selected ? MINT : INK);
		label(bottom, 14, y + 10, sighted(id) ? species[id].name : "???", 1, fg, 18);
		label(bottom, 129, y + 10, places[habitat(m, k)], 1, fg, 7);
		snprintf(line, sizeof line, "Search Lv %d", search_level[id]);
		label(bottom, 184, y + 10, line, 1, fg, 15);
		if (game.seen[id]) {
			oval(bottom, 295, y + 13, 5, 5, selected ? INK : GOLD);
		}
	}
	if (scent_available()) {
		center(bottom, 160, 187, "X   Sweet Scent", 1, GOLD, 25);
	}
	panel(bottom, 9, 199, 72, 32, INK);
	center(bottom, 45, 211, "B Back", 1, WHITE, 10);
	panel(bottom, 88, 199, 224, 32, search.active ? PEACH : MINT);
	if (search.active || cadence.ready()) {
		center(bottom, 200, 211, search.active ? "A   Stop tracking" : "A   Search nearby", 1, NIGHT, 32);
	} else {
		snprintf(line, sizeof line, "Steps to recharge   %d", SearchCadence::charge - cadence.walked);
		center(bottom, 200, 211, line, 1, NIGHT, 32);
	}
}
static void scanner_marker(int mag, int left, int up, int sx, int sy, int w, int h) {
	if (!search.timer.visible()) {
		center(bottom, 81, 164, "Signal moving", 1, GOLD, 22);
		return;
	}
	int x = bound(search.x * mag + mag / 2 - sx, 0, w - 1), y = bound(search.y * mag + mag / 2 - sy, 0, h - 1);
	oval(bottom, left + x, up + y, 5, 5, NIGHT);
	oval(bottom, left + x, up + y, 3, 3, GOLD);
	char line[60];
	snprintf(line, sizeof line, "Sneak   %d away", (int)ceilf(sqrtf(target_distance())));
	center(bottom, 81, 164, line, 1, GOLD, 22);
}
static void tracking_panel(void) {
	const Partner *p = &search.pending;
	char line[60];
	panel(bottom, 164, 30, 149, 151, INK);
	int level = search_level[p->id];
	snprintf(line, sizeof line, "Search Lv %d", level);
	center(bottom, 239, 42, line, 1, MINT, 22);
	center(bottom, 239, 59, species[p->id].types, 1, WHITE, 22);
	if (!search.timer.visible()) {
		center(bottom, 239, 96, "Wait for it", 1, GOLD, 22);
		center(bottom, 239, 115, "to resurface", 1, WHITE, 22);
	} else if (target_distance() <= 16) {
		snprintf(line, sizeof line, "%s Lv %d", species[p->id].name, p->level);
		center(bottom, 239, 77, line, 1, GOLD, 22);
		if (level >= 2) {
			center(bottom, 239, 96, technique(p, 0)->name, 1, WHITE, 22);
		}
		if (level >= 3) {
			center(bottom, 239, 115, search.held && p->slot != 2 ? items[search.held - 1].name : ability_of(p)->name, 1, CYAN, 22);
		}
		if (level >= 5) {
			for (int i = 0; i < 3; i++) {
				oval(bottom, 219 + i * 20, 142, 5, 5, i < search.stars ? GOLD : NIGHT);
			}
		}
	} else {
		center(bottom, 239, 88, "Lightly tilt", 1, GOLD, 22);
		center(bottom, 239, 105, "the Circle Pad", 1, GOLD, 22);
		center(bottom, 239, 128, travel == 4 ? "Avoid a wake" : "Sneak closer", 1, WHITE, 22);
	}
	meter(bottom, 180, 167, 117, search.timer.meter(), 40);
}

#endif // DEXNAV_UI_H
