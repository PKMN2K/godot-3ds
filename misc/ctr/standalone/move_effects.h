/**************************************************************************/
/*  move_effects.h                                                        */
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

#ifndef MOVE_EFFECTS_H
#define MOVE_EFFECTS_H

// The local profile reader supplies an effect identifier and independent
// hit, type, priority, stage, status, drain, recoil and targeting fields.
static int move_rule(const Move *m) {
	if (m == &fallback) {
		return 254;
	}
	if (m->routine) {
		return m->routine;
	}
	static const int effects[] = { 0, 17, 43, 101, 111, 32, 29, 33, 136, 137, 115, 164 };
	return effects[m->skill];
}
static int serial_index(int serial) {
	for (int i = 0; i < num_moves; i++) {
		if (moves[i].serial == serial) {
			return i;
		}
	}
	return -1;
}
static bool crystal(int held) {
	return held > 0 && held <= num_items && items[held - 1].effect == HOLD && items[held - 1].param == Z_CRYSTAL;
}
static bool can_z(int pos, int slot) {
	Unit *u = unit_at(pos);
	int side = team_of(pos);
	if (!ultra_rules || !alive(pos) || !crystal(u->held) || slot < 0 || slot >= slots(&u->p) || !u->p.pp[slot] ||
			u->locked || u->charge || fight.side[side].spent_z || (u->index >= 0 && u->index == (side ? fight.mega_enemy : fight.mega_slot))) {
		return false;
	}
	const Move *move = technique(&u->p, slot);
	if (move->serial == 165 || UltraRules::powered_only(move->serial)) {
		return false;
	}
	const Item &item = items[u->held - 1];
	if (item.z_signature == 923 && (u->transformed || !fight.side[side].ultra_slot || fight.side[side].ultra_slot != u->index + 1 || turns_done <= fight.side[side].ultra_turn)) {
		return false;
	}
	if (item.z_signature) {
		const Species &s = species[u->p.id];
		return s.z_result && UltraRules::signature(item.z_signature, s.z_signature, s.z_base, move->serial);
	}
	return UltraRules::compatible(ultra_rules, fight.side[side].spent_z, item.element, move->type, move->z_power, move->category, u->p.pp[slot], move->z_bonus);
}
static bool offer_z(int pos) {
	if (!ultra_rules || (pos == 1 && alive(0) && fight.plan[0].z) || exhausted_at(pos)) {
		return false;
	}
	for (int k = 0; k < slots(&unit_at(pos)->p); k++) {
		if (can_z(pos, k)) {
			return true;
		}
	}
	return false;
}
// Generic damaging Z-Moves inherit the source category, never its side effects.
// Look up localized labels by the move's identity, not by the order of the project.
static Move generic_z(const Move *base) {
	Move out = {};
	out.name = "Z-Power";
	out.type = base->type;
	out.category = base->category;
	out.power = base->z_power;
	out.accuracy = 100;
	out.sure = 1;
	out.aim = ONE_FOE;
	out.z_attack = true;
	for (int i = 0; i < num_moves; i++) {
		const Move *row = moves + i;
		if (row->serial >= 622 && row->serial <= 657 && row->type == base->type && row->category == base->category) {
			out.name = row->name;
			out.serial = row->serial;
			break;
		}
	}
	return out;
}
// Call only after eligibility has been checked. Keep the base slot for PP,
// move history and targeting, and resolve the powered profile on a copy.
static Move z_action(int pos, const Move *base) {
	const Unit *u = unit_at(pos);
	if (items[u->held - 1].z_signature) {
		Move out = moves[species[u->p.id].z_result - 1];
		out.z_attack = out.category != 2;
		if (out.z_attack) {
			out.sure = 1;
		}
		return out;
	}
	if (base->category == 2) {
		Move out = *base;
		out.z_status = true;
		return out;
	}
	return generic_z(base);
}
static Text z_bonus_name(int bonus) {
	static const Text names[] = {
		"Call / no extra effect", "Attack +1", "Attack +2", "Attack +3", "Defense +1", "Defense +2", "Defense +3",
		"Sp. Atk +1", "Sp. Atk +2", "Sp. Atk +3", "Sp. Def +1", "Sp. Def +2", "Sp. Def +3",
		"Speed +1", "Speed +2", "Speed +3", "Accuracy +1", "Accuracy +2", "Accuracy +3", "Evasion +1", "Evasion +2", "Evasion +3",
		"All five stats +1", "All five stats +2", "All five stats +3", "Critical rate +2", "Clear lowered stats", "Full HP", "Heal replacement",
		"Draw attacks", "Heal Ghost / Attack +1"
	};
	return names[bound(bonus, 0, 30)];
}
static void apply_z_bonus(int pos, int bonus) {
	Unit *u = unit_at(pos);
	if (bonus > 0 && bonus <= 24) {
		stage_change(u, (bonus - 1) / 3 + 1, (bonus - 1) % 3 + 1);
	} else if (bonus == 25) {
		u->focus = 2;
	} else if (bonus == 26) {
		for (int j = 1; j <= 7; j++) {
			u->stage[j] = max2(0, u->stage[j]);
		}
	} else if (bonus == 27 || (bonus == 30 && has_type(&u->p, 13))) {
		u->p.hp = ceiling_hp(&u->p);
	} else if (bonus == 29) {
		u->redirect = true;
	} else if (bonus == 30) {
		stage_change(u, 1, 1);
	}
	// Memento and Parting Shot arm the replacement heal on a successful switch.
}
static bool is_berry(int held) {
	if (!held) {
		return false;
	}
	int k = items[held - 1].param;
	return items[held - 1].effect == HOLD && (k == ORAN || k == SITRUS || k == LUM);
}
static bool protected_item(Unit *u) {
	return crystal(u->held) || (item_kind(u) == MEMORY_DISC && sun_trait(&u->p) == UltraRules::RksSystem) || (u->held && u->held == species[u->base].stone);
}
static void clear_hazards(TeamSide *s) {
	s->rock = s->web = s->spikes = s->toxic = 0;
}
static int boosts(Unit *u) {
	int n = 0;
	for (int i = 1; i <= 7; i++) {
		n += max2(0, u->stage[i]);
	}
	return n;
}
static void set_type(Unit *u, int type) {
	u->p.type_override[0] = type + 1;
	u->p.type_override[1] = u->p.type_override[2] = 0;
}
static void mix_type(Unit *u, int type) {
	if (has_type(&u->p, type)) {
		return;
	}
	int a = type_at(&u->p, 0), b = type_at(&u->p, 1);
	u->p.type_override[0] = a + 1;
	u->p.type_override[1] = b + 1;
	u->p.type_override[2] = type + 1;
}
static bool on_ground(Unit *u) {
	return fight.gravity || u->grounded || u->root || (!u->levitate && !u->telekinesis && (!has_type(&u->p, 9) || u->roost));
}
static void rearrange(int target, bool early) {
	for (int j = fight.current; j < fight.total; j++) {
		if (fight.order[j].actor == target) {
			Choice c = fight.order[j];
			if (early) {
				for (int k = j; k > fight.current; k--) {
					fight.order[k] = fight.order[k - 1];
				}
				fight.order[fight.current] = c;
			} else {
				for (int k = j; k + 1 < fight.total; k++) {
					fight.order[k] = fight.order[k + 1];
				}
				fight.order[fight.total - 1] = c;
			}
			break;
		}
	}
}
static int actor_ability(const Unit *u) {
	const Ability *a = ability_of(&u->p);
	return u->p.changed_ability < 0 ? -1 : (int)(a - abilities) + 1;
}
static int by_ability_name(Text name) {
	for (int i = 0; i < num_abilities; i++) {
		if (!strcmp(name, abilities[i].name)) {
			return i + 1;
		}
	}
	return -1;
}
static void clear_status(Unit *u) {
	u->p.condition = u->p.turns = 0;
	u->nightmare = false;
}
static void change_climate(int weather_kind, int terrain) {
	if (weather_kind >= 0) {
		battle_weather = weather_kind;
		weather_left = 5;
	} else {
		battle_terrain = terrain;
		terrain_left = 5;
	}
	for (int i = 0; i < LANES; i++) {
		arena_event(i, weather_kind >= 0 ? AE_WEATHER : AE_TERRAIN);
	}
	announce(weather_kind >= 0 ? weather_names[battle_weather] : terrain_names[battle_terrain]);
}
static bool can_leave(int pos) {
	return team_of(pos) ? trainer_id < 0 || opponent_reserve() >= 0 : reserve(-1) >= 0;
}
static void force_out(int target) {
	Unit *u = unit_at(target);
	if (u->root || !can_leave(target)) {
		return;
	}
	if (team_of(target)) {
		if (trainer_id < 0) {
			if (living(1) == 1) {
				fight.retreat = true;
			}
			return;
		}
		deploy_foe(target);
		enter_hazards(target);
	} else {
		switch_to(target, reserve(-1), false);
	}
	unit_at(target)->done = true;
}
static void switch_attack(int pos, bool baton) {
	if (!can_leave(pos)) {
		return;
	}
	if (team_of(pos)) {
		if (trainer_id >= 0) {
			force_out(pos);
		}
	} else {
		fight.switch_after = pos;
		fight.swap = baton;
	}
}
#include "sun_battle.h"

