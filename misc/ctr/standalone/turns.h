/**************************************************************************/
/*  turns.h                                                               */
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

#ifndef TURNS_H
#define TURNS_H

// Both teams plan before consuming PP or inventory. In Gen 7 the pending
// Mega form contributes its Speed, without activating its effects early.
static int allowed_targets(int pos, const Move *m, int *out) {
	int n = 0;
	for (int j = 0; j < LANES; j++) {
		if (alive(j)) {
			bool ally = team_of(pos) == team_of(j);
			switch (m->aim) {
				case SELF_OR_ALLY:
					if (ally) {
						out[n++] = j;
					}
					break;
				case ALLY_ONLY:
					if (ally && j != pos) {
						out[n++] = j;
					}
					break;
				case SELECT_ONE:
					if (j != pos) {
						out[n++] = j;
					}
					break;
				case ONE_FOE:
					if (!ally) {
						out[n++] = j;
					}
					break;
			}
		}
	}
	return n;
}
static bool can_pick(int pos, int slot) {
	Unit *a = unit_at(pos);
	if (slot < 0 || slot >= slots(&a->p) || !a->p.pp[slot]) {
		return false;
	}
	const Move *m = technique(&a->p, slot);
	int id = m - moves;
	if (ultra_rules && UltraRules::powered_only(m->serial)) {
		return false;
	}
	if (a->throat_chop && (m->flags & 0x100)) {
		return false;
	}
	if (a->taunt && m->category == 2) {
		return false;
	}
	if ((a->disabled && a->disable_id == id) || (a->encore && a->encore_id != id) || (a->torment && a->last == id)) {
		return false;
	}
	if (a->heal_block && (m->routine == 32 || m->routine == 37 || m->routine == 132 || m->routine == 214 || m->skill == RECOVER || m->drain)) {
		return false;
	}
	for (int k = 0; k < LANES; k++) {
		if (alive(k) && team_of(k) != team_of(pos) && fight.u[k].imprison && knows(&fight.u[k].p, id)) {
			return false;
		}
	}
	return true;
}
static bool exhausted_at(int i) {
	for (int k = 0; k < slots(&fight.u[i].p); k++) {
		if (can_pick(i, k)) {
			return false;
		}
	}
	return true;
}
#include "trainer_ai.h"

