/**************************************************************************/
/*  field_events.h                                                        */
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

#ifndef FIELD_EVENTS_H
#define FIELD_EVENTS_H

enum class SmashResult { Battle,
	Item,
	Clear };

template <typename Draw>
static SmashResult smash_result(const ZoneRules &rules, bool encounters, Draw draw) {
	if (rules.flags & ZoneRules::QUIET_ROCK) {
		return SmashResult::Clear;
	}
	if (rules.flags & ZoneRules::SCRIPTED_ROCK) {
		// Preserve conditional percentages in explicitly scripted projects.
		if (encounters && draw(100) < rules.battle) {
			return SmashResult::Battle;
		}
		if ((rules.count || !(rules.flags & ZoneRules::CUSTOM_DROPS)) && draw(100) < rules.item) {
			return SmashResult::Item;
		}
		return SmashResult::Clear;
	}
	const int ticket = draw(3);
	if (ticket == 0 && encounters) {
		return SmashResult::Battle;
	}
	return ticket == 1 ? SmashResult::Item : SmashResult::Clear;
}
template <typename Draw>
static int smash_item(const ZoneRules &rules, Draw draw) {
	if (rules.flags & ZoneRules::CUSTOM_DROPS) {
		return rules.count ? rules.drops[draw(rules.count)] : -1;
	}
	if (rules.flags & ZoneRules::FOSSILS) {
		return rock_items[11 + draw(4)];
	}
	const int tier = draw(100);
	if (tier < 60) {
		return rock_items[draw(5)];
	}
	return rock_items[(tier < 90 ? 5 : 8) + draw(3)];
}
static void enter_map(int id, int x, int y, bool first);
static Feature *pending_object;
static int pending_action;
static bool press_boulder(int dx, int dy) {
	if (ultra_rules) {
		if (!pager.action || !has_ride(pager.active) || abs(dx) + abs(dy) != 1) {
			return false;
		}
		Feature *target = object_at(game.x + dx, game.y + dy);
		if (!target) {
			return false;
		}
		if ((target->kind == ROCK && pager.active == TAUROS) || (target->kind == JET_ROCK && pager.active == SHARPEDO)) {
			target->kind = -1;
			if (can_enter(target->x, target->y, water_ride(pager.active))) {
				return true;
			}
			target->kind = pager.active == TAUROS ? ROCK : JET_ROCK;
			return false;
		}
		if (pager.active != MACHAMP || travel) {
			return false;
		}
	} else if (!strength_on || travel || field_user(USE_STRENGTH, -1, 1) < 0) {
		return false;
	}
	Feature *f = object_at(game.x + dx, game.y + dy);
	if (!f || f->kind != BOULDER) {
		return false;
	}
	int x = f->x + dx, y = f->y + dy;
	if (!can_enter(x, y, false) || cell(maps + game.map, x, y)->reserved || terrain_at(x, y) >= SLIP_E || object_at(x, y)) {
		return false;
	}
	const Map *m = maps + game.map;
	for (int i = 0; i < m->n; i++) {
		if (warp_at(m->events + i, x, y)) {
			return false;
		}
	}
	f->x = x;
	f->y = y;
	return true;
}
static int cascade_end;
static void begin_cascade(int y) {
	cascade_end = y;
	mode = CASCADE;
	face_direction(0, y - game.y);
	walk.x = game.x;
	walk.z = game.y;
	walk.speed = 0;
}
static void cascade_tick(void) {
	float delta = cascade_end - walk.z;
	walk.z += fminf(.15f, fmaxf(-.15f, delta));
	walk.moving = true;
	follow_player();
	if (fabsf(delta) <= .15f) {
		game.y = cascade_end;
		mode = FIELD;
		locate_walker();
		arrive();
	}
}
// A valid return tile also rescues an older save that lost the last
// Dive user. Descent always requires the configured permission and move.
static bool can_use_object(const Feature *f, int action, int slot = -1) {
	if (f->kind == RETURN_SURFACE && areas[game.map].underwater && policy.enabled(SURFACE_RESCUE) && slot < 0) {
		return true;
	}
	return slot < 0 ? field_user(action, -1, 1) >= 0 : eligible(action, slot);
}
static bool ask_field_move(int requested = -1, int slot = -1) {
	if (ultra_rules) {
		const Feature *at = object_at(game.x + face_dx[face], game.y + face_dz[face]);
		if (!at || requested >= 0) {
			return false;
		}
		int id = at->kind == ROCK ? TAUROS : at->kind == JET_ROCK ? SHARPEDO
				: at->kind == BOULDER							  ? MACHAMP
				: at->kind == ROUGH_GROUND						  ? MUDSDALE
																  : ON_FOOT;
		if (!id) {
			return false;
		}
		if (pager.active == id) {
			say(ride_names[id], ride_help[id], FIELD);
		} else {
			open_pager(id);
		}
		return true;
	}
	Feature *f = object_at(game.x, game.y);
	if (!f || f->kind < DEEP) {
		f = object_at(game.x + face_dx[face], game.y + face_dz[face]);
	}
	if (f && f->kind >= DEEP && (game.x != f->x || game.y != f->y)) {
		return false;
	}
	if (f && requested >= 0 && requested != USE_CUT + min2(f->kind, DEEP)) {
		return false;
	}
	if (!f || (f->kind >= FALLS) != (travel == 4)) {
		return false;
	}
	if (f->kind == FALLS && (game.x != f->x || (game.y != f->y && game.y != f->to) || (game.y == f->y ? face != 2 : face != 0))) {
		return false;
	}
	if (f->kind == FALLS && game.y == f->to && face == 0) {
		begin_cascade(f->y);
		return true;
	}
	pending_action = USE_CUT + min2(f->kind, DEEP);
	if (!can_use_object(f, pending_action, slot)) {
		say(action_name[pending_action], "Unlock this field move and bring a partner that knows it.", FIELD);
		return true;
	}
	pending_object = f;
	mode = USE_CONFIRM;
	return true;
}
static void perform_field_move(void) {
	Feature *f = pending_object;
	mode = FIELD;
	if (!f || !can_use_object(f, pending_action)) {
		return;
	}
	if (f->kind == TREE || f->kind == ROCK) {
		// Puzzle rocks use the spare destination field to skip all rewards.
		bool rock = f->kind == ROCK && f->to == 0;
		f->kind = -1;
		if (rock) {
			const auto &rules = zone_rules[game.map];
			const auto *m = maps + game.map;
			const auto result = smash_result(rules, encounter_weight(m, SMASH_ROCK) != 0, field_draw);
			if (result == SmashResult::Battle) {
				int traits = wild_traits();
				begin_wild(pool_row(m, SMASH_ROCK, ALL_ROWS, traits), traits, false, true);
				return;
			}
			if (result == SmashResult::Item) {
				int item = smash_item(rules, field_draw);
				if (item >= 0 && game.stock[item] < 9999) {
					++game.stock[item];
					share_available();
					char found[96];
					snprintf(found, sizeof found, "Found %.64s!", items[item].name);
					say("Rock Smash", found, FIELD);
					return;
				}
			}
		}
		say(action_name[pending_action], "The path is clear.", FIELD);
	} else if (f->kind == BOULDER) {
		strength_on = true;
		say("Strength", "Walk into a boulder to push it.", FIELD);
	} else if (f->kind == FALLS) {
		begin_cascade(f->to);
	} else {
		if (!fetch_map(f->to) || !(maps[f->to].flags & SURF_OK) || !cell(maps + f->to, f->dx, f->dy)->reserved) {
			say("Dive", "There is no open water at the destination.", FIELD);
			return;
		}
		enter_map(f->to, f->dx, f->dy, false);
	}
}
// Keep the authored position intact. Use this offset only for the alert,
// approach and pre-battle dialog, even if the page stays resident.
static int alert_event = -1, approach_cells;
static uint64_t alert_start;
static float approach_offset(void) {
	float ticks = (float)(motion_clock - alert_start) / SYSCLOCK_ARM11;
	return fminf(approach_cells, fmaxf(0, (ticks - 24) / 7));
}
static void alert_trainer(int j, int distance) {
	alert_event = j;
	approach_cells = distance - 1;
	alert_start = motion_clock;
	mode = APPROACH;
	event_audio(j);
}
static void approach_tick(void) {
	if (motion_clock - alert_start < (uint64_t)(24 + 7 * approach_cells) * SYSCLOCK_ARM11) {
		return;
	}
	const Event *v = maps[game.map].events + alert_event;
	face_direction(-v->sx, -v->sy);
	walk.course = walk.heading;
	start_trainer(v->ref, alert_event);
}
#endif // FIELD_EVENTS_H
