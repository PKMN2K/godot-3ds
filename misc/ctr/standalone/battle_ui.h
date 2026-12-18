/**************************************************************************/
/*  battle_ui.h                                                           */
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

#ifndef BATTLE_UI_H
#define BATTLE_UI_H
static void battle_stats(const Partner *p, int x, int y, bool ally) {
	char s[64];
	panel(top, x, y, 174, 49, NIGHT);
	label(top, x + 9, y + 7, species[p->id].name, 2, WHITE, 12);
	snprintf(s, sizeof s, "Lv%d %s", p->level, conditions[p->condition]);
	label(top, x + 9, y + 26, s, 1, GOLD, 12);
	if (ally) {
		snprintf(s, sizeof s, "%d / %d HP", p->hp, ceiling_hp(p));
		label(top, x + 91, y + 26, s, 1, WHITE, 13);
	}
	meter(top, x + 9, y + 37, 156, p->hp, ceiling_hp(p));
	if (ally && p->level < 100) {
		rect(top, x + 9, y + 45, 156 * p->xp / growth(p->level), 2, CYAN);
	}
}
static void battle(void) {
	duel_scene();
	if (arrival_samples) {
		rect(bottom, 0, 0, 320, 240, NIGHT);
		center(bottom, 160, 80, trainer_id < 0 ? "Wild encounter" : trainers[trainer_id].name, 2, GOLD, 24);
		center(bottom, 160, 114, "Get ready!", 2, WHITE, 24);
		center(bottom, 160, 208, "A or tap to skip", 1, CYAN, 32);
		return;
	}
	battle_stats(&enemy, 10, 10, false);
	battle_stats(&lead, 216, 181, true);
	rect(bottom, 0, 0, 320, 240, NIGHT);
	center(bottom, 160, 11, trainer_id < 0 ? "Wild encounter" : trainers[trainer_id].name, 2, GOLD, 24);
	center(bottom, 160, 37, feedback, 1, WHITE, 50);
	static const Text actions[] = { "Fight", "Bag", "Party", "Run" };
	if (phase || menu == COMMAND || menu == BATTLE_BAG) {
		for (int side = 0; side < 2; side++) {
			if (frame < ability_until[side]) {
				center(bottom, 160, 177 + side * 12, ability_line[side], 1, side ? PEACH : MINT, 49);
			}
		}
		if (battle_weather || battle_terrain != tile_terrain()) {
			char climate[48];
			snprintf(climate, sizeof climate, "%s  /  %s", weather_names[battle_weather], terrain_names[battle_terrain]);
			center(bottom, 160, 202, climate, 1, GOLD, 46);
		}
	}
	if (phase) {
		if (frame - strikeFrame < 14) {
			Partner *p = battler(activeSide);
			creature(bottom, p->id, 160, 141, 63);
			center(bottom, 160, 157, species[p->id].name, 2, MINT, 23);
		}
		return;
	}
	int availableSlots[4];
	bool exhausted = available(&lead, availableSlots) == 0;
	for (int i = 0; i < page_size(); i++) {
		int x = 7 + 156 * (i % 2), y = 56 + 48 * (i / 2);
		Pixel fg = i == option ? NIGHT : WHITE;
		panel(bottom, x, y, 150, 43, i == option ? MINT : INK);
		char s[64];
		if (menu == COMMAND) {
			center(bottom, x + 75, y + 15, actions[i], 2, fg, 11);
		} else if (menu == MOVES) {
			const Move *m = technique(&lead, i);
			center(bottom, x + 75, y + 7, exhausted ? fallback.name : m->name, 1, fg, 23);
			snprintf(s, sizeof s, "%s   PP %d/%d", elements[m->type], lead.pp[i], m->pp);
			center(bottom, x + 75, y + 26, exhausted ? "No PP left" : s, 1, fg, 23);
		} else if (menu == BATTLE_BAG) {
			int item = first_item(i);
			center(bottom, x + 75, y + 7, item < 0 ? (i ? "No capture item" : "No healing item") : items[item].name, 1, fg, 23);
			snprintf(s, sizeof s, "%s   x%d", i ? "Capture" : "Heal", item < 0 ? 0 : game.stock[item]);
			center(bottom, x + 75, y + 26, s, 1, fg, 23);
		} else {
			Partner *p = roster.team + i;
			center(bottom, x + 75, y + 7, species[p->id].name, 1, fg, 23);
			snprintf(s, sizeof s, "Lv%d  %d/%d HP  %s", p->level, p->hp, ceiling_hp(p), conditions[p->condition]);
			center(bottom, x + 75, y + 26, s, 1, fg, 23);
		}
	}
	if (menu == MOVES) {
		const Move *m = exhausted ? &fallback : technique(&lead, option);
		char s[64];
		snprintf(s, sizeof s, "%s   Power %d   Accuracy %d%%", m->category == 2 ? "Status" : m->category ? "Special"
																										 : "Physical",
				m->power, m->accuracy);
		center(bottom, 160, 169, s, 1, GOLD, 45);
	}
	center(bottom, 160, 215, menu == COMMAND ? "D-pad   A Choose   or tap a command" : menu == REPLACE ? "Choose a healthy partner"
																									   : "A Select      B Back",
			1, CYAN, 48);
}

#endif // BATTLE_UI_H