static Choice ai_command(int pos) {
	Unit *u = unit_at(pos);
	if (u->locked) {
		return (Choice){ .actor = pos, .kind = STRIKE, .slot = u->locked - 1, .target = u->lock_aim };
	}
	if (trainer_id >= 0) {
		return trainer_command(pos);
	}
	int pick = -1, target = choose_live(0, true), best = -1;
	for (int k = 0; k < slots(&u->p); k++) {
		if (can_pick(pos, k)) {
			const Move *m = technique(&u->p, k);
			int dest = target;
			if (m->aim == ALLY_ONLY) {
				dest = mate(pos);
				if (dest < 0) {
					continue;
				}
			} else if (m->aim == SELF_ONLY || m->aim == SELF_OR_ALLY) {
				dest = pos;
			} else if (m->routine == 309 && mate(pos) >= 0) {
				dest = mate(pos);
			}
			if (dest < 0) {
				continue;
			}
			int score = roll(32);
			if (score > best) {
				best = score;
				pick = k;
				target = dest;
			}
		}
	}
	return (Choice){ .actor = pos, .kind = STRIKE, .slot = pick, .target = target };
}
static bool acts_before(const Choice *a, const Choice *b) {
	if (a->priority != b->priority) {
		return a->priority > b->priority;
	}
	if (a->speed == b->speed) {
		return a->tie > b->tie;
	}
	return fight.trick ? a->speed < b->speed : a->speed > b->speed;
}
static void queue_action(Choice c) {
	int i = c.actor;
	Unit *u = unit_at(i);
	c.speed = agent_speed(i);
	if (ultra_rules && ((c.mega && species[u->base].mega) || (c.burst && species[u->base].ultra_form))) {
		Partner form = u->p;
		form.id = (c.burst ? species[u->base].ultra_form : species[u->base].mega) - 1;
		form.slot = form.changed_ability = 0;
		const TeamSide *side = &fight.side[team_of(i)];
		c.speed = stat_value(&form, 5, u->stage[5]) * (side->tailwind ? 2 : 1) / (side->swamp ? 4 : 1);
	}
	c.tie = roll(65536);
	c.priority = c.kind == RUN_AWAY ? 10 : c.kind == CHANGE ? 8
			: c.kind == STRIKE								? 0
															: 9;
	if (c.kind == STRIKE && c.slot >= 0) {
		const Move *m = technique(&u->p, c.slot);
		Move selected = c.z ? z_action(i, m) : *m;
		sun_move(u, selected);
		c.priority = selected.priority;
		u->chosen = m - moves;
	}
	fight.order[fight.total++] = c;
}
// Both sides must have committed their actions before Pursuit can intercept
// a switch. Planning a move never reads the other trainer's chosen action.
static void order_actions(void) {
	for (int k = 0; k < fight.total; k++) {
		Choice c = fight.order[k];
		if (c.kind == STRIKE && !c.z && c.slot >= 0 && technique(&unit_at(c.actor)->p, c.slot)->routine == 128 && switching_out(c.target)) {
			c.priority = 9;
		}
		int j = k;
		while (j > 0 && acts_before(&c, &fight.order[j - 1])) {
			fight.order[j] = fight.order[j - 1];
			j--;
		}
		fight.order[j] = c;
	}
}
static void arena_next(void);
static void start_turn(void) {
	fight.current = fight.total = 0;
	fight.post = fight.sos_checked = false;
	fight.offered = false;
	fight.ion = false;
	for (int i = 0; i < LANES; i++) {
		Unit *u = unit_at(i);
		u->chosen = -1;
		u->flinch = u->redirect = u->helping = u->endure = u->magic_coat = u->snatch = u->powder = u->electrified = u->roost = false;
		u->received = u->guard = 0;
		if (!u->bide) {
			u->source = -1;
		}
		u->done = u->switched = u->hit_effective = false;
		u->limits.used[AL_TURN] = 0;
	}
	for (int i = 0; i < 2; i++) {
		TeamSide *s = fight.side + i;
		s->wide = s->quick = s->crafty = s->mat = false;
		s->pledge = 0;
	}
	for (int i = 0; i < fight.players; i++) {
		if (alive(i)) {
			queue_action(fight.plan[i]);
		}
	}
	bool cpu_mega = false, cpu_z = false, cpu_burst = false;
	for (int i = FOES; i < FOES + fight.foes; i++) {
		if (alive(i)) {
			Choice c = ai_command(i);
			if (c.kind == STRIKE && !cpu_burst && can_burst(i)) {
				c.burst = cpu_burst = true;
			} else if (c.kind == STRIKE && !cpu_mega && can_mega(i)) {
				c.mega = cpu_mega = true;
			} else if (trainer_id >= 0 && c.kind == STRIKE && !cpu_z && can_z(i, c.slot)) {
				c.z = cpu_z = true;
			}
			queue_action(c);
		}
	}

	order_actions();
	for (int i = FOES; i < FOES + fight.foes; i++) {
		fight.last_damage_type[i] = -1;
	}
	menu = COMMAND;
	option = 0;
	arena_next();
}
static void ask_actor(int index) {
	while (index < fight.players) {
		Unit *u = unit_at(index);
		if (alive(index)) {
			if (u->locked || u->charge) {
				fight.plan[index] = (Choice){ .actor = index, .kind = STRIKE, .slot = u->locked ? u->locked - 1 : -1, .target = u->lock_aim };
			} else {
				fight.owner = index;
				fight.requested = fight.request_z = fight.request_burst = false;
				phase = READY;
				menu = COMMAND;
				option = 0;
				snprintf(feedback, sizeof feedback, "What will %.22s do?", species[u->p.id].name);
				return;
			}
		}
		index++;
	}
	start_turn();
}
static void plan_command(int kind, int slot, int target) {
	int i = fight.owner;
	fight.plan[i] = (Choice){ .actor = i, .kind = kind, .slot = slot, .target = target, .mega = kind == STRIKE && fight.requested, .z = kind == STRIKE && fight.request_z && slot >= 0, .burst = kind == STRIKE && fight.request_burst };
	ask_actor(i + 1);
}
static void conclude(bool win) {
	sos_rewards = false;
	save_team();
	if (trainer_id >= 0) {
		for (int k = 0; k < team_size(); k++) {
			int held = fight.initial_held[k];
			if (!held || (!is_berry(held) && items[held - 1].param != SASH)) {
				journey.partners[k].held = held;
			}
		}
	}
	arena_active = false;
	if (!lead.hp && healthy_reserve() > 0) {
		swap_partner(healthy_reserve());
	}
	if (!lead.hp) {
		defeat();
		return;
	}
	if (win) {
		game.coins = min2(99999999, game.coins + fight.bonus);
		if (trainer_id >= 0) {
			Trainer *t = trainers + trainer_id;
			int coins = t->reward * (fight.side[0].happy ? 2 : 1);
			game.won[trainer_id] = 1;
			game.coins = min2(99999999, game.coins + coins);
			if (match[trainer_id][2]) {
				play_clip(&music, match[trainer_id][2], false);
			}
			char line[2048];
			snprintf(line, sizeof line, "Won %d coins!\n%.1950s", coins, t->after);
			say(t->name, line, FIELD);
		}
	}
	end_match(win);
}
static void arena_after_rewards(void) {
	update_team();
	if (captured) {
		conclude(false);
		return;
	}
	arena_next();
}
static bool more_opponents(void) {
	return opponent_reserve() >= 0;
}
static void arena_next(void) {
	while (arena_active) {
		arena_snapshot();
		if (!living(0) && reserve(-1) < 0) {
			conclude(false);
			return;
		}
		for (int i = 0; i < LANES; i++) {
			Unit *u = unit_at(i);
			if (u->index >= 0 && !u->p.hp && !(fight.dead & (1 << i))) {
				fight.dead |= 1 << i;
				if (ultra_rules) {
					sun_faint(i);
				}
				fight.actor = i;
				fight.side[team_of(i)].retaliate = 2;
				snprintf(feedback, sizeof feedback, "%.25s fainted!", species[u->p.id].name);
				beat(FAINT, 670);
				return;
			}
		}
		if (!living(1) && !more_opponents()) {
			conclude(true);
			return;
		}
		if (ultra_rules) {
			resolve_exits();
		}
		if (fight.retreat) {
			feedback_line("The wild foe fled!");
			beat(ESCAPED, 650);
			return;
		}
		if (fight.switch_after >= 0) {
			int i = fight.switch_after;
			fight.switch_after = -1;
			if (alive(i) && !team_of(i) && reserve(-1) >= 0) {
				fight.replace = i;
				menu = PIVOT;
				option = reserve(-1);
				phase = READY;
				feedback_line("Choose a replacement.");
				return;
			}
		}
		if (!fight.post && living(0) && living(1)) {
			// Switches and items resolve before the Mega animation.
			if (fight.current < fight.total && fight.order[fight.current].kind == STRIKE) {
				for (int j = fight.current; j < fight.total; j++) {
					Choice *c = fight.order + j;
					if (c->burst && can_burst(c->actor)) {
						c->burst = c->z = false;
						ultra_burst(c->actor);
						return;
					}
					if (c->mega && alive(c->actor) && can_mega(c->actor)) {
						c->mega = false;
						transform_mega(c->actor);
						return;
					}
				}
			}
			if (fight.current < fight.total) {
				Choice c = fight.order[fight.current++];
				if (!alive(c.actor) || unit_at(c.actor)->done) {
					continue;
				}
				Unit *a = unit_at(c.actor);
				a->done = true;
				fight.actor = c.actor;
				switch (c.kind) {
					case PASS:
						continue;
					case CHANGE:
						if (team_of(c.actor)) {
							if (c.target < 0 || c.target >= trainers[trainer_id].n || !fight.bench[c.target].hp || trapped(c.actor)) {
								continue;
							}
							deploy_index(c.actor, c.target);
							a->done = true;
							enter_hazards(c.actor);
							snprintf(feedback, sizeof feedback, "%.16s sent out %.20s!", trainers[trainer_id].name, species[a->p.id].name);
							beat(NEXT_SEND, 800);
							return;
						}
						if (c.target < 0 || c.target >= team_size() || active_partner(c.target) || !roster.team[c.target].hp) {
							continue;
						}
						switch_to(c.actor, c.target, false);
						beat(SWITCH_IN, 730);
						return;
					case MEDICATE:
						if (team_of(c.actor)) {
							if (!apply_medicine(c.slot, &a->p)) {
								continue;
							}
							fight.used_bag |= 1u << c.target;
							snprintf(detail_line, sizeof detail_line, "%.87s", feedback);
							snprintf(feedback, sizeof feedback, "%.16s used %.20s!", trainers[trainer_id].name, items[c.slot].name);
							beat(AFTER_MOVE, 730);
							return;
						}
						save_team();
						if (items[c.slot].effect == ADRENALINE) {
							if (!fight.sos_battle || fight.sos_mode || fight.orb || !game.stock[c.slot]) {
								feedback_line("It had no effect.");
							} else {
								fight.orb = true;
								game.stock[c.slot]--;
								feedback_line("The wild foe became nervous!");
							}
						} else if (use_medicine(c.slot, c.target)) {
							update_team();
						} else {
							feedback_line("It had no effect.");
						}
						beat(AFTER_MOVE, 730);
						return;
					case CAPSULE_USE: {
						int id = choose_live(1, false);
						if (id < 0 || fight.sos_mode || living(1) != 1) {
							continue;
						}
						Unit *wild = unit_at(id);
						enemy = wild->transformed ? wild->original : wild->p;
						enemy.hp = wild->p.hp;
						enemy.condition = wild->p.condition;
						enemy.turns = wild->p.turns;
						enemy.id = wild->base;
						enemy.slot = wild->original.slot;
						enemy.base_hp = enemy.changed_ability = 0;
						memset(enemy.battle_stats, 0, sizeof enemy.battle_stats);
						if (wild->temporary) {
							enemy.training.known[wild->temporary - 1] = wild->old_move;
							enemy.pp[wild->temporary - 1] = wild->old_pp;
						}
						memset(enemy.type_override, 0, sizeof enemy.type_override);
						enemy_held = wild->held;
						enemy_gender = wild->gender;

						catch_wild(c.slot);
						if (phase == THROW) {
							return;
						}
						continue;
					}
					case RUN_AWAY: {
						int speed_max = 1;
						for (int k = FOES; k < LANES; k++) {
							if (alive(k)) {
								speed_max = max2(speed_max, agent_speed(k));
							}
						}
						escapes++;
						if (has_type(&a->p, 13) || agent_speed(c.actor) > speed_max || roll(256) < 128 * agent_speed(c.actor) / speed_max + 30 * escapes) {
							feedback_line("Got away safely.");
							beat(ESCAPED, 650);
							return;
						}
						feedback_line("Could not escape!");
						beat(AFTER_MOVE, 650);
						return;
					}
					default:
						use_attack(c.actor, c.slot, c.target, 0, c.z);
						beat(fight.retreat ? int(ESCAPED) : int(AFTER_MOVE), fight.z_film ? (fight.z_kind == 1 ? 3820 : fight.z_kind == 2 ? 2640
																																		  : 3240)
																						  : 850 + max2(0, move_hits - 1) * 165);
						return;
				}
			}
			fight.post = true;
			arena_residual();
			if (fight.retreat) {
				feedback_line("The wild foe fled!");
				beat(ESCAPED, 650);
				return;
			}
			if (fight.has_damage) {
				beat(AFTER_ROUND, 680);
				return;
			}
			continue;
		}
		fight.post = true;
		if (!fight.sos_checked) {
			fight.sos_checked = true;
			if (sos_call()) {
				return;
			}
		}
		for (int i = 0; i < fight.players; i++) {
			if (!alive(i) && reserve(-1) >= 0) {
				// Only suppress a free switch when both sides need a replacement.
				fight.offered = !living(1);
				fight.replace = i;
				menu = REPLACE;
				option = reserve(-1);
				phase = READY;
				feedback_line("Send out a healthy partner.");
				return;
			}
		}
		for (int i = FOES; i < FOES + fight.foes; i++) {
			if (!alive(i) && more_opponents()) {
				if (!fight.offered && fight.foes == 1 && fight.players == 1 && trainer_id >= 0 && !trainers[trainer_id].pairs && switch_style() && reserve(-1) >= 0) {
					fight.offered = true;
					menu = OFFER;
					option = 0;
					phase = READY;
					snprintf(feedback, sizeof feedback, "Next up: %.23s. Switch?", species[fight.bench[opponent_reserve()].id].name);
					return;
				}
				fight.offered = false;
				deploy_foe(i);
				fight.actor = i;
				fight.dead &= ~(1 << i);
				participants = 0;
				for (int j = 0; j < fight.players; j++) {
					if (alive(j)) {
						participants |= 1 << fight.u[j].index;
					}
				}
				enter_hazards(i);
				snprintf(feedback, sizeof feedback, "%.16s sent out %.20s!", trainers[trainer_id].name, species[fight.u[i].p.id].name);
				beat(NEXT_SEND, 800);
				return;
			}
		}
		save_team();
		turns_done++;
		memset(fight.plan, 0, sizeof fight.plan);
		ask_actor(0);
		return;
	}
}
static void advance_arena(void) {
	switch (phase) {
		case ARRIVE_FOE:
			feedback_line(fight.players == 2 ? "Go, team!" : "Go, partner!");
			beat(ARRIVE_PLAYER, 580);
			break;
		case ARRIVE_PLAYER:
			ask_actor(0);
			break;
		case THROW:
			save_team();
			resolve_throw();
			break;
		case REGISTER:
			begin_rewards(true, reward_count);
			break;
		case REWARDS:
			advance_rewards();
			break;
		case ESCAPED:
			conclude(false);
			break;
		case FAINT: {
			int i = fight.actor;
			Unit *u = unit_at(i);
			save_team();
			if (team_of(i)) {
				enemy = u->p;
				enemy.id = u->base;
				u->index = -1;
				begin_rewards(false, team_size());
			} else {
				arena_next();
			}
			break;
		}
		default:
			arena_next();
			break;
	}
}
static int arena_count(void) {
	if (menu == AIM) {
		return fight.count;
	}
	if (menu == MOVES) {
		return exhausted_at(fight.owner) ? 1 : slots(&unit_at(fight.owner)->p);
	}
	if (menu == PIVOT) {
		return team_size();
	}
	return page_size();
}
static void arena_commands(uint32_t keys, int tx, int ty) {
	if (phase != READY) {
		if (clock_ms - beat_start >= beat_length || (keys & (KEY_A | KEY_B | KEY_TOUCH))) {
			advance_arena();
		}
		return;
	}
	if (menu == LEARN) {
		commands(keys, tx, ty);
		return;
	}
	if (menu == COMMAND) {
		keys = ui_command_input(keys, tx, ty, &option);
	}
	int count = arena_count(), i = fight.owner;
	Unit *a = unit_at(i);
	if (keys & KEY_TOUCH) {
		if (ty >= 204) {
			if (menu == BATTLE_BAG && (tx < 80 || tx >= 240)) {
				keys |= tx < 80 ? KEY_L : KEY_R;
			} else if (menu == MOVES && tx < 196 && (can_mega(i) || can_burst(i) || offer_z(i))) {
				keys |= KEY_Y;
			} else {
				keys |= KEY_B;
			}
		} else if (ty >= 56 && ty < 200) {
			int n = (ty - 56) / 48 * 2 + (tx >= 160);
			if (n < count) {
				option = n;
				keys |= KEY_A;
			}
		}
	}
	if (menu == BATTLE_BAG && (keys & (KEY_L | KEY_R))) {
		int n = max2(1, (bag_count() + 5) / 6);
		bag_page = (bag_page + n + ((keys & KEY_L) ? -1 : 1)) % n;
		option = 0;
		return;
	}
	if ((keys & KEY_Y) && menu == MOVES && can_burst(i)) {
		fight.request_burst = !fight.request_burst;
		fight.request_z = fight.requested = false;
		return;
	}
	if ((keys & KEY_Y) && menu == MOVES && offer_z(i)) {
		fight.request_z = !fight.request_z;
		fight.requested = false;
		return;
	}
	if ((keys & KEY_Y) && menu == MOVES && can_mega(i)) {
		fight.requested = !fight.requested;
		return;
	}
	if ((keys & (KEY_LEFT | KEY_RIGHT)) && (option ^ 1) < count) {
		option ^= 1;
	}
	if (keys & KEY_DOWN) {
		option = option + 2 < count ? option + 2 : option % 2;
	}
	if (keys & KEY_UP) {
		option = option >= 2 ? option - 2 : option + 2 * ((count - 1 - option) / 2);
	}
	if (menu == OFFER) {
		if (keys & KEY_B || ((keys & KEY_A) && !option)) {
			menu = COMMAND;
			arena_next();
		} else if (keys & KEY_A) {
			menu = FREE_SWITCH;
			option = reserve(-1);
			feedback_line("Choose a healthy reserve.");
		}
		return;
	}
	if (menu == FREE_SWITCH) {
		if (keys & KEY_B) {
			menu = OFFER;
			option = 0;
			feedback_line("Switch before the next opponent?");
		} else if (keys & KEY_A) {
			if (active_partner(option) || !roster.team[option].hp) {
				feedback_line("Choose a healthy reserve.");
				return;
			}
			menu = COMMAND;
			switch_to(0, option, false);
			beat(SWITCH_IN, 730);
		}
		return;
	}
	if (keys & KEY_B) {
		if (menu == REPLACE || menu == PIVOT) {
			return;
		}
		if (menu == TREAT_TEAM) {
			menu = BATTLE_BAG;
			option = bag_choice;
			return;
		}
		if (menu == AIM) {
			menu = MOVES;
			option = fight.selected_move;
			return;
		}
		if (menu == COMMAND && i && alive(0) && !unit_at(0)->locked && !unit_at(0)->charge) {
			ask_actor(0);
			return;
		}
		ask_actor(i);
		return;
	}
	if (!(keys & KEY_A)) {
		return;
	}
	if (menu == REPLACE || menu == PIVOT || menu == SWITCH) {
		if (active_partner(option) || !roster.team[option].hp || (menu == SWITCH && i && fight.plan[0].kind == CHANGE && fight.plan[0].target == option)) {
			feedback_line("Choose a healthy reserve.");
			return;
		}
		if (menu == SWITCH) {
			if (trapped(i)) {
				feedback_line("It cannot switch out.");
				return;
			}
			plan_command(CHANGE, 0, option);
		} else {
			int pos = fight.replace;
			switch_to(pos, option, menu == PIVOT && fight.swap);
			fight.swap = false;
			unit_at(pos)->done = true;
			fight.dead &= ~(1 << pos);
			beat(SWITCH_IN, 730);
		}
		return;
	}
	if (menu == COMMAND) {
		if (option == 3) {
			if (trainer_id >= 0 || trapped(i)) {
				feedback_line("You cannot run away.");
				return;
			}
			fight.plan[0] = (Choice){ .actor = alive(0) ? 0 : i, .kind = RUN_AWAY };
			if (fight.players == 2) {
				fight.plan[1] = (Choice){ .actor = 1, .kind = PASS };
			}
			if (!alive(0)) {
				fight.plan[1] = fight.plan[0];
			}
			start_turn();
			return;
		}
		if (option == 1 && !bag_count()) {
			feedback_line("No usable items.");
			return;
		}
		if (option == 2 && reserve(-1) < 0) {
			feedback_line("No healthy reserves.");
			return;
		}
		menu = (int[]){ MOVES, BATTLE_BAG, SWITCH }[option];
		bag_page = 0;
		option = 0;
		return;
	}
	if (menu == MOVES) {
		if (exhausted_at(i)) {
			plan_command(STRIKE, -1, choose_live(1, false));
			return;
		}
		if (fight.request_z && !can_z(i, option)) {
			feedback_line("Choose a compatible move with PP.");
			return;
		}
		if (!fight.request_z && !can_pick(i, option)) {
			feedback_line("This move is unavailable.");
			return;
		}
		const Move *m = technique(&a->p, option);
		Move powered;
		if (fight.request_z) {
			powered = z_action(i, m);
			m = &powered;
		}
		int n = allowed_targets(i, m, fight.targets);
		if (m->aim == ALLY_ONLY && !n) {
			feedback_line("No ally is in range.");
			return;
		}
		if (n > 1) {
			fight.count = n;
			fight.selected_move = option;
			option = 0;
			for (int k = 0; k < n; k++) {
				if (team_of(fight.targets[k])) {
					option = k;
					break;
				}
			}
			menu = AIM;
			feedback_line("Choose a target.");
			return;
		}
		plan_command(STRIKE, option, n ? fight.targets[0] : choose_live(1, false));
		return;
	}
	if (menu == AIM) {
		plan_command(STRIKE, fight.selected_move, fight.targets[option]);
		return;
	}
	if (menu == BATTLE_BAG) {
		int item = bag_item(6 * bag_page + option);
		if (item < 0) {
			return;
		}
		if (i && fight.plan[0].kind == MEDICATE && fight.plan[0].slot == item && game.stock[item] < 2) {
			feedback_line("Already selected the last one.");
			return;
		}
		if (items[item].effect == ADRENALINE) {
			if (!fight.sos_battle) {
				feedback_line("Only usable in a wild single battle.");
				return;
			}
			plan_command(MEDICATE, item, i);
			return;
		}
		if (items[item].effect == CAPSULE) {
			if (trainer_id >= 0) {
				feedback_line("You cannot catch a trainer's partner.");
				return;
			}
			if (fight.sos_mode) {
				feedback_line("You cannot catch a trial opponent.");
				return;
			}
			if (living(1) != 1) {
				feedback_line("Only one wild target can remain.");
				return;
			}
			if (roster.count >= MAX_SPECIES) {
				feedback_line("Storage is full.");
				return;
			}
			if (i && fight.plan[0].kind == CAPSULE_USE) {
				feedback_line("Only one throw per turn.");
				return;
			}
			plan_command(CAPSULE_USE, item, 0);
			return;
		}
		medicine = item;
		bag_choice = option;
		menu = TREAT_TEAM;
		option = a->index;
		feedback_line("Choose a partner to treat.");
		return;
	}
	if (menu == TREAT_TEAM) {
		Partner *p = roster.team + option;
		int effect = items[medicine].effect;
		if ((effect == REVIVE) == !!p->hp || (effect == MEDICINE && p->hp >= ceiling_hp(p)) || (effect == CURE && !p->condition)) {
			feedback_line("That would have no effect.");
			return;
		}
		plan_command(MEDICATE, medicine, option);
	}
}

#endif // TURNS_H
