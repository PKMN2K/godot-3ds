/**************************************************************************/
/*  trainer_score.h                                                       */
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

#ifndef TRAINER_SCORE_H
#define TRAINER_SCORE_H

// Score a move against one target. Both the original single battle path
// and the arena use the same rules. No attack or ability event runs here.
typedef struct {
	const Partner *target;
	int slot, pos, factor, hit;
	bool ally, capped;
} TrainerOption;

static bool stages_capped(const Move *m, const int *stage) {
	int n = m->changes + (m->stage != 0);
	for (int j = 0; j < n; j++) {
		int stat = j < m->changes ? m->extra[j][0] : m->stage;
		int delta = j < m->changes ? m->extra[j][1] : m->change;
		if (stat > 7 || !delta || stage[stat] != (delta < 0 ? -6 : 6)) {
			return false;
		}
	}
	return n > 0;
}

static int trainer_score(int flags, const Partner *user, const TrainerOption *o, int high, int age, bool reserve_available, int shared) {
	const Move *m = technique(user, o->slot);
	const Partner *d = o->target;
	int rule = m->routine, hp = 100 * user->hp / ceiling_hp(user), other = 100 * d->hp / ceiling_hp(d);
	bool attack = m->category != 2, heal = rule == 32 || rule == 37 || rule == 132 || m->skill == RECOVER;
	int score = 100;
	if (flags & AI_BASIC) {
		if (attack && !o->factor) {
			score -= 10;
		} else if (heal && hp == 100) {
			score -= 8;
		} else if (!attack && d->condition && (m->condition || m->skill == TOXIC || rule == 1 || rule == 33 || rule == 66 || rule == 67)) {
			score -= 10;
		} else if ((!attack && o->capped) || (rule == 158 && age) || (rule == 28 && !reserve_available)) {
			score -= 10;
		} else if (!(flags & AI_DOUBLE) && (rule == 176 || rule == 309)) {
			score -= rule == 176 ? 20 : 10;
		}
	}
	if ((flags & AI_STRONG) && attack) {
		if (o->hit >= d->hp) {
			if (roll(256) < 230) {
				score += 3;
			}
			if (rule == 103 && roll(256) < 230) {
				score += 5;
			}
		}
		if (o->hit && o->hit < high) {
			score--;
		}
		if (o->factor >= 16 && roll(256) < 180) {
			score += 2;
		}
	}
	if (flags & AI_EXPERT) {
		if (heal) {
			if (hp > 80) {
				score -= 5;
			} else if (hp < 50 && roll(256) < 128) {
				score += 2;
			}
		} else if (rule == 158 && roll(256) < 230) {
			score += 2;
		} else if (rule == 10 && hp < 70 && roll(256) < (hp < 40 ? 230 : 180)) {
			score -= 2;
		}
	}
	if (flags & AI_DOUBLE) {
		if (o->ally && rule != 309 && rule != 176) {
			score -= 20;
		} else if (rule == 309) {
			if (!o->ally) {
				score -= 12;
			} else if (other == 100 && shared > 50) {
				score--;
			} else if (other < 50 && shared < 128) {
				score += 2;
			}
		}
	}
	if ((flags & AI_LENIENT) && attack) {
		if (!age) {
			score++;
		} else if (other < 40 && roll(256) < (other < 20 ? 220 : 150)) {
			score--;
		}
	}
	return score;
}

// The maximum is over pairs, not over four moves followed by a target roll.
// An ally below the starting score is ineligible even if all foes score less.
static int trainer_pick(const Partner *user, const TrainerOption *options, int count, int age, bool reserve_available) {
	int ties[4 * 3], n = 0, best = 0;
	int flags = trainers[trainer_id].ai;
	int shared = flags & AI_DOUBLE ? roll(256) : 0;
	for (int i = 0; i < count; i++) {
		const TrainerOption *o = options + i;
		int high = 0;
		for (int j = 0; j < count; j++) {
			if (options[j].target == o->target) {
				high = max2(high, options[j].hit);
			}
		}
		int score = trainer_score(flags, user, o, high, age, reserve_available, shared);
		if (o->ally && score < 100) {
			continue;
		}
		if (!n || score > best) {
			n = 0;
			best = score;
		}
		if (score == best) {
			ties[n++] = i;
		}
	}
	return n ? ties[roll(n)] : -1;
}

#endif // TRAINER_SCORE_H
