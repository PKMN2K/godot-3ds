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

// Faceted light in world space. Depth testing lets each model pass in front
// of the far side of the halo without any screen-space cutout.
static void light_shard(Point o, float w, float h, uint32_t color) {
	Point a = pt(o.x - w, o.y, o.z), b = pt(o.x, o.y, o.z + w), c = pt(o.x + w, o.y, o.z), d = pt(o.x, o.y, o.z - w);
	Point up = pt(o.x, o.y + h, o.z), down = pt(o.x, o.y - h, o.z);
	Point edge[] = { a, b, c, d, a };
	for (int k = 0; k < 4; k++) {
		tri(edge[k], edge[k + 1], up, ink(k & 1 ? color : 0xfffeed));
		tri(edge[k + 1], edge[k], down, light(color, k & 1 ? .78f : 1.1f));
	}
}
static void energy_wheel(Point o, float t, float size, uint32_t color, int facets) {
	if (t <= 0 || t >= 1) {
		return;
	}
	float power = sinf(t * TAU * .5f);
	float r = size * (1.19f - .6f * t);
	ring(o.x, .04f, o.z, r, r, o.x, .05f, o.z, r + .08f * power, r + .08f * power, color, 1, 1);
	for (int k = 0; k < facets; k++) {
		float theta = TAU * (float(k) / facets + t * .71f);
		Point at = pt(o.x + r * cosf(theta), .14f + t * o.y * 1.7f + .12f * sinf(theta * 3), o.z + r * sinf(theta));
		light_shard(at, .069f * power, .24f * power, k % 3 ? color : 0xffd16b);
	}
}
static void powered_effect(float t, int start, int end, float *x, float *y, float *z, float *scale, float *angle, bool burst) {
	static const uint32_t colors[] = { 0xffdfaa, 0xff562b, 0x37baff, 0xffdf33, 0x86ec35, 0x9cfcff, 0xff8756, 0xa956ef, 0xf3b870, 0x7eafff, 0xfc78bd, 0xbce834, 0xc39b72, 0x9462eb, 0x6c78ff, 0xb67598, 0xade4ff, 0xff85d2 };
	uint32_t c = burst || fight.z_serial == 723 ? 0xffce47 : colors[bound(fight.z_type, 0, 17)];
	bool signature = fight.z_kind == 1;
	Point from = contact_point(unit_at(start)->p.id, scale[start], x[start], y[start], z[start], angle[start]);
	float size = fmaxf(.68f, scale[start]);
	Point feet = pt(x[start], fmaxf(.58f, from.y), z[start]);
	energy_wheel(feet, burst ? t : unit(t / .52f), size, c, burst || signature ? 12 : 8);
	if (burst || fight.z_kind == 2 || fight.z_serial == 702) {
		energy_wheel(feet, unit((t - .24f) / .74f), size * 1.27f, burst ? 0xfff0a1 : 0x96fff7, 6);
		sparks(feet.x, feet.y, feet.z, unit((t - .34f) / .65f), c);
		return;
	}
	if (t < .28f || t >= .98f) {
		return;
	}
	Point to = contact_point(unit_at(end)->p.id, scale[end], x[end], y[end], z[end], angle[end]);
	float travel = shot_ramp(.39f, .68f, t);
	float fade = shot_ramp(.28f, .4f, t) * (1 - shot_ramp(.67f, .77f, t));
	if (fade > 0) {
		for (int k = 0; k < (signature ? 13 : 7); k++) {
			float v = unit(travel - k * (signature ? .057f : .044f));
			Point head = between(from, to, v);
			float radius = fade * (.182f - .011f * k) * (signature ? 1.45f : 1.f);
			float twist = TAU * (v * 1.35f + t);
			float curl = sinf(v * TAU * .5f);
			head.x += cosf(twist) * curl * .23f;
			head.y += (.38f + .2f * sinf(twist)) * curl;
			light_shard(head, radius, radius * (k ? 1.42f : 2.1f), k % 2 ? c : 0xffffdb);
			if (signature) {
				head.x -= cosf(twist) * curl * .54f;
				head.y -= sinf(twist) * curl * .52f;
				light_shard(head, radius * .77f, radius * 1.21f, c);
			}
		}
	}
	if (t >= .64f && (fight.hit & (1 << end))) {
		float wave = unit((t - .64f) / .34f), r = .15f + wave * (signature ? 1.8f : 1.27f);
		sparks(to.x, to.y, to.z, wave, c);
		ring(to.x, .07f, to.z, r, r, to.x, .10f, to.z, r + .14f * (1 - wave), r + .14f * (1 - wave), c, 1, 1);
		if (signature) {
			float h = sinf(wave * TAU * .5f);
			for (int i = 0; i < 9; i++) {
				float theta = TAU * i / 9;
				light_shard(pt(to.x + cosf(theta) * r, h, to.z + sinf(theta) * r), .11f * h, h * .87f, i % 2 ? 0xfff7ab : c);
			}
		}
	}
}

