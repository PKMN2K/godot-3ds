/**************************************************************************/
/*  trainer_ai.h                                                          */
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

#ifndef TRAINER_AI_H
#define TRAINER_AI_H

// Process one trainer's bag and reserves only once per decision. In a
// double battle the other active partner may already have claimed a slot.
static bool trainer_reserved(int kind, int index) {
	for (int k = 0; k < fight.total; k++) {
		const Choice *c = fight.order + k;
		if (team_of(c->actor) && c->kind == kind && c->target == index) {
			return true;
		}
	}
	return false;
}

static int medicine_rank(const Item *item, const Partner *p) {
	if (item->effect == MEDICINE) {
		return p->hp <= ceiling_hp(p) / 4 ? 4 : 0;
	}
	if (item->effect != CURE || !p->condition) {
		return 0;
	}
	if (!item->param) {
		return 3;
	}
	int condition = p->condition == BAD_POISON ? POISONED : p->condition;
	if (item->param != condition) {
		return 0;
	}
	return condition == SLEEPING || condition == FROZEN ? 5 : condition == PARALYZED ? 2
																					 : 1;
}

static int trainer_medicine(int pos) {
	static const int limits[] = { 6, 4, 2, 1 };
	const Trainer *t = trainers + trainer_id;
	int count = living(1);
	for (int i = 0; i < t->n; i++) {
		count += fight.bench[i].hp > 0;
	}
	int best = 0, index = -1;
	for (int i = 0; i < 4; i++) {
		if (!t->bag[i] || count > limits[i] || (fight.used_bag & (1u << i)) || trainer_reserved(MEDICATE, i)) {
			continue;
		}
		int rank = medicine_rank(items + t->bag[i] - 1, &unit_at(pos)->p);
		if (rank > best) {
			best = rank;
			index = i;
		}
	}
	return index;
}

// Compare reserve coverage without rolling damage or spending PP.
static int coverage(const Partner *p, const Partner *threat, int minimum) {
	int high = 0;
	for (int i = 0; i < slots(p); i++) {
		const Move *m = technique(p, i);
		if (p->pp[i] && m->category != 2) {
			int factor = effectiveness(m->type, threat);
			if (factor >= minimum) {
				high = max2(high, factor * (m->power < 10 ? 60 : m->power));
			}
		}
	}
	return high;
}

static int trainer_switch(int pos) {
	const Unit *u = unit_at(pos);
	if (trapped(pos) || u->charging || opponent_reserve() < 0) {
		return -1;
	}
	int other = choose_live(0, living(0) > 1);
	if (other < 0) {
		return -1;
	}
	const Partner *threat = &unit_at(other)->p;
	int attacks = 0, best_match = 0;
	bool encored_status = false;
	for (int i = 0; i < slots(&u->p); i++) {
		if (can_pick(pos, i)) {
			const Move *m = technique(&u->p, i);
			if (m->category != 2) {
				attacks++;
				best_match = max2(best_match, hit_factor(pos, other, m, move_rule(m)));
			} else if (u->encore) {
				encored_status = true;
			}
		}
	}
	bool perish = u->perish == 1;
	bool ineffective = !best_match && (attacks >= 2 || (u->encore && attacks));
	bool change = perish || (encored_status && !roll(2));
	int last = fight.last_damage_type[pos];
	if (!change && !ineffective) {
		int boosts = 0;
		for (int j = 1; j <= 7; j++) {
			boosts += u->stage[j];
		}
		if (last < 0 || boosts >= 4 || (best_match > 4 && roll(10))) {
			return -1;
		}
	}
	int pick = -1, best = -1;
	bool strong = false;
	for (int j = 0; j < trainers[trainer_id].n; j++) {
		const Partner *p = fight.bench + j;
		if (!p->hp || trainer_reserved(CHANGE, j)) {
			continue;
		}
		int score = coverage(p, threat, 8);
		if (!change && !ineffective) {
			int factor = effectiveness(last, p);
			if (score && factor < 4 && !roll(factor ? 3 : 2)) {
				return j;
			}
			continue;
		}
		if (score && !strong) {
			strong = true;
			best = -1;
		}
		if (!strong) {
			score = coverage(p, threat, change ? 1 : 4);
		}
		if (score > best) {
			pick = j;
			best = score;
		}
	}
	if (change) {
		return pick;
	}
	if (best <= 0) {
		return -1;
	}
	return (strong ? roll(3) < 2 : !roll(2)) ? pick : -1;
}

static int predict_hit(int pos, int target, const Move *m, int factor) {
	if (!factor || m->category == 2) {
		return 0;
	}
	switch (move_rule(m)) {
		case 40:
			return max2(1, unit_at(target)->p.hp / 2);
		case 41:
			return 40;
		case 87:
			return unit_at(pos)->p.level;
	}
	focus_pair(pos, target);
	int hit = damage(0, m, factor, false, 100);
	release_pair(pos, target);
	if (!hit) {
		return 0;
	}
	if ((m->aim == ALL_FOES && living(0) > 1) || (m->aim == ALL_OTHER && living(0) + living(1) > 2)) {
		hit = max2(1, 3 * hit / 4);
	}
	if (m->category == 1 ? fight.side[team_of(target)].screen : fight.side[team_of(target)].reflect) {
		hit = max2(1, living(team_of(target)) > 1 ? hit * 2 / 3 : hit / 2);
	}
	return m->skill == BARRAGE ? hit * 3 : hit;
}

static Choice trainer_command(int pos) {
	const Unit *u = unit_at(pos);
	int bag = trainer_medicine(pos);
	if (bag >= 0) {
		return (Choice){ .actor = pos, .kind = MEDICATE, .slot = trainers[trainer_id].bag[bag] - 1, .target = bag };
	}
	int index = trainer_switch(pos);
	if (index >= 0) {
		return (Choice){ .actor = pos, .kind = CHANGE, .target = index };
	}

	TrainerOption options[4 * 3];
	int count = 0, fallback_slot = -1;
	for (int k = 0; k < slots(&u->p); k++) {
		if (!can_pick(pos, k)) {
			continue;
		}
		fallback_slot = k;
		const Move *m = technique(&u->p, k);
		int targets[LANES], n = allowed_targets(pos, m, targets);
		switch (m->aim) {
			case SELECT_ONE:
			case ONE_FOE:
			case SELF_OR_ALLY:
			case ALLY_ONLY:
				break;
			case SELF_ONLY:
			case WHOLE_TEAM:
			case OWN_FIELD:
			case WHOLE_FIELD:
				targets[n++] = pos;
				break;
			default:
				for (int j = 0; j < fight.players; j++) {
					if (alive(j)) {
						targets[n++] = j;
					}
				}
		}
		for (int i = 0; i < n; i++) {
			int j = targets[i], factor = hit_factor(pos, j, m, move_rule(m));
			options[count++] = (TrainerOption){
				.slot = k,
				.pos = j,
				.target = &unit_at(j)->p,
				.factor = factor,
				.hit = predict_hit(pos, j, m, factor),
				.ally = j != pos && team_of(j),
				.capped = stages_capped(m, unit_at(m->self ? pos : j)->stage),
			};
		}
	}
	int pick = trainer_pick(&u->p, options, count, u->age, reserve(-1) >= 0);
	return (Choice){ .actor = pos, .kind = STRIKE, .slot = pick < 0 ? fallback_slot : options[pick].slot, .target = pick < 0 ? choose_live(0, false) : options[pick].pos };
}

#endif // TRAINER_AI_H