static void copy_stats(Unit *a, Unit *b, int effect) {
	for (int i = 1; i < 8; i++) {
		if (effect == 243 && i != 1 && i != 3) {
			continue;
		}
		if (effect == 244 && i != 2 && i != 4) {
			continue;
		}
		int temp = a->stage[i];
		a->stage[i] = b->stage[i];
		if (effect != 143) {
			b->stage[i] = temp;
		}
	}
}
static void share_stat(Unit *a, Unit *b, int stat) {
	int x = stat_value(&a->p, stat, 0), y = stat_value(&b->p, stat, 0);
	a->p.battle_stats[stat] = b->p.battle_stats[stat] = (x + y) / 2;
}
static void berry(Unit *a, int held) {
	if (!is_berry(held)) {
		return;
	}
	a->consumed = true;
	switch (items[held - 1].param) {
		case LUM:
			clear_status(a);
			a->confusion = 0;
			break;
		case ORAN:
			heal_unit(a, 10);
			break;
		case SITRUS:
			heal_unit(a, ceiling_hp(&a->p) / 4);
			break;
	}
}
static void field_effect(int pos, int target, int effect, const Move *m, int slot) {
	Unit *a = unit_at(pos), *b = unit_at(target);
	Partner *p = &a->p, *d = &b->p;
	int side = team_of(pos), hp = ceiling_hp(p), other = ceiling_hp(d);
	TeamSide *own = fight.side + side, *opp = fight.side + !side;
	int tmp;
	switch (effect) {
		case 25:
			for (int i = 0; i < LANES; i++) {
				memset(fight.u[i].stage, 0, sizeof a->stage);
			}
			break;
		case 28:
			force_out(target);
			break;
		case 30:
			set_type(a, technique(p, 0)->type);
			break;
		case 32:
		case 214:
			heal_unit(a, hp / 2, m->z_status);
			a->roost = effect == 214;
			break;
		case 35:
			own->screen = 5;
			break;
		case 37:
			if (p->hp < hp && (m->z_status || !a->heal_block) && !uproar_active() && !asleep(p)) {
				int prior = p->condition, remaining = p->turns;
				clear_status(a);
				if (set_status(p, SLEEPING)) {
					p->turns = 2;
					p->hp = hp;
				} else {
					p->condition = prior;
					p->turns = remaining;
				}
			}
			break;
		case 46:
			own->mist = 5;
			break;
		case 47:
			a->focus = 2;
			break;
		case 57:
			if (!a->transformed && !b->transformed && !b->sub) {
				a->original = *p;
				p->base_hp = species[a->base].hp;
				for (int k = 1; k < 6; k++) {
					p->battle_stats[k] = stat_value(d, k, 0);
				}
				a->transformed = true;
				p->id = d->id;
				p->slot = d->slot;
				p->changed_ability = d->changed_ability;
				memcpy(p->type_override, d->type_override, sizeof p->type_override);
				memcpy(a->stage, b->stage, sizeof a->stage);
				memcpy(p->training.known, d->training.known, sizeof p->training.known);
				for (int i = 0; i < slots(p); i++) {
					p->pp[i] = min2(5, technique(p, i)->pp);
				}
			}
			break;
		case 65:
			own->reflect = 5;
			break;
		case 79:
			if (!a->sub && p->hp > hp / 4) {
				a->sub = max2(1, hp / 4);
				p->hp -= a->sub;
			}
			break;
		case 82:
		case 95:
			if (slot >= 0 && b->last >= 0 && !knows(p, b->last)) {
				if (effect == 82) {
					a->temporary = slot + 1;
					a->old_move = p->training.known[slot];
					a->old_pp = p->pp[slot];
				}
				teach(p, slot, b->last);
				if (effect == 82) {
					p->pp[slot] = min2(5, p->pp[slot]);
				}
			}
			break;
		case 84:
			if (!has_type(d, 4)) {
				b->seed = pos;
			}
			break;
		case 85:
		case 369:
		case 370:
			if (!m->z_status || !m->z_bonus) {
				announce(effect == 85 ? "Nothing happened." : "The team celebrated!");
			}
			break;
		case 86:
			if (b->last >= 0) {
				b->disabled = 4;
				b->disable_id = b->last;
			}
			break;
		case 90:
			if (b->last >= 0) {
				b->encore = 3;
				b->encore_id = b->last;
			}
			break;
		case 91:
			tmp = (p->hp + d->hp) / 2;
			p->hp = min2(hp, tmp);
			d->hp = min2(other, tmp);
			break;
		case 93:
			if (a->last_type >= 0 && a->last_type < num_types) {
				for (int k = 0; k < num_types; k++) {
					if (matchup[a->last_type][k] < 2 && !has_type(p, k)) {
						set_type(a, k);
						break;
					}
				}
			}
			break;
		case 94:
			a->focus_pos = target + 1;
			break;
		case 98:
			a->destiny = true;
			break;
		case 100:
			for (int k = 0; k < slots(d); k++) {
				if (technique(d, k) - moves == b->last) {
					d->pp[k] = max2(0, d->pp[k] - 4);
				}
			}
			break;
		case 102:
			if (!side) {
				for (int k = 0; k < team_size(); k++) {
					roster.team[k].condition = roster.team[k].turns = 0;
				}
			}
			for (int k = start_of(side); k < end_of(side); k++) {
				clear_status(unit_at(k));
			}
			break;
		case 106:
			b->trap = pos + 1;
			break;
		case 107:
			b->nightmare = asleep(d);
			break;
		case 108:
			a->minimized = true;
			break;
		case 109:
			if (has_type(p, 13)) {
				hurt_unit(a, hp / 2);
				b->curse = 1;
			} else {
				stage_change(a, 1, 1);
				stage_change(a, 2, 1);
				stage_change(a, 5, -1);
			}
			break;
		case 111:
		case 116:
		case 355:
		case 383:
		case 361: {
			int odds = 1;
			for (int i = 0; i < a->guard_streak; i++) {
				odds *= 3;
			}
			if (!roll(odds)) {
				a->guard_streak = min2(6, a->guard_streak + 1);
				a->endure = effect == 116;
				a->guard = a->endure ? 0 : effect;
				announce("Ready to defend.");
			} else {
				a->guard_streak = 0;
				announce("Protection failed.");
			}
			break;
		}
		case 112:
			opp->spikes = min2(3, opp->spikes + 1);
			break;
		case 113:
		case 216:
			b->identified = true;
			break;
		case 114:
			if (!b->perish) {
				b->perish = 4;
			}
			break;
		case 115:
		case 136:
		case 137:
		case 164:
			change_climate(effect == 115 ? 4 : effect == 136 ? 1
							: effect == 137					 ? 2
															 : 3,
					0);
			break;
		case 120:
			if (a->gender < 2 && b->gender < 2 && a->gender != b->gender) {
				b->attracted = pos;
			}
			break;
		case 124:
			own->veil = 5;
			break;
		case 127:
			switch_attack(pos, true);
			break;
		case 132:
			heal_unit(a, battle_weather == 2 ? hp * 2 / 3 : battle_weather ? hp / 4
																		   : hp / 2,
					m->z_status);
			break;
		case 142:
			if (p->hp > hp / 2) {
				p->hp -= hp / 2;
				a->stage[1] = 6;
			}
			break;
		case 143:
		case 243:
		case 244:
		case 250:
			copy_stats(a, b, effect);
			break;
		case 153:
			if (trainer_id < 0 && !trapped(pos)) {
				fight.retreat = true;
			}
			break;
		case 156:
			a->curled = true;
			break;
		case 160:
			if (a->stock < 3) {
				a->stock++;
				stage_change(a, 2, 1);
				stage_change(a, 4, 1);
			}
			break;
		case 162:
			if (a->stock) {
				heal_unit(a, hp >> (3 - a->stock), m->z_status);
				stage_change(a, 2, -a->stock);
				stage_change(a, 4, -a->stock);
				a->stock = 0;
			}
			break;
		case 165:
			b->torment = true;
			break;
		case 168:
			if (ultra_rules && !m->changes && !m->stage && !blocks_drop(b) && !fight.side[team_of(target)].mist) {
				stage_change(b, 1, -2);
				stage_change(b, 3, -2);
			}
			if (m->z_status && m->z_bonus == 28) {
				fight.heal_wish[pos] = 28;
			}
			p->hp = 0;
			break;
		case 172:
			a->redirect = true;
			break;
		case 174:
			a->charge_boost = 2;
			break;
		case 175:
			b->taunt = 3;
			break;
		case 176:
			b->helping = true;
			break;
		case 177:
			if (!protected_item(a) && !protected_item(b)) {
				tmp = a->held;
				a->held = b->held;
				b->held = tmp;
			}
			break;
		case 178:
			if (UltraRules::permanent_trait(sun_trait(p)) || UltraRules::permanent_trait(sun_trait(d))) {
				break;
			}
			p->changed_ability = actor_ability(b);
			if (ultra_rules) {
				sun_entry(pos);
			}
			break;
		case 179:
			a->wish = 2;
			a->heal = hp / 2;
			break;
		case 181:
			a->root = true;
			break;
		case 183:
			a->magic_coat = true;
			break;
		case 184:
			if (!a->held) {
				a->held = a->spent;
				a->spent = 0;
			}
			break;
		case 187:
			if (!d->condition) {
				b->sleep_next = 2;
			}
			break;
		case 191:
			if (UltraRules::permanent_trait(sun_trait(p)) || UltraRules::permanent_trait(sun_trait(d))) {
				break;
			}
			tmp = actor_ability(a);
			p->changed_ability = actor_ability(b);
			d->changed_ability = tmp;
			if (ultra_rules) {
				sun_entry(pos);
				sun_entry(target);
			}
			break;
		case 192:
			a->imprison = true;
			break;
		case 193:
			if (p->condition != SLEEPING && p->condition != FROZEN) {
				clear_status(a);
			}
			break;
		case 194:
			a->grudge = true;
			break;
		case 195:
			a->snatch = true;
			break;
		case 201:
			fight.mud = 5;
			break;
		case 210:
			fight.water = 5;
			break;
		case 213:
			set_type(a, (int[]){ 0, 0, 8, 12, 2, 0, 4, 3, 4, 17, 10 }[battle_terrain]);
			break;
		case 215:
			fight.gravity = 5;
			break;
		case 220:
		case 270:
			if (can_leave(pos)) {
				fight.heal_wish[pos] = effect;
				p->hp = 0;
			}
			break;
		case 225:
			own->tailwind = 4;
			break;
		case 226:
			stage_change(b, 1 + roll(7), 2);
			break;
		case 232:
			b->embargo = 5;
			break;
		case 234:
			if (set_status(d, p->condition, sun_trait(p) == UltraRules::Corrosion)) {
				clear_status(a);
			}
			break;
		case 236:
			b->heal_block = 5;
			break;
		case 238:
			tmp = stat_value(p, 1, 0);
			p->battle_stats[1] = stat_value(p, 2, 0);
			p->battle_stats[2] = tmp;
			break;
		case 239:
			if (UltraRules::permanent_trait(sun_trait(d))) {
				break;
			}
			d->changed_ability = -1;
			break;
		case 240:
			own->lucky = 5;
			break;
		case 247:
			if (UltraRules::permanent_trait(sun_trait(d))) {
				break;
			}
			d->changed_ability = by_ability_name("Insomnia");
			if (asleep(d)) {
				clear_status(b);
			}
			break;
		case 249:
			opp->toxic = min2(2, opp->toxic + 1);
			break;
		case 251:
			a->ring = true;
			break;
		case 252:
			if (!fight.gravity) {
				a->levitate = 5;
			}
			break;
		case 258:
			if (!blocks_drop(b)) {
				stage_change(b, 7, -1);
			}
			clear_hazards(opp);
			clear_hazards(own);
			opp->screen = opp->reflect = opp->mist = opp->veil = 0;
			break;
		case 259:
			fight.trick = fight.trick ? 0 : 5;
			break;
		case 266:
			opp->rock = 1;
			break;
		case 278:
			own->wide = true;
			break;
		case 279:
			share_stat(a, b, 2);
			share_stat(a, b, 4);
			break;
		case 280:
			share_stat(a, b, 1);
			share_stat(a, b, 3);
			break;
		case 281:
			fight.wonder = fight.wonder ? 0 : 5;
			break;
		case 284:
			if (a->stage[5] < 6) {
				a->weight = max2(1, a->weight - 1000);
			}
			break;
		case 285:
			if (!fight.gravity) {
				b->telekinesis = 3;
			}
			break;
		case 286:
			fight.magic = fight.magic ? 0 : 5;
			break;
		case 294:
			set_type(b, 2);
			break;
		case 298:
			if (UltraRules::permanent_trait(sun_trait(d))) {
				break;
			}
			d->changed_ability = by_ability_name("Simple");
			break;
		case 299:
			if (UltraRules::permanent_trait(sun_trait(d)) || UltraRules::permanent_trait(sun_trait(p))) {
				break;
			}
			d->changed_ability = actor_ability(a);
			if (ultra_rules) {
				sun_entry(target);
			}
			break;
		case 300:
		case 315:
			rearrange(target, effect == 300);
			break;
		case 306:
			own->quick = true;
			break;
		case 307: {
			int j = mate(pos);
			if (j >= 0) {
				Unit old = *a;
				*a = fight.u[j];
				fight.u[j] = old;
				for (int k = fight.current; k < fight.total; k++) {
					if (fight.order[k].actor == j) {
						fight.order[k].actor = pos;
					}
				}
			}
			break;
		}
		case 308:
			for (int i = 1; i <= 5; i++) {
				stage_change(a, i, i == 2 || i == 4 ? -1 : 2);
			}
			break;
		case 309:
			heal_unit(b, other / 2, m->z_status);
			break;
		case 318:
			for (int k = 0; k < 3; k++) {
				p->type_override[k] = type_at(d, k) + 1;
			}
			break;
		case 323:
			if (!b->held && !protected_item(a)) {
				b->held = a->held;
				a->held = 0;
			}
			break;
		case 340:
			opp->web = 1;
			break;
		case 342:
		case 375:
			mix_type(b, effect == 342 ? 13 : 4);
			break;
		case 344:
			fight.ion = true;
			break;
		case 346:
			if (m->z_status && m->z_bonus == 28 && can_leave(pos)) {
				fight.heal_wish[pos] = 28;
			}
			switch_attack(pos, false);
			break;
		case 347:
			for (int k = 1; k <= 7; k++) {
				b->stage[k] = -b->stage[k];
			}
			break;
		case 349:
			own->crafty = true;
			break;
		case 381: // Shore Up
			heal_unit(a, battle_weather == 4 ? hp * 2 / 3 : hp / 2, m->z_status);
			break;
		case 386: // Floral Healing
			heal_unit(b, battle_terrain == 8 ? other * 2 / 3 : other / 2, m->z_status);
			break;
		case 387: // Strength Sap
			if (b->stage[1] > -6) {
				heal_unit(a, stat_value(d, 1, b->stage[1]), m->z_status);
				if (!blocks_drop(b)) {
					stage_change(b, 1, -1);
				}
			}
			break;
		case 388:
			b->redirect = true;
			break;
		case 390:
			a->laser_focus = 2;
			break;
		case 394:
			change_climate(-1, 10);
			break;
		case 399:
			if (d->condition) {
				clear_status(b);
				heal_unit(a, hp / 2, m->z_status);
			}
			break;
		case 406:
			if (battle_weather == 3 && !own->aurora) {
				own->aurora = 5;
				announce("Aurora Veil!");
			} else {
				announce("The move failed.");
			}
			break;
		case 351:
		case 352:
		case 368:
			change_climate(-1, effect == 351 ? 8 : effect == 352 ? 9
																 : 7);
			break;
		case 353:
			b->electrified = true;
			break;
		case 354:
			fight.lock = 2;
			break;
		case 365:
			if (!m->changes) {
				stage_change(a, 3, 2);
				stage_change(a, 4, 2);
				stage_change(a, 5, 2);
			}
			break;
		case 367:
			own->happy = true;
			break;
		case 376:
			if (!a->age) {
				own->mat = true;
			}
			break;
		case 377:
			b->powder = true;
			break;
	}
}