// Stagger wild groups so all five targets stay visible behind the player.
static void arena_scene(int start, float t, uint32_t ground) {
	float angle[LANES], x[LANES], y[LANES] = { 0 }, z[LANES], scale[LANES] = { 0 }, u = progress();
	BattlePose poses[LANES] = { 0 };
	bool film = phase == AFTER_MOVE && fight.z_film;
	float motion = film ? unit((u - .38f) / .60f) : u;
	float hit = 0;
	if (phase == AFTER_MOVE && move_hits) {
		float steps = unit(motion * 1.25f) * move_hits;
		hit = steps - floorf(steps);
	}
	for (int k = 0; k < LANES; k++) {
		Unit *a = unit_at(k);
		bool foe = team_of(k);
		int n = foe ? fight.foes : fight.players;
		Point origin = lane_origin(k);
		x[k] = origin.x;
		z[k] = origin.z;
		angle[k] = (foe ? 0.f : 3.14f) + (foe ? -1 : 1) * x[k] * .28f;
		if (!lane_on_stage(k) || (!foe && phase == ARRIVE_FOE) || (foe && caught_rewards())) {
			continue;
		}
		float r = n == 5 ? .65f : n == 2 ? 1.07f
										 : 1.27f;
		if (!ruby_terrain) {
			disc(x[k], .006f, z[k], r, r * .86f, ink(0xc5e580));
			disc(x[k], .009f, z[k], r * .93f, r * .79f, ink(ground));
		}
		float amount = 1.f;
		poses[k] = lane_motion(k, motion);
		if (!poses[k].slot) {
			angle[k] += .08f * sinf(t * .7f + k);
		}
		if (entering_lane(k)) {
			amount = unit(3 * u);
		}
		if (phase == FAINT && fight.actor == k) {
			amount = faint_scale(poses[k], u, 1.64f);
		}
		if (a->vanished) {
			amount = 0;
		}
		if ((phase == TRANSFORM_BEAT || phase == BURST_BEAT) && fight.actor == k) {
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
		y[k] = .04f + (poses[k].slot ? 0 : .054f * fabsf(sinf(t + k)));
		if (fight.horde) {
			// Keep a large player form below the distant encounter row.
			scale[k] = fminf((foe ? .88f : .82f) * amount, scale[k]);
		}
		if (k == fight.actor && hit) {
			float dash = sinf(TAU * .5f * unit(hit * 1.65f));
			z[k] += dash * (foe ? 1 : -1) * (last_category ? .21f : .93f);
			if (!poses[k].attack) {
				y[k] += .25f * dash;
			}
		}
		if ((fight.hit & (1 << k)) && hit > .48f) {
			x[k] += .12f * sinf((hit - .48f) * TAU * 3);
		}
		shadow(x[k], .015f, z[k], .45f * scale[k]);
	}
	if (film || phase == BURST_BEAT) {
		int actor = film ? fight.z_actor : fight.actor;
		int dst = film ? fight.z_target : actor;
		if (actor >= 0 && dst >= 0 && scale[actor] > .01f) {
			powered_effect(u, actor, dst, x, y, z, scale, angle, !film);
		}
	}
	if (fight.actor >= 0 && hit && !film) {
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
			companion(unit_at(k)->p.id, poses[k], x[k], y[k], z[k], angle[k], scale[k]);
		}
	}
	draw_impacts();
}

#endif // ARENA_SCENE_H
