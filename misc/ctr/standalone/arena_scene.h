/**************************************************************************/
/*  arena_scene.h                                                         */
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

#ifndef ARENA_SCENE_H
#define ARENA_SCENE_H
#include "battle_camera.h"

// Stagger wild groups so all five targets stay visible behind the player.
static void arena_scene(int start, float t, uint32_t ground) {
	float angle[LANES], x[LANES], y[LANES] = { 0 }, z[LANES], scale[LANES] = { 0 }, u = progress();
	float hit = 0;
	if (phase == AFTER_MOVE && move_hits) {
		float steps = unit(u * 1.25f) * move_hits;
		hit = steps - floorf(steps);
	}
	for (int k = 0; k < LANES; k++) {
		Unit *a = unit_at(k);
		bool foe = team_of(k);
		int n = foe ? fight.foes : fight.players, rank = k - start_of(foe);
		// Keep five lanes clear of the touch-target labels. The single
		// lanes are identical to those in the legacy single-battle path.
		if (fight.horde) {
			x[k] = foe ? 1.13f * (rank - 2) - (active_size(1) ? .32f : 1.1f) : 0;
			z[k] = foe ? -1.35f - (rank % 2) * .68f : 1.24f;
		} else if (fight.foes == 2) {
			x[k] = n == 1 ? 0 : foe ? (rank ? 1.24f : -1.24f)
									: (rank ? .93f : -1.19f);
			z[k] = foe ? -1.82f : 1.16f;
		} else {
			x[k] = 0;
			z[k] = foe ? -2.2f : 2.f;
		}
		angle[k] = (foe ? 0.f : 3.14f) + (foe ? -1 : 1) * x[k] * .28f + .08f * sinf(t * .7f + k);
		if (a->index < 0 || (!foe && phase == ARRIVE_FOE) || (foe && caught_rewards())) {
			continue;
		}
		if (!alive(k) && (fight.dead & (1 << k)) && !((phase == FAINT && fight.actor == k) || ((phase == AFTER_MOVE || phase == AFTER_ROUND) && a->before > 0))) {
			continue;
		}
		float r = n == 5 ? .65f : n == 2 ? 1.07f
										 : 1.27f;
		disc(x[k], .006f, z[k], r, r * .86f, ink(0xc5e580));
		disc(x[k], .009f, z[k], r * .93f, r * .79f, ink(ground));
		float amount = 1.f;
		if ((phase == ARRIVE_FOE && foe) || (phase == ARRIVE_PLAYER && !foe) || ((phase == NEXT_SEND || phase == SWITCH_IN) && fight.actor == k) || (phase == BREAK_OUT && foe)) {
			amount = unit(3 * u);
		}
		if (phase == FAINT && fight.actor == k) {
			amount = 1 - unit(1.64f * u);
		}
		if (a->vanished) {
			amount = 0;
		}
		if (phase == TRANSFORM_BEAT && fight.actor == k) {
			float glow = sinf(TAU * .5f * u);
			amount = .65f + .35f * u + .32f * glow;
			disc(x[k], .022f, z[k], r * glow, r * glow, ink(0xa8fff8));
			sparks(x[k], .94f, z[k] + .3f, u, 0xf1a7ff);
			sparks(x[k], .55f, z[k] - .1f, unit(u * 1.45f), 0xfcffce);
		}
		if (a->p.training.shiny && (phase == ARRIVE_PLAYER || phase == ARRIVE_FOE)) {
			sparks(x[k], .9f, z[k], u, 0xffdb61);
		}
		scale[k] = amount * body_scale(a->p.id);
		y[k] = .04f + .054f * fabsf(sinf(t + k));
		if (fight.horde) {
			// Keep a large player form below the distant encounter row.
			scale[k] = fminf((foe ? .88f : .82f) * amount, scale[k]);
		}
		if (k == fight.actor && hit) {
			float dash = sinf(TAU * .5f * unit(hit * 1.65f));
			z[k] += dash * (foe ? 1 : -1) * (last_category ? .21f : .93f);
			y[k] += .25f * dash;
		}
		if ((fight.hit & (1 << k)) && hit > .48f) {
			x[k] += .12f * sinf((hit - .48f) * TAU * 3);
		}
		shadow(x[k], .015f, z[k], .45f * scale[k]);
	}
	if (fight.actor >= 0 && hit) {
		for (int j = 0; j < LANES; j++) {
			if (fight.hit & (1 << j)) {
				int i = fight.actor, id = unit_at(j)->p.id;
				Point from = contact_point(unit_at(i)->p.id, scale[i], x[i], y[i], z[i], angle[i]);
				Point to = contact_point(id, scale[j], x[j], y[j], z[j], angle[j]);
				impact(hit, from, to, model_height(id, scale[j]));
			}
		}
	}
	sendBatch(start, &paper);
	for (int k = 0; k < LANES; k++) {
		if (scale[k] > .01f) {
			companion(unit_at(k)->p.id, x[k], y[k], z[k], angle[k], scale[k]);
		}
	}
	draw_impacts();
}

#endif // ARENA_SCENE_H
