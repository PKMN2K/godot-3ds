/**************************************************************************/
/*  battle_motion.h                                                       */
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

#ifndef BATTLE_MOTION_H
#define BATTLE_MOTION_H

typedef struct {
	int slot;
	float sample;
	bool attack;
} BattlePose;

// Select among the present clips only. Rendering never consumes battle RNG.
static int motion_variant(const TrainerMotion *rig, int first, int count, int choice) {
	int available[4], n = 0;
	for (int i = first; i < first + count; i++) {
		if (rig->slot[i].samples) {
			available[n++] = i;
		}
	}
	return n ? available[choice % n] : 0;
}

// DllBattle.cro 0x6386c and ExeFS 0x255cc0. Rates are in half-steps.
// Preserve fractional time per lane when HP or a persistent status changes.
typedef struct {
	uint64_t stamp, half_ticks;
	int model, speed;
} IdleClock;
static IdleClock idle_clocks[LANES];

static int idle_speed(const Partner *p) {
	if (p->condition == FROZEN) {
		return 0;
	}
	return p->condition || p->hp * 5 <= ceiling_hp(p) ? 1 : 2;
}

static uint64_t idle_time(const Partner *p, int lane) {
	IdleClock *timer = idle_clocks + lane;
	int model = species[p->id].art;
	// Use the shared clock for new entrants. Long gaps include travel and
	// menus. Never integrate time away from the battle into a frozen pose.
	if (timer->model != model || motion_clock - timer->stamp > 30ull * SYSCLOCK_ARM11) {
		timer->half_ticks = motion_clock * 2;
		timer->model = model;
	} else {
		timer->half_ticks += (motion_clock - timer->stamp) * timer->speed;
	}
	timer->stamp = motion_clock;
	timer->speed = idle_speed(p);
	return timer->half_ticks / 2;
}

static BattlePose partner_motion(const Partner *p, int lane, bool enter, bool faint, bool actor, bool target, float u, float strike_rate) {
	const TrainerMotion *rig = motions + species[p->id].art;
	const TrainerClip *clips = rig->slot;
	if (!rig->bones || !clips[PET_IDLE].samples) {
		return (BattlePose){ 0 };
	}
	uint64_t idle = idle_time(p, lane);
	int slot = 0;
	float at = u;
	bool attack = false;
	if (faint && clips[PET_FAINT].samples) {
		slot = PET_FAINT;
		at = unit(u / .86f);
	} else if (enter) {
		slot = motion_variant(rig, PET_LAND, 4, turns_done);
	} else if ((actor || target) && move_hits > 0) {
		// Use the same timeline as the strike effects. Retain the final
		// endpoint instead of starting another hit at the end of the beat.
		float steps = unit(u * strike_rate) * move_hits;
		int strike = min2((int)steps, move_hits - 1);
		float fraction = steps - strike;
		if (target && fraction >= .44f && clips[PET_HIT].samples) {
			slot = PET_HIT;
			at = unit((fraction - .44f) / .56f);
		} else if (actor) {
			int first = last_category == 1 ? PET_SPECIAL : PET_PHYSICAL;
			slot = motion_variant(rig, first, 3, turns_done + strike);
			if (!slot) {
				slot = motion_variant(rig, first == PET_PHYSICAL ? PET_SPECIAL : PET_PHYSICAL, 3, turns_done + strike);
			}
			at = fraction;
			attack = slot != 0;
		}
	}
	if (slot) {
		return (BattlePose){ slot, at * (clips[slot].samples - 1), attack };
	}
	// At 30 Hz a loop has N intervals and N+1 samples. Keep the subframe
	// component separate to avoid losing precision during long sessions.
	int main = clips[PET_IDLE].samples - 1;
	int alt = max2(0, clips[PET_ALT].samples - 1);
	int frame = (idle / SYSCLOCK_ARM11) % (3 * main + alt);
	float sub = (float)(idle % SYSCLOCK_ARM11) / SYSCLOCK_ARM11;
	if (frame >= 3 * main) {
		return (BattlePose){ PET_ALT, frame - 3 * main + sub, false };
	}
	return (BattlePose){ PET_IDLE, frame % main + sub, false };
}

static BattlePose duel_motion(const Partner *p, int side, float u) {
	bool enter = side ? phase == ARRIVE_FOE || phase == ARRIVE_NEXT || phase == BREAK_OUT : phase == ARRIVE_PLAYER || phase == SWITCH_IN;
	return partner_motion(p, side ? FOES : 0, enter, phase == FAINT && !p->hp,
			phase == ACT && activeSide == side, phase == ACT && flash_side == side, u, 1.32f);
}

static bool entering_lane(int k) {
	bool foe = team_of(k);
	return (phase == ARRIVE_FOE && foe) || (phase == ARRIVE_PLAYER && !foe) ||
			((phase == NEXT_SEND || phase == SWITCH_IN) && fight.actor == k) || (phase == BREAK_OUT && foe);
}

static BattlePose lane_motion(int k, float u) {
	bool custom = phase == AFTER_MOVE && active_presentation;
	if (custom) {
		float impact = (float)active_presentation->impact / active_presentation->frames;
		u = u < impact ? .44f * u / impact : .44f + .56f * (u - impact) / (1 - impact);
	}
	bool hit = phase == AFTER_MOVE && (fight.hit & (1 << k)) && (!custom || (last_category != 2 && fight.actor != k));
	return partner_motion(&unit_at(k)->p, k, entering_lane(k), phase == FAINT && fight.actor == k,
			phase == AFTER_MOVE && fight.actor == k, hit, u, custom ? 1.f : 1.25f);
}

static float faint_scale(BattlePose pose, float u, float speed) {
	return pose.slot == PET_FAINT ? unit((1 - u) / .2f) : 1 - unit(speed * u);
}

#endif // BATTLE_MOTION_H
