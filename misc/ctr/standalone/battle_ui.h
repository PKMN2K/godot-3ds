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
static Pixel type_color(int id) {
	static const Pixel colors[] = { RGB(0xc1c3b8), RGB(0xff8953), RGB(0x73bcff), RGB(0xffdc63), RGB(0x94da6d), RGB(0x88f2ef), RGB(0xf28271), RGB(0xd292ee), RGB(0xe9bf79), RGB(0xb4b4ff), RGB(0xff85ab), RGB(0xc9da46), RGB(0xdbbf89), RGB(0xbc9dfa), RGB(0xaf98ff), RGB(0xaf9591), RGB(0xaacee2), RGB(0xffb0e4) };
	return (unsigned)id < 18 ? colors[id] : MINT;
}
static int shown_hp(const Partner *p, int side) {
	if (phase != ACT && phase != RESIDUAL) {
		return p->hp;
	}
	int a = hp_start[side];
	float u = progress();
	if (move_hits) {
		u = fmaxf(0, (u - .26f) * 1.7f);
	}
	return bound(a + (int)roundf((p->hp - a) * fminf(1, u)), 0, ceiling_hp(p));
}
// Ruby plates already contain the level prefix, HP label and gauge borders.
// The separate HP and EXP textures belong to the Party screen.
static bool battle_plate(const Partner *p, int hp, int x, int y, bool ally, bool selected) {
	int id = ally ? UI_ALLY : UI_FOE;
	if (!ui_put(top, id, x, y)) {
		return false;
	}
	int maximum = ceiling_hp(p), name_x = x + (ally ? 8 : 13), name_y = y + (ally ? 3 : 8);
	Pixel ink = ui_text(id, WHITE);
	char value[32];
	if (selected) {
		rect(top, x - 3, y + 4, 3, 24, GOLD);
	}
	if (p->training.shiny) {
		label(top, x + 114, name_y, "*", 1, GOLD, 1);
	}
	label(top, name_x, name_y, species[p->id].name, 1, ink, 11);
	snprintf(value, sizeof value, "%d", p->level);
	label(top, x + (ally ? 88 : 94), name_y, value, 1, ink, 3);
	Pixel fill = hp * 5 <= maximum ? PEACH : hp * 2 <= maximum ? GOLD
															   : MINT;
	rect(top, x + (ally ? 53 : 63), y + (ally ? 13 : 18), hp ? max2(1, 48 * hp / maximum) : 0, 4, fill);
	if (p->condition) {
		static const int state[] = { 0, UI_SLEEP, UI_PARALYSIS, UI_FREEZE, UI_BURN, UI_POISON, UI_POISON };
		int sy = y + (ally ? 19 : 30);
		if (!ui_put(top, state[p->condition], x + 6, sy)) {
			panel(top, x + 6, sy, 35, 11, NIGHT);
			label(top, x + 10, sy + 2, conditions[p->condition], 1, PEACH, 4);
		}
	}
	if (ally) {
		snprintf(value, sizeof value, "%d / %d", hp, maximum);
		center(top, x + 87, y + 20, value, 1, ink, 10);
		if (p->level < 100) {
			rect(top, x + 18, y + 29, 92 * p->xp / growth(p), 2, RGB(0x68b7ff));
		}
	} else if (game.seen[p->id]) {
		panel(top, x + 79, y + 30, 40, 11, NIGHT);
		label(top, x + 84, y + 32, "OWNED", 1, MINT, 5);
	}
	return true;
}
static void battle_stats(const Partner *p, int x, int y, bool ally) {
	int hp = shown_hp(p, !ally), maximum = ceiling_hp(p);
	if (battle_plate(p, hp, x + (ally ? 46 : 0), y + (ally ? 19 : 0), ally, false)) {
		return;
	}
	char text_line[52];
	panel(top, x, y, 174, ally ? 51 : 44, NIGHT);
	rect(top, x, y, 3, ally ? 51 : 42, type_color(species[p->id].types_id[0]));
	label(top, x + 9, y + 7, species[p->id].name, 1, WHITE, 17);
	snprintf(text_line, sizeof text_line, "Lv %d", p->level);
	label(top, x + 125, y + 7, text_line, 1, CYAN, 7);
	label(top, x + 9, y + 21, "HP", 1, GOLD, 2);
	rect(top, x + 26, y + 21, 137, 6, RGB(0x324e65));
	rect(top, x + 26, y + 21, 137 * hp / maximum, 6, hp * 5 <= maximum ? PEACH : hp * 2 <= maximum ? GOLD
																								   : MINT);
	if (p->condition) {
		static const int state[] = { 0, UI_SLEEP, UI_PARALYSIS, UI_FREEZE, UI_BURN, UI_POISON, UI_POISON };
		if (!ui_put(top, state[p->condition], x + 9, y + 32)) {
			label(top, x + 9, y + 33, conditions[p->condition], 1, PEACH, 4);
		}
	}
	if (ally) {
		snprintf(text_line, sizeof text_line, "%d / %d", hp, maximum);
		label(top, x + 97, y + 33, text_line, 1, WHITE, 12);
		if (p->level < 100) {
			rect(top, x + 9, y + 45, 154, 2, INK);
			rect(top, x + 9, y + 45, 154 * p->xp / growth(p), 2, RGB(0x68b7ff));
		}
	} else if (game.seen[p->id]) {
		label(top, x + 121, y + 32, "OWNED", 1, MINT, 5);
	}
}
static void dex_page(int id, bool caught) {
	const Species *s = species + id;
	bool owned = game.seen[id] > 0;
	char line[96];
	panel(bottom, 7, 6, 306, 228, INK);
	ui_draw(bottom, UI_DEX_BG, 7, 34, 306, 178, false);
	if (ui_draw(bottom, UI_DEX_TITLE, 7, 6, 128, 26, false)) {
		// The source supplies the complete title. Keep the index separate.
		snprintf(line, sizeof line, "%03d", s->number ? s->number : id + 1);
		label(bottom, 141, 17, line, 1, MINT, 5);
		if (caught) {
			label(bottom, 182, 17, "REGISTERED", 1, GOLD, 10);
		}
	} else {
		snprintf(line, sizeof line, caught ? "REGISTERED     %03d" : "FIELD GUIDE     %03d", s->number ? s->number : id + 1);
		label(bottom, 18, 17, line, 1, MINT, 32);
	}
	if (!caught) {
		snprintf(line, sizeof line, "%d seen  %d owned", registered(false), registered(true));
		label(bottom, 182, 17, line, 1, CYAN, 21);
	}
	panel(bottom, 17, 36, 80, 79, NIGHT);
	if (owned || !ui_put(bottom, UI_UNKNOWN, 42, 60)) {
		creature(bottom, id, 57, 99, 51);
	}
	if (ui_pixels[UI_DEX_BG]) {
		panel(bottom, 103, 37, 202, 61, NIGHT);
		if (caught || (owned && *s->entry)) {
			panel(bottom, 12, 119, 296, 88, NIGHT);
		} else if (owned) {
			panel(bottom, 12, 145, 296, 41, NIGHT);
		}
	}
	label(bottom, 108, 45, s->name, 2, WHITE, 16);
	label(bottom, 108, 69, owned ? s->types : "Seen", 1, CYAN, 32);
	label(bottom, 108, 88, owned ? s->category : "Catch to reveal its entry.", 1, GOLD, 32);
	Text entry = owned ? s->entry : "";
	if (caught) {
		label(bottom, 18, 126, detail_line, 1, MINT, 47);
	}
	guide_pages = 1;
	if (*entry) {
		for (int row = 0; *entry; row++) {
			int n = min2(46, strlen(entry));
			if (entry[n]) {
				int split = n;
				while (split && entry[split] != ' ') {
					split--;
				}
				if (split) {
					n = split;
				}
			}
			if (caught && row == 3) {
				break;
			}
			if (!caught) {
				guide_pages = row / 5 + 1;
			}
			if (caught || row / 5 == guide_page) {
				label(bottom, 18, (caught ? 145 : 126) + (row % 5) * 14, entry, 1, WHITE, n);
			}
			entry += n;
			while (*entry == ' ') {
				entry++;
			}
		}
	} else if (owned) {
		snprintf(line, sizeof line, "HP %d   ATK %d   DEF %d   SPEED %d", s->hp, s->atk, s->def, s->speed);
		label(bottom, 18, 151, line, 1, WHITE, 45);
		snprintf(line, sizeof line, "SP. ATK %d   SP. DEF %d", s->spa, s->spd);
		label(bottom, 18, 170, line, 1, WHITE, 45);
	}
	snprintf(line, sizeof line, "Left/Right Browse   A Page %d/%d   B Back", guide_page + 1, guide_pages);
	center(bottom, 160, 212, caught ? "A or tap   Continue" : guide_pages > 1 ? line
																			  : "Left / Right   Browse       B   Back",
			1, CYAN, 47);
}
static void move_summary(const Partner *p) {
	const Training *t = &p->training;
	char line[80];
	for (int i = 0; i < slots(p); i++) {
		const Move *m = technique(p, i);
		int y = 57 + i * 22;
		panel(bottom, 16, y, 288, 20, INK);
		rect(bottom, 16, y, 3, 20, type_color(m->type));
		label(bottom, 25, y + 6, m->name, 1, WHITE, 22);
		label(bottom, 164, y + 6, elements[m->type], 1, type_color(m->type), 10);
		snprintf(line, sizeof line, "%d/%d PP", p->pp[i], m->pp);
		label(bottom, 234, y + 6, line, 1, p->pp[i] ? MINT : PEACH, 11);
	}
	if (met_location(p)) {
		snprintf(line, sizeof line, "Met at Lv %d   %.27s", t->met_level, maps[met_location(p) - 1].name);
		center(bottom, 160, 151, line, 1, CYAN, 45);
		if (t->ball) {
			snprintf(line, sizeof line, "Caught with %.28s", items[t->ball - 1].name);
			center(bottom, 160, 165, line, 1, GOLD, 45);
		}
	}
	snprintf(line, sizeof line, "EVs  HP%d ATK%d DEF%d SPA%d SPD%d SPE%d", t->ev[0], t->ev[1], t->ev[2], t->ev[3], t->ev[4], t->ev[5]);
	center(bottom, 160, 185, line, 1, WHITE, 50);
}
static void field_pages(void) {
	rect(bottom, 0, 0, 320, 240, NIGHT);
	if (mode == JOURNAL) {
		dex_page(choice, false);
		return;
	}
	center(bottom, 160, 15, items[medicine].name, 2, GOLD, 23);
	for (int i = 0; i < team_size(); i++) {
		Partner *p = roster.team + i;
		char line[56];
		snprintf(line, sizeof line, "%.17s   %d / %d HP  %s", species[p->id].name, p->hp, ceiling_hp(p), conditions[p->condition]);
		panel(bottom, 12, 42 + i * 27, 296, 24, choice == i ? MINT : INK);
		label(bottom, 20, 50 + i * 27, line, 1, choice == i ? NIGHT : WHITE, 45);
	}
	center(bottom, 160, 219, "Up / Down   A Use   B Back", 1, CYAN, 46);
}
static void combat_hud(void) {
	if (phase == REGISTER && attempt.first) {
		dex_page(enemy.id, true);
		return;
	}
	int id = phase == REWARDS && reward_index >= 0 && reward_index < team_size() ? roster.team[reward_index].id : phase == THROW || phase == REGISTER || phase == BREAK_OUT || phase == ARRIVE_FOE || phase == ARRIVE_NEXT ? enemy.id
																																																						   : lead.id;
	if (phase == ACT && activeSide >= 0) {
		id = battler(activeSide)->id;
	}
	if (arena_active && fight.actor >= 0 && phase != THROW && phase != REGISTER && phase != REWARDS) {
		id = unit_at(fight.actor)->p.id;
	}
	creature(bottom, id, 160, species[id].art ? 105 : 119, 69);
	bool film = arena_active && phase == AFTER_MOVE && fight.z_film;
	if (film) {
		char title[100];
		snprintf(title, sizeof title, "%s%.88s", fight.z_kind == 2 ? "Z-" : "", fight.z_name);
		center(bottom, 160, 114, species[id].name, 1, CYAN, 45);
		center(bottom, 160, 134, title, strlen(title) <= 24 ? 2 : 1, WHITE, 49);
	} else {
		center(bottom, 160, 133, feedback, strlen(feedback) <= 24 ? 2 : 1, WHITE, 49);
	}
	if (film || phase == BURST_BEAT) {
		float t = progress();
		Text cue = phase == BURST_BEAT ? "ULTRA BURST" : t < .36f ? "Z-POWER"
				: fight.z_kind == 2								  ? "STATUS BOOST"
				: fight.z_kind == 1								  ? "SIGNATURE Z-MOVE"
																  : "Z-MOVE";
		center(bottom, 160, 15, cue, 1, GOLD, 32);
		for (int k = 0; k < 3; k++) {
			rect(bottom, 79 + k * 55, 184, 51, 3, t >= k * .33f ? GOLD : INK);
		}
	}
	if (!film || progress() >= .61f) {
		center(bottom, 160, 160, detail_line, 1, GOLD, 49);
	}
	if (phase == THROW) {
		int n = bound(((int)(clock_ms - beat_start) - 760) / 440, 0, attempt.shakes);
		int count = attempt.critical ? 1 : 3;
		for (int i = 0; i < count; i++) {
			oval(bottom, 160 + (2 * i - count + 1) * 16, 184, 6, 6, i < n ? MINT : INK);
		}
	} else if (phase == REWARDS && reward_index >= 0 && reward_index < team_size()) {
		Partner *p = roster.team + reward_index;
		if (p->level < 100) {
			meter(bottom, 62, 185, 196, p->xp, growth(p));
		}
	}
	rect(bottom, 18, 207, 284, 2, INK);
	rect(bottom, 18, 207, (int)(284 * progress()), 2, MINT);
	center(bottom, 160, 221, "A or tap to advance", 1, CYAN, 44);
}
static void arena_stats(void) {
	for (int i = 0; i < LANES; i++) {
		Unit *a = unit_at(i);
		Partner *p = &a->p;
		bool foe = team_of(i);
		if (!lane_on_stage(i) || (foe && (phase == THROW || phase == REGISTER || caught_rewards())) || (!foe && phase == ARRIVE_FOE)) {
			continue;
		}
		int n = foe ? fight.foes : fight.players, j = i - start_of(foe), width = n == 5 ? 79 : 155;
		int x = foe ? (n == 5 ? 3 + j * 79 : n == 2 ? 9 + j * 228
													: 236)
					: 9 + 228 * i,
			y = foe ? 4 : 195;
		int hp = p->hp, maxhp = ceiling_hp(p);
		if (phase == AFTER_MOVE || phase == AFTER_ROUND) {
			hp = bound(a->before + (int)roundf((p->hp - a->before) * (fight.z_film ? shot_ramp(.66f, .93f, progress()) : unit((progress() - .23f) * 1.7f))), 0, maxhp);
		}
		bool selected = phase == READY && (menu == AIM ? fight.targets[option] == i : !foe && fight.owner == i);
		// Five opponents need the compact 77-pixel display.
		if (n != 5 && battle_plate(p, hp, x + (width - 130) / 2, y + 2, !foe, selected)) {
			continue;
		}
		Pixel accent = selected ? GOLD : type_color(type_at(p, 0));
		int length = width - 16;
		panel(top, x, y, width - 2, foe ? 35 : 40, NIGHT);
		rect(top, x + 1, y + 3, 3, foe ? 29 : 34, accent);
		char line[48];
		snprintf(line, sizeof line, "%s%.22s", p->training.shiny ? "*" : "", species[p->id].name);
		label(top, x + 8, y + 5, line, 1, selected ? GOLD : WHITE, n == 5 ? 10 : 17);
		rect(top, x + 8, y + 16, length, 4, INK);
		rect(top, x + 8, y + 16, length * hp / maxhp, 4, hp * 5 <= maxhp ? PEACH : hp * 2 <= maxhp ? GOLD
																								   : MINT);
		snprintf(line, sizeof line, "L%d %.4s", p->level, p->condition ? conditions[p->condition] : "");
		label(top, x + 8, y + 24, line, 1, p->condition ? PEACH : CYAN, 10);
		if (n != 5) {
			if (foe) {
				snprintf(line, sizeof line, "Foe %d", j + 1);
			} else {
				snprintf(line, sizeof line, "%d/%d", hp, maxhp);
			}
			label(top, x + 87, y + 24, line, 1, WHITE, 10);
		}
		if (!foe && p->level < 100) {
			rect(top, x + 8, y + 35, length * p->xp / growth(p), 2, RGB(0x68b7ff));
		}
	}
}
// Fight is one mirrored texture plus a separate label. Bag and Party
// bleed past the outside edges. Keep these positions in sync with ui_command_input.
static void command_art(void) {
	static const Text actions[] = { "Fight", "Bag", "Party", "Run" };
	static const Pixel accents[] = { RGB(0xf97564), GOLD, MINT, RGB(0x8ec9ff) };
	static const int left[] = { 32, -UI_BLEED, 320 - UI_SIDE, 110 }, mid[] = { 160, 53, 267, 160 }, y[] = { UI_FIGHT_Y, UI_SIDE_Y, UI_SIDE_Y, UI_RUN_Y };
	for (int i = 0; i < 4; i++) {
		bool sel = i == option;
		int id = ui_variant(UI_FIGHT + 2 * i, sel);
		Pixel ink = ui_text(id, sel ? NIGHT : WHITE);
		if (ui_put(bottom, id, left[i], y[i])) {
			if (!i) {
				ui_draw(bottom, id, 160, UI_FIGHT_Y, 128, 168, true);
			}
		} else if (!i) {
			oval(bottom, 160, 99, 123, 60, sel ? WHITE : accents[i]);
			oval(bottom, 160, 99, 119, 56, sel ? accents[i] : INK);
		} else {
			int x = i == 1 ? 3 : i == 2 ? 227
										: 112,
				top_y = y[i] + 4;
			panel(bottom, x, top_y, i == 3 ? 96 : 90, 235 - top_y, sel ? WHITE : accents[i]);
			panel(bottom, x + 2, top_y + 2, i == 3 ? 92 : 86, 231 - top_y, sel ? accents[i] : INK);
		}
		if ((i || !ui_put(bottom, UI_FIGHT_TEXT, 120, 75)) && ui_ink[id] != 3) {
			center(bottom, mid[i], !i ? 89 : i == 3 ? 208
													: 201,
					actions[i], i ? 2 : 3, ink, 9);
		}
		if (sel) {
			int cx = !i ? 87 : mid[i], cy = !i ? 100 : y[i] + 4;
			if (!ui_put(bottom, UI_CUR, cx - 8, cy - 8)) {
				oval(bottom, cx, cy, 6, 6, NIGHT);
				oval(bottom, cx, cy, 4, 4, WHITE);
			}
		}
	}
}
static void battle(void) {
	duel_scene();
	rect(bottom, 0, 0, 320, 240, NIGHT);
	if (arrival_samples) {
		center(bottom, 160, 80, trainer_id < 0 ? "Wild encounter" : trainers[trainer_id].name, 2, GOLD, 24);
		center(bottom, 160, 114, "Get ready!", 2, WHITE, 24);
		center(bottom, 160, 208, "A, B or tap to skip", 1, CYAN, 32);
		return;
	}
	if (arena_active && !entering_single()) {
		arena_stats();
	} else if (!arena_active && !entering_single()) {
		if (phase != THROW && phase != REGISTER && !caught_rewards() && enemy.hp + hp_start[1] > 0 && (enemy.hp || phase == ACT || phase == RESIDUAL)) {
			battle_stats(&enemy, 10, 10, false);
		}
		if (phase != ARRIVE_FOE && (lead.hp || phase == ACT || phase == RESIDUAL)) {
			battle_stats(&lead, 216, 179, true);
		}
	}
	char s[100];
	if (menu == COMMAND && !phase) {
		command_art();
	}
	ui_put(bottom, UI_BAR, 0, 0);
	ui_draw(bottom, UI_BAR, 160, 0, 160, 32, true);
	snprintf(s, sizeof s, "TURN %02d", turns_done + 1);
	label(bottom, 10, 4, s, 1, CYAN, 11);
	char chain[26];
	snprintf(chain, sizeof chain, "SOS BATTLE   %d", fight.sos_chain);
	center(bottom, 160, 4, arena_active && fight.sos_chain ? chain : arena_active && fight.horde ? "WILD HORDE"
					: arena_active && fight.foes == 2											 ? "DOUBLE BATTLE"
					: trainer_id < 0															 ? "WILD ENCOUNTER"
																								 : trainers[trainer_id].name,
			1, GOLD, 25);
	int team = trainer_id < 0 ? (arena_active ? living(1) : 1) : trainers[trainer_id].n;
	for (int i = 0; i < team; i++) {
		Pixel state = i < party_index ? INK : i == party_index ? GOLD
															   : WHITE;
		if (arena_active) {
			bool active = (alive(FOES) && unit_at(FOES)->index == i) || (alive(FOES + 1) && unit_at(FOES + 1)->index == i);
			state = trainer_id < 0 || fight.bench[i].hp ? WHITE : active ? GOLD
																		 : INK;
		}
		oval(bottom, 305 - 10 * i, 7, 3, 3, state);
	}
	if (phase) {
		combat_hud();
		return;
	}
	if (*feedback) {
		if (menu == COMMAND) {
			panel(bottom, 7, 14, 306, 12, NIGHT);
		}
		center(bottom, 160, menu == COMMAND ? 17 : 34, feedback, 1, WHITE, 49);
	}
	int available_slots[4];
	const Partner *acting = arena_active ? &unit_at(fight.owner)->p : &lead;
	bool exhausted = arena_active ? exhausted_at(fight.owner) : !available(&lead, available_slots);
	for (int i = 0; menu != COMMAND && i < (arena_active ? arena_count() : page_size()); i++) {
		int x = 7 + 156 * (i % 2), y = 56 + 48 * (i / 2);
		Pixel accent = MINT;
		if (menu == MOVES) {
			accent = type_color(exhausted ? -1 : technique(acting, i)->type);
		}
		Pixel fg = i == option ? NIGHT : WHITE;
		int id = ui_variant(menu == MOVES || menu == LEARN ? UI_MOVE : menu == BATTLE_BAG ? UI_ITEM
																						  : UI_PARTNER,
				i == option);
		bool themed = ui_draw(bottom, id, x, y, 150, 43, false);
		if (!themed) {
			panel(bottom, x, y, 150, 43, i == option ? accent : INK);
			rect(bottom, x + 1, y + 3, 3, 37, accent);
		} else {
			fg = ui_text(id, fg);
			if (i == option && !ui_put(bottom, UI_CUR, x - 6, y + 12)) {
				rect(bottom, x + 1, y + 3, 3, 37, GOLD);
			}
		}
		if (menu == AIM) {
			int slot = fight.targets[i];
			Partner *target = &unit_at(slot)->p;
			snprintf(s, sizeof s, "%s %d   %.15s", team_of(slot) ? "Foe" : "Ally", slot - start_of(team_of(slot)) + 1, species[target->id].name);
			center(bottom, x + 75, y + 8, s, 1, fg, 23);
			snprintf(s, sizeof s, "Lv%d    %d/%d HP", target->level, target->hp, ceiling_hp(target));
			center(bottom, x + 75, y + 26, s, 1, fg, 23);
		} else if (menu == MOVES || menu == LEARN) {
			if (i == 4) {
				center(bottom, x + 75, y + 18, "Keep current moves", 1, fg, 22);
				continue;
			}
			const Partner *p = menu == LEARN ? roster.team + reward_index : acting;
			const Move *m = menu == MOVES && exhausted ? &fallback : technique(p, i);
			// Move templates use a dark PP band below a light name strip.
			Pixel pp_ink = themed ? WHITE : fg;
			Text label = m->name;
			if (arena_active && menu == MOVES && fight.request_z) {
				label = "-";
				if (can_z(fight.owner, i)) {
					Move resolved = z_action(fight.owner, m);
					if (resolved.z_status) {
						snprintf(s, sizeof s, "Z-%.20s", resolved.name);
						label = s;
					} else {
						label = resolved.name;
					}
				}
			}
			center(bottom, x + 75, y + 8, label, 1, fg, 22);
			if (menu == LEARN && protected_move(m->serial)) {
				snprintf(s, sizeof s, "HM - protected");
			} else if (m == &fallback) {
				snprintf(s, sizeof s, "No PP left");
			} else if ((unsigned)m->type < 18 && ui_put(bottom, UI_TYPE_NORMAL + m->type, x + 12, y + 20)) {
				snprintf(s, sizeof s, "PP %d/%d", p->pp[i], m->pp);
				if (themed) {
					center(bottom, x + 103, y + 27, s, 1, NIGHT, 13);
				}
				center(bottom, x + 102, y + 26, s, 1, pp_ink, 13);
				continue;
			} else {
				snprintf(s, sizeof s, "%.10s   PP %d/%d", elements[m->type], p->pp[i], m->pp);
			}
			if (themed) {
				center(bottom, x + 76, y + 27, s, 1, NIGHT, 23);
			}
			center(bottom, x + 75, y + 26, s, 1, pp_ink, 23);
		} else if (menu == BATTLE_BAG) {
			int id = bag_item(bag_page * 6 + i);
			center(bottom, x + 75, y + (themed ? 10 : 8), items[id].name, 1, fg, themed ? 20 : 23);
			snprintf(s, sizeof s, "%s    x%d", items[id].effect == ADRENALINE ? "SOS" : is_medicine(id) ? "Medicine"
																										: "Capture",
					game.stock[id]);
			center(bottom, x + 75, y + 26, s, 1, fg, 23);
		} else if (menu == OFFER) {
			center(bottom, x + 75, y + 16, i ? "Switch" : "Stay in", 2, fg, 12);
		} else {
			Partner *p = roster.team + i;
			center(bottom, x + (themed ? 85 : 75), y + (themed ? 10 : 8), species[p->id].name, 1, fg, themed ? 18 : 23);
			snprintf(s, sizeof s, themed ? "L%d %d/%d %.4s" : "Lv%d  %d/%d HP  %s", p->level, p->hp, ceiling_hp(p), conditions[p->condition]);
			center(bottom, x + (themed ? 85 : 75), y + (themed ? 28 : 26), s, 1, fg, themed ? 19 : 23);
		}
	}
	if (menu == MOVES) {
		const Move *m = exhausted ? &fallback : technique(acting, option);
		Move powered;
		if (arena_active && fight.request_z && can_z(fight.owner, option)) {
			powered = z_action(fight.owner, m);
			m = &powered;
		}
		if (arena_active && fight.request_z && m != &powered) {
			snprintf(s, sizeof s, "Select a compatible move with PP");
		} else if (m->z_status) {
			snprintf(s, sizeof s, "Z: %s   Accuracy %d%%", z_bonus_name(m->z_bonus), m->accuracy);
		} else if (m->serial == 698 && m->z_attack) {
			snprintf(s, sizeof s, "75%% of current HP");
		} else if (arena_active && fight.request_z && m->serial == 702) {
			snprintf(s, sizeof s, "All five stats +2");
		} else {
			snprintf(s, sizeof s, "%s   Power %d   Accuracy %d%%", m->category == 2 ? "Status" : m->category ? "Special"
																											 : "Physical",
					m->power, m->accuracy);
		}
		center(bottom, 160, 173, s, 1, GOLD, 45);
	} else if (menu == COMMAND) {
		for (int i = 0; i < 2; i++) {
			if (frame < ability_until[i]) {
				panel(bottom, 7, 40 + i * 14, 306, 14, NIGHT);
				center(bottom, 160, 43 + i * 14, ability_line[i], 1, i ? PEACH : MINT, 48);
			}
		}
		Text place = terrain_names[battle_terrain];
		if (trainer_id < 0 && battle_terrain < 7) {
			static const Text habitats[] = { "Tall grass", "Cave", "Surfing", "Fishing" };
			place = habitats[wild_kind];
		}
		label(bottom, 6, 32, weather_names[battle_weather], 1, CYAN, 11);
		label(bottom, 314 - 6 * min2(11, strlen(place)), 32, place, 1, CYAN, 11);
		for (int i = 0; i < team_size(); i++) {
			int x = 13, y = 73 + i * 17;
			int id = !roster.team[i].hp ? UI_DEAD : roster.team[i].condition ? UI_SICK
																			 : UI_ALIVE;
			if (!ui_put(bottom, id, x - 7, y - 7)) {
				oval(bottom, x, y, 6, 6, NIGHT);
				oval(bottom, x, y, 4, 4, id == UI_ALIVE ? MINT : id == UI_SICK ? GOLD
																			   : INK);
			}
		}
		return;
	}
	Text help = menu == REPLACE ? "Choose a healthy partner" : menu == LEARN ? "A   Replace move       B   Keep current moves"
																			 : "A   Select       B   Back";
	if (menu == BATTLE_BAG) {
		snprintf(s, sizeof s, "L   Prev         B  Back  %d/%d       Next   R", bag_page + 1, (bag_count() + 5) / 6);
		help = s;
	}
	if (arena_active && menu == MOVES && (can_burst(fight.owner) || offer_z(fight.owner))) {
		bool burst = can_burst(fight.owner);
		bool armed = burst ? fight.request_burst : fight.request_z;
		panel(bottom, 7, 205, 184, 29, armed ? MINT : INK);
		center(bottom, 99, 216, burst ? (armed ? "Y   Ultra Burst ON" : "Y   Ultra Burst") : (armed ? "Y   Z-Power ON" : "Y   Z-Power"), 1, armed ? NIGHT : GOLD, 28);
		ui_draw(bottom, UI_BACK, 206, 203, 100, 34, false);
		if (ui_ink[UI_BACK] != 3) {
			center(bottom, 256, 216, "B   Back", 1, ui_text(UI_BACK, CYAN), 14);
		}
	} else if (arena_active && menu == MOVES && can_mega(fight.owner)) {
		int id = ui_variant(UI_MEGA, fight.requested);
		panel(bottom, 7, 205, 184, 29, fight.requested ? MINT : INK);
		ui_draw(bottom, id, 7, 205, 184, 29, false);
		if (ui_ink[id] != 3) {
			center(bottom, 99, 216, fight.requested ? "Y   Mega Evolution ON" : "Y   Mega Evolution", 1, ui_text(id, fight.requested ? NIGHT : GOLD), 28);
		}
		ui_draw(bottom, UI_BACK, 206, 203, 100, 34, false);
		if (ui_ink[UI_BACK] != 3) {
			center(bottom, 256, 216, "B   Back", 1, ui_text(UI_BACK, CYAN), 14);
		}
	} else if (menu == MOVES && ui_draw(bottom, UI_BACK, 110, 203, 100, 34, false)) {
		if (ui_ink[UI_BACK] != 3) {
			center(bottom, 160, 216, "B   Back", 1, ui_text(UI_BACK, CYAN), 14);
		}
	} else {
		center(bottom, 160, 218, help, 1, CYAN, 49);
	}
}

#endif // BATTLE_UI_H