static bool switching_out(int target) {
	for (int k = 0; k < fight.total; k++) {
		if (fight.order[k].actor == target && fight.order[k].kind == CHANGE) {
			return true;
		}
	}
	return false;
}
static int modified_power(int pos, int target, int rule, Move *m, int hit) {
	Unit *a = unit_at(pos), *b = unit_at(target);
	Partner *p = &a->p, *d = &b->p;
	int level = p->level, maxhp = ceiling_hp(p), other = ceiling_hp(d), base = m->power;
	int speed = agent_speed(pos), def_speed = max2(1, agent_speed(target));
	int affection = team_of(pos) ? 70 : journey.partners[a->index].friendship;
	int temp;
	switch (rule) {
		case 26:
			return a->taken * 2;
		case 38:
			return level < d->level ? 0 : d->hp;
		case 40:
			return max2(1, d->hp / 2);
		case 412:
			return UltraRules::guardian_damage(d->hp);
		case 41:
			return 40;
		case 87:
			return level;
		case 88:
			return max2(1, level * (50 + roll(101)) / 100);
		case 89:
		case 144:
		case 227:
			if (!a->received || (rule == 89 && !a->physical) || (rule == 144 && a->physical)) {
				return 0;
			}
			return rule == 227 ? a->received * 3 / 2 : a->received * 2;
		case 99:
			temp = 48 * p->hp / maxhp;
			base = temp < 2 ? 200 : temp < 5 ? 150
					: temp < 10				 ? 100
					: temp < 17				 ? 80
					: temp < 33				 ? 40
											 : 20;
			break;
		case 104:
			base = 10 * (hit + 1);
			break;
		case 117:
			base <<= min2(4, a->rollout);
			if (a->curled) {
				base *= 2;
			}
			break;
		case 119:
			base = min2(160, base << min2(2, a->streak));
			break;
		case 121:
		case 123:
			base = max2(1, (rule == 121 ? affection : 255 - affection) * 2 / 5);
			break;
		case 122:
			temp = roll(10);
			if (temp >= 8) {
				heal_unit(b, other / 4);
				return 0;
			}
			base = temp < 4 ? 40 : temp < 7 ? 80
											: 120;
			break;
		case 126:
			temp = roll(100);
			base = temp < 5 ? 10 : temp < 15 ? 30
					: temp < 35				 ? 50
					: temp < 65				 ? 70
					: temp < 85				 ? 90
					: temp < 95				 ? 110
											 : 150;
			break;
		case 128:
			if (switching_out(target)) {
				base *= 2;
			}
			break;
		case 130:
			return 20;
		case 135: {
			int bits = 0;
			for (int j = 0; j < 6; j++) {
				bits |= (p->training.iv[(int[]){ 0, 1, 2, 5, 3, 4 }[j]] & 1) << j;
			}
			m->type = (int[]){ 6, 9, 7, 8, 12, 11, 13, 16, 1, 2, 4, 3, 10, 5, 14, 15 }[bits * 15 / 63];
			break;
		}
		case 146:
		case 149:
			if (b->charging == 155 || b->charging == 263 || b->charging == 311) {
				base *= 2;
			}
			break;
		case 147:
			if (b->charging == 256) {
				base *= 2;
			}
			break;
		case 150:
			if (b->minimized) {
				base *= 2;
			}
			break;
		case 151:
			if (battle_weather && battle_weather != 2) {
				base /= 2;
			}
			break;
		case 154:
			base = 5 + species[!team_of(pos) && hit < team_size() ? roster.team[hit].id : p->id].atk / 10;
			break;
		case 161:
			base = a->stock * 100;
			if (!base) {
				return 0;
			}
			break;
		case 169:
			if (p->condition >= PARALYZED && p->condition != FROZEN) {
				base *= 2;
			}
			break;
		case 171:
			if (d->condition == PARALYZED) {
				base *= 2;
			}
			break;
		case 185:
			if (a->received) {
				base *= 2;
			}
			break;
		case 188:
			if (b->held && !protected_item(b)) {
				base = base * 3 / 2;
			}
			break;
		case 189:
			return max2(0, d->hp - p->hp);
		case 190:
			base = max2(1, base * p->hp / maxhp);
			break;
		case 196:
			base = b->weight < 100 ? 20 : b->weight < 250 ? 40
					: b->weight < 500					  ? 60
					: b->weight < 1000					  ? 80
					: b->weight < 2000					  ? 100
														  : 120;
			break;
		case 203:
			if (battle_weather && battle_weather <= 4) {
				m->type = (int[]){ 0, 2, 1, 5, 12 }[battle_weather];
				base *= 2;
			}
			break;
		case 217:
			if (asleep(d)) {
				base *= 2;
			}
			break;
		case 219:
			base = min2(150, 25 * def_speed / max2(1, speed) + 1);
			break;
		case 221:
			if (d->hp * 2 <= other) {
				base *= 2;
			}
			break;
		case 222:
			if (!is_berry(a->held)) {
				return 0;
			}
			base = 80;
			m->type = items[a->held - 1].param == LUM ? 9 : items[a->held - 1].param == SITRUS ? 10
																							   : 7;
			break;
		case 230:
			if (b->done) {
				base *= 2;
			}
			break;
		case 231:
			if (b->received) {
				base *= 2;
			}
			break;
		case 233:
			if (!a->held || protected_item(a)) {
				return 0;
			}
			base = is_berry(a->held) ? 10 : 60;
			break;
		case 235:
			base = (int[]){ 200, 80, 60, 50, 40 }[min2(4, p->pp[max2(0, a->turns)])];
			break;
		case 237:
			base = 1 + 120 * d->hp / other;
			break;
		case 245:
			base = min2(200, 60 + 20 * boosts(b));
			break;
		case 257:
		case 261:
			if (b->charging == 255) {
				base *= 2;
			}
			break;
		case 268:
			if (a->held && !crystal(a->held) && items[a->held - 1].element) {
				m->type = items[a->held - 1].element - 1;
			}
			break;
		case 283:
			if (d->condition >= POISONED) {
				base *= 2;
			}
			break;
		case 291:
			temp = a->weight / max2(1, b->weight);
			base = temp >= 5 ? 120 : temp == 4 ? 100
					: temp == 3				   ? 80
					: temp == 2				   ? 60
											   : 40;
			break;
		case 293:
			temp = speed / def_speed;
			base = temp >= 4 ? 150 : temp == 3 ? 120
					: temp == 2				   ? 80
					: temp == 1				   ? 60
											   : 40;
			break;
		case 301:
			if (fight.round) {
				base *= 2;
			}
			break;
		case 302:
			base = min2(200, 40 * (1 + fight.echo));
			break;
		case 305:
			base = 20 + 20 * boosts(a);
			break;
		case 310:
			if (d->condition || asleep(d)) {
				base *= 2;
			}
			break;
		case 317:
			if (!a->held) {
				base *= 2;
			}
			break;
		case 319:
			if (fight.side[team_of(pos)].retaliate) {
				base *= 2;
			}
			break;
		case 320:
			return p->hp;
		case 324:
		case 325:
		case 326: {
			TeamSide *s = fight.side + team_of(pos), *e = fight.side + !team_of(pos);
			if (s->pledge && s->pledge != rule) {
				base = 150;
				int sum = s->pledge + rule;
				if (sum == 649) {
					m->type = 2;
					s->rainbow = 4;
				}
				if (sum == 650) {
					m->type = 4;
					e->swamp = 4;
				}
				if (sum == 651) {
					m->type = 1;
					e->sea = 4;
				}
			}
			s->pledge = 0;
			break;
		}
		case 335:
		case 336:
			if (fight.last >= 0 && moves[fight.last].routine == 671 - rule) {
				base *= 2;
			}
			break;
	}
	if (a->helping) {
		base = base * 3 / 2;
	}
	if (a->charge_boost && m->type == 3) {
		base *= 2;
	}
	if ((fight.water && m->type == 1) || (fight.mud && m->type == 3)) {
		base /= 3;
	}
	if (battle_terrain == 8 && (rule == 147 || rule == 126 || m->serial == 523) && on_ground(b)) {
		base /= 2;
	}
	m->power = bound(base, 1, 9999);
	return -1;
}
static int hit_factor(int pos, int target, const Move *m, int rule) {
	Unit *b = unit_at(target);
	int type = m->type;
	if (type < 0) {
		return 4;
	}
	const Ability *ab = ability_of(&b->p);
	if (!UltraRules::ignores_ability(ultra_rules, m->serial) && ab->argument == type && (ab->effect == TYPE_IMMUNITY || (ab->effect == TYPE_RESIST && ab->percent == 100))) {
		return 0;
	}
	if (type == 8 && !on_ground(b) && rule != 372) {
		return 0;
	}
	int factor = 4;
	for (int k = 0; k < 3; k++) {
		int dt = type_at(&b->p, k);
		if (dt < 0) {
			continue;
		}
		int x = matchup[type][dt];
		if (dt == 9 && ((type == 8 && (rule == 372 || on_ground(b))) || b->roost)) {
			x = 2;
		}
		if (dt == 2 && rule == 379) {
			x = 4;
		}
		if (!x && b->identified && (dt == 13 || dt == 15)) {
			x = 2;
		}
		factor = factor * x / 2;
		if (rule == 337) {
			factor = factor * matchup[9][dt] / 2;
		}
	}
	return factor;
}
static void stat_effects(int pos, int target, const Move *m, int rule) {
	Unit *a = unit_at(pos), *b = unit_at(target);
	bool self = m->self || pos == target;
	Unit *recipient = self ? a : b;
	if (!recipient->p.hp) {
		return;
	}
	TeamSide *side = fight.side + team_of(target);
	int mult = fight.side[team_of(pos)].rainbow ? 2 : 1;
	if (!self && side->mist && team_of(pos) != team_of(target)) {
		return;
	}
	int count = m->changes + (m->stage != 0);
	int check = roll(100);
	for (int j = 0; j < count; j++) {
		int stat = j < m->changes ? m->extra[j][0] : m->stage;
		int delta = j < m->changes ? m->extra[j][1] : m->change;
		int chance = j < m->changes ? m->extra[j][2] : m->chance;
		if (rule == 316 && battle_weather == 2) {
			delta *= 2;
		}
		if (delta < 0 && !self && blocks_drop(b)) {
			continue;
		}
		if (check < chance * mult) {
			stage_change(recipient, stat, delta);
			if (m->category == 2) {
				announce(delta > 0 ? "Stats rose." : "Stats fell.");
			}
		}
	}
}
static void apply_secondary(int pos, int target, int rule, const Move *m, int slot) {
	Unit *a = unit_at(pos), *b = unit_at(target);
	Partner *d = &b->p;
	TeamSide *team = fight.side + team_of(target);
	if (rule == 339 && (!has_type(d, 4) || !on_ground(b))) {
		return;
	}
	if (rule == 350 && !has_type(d, 4)) {
		return;
	}
	if (rule == 366 && strcmp(ability_of(d)->name, "Plus") && strcmp(ability_of(d)->name, "Minus")) {
		return;
	}
	if (rule == 363 && d->condition < POISONED) {
		return;
	}
	if (rule == 265 && (a->gender == 2 || b->gender == 2 || a->gender == b->gender)) {
		return;
	}
	if (m->category == 2) {
		field_effect(pos, target, rule, m, slot);
	}
	if (rule != 418) {
		stat_effects(pos, target, m, rule);
	}
	if (!d->hp) {
		if (rule == 341) {
			stage_change(a, 1, 2);
		}
		// Switching, stealing, berry and hazard effects can follow a knockout.
		if (rule != 105 && rule != 129 && rule != 188 && rule != 224 && rule != 228 && rule != 289 && rule != 314) {
			return;
		}
	}
	int chance = m->chance * (fight.side[team_of(pos)].rainbow ? 2 : 1);
	if (!team->veil || pos == target) {
		int cond = rule == 33 || rule == 202 ? BAD_POISON : m->condition;
		if (rule == 36) {
			cond = (int[]){ BURNED, PARALYZED, FROZEN }[roll(3)];
		}
		if (rule == 197 && roll(100) < 30) {
			if (battle_terrain == 6 || battle_terrain == 8) {
				cond = SLEEPING;
			} else if (battle_terrain == 3) {
				if (!blocks_drop(b)) {
					stage_change(b, 1, -1);
				}
			} else {
				cond = PARALYZED;
			}
			chance = 100;
		}
		if (cond && !(cond == SLEEPING && uproar_active()) && roll(100) < chance) {
			Unit *r = m->self ? a : b;
			if (set_status(&r->p, cond, sun_trait(&a->p) == UltraRules::Corrosion)) {
				arena_event(m->self ? pos : target, AE_STATUS);
				announce(conditions[cond]);
			} else if (m->category == 2) {
				announce("It had no effect.");
			}
		}
		if ((m->ailment == 6 || rule == 49 || rule == 118 || rule == 166 || rule == 199) && !b->confusion && !(ultra_rules && battle_terrain == 9 && on_ground(b)) && roll(100) < chance) {
			b->confusion = 2 + roll(4);
			announce("Confused!");
		}
	}
	if (!b->done && (rule == 158 || roll(100) < m->flinch)) {
		b->flinch = true;
	}
	switch (rule) {
		case 42:
		case 261:
			b->bind = 4 + roll(2);
			break;
		case 81:
			a->rage = true;
			break;
		case 105:
			if (!a->held && !protected_item(b)) {
				a->held = b->held;
				b->held = 0;
			}
			break;
		case 129:
			a->bind = 0;
			a->seed = -1;
			clear_hazards(fight.side + team_of(pos));
			break;
		case 171:
		case 217:
			if (d->condition == (rule == 171 ? PARALYZED : SLEEPING)) {
				clear_status(b);
			}
			break;
		case 188:
			if (!protected_item(b)) {
				b->held = 0;
			}
			break;
		case 224:
			if (is_berry(b->held)) {
				berry(a, b->held);
				b->held = 0;
			}
			break;
		case 228:
			switch_attack(pos, false);
			break;
		case 233:
			berry(b, a->held);
			break;

		case 287:
		case 372:
			b->grounded = true;
			b->levitate = b->telekinesis = 0;
			break;
		case 289: {
			int other = mate(target);
			if (other >= 0) {
				hurt_unit(unit_at(other), ceiling_hp(&unit_at(other)->p) / 16);
			}
			break;
		}
		case 304:
			memset(b->stage, 0, sizeof b->stage);
			break;
		case 313:
			force_out(target);
			break;
		case 314:
			if (is_berry(b->held)) {
				b->held = 0;
			}
			break;

		case 385:
			if (d->condition == BURNED) {
				clear_status(b);
			}
			break;
		case 401: // Core Enforcer
			if (ultra_rules && b->done && !UltraRules::permanent_trait(sun_trait(d))) {
				d->changed_ability = -1;
			}
			break;
		case 392:
			b->throat_chop = 3;
			break;
		case 384:
		case 373:
			b->trap = pos + 1;
			break;
	}
}
static bool protected_from(const Unit *b, const TeamSide *def, const Move *m) {
	return (b->guard && (b->guard != 355 || m->category != 2)) ||
			(def->wide && m->category != 2 && (m->aim == ALL_FOES || m->aim == ALL_OTHER)) ||
			(def->quick && m->priority > 0) || (def->crafty && m->category == 2) || (def->mat && m->category != 2);
}
static bool can_connect(int pos, int target, int rule, const Move *m) {
	Unit *a = unit_at(pos), *b = unit_at(target);
	if (pos == target) {
		return true;
	}
	TeamSide *def = &fight.side[team_of(target)];
	if (priority_guard(pos, target, *m)) {
		announce("Priority move blocked!");
		return false;
	}
	bool bypass = rule == 223 || rule == 272 || rule == 359;
	if (bypass) {
		b->guard = 0;
		def->wide = def->quick = def->crafty = def->mat = false;
	}
	if (ultra_rules && battle_terrain == 10 && team_of(pos) != team_of(target) && m->priority > 0 && m->aim != EVERYONE && on_ground(b)) {
		announce("Psychic Terrain blocked it!");
		return false;
	}
	if (!m->z_attack && protected_from(b, def, m)) {
		if (m->contact && b->guard == 383) {
			set_condition(pos, POISONED);
		}
		if (m->contact && b->guard == 355) {
			if (!blocks_drop(a)) {
				stage_change(a, 1, -2);
			}
		}
		if (m->contact && b->guard == 361) {
			int old = a->p.hp;
			hurt_unit(a, ceiling_hp(&a->p) / 8);
			threshold_response(a, old);
		}
		announce("Protected!");
		return false;
	}
	if (a->focus_pos == target + 1) {
		a->focus_pos = 0;
		return true;
	}
	if (b->vanished) {
		if (b->charging == 256) {
			return rule == 147 || rule == 126;
		}
		if (b->charging == 255) {
			return rule == 257 || rule == 261;
		}
		if (b->charging == 272) {
			return false;
		}
		if (!(rule == 146 || rule == 149 || rule == 152 || rule == 207 || rule == 287 || rule == 333)) {
			return false;
		}
	}
	if (m->category == 2 && b->sub && !(m->flags & 0x100)) {
		return false;
	}
	if (m->category == 2 && (m->serial == 86 || m->serial == 92) && !effectiveness(m->type, &b->p)) {
		return false;
	}
	if (has_type(&b->p, 4) && (m->serial == 77 || m->serial == 78 || m->serial == 79 || m->serial == 147 || m->serial == 178 || rule == 377)) {
		return false;
	}
	if (m->sure || m->skill == SWIFT || rule == 17 || (rule == 33 && has_type(&a->p, 7)) || b->telekinesis || (b->minimized && rule == 150)) {
		return true;
	}
	if ((rule == 152 || rule == 333) && battle_weather == 1) {
		return true;
	}
	if (rule == 260 && battle_weather == 3) {
		return true;
	}
	int stage = bound(a->stage[6] - (b->identified ? 0 : b->stage[7]), -6, 6);
	int accuracy = (rule == 152 || rule == 333) && battle_weather == 2 ? 50 : m->accuracy;
	if (fight.gravity) {
		accuracy = accuracy * 5 / 3;
	}
	return roll(100) < (rule == 38 ? accuracy + a->p.level - b->p.level : accuracy * (3 + max2(0, stage)) / (3 + max2(0, -stage)));
}
static int one_hit(int pos, int target, Move m, int rule, int hit, bool spread, int slot) {
	Unit *a = unit_at(pos), *b = unit_at(target);
	Partner *p = &a->p, *d = &b->p;
	int fixed = modified_power(pos, target, rule, &m, hit);
	int match = hit_factor(pos, target, &m, rule);
	if (!match || !fixed) {
		announce("It had no effect.");
		return 0;
	}
	if (ultra_rules && m.serial == 712) {
		// Spectral Thief takes the target's boosts before damage is calculated.
		for (int k = 1; k <= 7; k++) {
			if (b->stage[k] > 0) {
				stage_change(a, k, b->stage[k]);
				b->stage[k] = 0;
			}
		}
	}
	bool ignore = UltraRules::ignores_ability(ultra_rules, m.serial);
	int crit_stage = m.crit + a->focus + (rule == 43 && !m.crit);
	bool crit = fixed < 0 && !fight.side[team_of(target)].lucky && (ignore || ability_of(d)->effect != CRIT_GUARD) && ((sun_trait(p) == UltraRules::Merciless && (d->condition == POISONED || d->condition == BAD_POISON)) || rule == 288 || a->laser_focus || crit_stage >= 3 || !roll(UltraRules::critical(ultra_rules, crit_stage)));
	focus_pair(pos, target);
	if (rule == 303) {
		stages[1][2] = stages[1][4] = 0;
	}
	if (rule == 297) {
		stages[0][1] = stages[1][1];
	}
	int amount = fixed > 0 ? fixed : damage(0, &m, match, crit, 85 + roll(16));
	if (fixed < 0) {
		if (spread) {
			amount = max2(1, amount * 3 / 4);
		}
		TeamSide *def = fight.side + team_of(target);
		if (rule == 186) {
			def->screen = def->reflect = def->aurora = 0;
		}
		if (!crit && (def->aurora || (m.category == 1 ? def->screen : def->reflect))) {
			amount = max2(1, living(team_of(target)) > 1 ? amount * 2 / 3 : amount / 2);
		}
		if (rule == 169 && p->condition == BURNED) {
			amount *= 2;
		}
		amount = sun_damage(pos, target, m, match, amount, ignore);
		amount = ability_event(0, AE_OUTGOING, &m, match, crit, amount);
		if (!ignore) {
			amount = ability_event(1, AE_INCOMING, &m, match, crit, amount);
		}
	}
	if (m.z_attack && protected_from(b, fight.side + team_of(target), &m)) {
		amount = UltraRules::protected_damage(amount);
		announce("Partly protected!");
	}
	if (rule == 303) {
		stages[1][2] = b->stage[2];
		stages[1][4] = b->stage[4];
	}
	if (rule == 297) {
		stages[0][1] = a->stage[1];
	}
	if (rule == 148) {
		if (!b->delayed) {
			b->delayed = 3;
			b->damage_later = amount;
		}
		release_pair(pos, target);
		announce("A future strike was set.");
		return 0;
	}
	if (b->sub && !(m.flags & 0x100) && !(ultra_rules && m.serial == 712)) {
		int dealt = min2(amount, b->sub);
		b->sub -= dealt;
		release_pair(pos, target);
		announce("The substitute took the hit.");
		return dealt;
	}
	if (!ignore && amount && shatter_disguise(b)) {
		release_pair(pos, target);
		return -1; // Connected without any HP loss. Subsequent strikes still land.
	}
	if (d->hp <= amount && (rule == 101 || b->endure || (item_kind(b) == SASH && d->hp == ceiling_hp(d)))) {
		if (rule != 101 && !b->endure) {
			b->spent = b->held;
			b->held = 0;
		}
		amount = d->hp - 1;
	}
	int lost = min2(amount, d->hp), old = d->hp;
	d->hp -= lost;
	if (lost) {
		b->received = lost;
		b->taken += lost;
		b->source = pos;
		b->physical = m.category == 0;
		b->last_type = m.type;
		if (team_of(pos) != team_of(target)) {
			fight.last_damage_type[target] = m.type;
		}
		b->last_hit = a->chosen;
		if (b->rage) {
			stages[1][1] = min2(6, stages[1][1] + 1);
		}
		if (d->condition == FROZEN && (m.type == 1 || m.serial == 503)) {
			clear_status(b);
		}
		RuleChain fresh = {};
		hp_response(1, old, &fresh);
		ability_event(0, AE_HIT, &m, match, crit, lost);
		ability_event(1, AE_HURT, &m, match, crit, lost);
		if (!d->hp) {
			ability_event(0, AE_KO, &m, match, crit, lost);
			if (b->destiny) {
				p->hp = 0;
			}
			if (b->grudge && slot >= 0 && slot < 4) {
				p->pp[slot] = 0;
			}
		}
		if (m.drain) {
			heal_unit(a, (lost * m.drain + 2048) / 4096);
		}
		int held = b->held;
		held_response(1, false);
		if (held && !b->held) {
			b->spent = held;
			b->consumed = is_berry(held);
		}
	}
	release_pair(pos, target);
	sun_hit(pos, target, m, old, lost, match);
	if (crit) {
		announce("Critical hit!");
	} else if (match > 4) {
		announce("Super effective!");
	} else if (match < 4) {
		announce("Not very effective.");
	}
	return lost;
}

static bool charging_move(int rule) {
	switch (rule) {
		case 151:
			return battle_weather != 2;
		case 39:
		case 75:
		case 145:
		case 155:
		case 255:
		case 256:
		case 263:
		case 272:
		case 311:
		case 331:
		case 332:
		case 365:
			return true;
		default:
			return false;
	}
}
static int called_move(int pos, int target, int rule) {
	Unit *u = unit_at(pos), *v = unit_at(target);
	int selected = -1, n = 0;
	switch (rule) {
		case 9:
			return u->last_hit;
		case 242:
			return fight.last;
		case 241:
			return v->done || v->chosen < 0 || moves[v->chosen].category == 2 ? -1 : v->chosen;
		case 173:
			return serial_index((int[]){ 161, 161, 89, 408, 56, 161, 412, 85, 412, 585, 94 }[battle_terrain]);
		case 83:
			for (int j = 0; j < num_moves; j++) {
				if (!knows(&u->p, j) && moves[j].routine != 254 && !(ultra_rules && UltraRules::powered_only(moves[j].serial)) && !roll(++n)) {
					selected = j;
				}
			}
			break;
		case 97:
		case 180:
			for (int j = 0; j < (rule == 97 ? 1 : team_of(pos) ? 0
															   : team_size());
					j++) {
				if (rule == 180 && j == u->index) {
					continue;
				}
				Partner *p = rule == 97 ? &u->p : roster.team + j;
				for (int k = 0; k < slots(p); k++) {
					const Move *candidate = technique(p, k);
					if (candidate->routine != rule && !charging_move(candidate->routine) && !(ultra_rules && UltraRules::powered_only(candidate->serial)) && !roll(++n)) {
						selected = candidate - moves;
					}
				}
			}
			break;
		default:
			return -2;
	}
	return selected;
}
static int target_mask(int pos, int dst, const Move *m, int rule) {
	int side = team_of(pos), mask = 0;
	switch (m->aim) {
		case ALL_OTHER:
		case ALL_FOES:
		case EVERYONE:
			for (int k = 0; k < LANES; k++) {
				if (alive(k) && (m->aim == EVERYONE || (m->aim == ALL_OTHER ? k != pos : team_of(k) != side))) {
					mask |= 1 << k;
				}
			}
			return mask;
		case SELF_ONLY:
		case WHOLE_TEAM:
		case OWN_FIELD:
		case WHOLE_FIELD:
			return 1 << pos;
		case ALLY_ONLY:
			return alive(dst) && dst != pos && team_of(dst) == side ? 1 << dst : 0;
		case SELF_OR_ALLY:
			return alive(dst) && team_of(dst) == side ? 1 << dst : 0;
		case FOE_FIELD:
			dst = choose_live(!side, false);
			break;
		case REACTIVE:
			if (rule == 109 && !has_type(&unit_at(pos)->p, 13)) {
				return 1 << pos;
			}
		// fall through
		case RANDOM_FOE:
			dst = choose_live(!side, true);
			break;
		default:
			if (!alive(dst) || dst == pos || (m->aim == ONE_FOE && team_of(dst) == side)) {
				dst = choose_live(!side, true);
			}
			if (dst >= 0 && team_of(dst) != side && rule != 89 && rule != 144 && rule != 227) {
				for (int k = start_of(!side); k < end_of(!side); k++) {
					if (alive(k) && unit_at(k)->redirect && !(unit_at(k)->last >= 0 && moves[unit_at(k)->last].serial == 476 && has_type(&unit_at(pos)->p, 4))) {
						dst = k;
					}
				}
			}
	}
	return dst < 0 ? 0 : 1 << dst;
}
static int hit_total(int pos, const Move *m, int rule) {
	if (m->serial == 594 && unit_at(pos)->alt_form && sun_trait(&unit_at(pos)->p) == UltraRules::BattleBond) {
		return 3;
	}
	if (m->hits == 34 || rule == 44 || rule == 77) {
		return 2;
	}
	if (m->hits == 51 || rule == 104) {
		return 3;
	}
	if (m->hits == 82 || rule == 29) {
		return (int[]){ 2, 2, 2, 3, 3, 3, 4, 5 }[roll(8)];
	}
	if (rule == 154 || m->hits == 102) {
		if (team_of(pos)) {
			return trainer_id < 0 ? 1 : trainers[trainer_id].n;
		}
		int n = 0;
		for (int k = 0; k < team_size(); k++) {
			n += roster.team[k].hp && !roster.team[k].condition;
		}
		return n;
	}
	return 1;
}
static bool prevented(Unit *a, int rule) {
	Partner *p = &a->p;
	if (a->flinch) {
		announce("Flinched!");
		return true;
	}
	if (alive(a->carrier) && unit_at(a->carrier)->charging == 311) {
		announce("Held in the air!");
		return true;
	}
	if (p->condition == FROZEN && (rule == 125 || rule == 253 || (a->chosen >= 0 && (moves[a->chosen].flags & 1024)))) {
		clear_status(a);
	}
	if ((rule == 92 || rule == 97) && p->condition == SLEEPING && p->turns) {
		p->turns--;
	} else if (!can_move(p)) {
		announce(conditions[p->condition]);
		return true;
	}
	if ((rule == 92 || rule == 97) && !asleep(p)) {
		announce("It only works asleep.");
		return true;
	}
	if (a->confusion && --a->confusion && roll(UltraRules::confusion(ultra_rules)) == 1) {
		if (shatter_disguise(a)) {
			return true;
		}
		int atk = stat_value(p, 1, a->stage[1]), def = stat_value(p, 2, a->stage[2]);
		hurt_unit(a, (2 * p->level / 5 + 2) * 40 * atk / def / 50 + 2);
		announce("Hurt itself in confusion!");
		return true;
	}
	if (alive(a->attracted) && roll(2)) {
		announce("Immobilized by love!");
		return true;
	}
	return false;
}
static void cancel_sequence(Unit *a) {
	a->locked = a->charging = a->rampage = a->bide = a->rollout = a->uproar = 0;
	a->vanished = false;
}
static void perform_arena_move(int pos, int slot, int target, int id, int depth, bool z = false) {
	Unit *a = unit_at(pos);
	Partner *p = &a->p;
	Move m = id < 0 ? fallback : moves[id];
	if (z && depth) {
		m = generic_z(&moves[id]);
	} else if (z) {
		if (!can_z(pos, slot)) {
			announce("Z-Power is unavailable.");
			return;
		}
		m = z_action(pos, &moves[id]);
	}
	sun_move(a, m);
	int rule = id < 0 ? 254 : move_rule(&m);
	if (!alive(target)) {
		target = choose_live(!team_of(pos), true);
	}
	if (target < 0) {
		return;
	}
	Unit *b = unit_at(target);
	if (!depth) {
		if (a->charge) {
			a->charge = 0;
			feedback_line("Must recharge!");
			return;
		}
		if (prevented(a, rule)) {
			cancel_sequence(a);
			return;
		}
		if (slot >= 0 && !a->locked) {
			if (!z && !can_pick(pos, slot)) {
				announce("The move was blocked.");
				return;
			}
			if (z) {
				fight.side[team_of(pos)].spent_z = true;
				fight.z_film = true;
				fight.z_actor = pos;
				fight.z_target = target;
				fight.z_serial = m.serial;
				fight.z_name = m.name;
				fight.z_type = m.type;
				fight.z_kind = m.z_status ? 2 : items[a->held - 1].z_signature ? 1
																			   : 0;
			}
			p->pp[slot]--;
			if (m.z_status) {
				apply_z_bonus(pos, m.z_bonus);
				if (m.z_bonus && m.z_bonus != 28) {
					announce(z_bonus_name(m.z_bonus));
				}
			}
			a->used |= 1 << slot;
			if (!team_of(pos)) {
				record_move(a->index, id);
			}
		}
		a->streak = a->last == id ? a->streak + 1 : 0;
		a->last = id;
		a->turns = slot;
		if (rule != 81) {
			a->rage = false;
		}
		a->lock_aim = target;
		a->destiny = a->grudge = false;
		if (rule != 111 && rule != 116 && rule != 355 && rule != 361 && rule != 383) {
			a->guard_streak = 0;
		}
	}
	a->chosen = id;
	snprintf(feedback, sizeof feedback, "%.17s used %s%.19s!", species[p->id].name, m.z_status ? "Z-" : "", m.name);
	int call_id = called_move(pos, target, rule);
	if (call_id != -2) {
		if (call_id < 0 || call_id == id || depth >= 2 || (ultra_rules && UltraRules::powered_only(moves[call_id].serial))) {
			announce("The move failed.");
			return;
		}
		bool powered_call = m.z_status && moves[call_id].category != 2 && moves[call_id].z_power > 0;
		perform_arena_move(pos, slot, target, call_id, depth + 1, powered_call);
		return;
	}
	if (depth && id != a->last && a->last >= 0 && moves[a->last].routine == 241) {
		m.power = m.power * 3 / 2;
	}
	if ((rule == 8 && !asleep(&b->p)) || ((rule == 158 || rule == 382) && a->age) || (rule == 170 && a->received) ||
			(rule == 248 && (b->done || b->chosen < 0 || moves[b->chosen].category == 2)) || (rule == 338 && !a->consumed) ||
			(rule == 246 && (slots(p) < 2 || a->used != (1 << slots(p)) - 1)) || (fight.gravity && (rule == 155 || rule == 263 || rule == 311 || rule == 45))) {
		announce("The move failed.");
		return;
	}
	if (rule == 400) {
		m.type = type_at(p, 0);
	}
	if (ultra_rules && (m.serial == 722 || rule == 415)) {
		m.category = stat_value(p, 1, a->stage[1]) > stat_value(p, 3, a->stage[3]) ? 0 : 1;
	}
	if (rule == 254) {
		m.type = -1;
	}
	if (a->electrified || (fight.ion && m.type == 0)) {
		m.type = 3;
	}
	if (a->powder && m.type == 1) {
		hurt_unit(a, ceiling_hp(p) / 4);
		announce("Powder exploded!");
		return;
	}
	if ((m.flags & 32) && m.category == 2) {
		for (int j = 0; j < LANES; j++) {
			if (j != pos && alive(j) && unit_at(j)->snatch) {
				unit_at(j)->snatch = false;
				apply_secondary(j, j, rule, &m, -1);
				announce("The move was snatched!");
				return;
			}
		}
	}
	if (!depth && slot >= 0) {
		if (a->charging) {
			a->charging = a->locked = 0;
			a->vanished = false;
			b->carrier = -1;
		} else if (charging_move(rule)) {
			if (rule == 311) {
				if (b->weight >= 2000 || b->sub) {
					announce("Cannot lift the target.");
					return;
				}
				b->carrier = pos;
			}
			a->charging = rule;
			a->locked = slot + 1;
			a->vanished = rule == 155 || rule == 255 || rule == 256 || rule == 263 || rule == 272 || rule == 311;
			if (rule == 145) {
				stage_change(a, 2, 1);
			}
			announce("Charging up!");
			return;
		}
		if (rule == 26) {
			if (!a->bide) {
				a->taken = 0;
				a->bide = 2;
				a->locked = slot + 1;
			} else {
				a->bide--;
			}
			if (a->bide) {
				announce("Storing energy!");
				return;
			}
			a->locked = 0;
			m.aim = ONE_FOE;
		}
		if (rule == 27 || rule == 159) {
			if (!a->rampage) {
				a->rampage = rule == 159 ? 3 : 2 + roll(2);
			}
			if (rule == 159) {
				a->uproar = a->rampage;
				for (int i = 0; i < LANES; i++) {
					if (alive(i) && unit_at(i)->p.condition == SLEEPING) {
						clear_status(unit_at(i));
					}
				}
			}
			if (--a->rampage) {
				a->locked = slot + 1;
			} else {
				a->locked = 0;
				if (rule == 27) {
					a->confusion = 2 + roll(4);
				}
			}
		}
	}
	if (rule == 89 || rule == 144 || rule == 227 || rule == 26) {
		if (alive(a->source)) {
			target = a->source;
		}
		m.aim = ONE_FOE;
	}
	if (rule == 366) {
		m.aim = EVERYONE;
	}
	if (rule == 301 || (rule >= 324 && rule <= 326 && !fight.side[team_of(pos)].pledge)) {
		for (int i = fight.current; i < fight.total; i++) {
			int other = fight.order[i].actor;
			Unit *ally = unit_at(other);
			if (other == pos || team_of(other) != team_of(pos) || !alive(other) || ally->chosen < 0 || ally->done) {
				continue;
			}
			int next = moves[ally->chosen].routine;
			if (rule == 301) {
				if (next == 301) {
					rearrange(other, true);
				}
			} else if (next >= 324 && next <= 326 && next != rule) {
				fight.side[team_of(pos)].pledge = rule;
				rearrange(other, true);
				announce("Waiting for a combined attack.");
				return;
			}
		}
	}
	int mask = target_mask(pos, target, &m, rule);
	if (rule == 366) {
		for (int i = 0; i < LANES; i++) {
			if (team_of(i) != team_of(pos)) {
				mask &= ~(1 << i);
			}
		}
	}
	bool spread = (mask & (mask - 1)) != 0;
	int damage_sum = 0, success = 0;
	focus_pair(pos, target);
	ability_event(0, AE_BEFORE, &m, 0, false, 0);
	release_pair(pos, target);
	last_type = m.type;
	last_category = m.category;
	flash_side = 1;
	for (int j = 0; j < LANES && alive(pos); j++) {
		if (!(mask & (1 << j)) || !alive(j)) {
			continue;
		}
		Unit *d = unit_at(j);
		if (rule == 292 && !has_type(&d->p, type_at(p, 0)) && (type_at(p, 1) < 0 || !has_type(&d->p, type_at(p, 1)))) {
			continue;
		}
		if (!can_connect(pos, j, rule, &m)) {
			if (!detail_line[0]) {
				announce("It missed!");
			}
			continue;
		}
		if (m.category == 2) {
			if (d->magic_coat && j != pos && (m.flags & 16)) {
				apply_secondary(j, pos, rule, &m, -1);
				announce("Reflected!");
			} else {
				apply_secondary(pos, j, rule, &m, slot);
			}
			fight.hit |= 1 << j;
			success++;
			continue;
		}
		if (rule == 393 && team_of(pos) == team_of(j)) {
			heal_unit(d, ceiling_hp(&d->p) / 2);
			fight.hit |= 1 << j;
			success++;
			continue;
		}
		int hits = hit_total(pos, &m, rule), landed = 0;
		int before_hits = d->p.hp;
		bool sub = d->sub != 0;
		for (int k = 0; k < hits && alive(pos) && alive(j); k++) {
			if (rule == 104 && k && !can_connect(pos, j, rule, &m)) {
				break;
			}
			int loss = one_hit(pos, j, m, rule, k, spread, slot);
			if (!loss) {
				break;
			}
			damage_sum += max2(0, loss);
			landed++;
		}
		if (landed) {
			if (sun_trait(&d->p) == UltraRules::Berserk && alive(j) && before_hits * 2 > ceiling_hp(&d->p) && d->p.hp * 2 <= ceiling_hp(&d->p)) {
				stage_change(d, 3, 1);
			}
			fight.hit |= 1 << j;
			move_hits = max2(move_hits, landed);
			success++;
			if (!sub || (m.flags & 0x100) || rule == 228 || rule == 129 || m.self) {
				apply_secondary(pos, j, rule, &m, slot);
			}
		}
	}
	if (rule == 419 && alive(pos)) {
		hurt_unit(a, (ceiling_hp(p) + 1) / 2);
	}
	if (success && rule == 413) {
		announce("All five stats +2");
	}
	if (success && rule == 418) {
		// Clangorous Soulblaze boosts its user once, including in double battles.
		stat_effects(pos, pos, &m, rule);
	}
	if (success && rule == 414) {
		change_climate(-1, 10);
	}
	if (success && rule == 417) {
		change_climate(-1, tile_terrain());
		terrain_left = 0;
	}
	if (success && ultra_rules && m.serial == 721) {
		fight.ion = true;
	}
	if (rule == 7 || (rule == 320 && success)) {
		p->hp = 0;
	}
	if (!success && rule == 45) {
		int old = p->hp;
		hurt_unit(a, ceiling_hp(p) / 2);
		threshold_response(a, old);
	}
	if (!success) {
		a->streak = 0;
	}
	if (success) {
		if (rule == 329 && alive(pos) && !a->transformed && species[a->base].song_form) {
			p->base_hp = species[a->base].hp;
			p->id = p->id == a->base ? species[a->base].song_form - 1 : a->base;
			a->weight = species[p->id].weight;
			sight(p->id);
			announce("Changed form!");
		}
		if (rule == 34 && !team_of(pos)) {
			fight.bonus += 5 * p->level;
		}
		if (rule == 80) {
			a->charge = 1;
		}
		if (rule == 161) {
			stage_change(a, 2, -a->stock);
			stage_change(a, 4, -a->stock);
			a->stock = 0;
		}
		if (rule == 222 || rule == 233) {
			a->spent = a->held;
			a->held = 0;
		}
		int before_recoil = a->p.hp;
		if (rule == 254) {
			hurt_unit(a, ceiling_hp(p) / 4);
		} else if (m.recoil && damage_sum) {
			hurt_unit(a, (damage_sum * m.recoil + 2048) / 4096);
		}
		threshold_response(a, before_recoil);
		if (rule == 301) {
			fight.round = 1;
		}
		if (rule == 302 && !fight.echoed) {
			fight.echoed = true;
			fight.echo = min2(4, fight.echo + 1);
		}
	}
	if (rule == 117 && !depth) {
		if (success && ++a->rollout < 5) {
			a->locked = slot + 1;
		} else {
			a->locked = a->rollout = 0;
		}
	}
	if (m.type == 3) {
		a->charge_boost = 0;
	}

	if (success && ultra_rules && !fight.dancing && UltraRules::dance(m.serial) && !m.z_attack) {
		// Copies are extra actions in descending Speed order and never consume PP.
		fight.dancing = true;
		unsigned copied = 1u << pos;
		for (;;) {
			int next = -1;
			for (int j = 0; j < LANES; j++) {
				if (!(copied & (1u << j)) && alive(j) && !unit_at(j)->vanished && sun_trait(&unit_at(j)->p) == UltraRules::Dancer && (next < 0 || agent_speed(j) > agent_speed(next))) {
					next = j;
				}
			}
			if (next < 0) {
				break;
			}
			copied |= 1u << next;
			int dst = m.aim == SELF_ONLY ? next : team_of(next) == team_of(pos) ? target
																				: pos;
			int chosen = unit_at(next)->chosen;
			perform_arena_move(next, -1, dst, id, depth + 1);
			unit_at(next)->chosen = chosen;
			announce("Dancer copied the move!");
		}
		fight.dancing = false;
	}
	fight.last = id;
	if (spread && success > 0) {
		snprintf(detail_line, sizeof detail_line, "%d targets affected.", success);
	}
	if (!success && !detail_line[0]) {
		announce("No target was hit.");
	}
	if (move_hits > 1) {
		snprintf(detail_line, sizeof detail_line, "Hit %d times!", move_hits);
	}
}
static void use_attack(int pos, int slot, int target, int depth, bool z) {
	Unit *a = unit_at(pos);
	move_hits = 0;
	detail_line[0] = 0;
	snprintf(feedback, sizeof feedback, "%.18s couldn't move!", species[a->p.id].name);
	int id = slot < 0 ? -1 : (int)(technique(&a->p, slot) - moves);
	perform_arena_move(pos, slot, target, id, depth, z);
	// Follow a redirection or a retargeted strike in both camera and effects.
	if (fight.z_film && fight.hit && !(fight.hit & (1 << fight.z_target))) {
		for (int j = 0; j < LANES; j++) {
			if (fight.hit & (1 << j)) {
				fight.z_target = j;
				break;
			}
		}
	}
	resolve_exits();
}
static void tick_down(int *counter) {
	if (*counter > 0) {
		--*counter;
	}
}
static void arena_residual(void) {
	fight.has_damage = false;
	feedback_line("End of turn");
	detail_line[0] = 0;
	for (int i = 0; i < LANES; i++) {
		if (alive(i)) {
			Unit *u = unit_at(i);
			Partner *p = &u->p;
			int hp = ceiling_hp(p), old = p->hp;
			int peer = choose_live(!team_of(i), false);
			if ((battle_weather == 4 && !has_type(p, 8) && !has_type(p, 12) && !has_type(p, 16)) || (battle_weather == 3 && !has_type(p, ICE_TYPE))) {
				hurt_unit(u, hp / 16);
			}
			if (battle_terrain == 8 && on_ground(u)) {
				heal_unit(u, hp / 16);
			}
			if (u->delayed && !--u->delayed) {
				hurt_unit(u, u->damage_later);
			}
			if (u->wish && !--u->wish) {
				heal_unit(u, u->heal);
			}
			if (u->root) {
				heal_unit(u, hp / 16);
			}
			if (u->ring) {
				heal_unit(u, hp / 16);
			}
			if (alive(u->seed)) {
				int prev = p->hp;
				hurt_unit(u, hp / 8);
				if (prev > p->hp) {
					heal_unit(unit_at(u->seed), prev - p->hp);
				}
			}
			if (u->bind) {
				hurt_unit(u, hp / 8);
				u->bind--;
			}
			if (u->curse) {
				hurt_unit(u, hp / 4);
			}
			if (u->nightmare && asleep(p)) {
				hurt_unit(u, hp / 4);
			}
			if (fight.side[team_of(i)].sea && !has_type(p, 1)) {
				hurt_unit(u, hp / 8);
			}
			if (p->condition == BURNED || p->condition == POISONED) {
				hurt_unit(u, hp / UltraRules::residual(ultra_rules, p->condition == BURNED));
			}
			if (p->condition == BAD_POISON) {
				p->turns = min2(15, p->turns + 1);
				hurt_unit(u, hp * p->turns / 16);
			}
			if (u->sleep_next && !--u->sleep_next) {
				set_condition(i, SLEEPING);
			}
			if (u->perish && !--u->perish) {
				p->hp = 0;
			}
			if (peer >= 0) {
				focus_pair(i, peer);
				RuleChain fresh = {};
				hp_response(0, old, &fresh);
				int held = u->held;
				held_response(0, true);
				held_response(0, false);
				if (held && !u->held) {
					u->spent = held;
					u->consumed = is_berry(held);
				}
				if (p->hp) {
					trigger_ability(0, AE_END);
				}
				release_pair(i, peer);
			}
			int *timers[] = { &u->encore, &u->disabled, &u->taunt, &u->embargo, &u->levitate, &u->telekinesis, &u->heal_block, &u->charge_boost, &u->uproar, &u->laser_focus, &u->throat_chop };
			for (unsigned k = 0; k < sizeof timers / sizeof *timers; k++) {
				tick_down(timers[k]);
			}
			u->age++;
			threshold_response(u, old);
			if (ultra_rules) {
				health_form(i, false);
			}
			if (old != p->hp) {
				fight.has_damage = true;
				fight.hit |= 1 << i;
			}
		}
	}
	for (int k = 0; k < 2; k++) {
		TeamSide *s = fight.side + k;
		int *timers[] = { &s->mist, &s->screen, &s->reflect, &s->veil, &s->tailwind, &s->aurora, &s->lucky, &s->rainbow, &s->swamp, &s->sea, &s->retaliate };
		for (unsigned j = 0; j < sizeof timers / sizeof *timers; j++) {
			tick_down(timers[j]);
		}
	}
	resolve_exits();
	tick_down(&fight.trick);
	tick_down(&fight.wonder);
	tick_down(&fight.gravity);
	tick_down(&fight.magic);
	tick_down(&fight.water);
	tick_down(&fight.mud);
	tick_down(&fight.lock);
	fight.round = 0;
	if (!fight.echoed) {
		fight.echo = 0;
	}
	fight.echoed = false;
	if (weather_left && !--weather_left) {
		change_climate(weather[game.map], 0);
		weather_left = 0;
		fight.has_damage = true;
	}
	if (terrain_left && !--terrain_left) {
		change_climate(-1, tile_terrain());
		terrain_left = 0;
		fight.has_damage = true;
	}
}

#endif // MOVE_EFFECTS_H
