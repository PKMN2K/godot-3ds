/**************************************************************************/
/*  battle_camera.h                                                       */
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

#ifndef BATTLE_CAMERA_H
#define BATTLE_CAMERA_H

// Rev 2 command views. Each side contributes the largest active size class.
// The stage uses one world unit per hundred battle units. Values here are
// eye and look-at coordinates, independent of the 3DS projection convention.
typedef struct {
	Point eye, aim;
} BattleView;
static BattleView command_view(int near_size, int far_size, int foes) {
	static const BattleView single[3][3] = {
		{ { { 1.25f, .89f, 3.42f }, { -.50f, .15f, 0 } }, { { 1.55f, .79f, 3.86f }, { -.47f, .42f, 0 } }, { { 1.86f, .77f, 4.10f }, { -.35f, .70f, 0 } } },
		{ { { 2.33f, 1.38f, 4.34f }, { -.50f, .60f, 0 } }, { { 2.38f, 1.36f, 4.53f }, { -.35f, .70f, 0 } }, { { 2.43f, 1.34f, 4.72f }, { -.20f, .80f, 0 } } },
		{ { { 1.70f, 2.00f, 4.19f }, { -.20f, 1.20f, .88f } }, { { 1.91f, 1.99f, 4.66f }, { -.10f, 1.25f, .88f } }, { { 2.18f, 1.98f, 5.13f }, { 0, 1.30f, .88f } } }
	};
	static const BattleView pairs[3][3] = {
		{ { { 1.68f, 1.80f, 4.82f }, { -.30f, .20f, 0 } }, { { 1.62f, 1.73f, 5.29f }, { -.15f, .42f, 0 } }, { { 1.56f, 1.66f, 5.77f }, { 0, .65f, 0 } } },
		{ { { 2.00f, 2.80f, 6.20f }, { -.30f, .40f, 0 } }, { { 3.27f, 3.23f, 6.52f }, { -.30f, .75f, 0 } }, { { 3.53f, 3.48f, 6.98f }, { -.30f, .80f, 0 } } },
		{ { { 2.77f, 3.88f, 6.50f }, { -.70f, .20f, 0 } }, { { 2.76f, 4.20f, 7.29f }, { -.70f, .55f, 0 } }, { { 3.97f, 3.63f, 7.60f }, { -.70f, .90f, 0 } } }
	};
	if (foes == 5) {
		Point eye = far_size ? pt(1.30f, 2.80f, 5.70f) : pt(2.50f, 2.40f, 4.80f);
		return (BattleView){ eye, { 0, .50f, 0 } };
	}
	return foes == 2 ? pairs[near_size][far_size] : single[near_size][far_size];
}
// Damage changes HP before the impact, HP bar and faint animations finish.
// Use the same visibility test for the stage, the HUD and the size class.
static bool lane_on_stage(int k) {
	const Unit *a = unit_at(k);
	return a->index >= 0 && (alive(k) || !(fight.dead & (1 << k)) || (phase == FAINT && fight.actor == k) || ((phase == AFTER_MOVE || phase == AFTER_ROUND) && a->before > 0));
}
static bool single_on_stage(const Partner *p) {
	return p->hp || phase == ACT || phase == RESIDUAL || phase == FAINT;
}
static int active_size(int side) {
	if (!arena_active) {
		const Partner *p = side ? &enemy : &lead;
		return single_on_stage(p) ? species[p->id].battle_size : 0;
	}
	int largest = 0;
	for (int k = start_of(side); k < end_of(side); k++) {
		if (lane_on_stage(k)) {
			largest = max2(largest, species[unit_at(k)->p.id].battle_size);
		}
	}
	return largest;
}
static float body_scale(int id) {
	static const float sizes[] = { .62f, 1.02f, 1.47f };
	return sizes[species[id].battle_size];
}
static Point between(Point a, Point b, float t) {
	return pt(a.x + t * (b.x - a.x), a.y + t * (b.y - a.y), a.z + t * (b.z - a.z));
}
static uint32_t command_start;
static bool entering_single(void) {
	return (!arena_active || fight.foes == 1) && (phase == ARRIVE_FOE || phase == ARRIVE_PLAYER);
}
static float focal_length(float degrees) {
	return 1.f / tanf(degrees * TAU / 720);
}
// Fit the standing mesh inside a cylinder so the camera stays steady while
// the model sways. Project its side and cap extrema against the four edges
// of the 400x240 screen. Only pull back when the measured view would crop.
static float mesh_distance(float x, float y, float z, float yaw, float pitch, float lens, float radius, float height) {
	float s = sinf(yaw), c = cosf(yaw), e = sinf(pitch), h = cosf(pitch);
	float front = s * x + c * z, side = c * x - s * z;
	float vertical = lens / .94f, horizontal = vertical * .6f;
	float edges = front * h + fabsf(side) * horizontal + radius * sqrtf(h * h + horizontal * horizontal);
	float distance = 0;
	for (int i = 0; i < 2; ++i) {
		float dy = y + (i ? height + .11f : .04f);
		float depth = front * h + e * dy, up = h * dy - e * front;
		distance = fmaxf(distance, edges + dy * e);
		distance = fmaxf(distance, depth + up * vertical + radius * fabsf(h - vertical * e));
		distance = fmaxf(distance, depth - up * vertical + radius * fabsf(h + vertical * e));
	}
	return distance;
}
static float fit_model(int id, float z, Point aim, float yaw, float pitch, float lens, float distance) {
	const Mesh *m = meshes + species[id].art;
	if (!m->n) {
		return distance;
	}
	float size = body_scale(id);
	return fmaxf(distance, mesh_distance(-aim.x, -aim.y, z - aim.z, yaw, pitch, lens, m->radius * size, m->height * size));
}
static float fit_pair(int near_id, int far_id, Point aim, float yaw, float pitch, float lens, float distance) {
	distance = fit_model(near_id, 2.f, aim, yaw, pitch, lens, distance);
	return fit_model(far_id, -2.2f, aim, yaw, pitch, lens, distance);
}
static void look_at(BattleView view, float lens, float bank, int near_id, int far_id) {
	Point e = view.eye, a = view.aim;
	float x = e.x - a.x, y = e.y - a.y, z = e.z - a.z;
	float horizontal = sqrtf(x * x + z * z);
	float yaw = atan2f(x, z), pitch = atan2f(y, horizontal);
	float distance = sqrtf(x * x + y * y + z * z);
	if (near_id >= 0 && far_id >= 0) {
		distance = fit_pair(near_id, far_id, a, yaw, pitch, lens, distance);
	}
	banked_pose(a.x, a.y, a.z, yaw, pitch, distance, lens, bank);
}
// Measure the landing pose before the stage batch starts. skin_vertices
// caches the result, so the camera sees exactly the geometry that is drawn.
// Scaling grows from the floor. Use full size here to avoid undoing the
// send-out effect with a compensating camera zoom.
typedef struct {
	float low, high, radius;
} LandingBounds;
static LandingBounds landing_bounds(bool group, bool player_side, int id, float u) {
	int art_id = species[id].art;
	BattlePose action = group ? lane_motion(player_side ? 0 : FOES, u) : duel_motion(player_side ? &lead : &enemy, !player_side, u);
	if (!action.slot) {
		return (LandingBounds){ 0 };
	}
	int start = skin_vertices(art_id, action.slot, action.sample);
	if (start < 0) {
		return (LandingBounds){ 0 };
	}
	LandingBounds shape = { 0 };
	for (int i = 0; i < meshes[art_id].n; i++) {
		Point v = stream[start + i].p;
		shape.low = fminf(shape.low, v.y);
		shape.high = fmaxf(shape.high, v.y);
		shape.radius = fmaxf(shape.radius, v.x * v.x + v.z * v.z);
	}
	float scale = body_scale(id);
	return (LandingBounds){ shape.low * scale, shape.high * scale, sqrtf(shape.radius) * scale };
}
// The wild reveal sweeps around the opponent with a fixed lens. The first
// part moves in rapidly, then the camera follows a shallow arc.
static void wild_view(float u, int id, LandingBounds shape) {
	float size = body_scale(id), t = unit(u * 5), tail = unit((u - .20f) / .80f);
	float yaw = 30.f + 3.59f * (1 - t) + 7.65f * tail * (2 - tail);
	float distance = 1.87f + .40f * (1 - t) * (1 - t);
	yaw *= TAU / 360;
	float pitch = (3.51f + .42f * t) * TAU / 360, lens = focal_length(39.89f);
	Point aim = pt(0, .54f * size, -2.2f);
	distance *= fmaxf(1.f, size);
	if (shape.high > shape.low) {
		aim.y = .045f + .5f * (shape.high + shape.low);
		distance = fmaxf(distance, mesh_distance(0, shape.low - aim.y, 0, yaw, pitch, lens, shape.radius, shape.high - shape.low));
	} else {
		distance = fit_model(id, aim.z, aim, yaw, pitch, lens, distance);
	}
	pose(0, aim.y, aim.z, yaw, pitch, distance, lens);
}
// Two six-second idle shots sampled from the wild battle command loop.
// Widen the side-on part of the orbit to keep both custom models in frame.
static bool idle_view(int near_id, int id, uint32_t elapsed) {
	uint32_t ms = elapsed % 18000u;
	if (ms < 6000) {
		return false;
	}
	if (ms < 12000) {
		static const float angles[] = { 34.11f, 40.02f, 46.37f, 66.17f, 149.84f, 159.82f, 160.92f, 161.94f, 162.86f, 163.66f, 164.33f, 164.91f, 165.40f };
		int i = (ms - 6000) / 500;
		float yaw = (angles[i] + (angles[i + 1] - angles[i]) * (ms % 500) / 500.f) * TAU / 360;
		float half_width = 2.1f * sinf(yaw) + .50f;
		float distance = fmaxf(4.55f, 2.1f * fabsf(cosf(yaw)) + .6f * focal_length(24.70f) * half_width);
		float pitch = -2.f * TAU / 360, lens = focal_length(24.70f);
		distance = fit_pair(near_id, id, pt(0, .56f, -.1f), yaw, pitch, lens, distance);
		pose(0, .56f, -.1f, yaw, pitch, distance, lens);
	} else {
		float t = (ms - 12000) / 6000.f;
		float size = body_scale(id);
		float lens = focal_length(12.82f) * (1 - t) + focal_length(31.76f) * t;
		float yaw = (30.09f + .82f * t) * TAU / 360, pitch = (1.35f + 1.54f * t) * TAU / 360;
		float distance = (2.8f + .65f * t) * fmaxf(1.f, size / .67f);
		Point aim = pt(0, .57f * size, -2.2f);
		distance = fit_model(id, aim.z, aim, yaw, pitch, lens, distance);
		pose(0, aim.y, aim.z, yaw, pitch, distance, lens);
	}
	return true;
}
// Trainer send-outs cut from the approach to a low, banked close-up.
// Adapt the measured framing to the selected model class and beat length.
static void entrance_view(bool player_side, float u, int id, LandingBounds shape) {
	float size = body_scale(id);
	float sign = player_side ? -1.f : 1.f;
	float z = player_side ? 2.f : -2.2f;
	float t = unit(u / .36f);
	float k = 1.f - (1.f - t) * (1.f - t);
	float tail = unit((u - .36f) / .64f);
	float distance = u < .36f ? 3.6f - k * .95f : 1.65f - .12f * tail;
	float yaw = (33.f - 2.7f * tail) * TAU / 360;
	float pitch = -3.23f * TAU / 360;
	float bank = (player_side ? 7.03f : -5.8f - .4f * tail) * TAU / 360;
	float d = distance * fmaxf(.82f, size);
	Point aim = pt(0, .55f * size, z);
	if (shape.high > shape.low) {
		float height = shape.high - shape.low;
		aim.y = .045f + .5f * (shape.high + shape.low);
		float lens = focal_length(35.23f);
		d = fmaxf(d, mesh_distance(0, shape.low - aim.y, 0, yaw, pitch, lens, shape.radius, height) + shape.radius * fabsf(sinf(bank)) * lens);
	} else if (species[id].art) {
		// Fit the GLB's standing height during the banked close-up. Keep
		// clearance for the idle bounce, camera roll and nearer vertices.
		float height = model_height(id, size);
		aim.y = .07f + .5f * height;
		d = fmaxf(d, (.55f * height + .04f) * focal_length(35.23f) + .3f * size);
	}
	Point eye = pt(d * sinf(yaw) * cosf(pitch), aim.y + d * sinf(pitch), z + sign * d * cosf(yaw) * cosf(pitch));
	look_at((BattleView){ eye, aim }, focal_length(35.23f), bank, -1, -1);
}
static float shot_ramp(float start, float end, float t) {
	float x = unit((t - start) / (end - start));
	return x * x * (3.f - 2.f * x);
}
// Staging, camera aim and projectiles use the same lane coordinates.
static Point lane_origin(int k) {
	bool foe = team_of(k);
	int rank = k - start_of(foe);
	if (fight.horde) {
		return foe ? pt(1.13f * (rank - 2) - (active_size(1) ? .32f : 1.1f), 0, -1.35f - (rank % 2) * .68f) : pt(0, 0, 1.24f);
	}
	if (fight.foes == 2) {
		return foe ? pt(rank ? 1.24f : -1.24f, 0, -1.82f) : pt(fight.players == 1 ? 0.f : rank ? .93f
																							   : -1.19f,
																	0, 1.16f);
	}
	return pt(0, 0, foe ? -2.2f : 2.f);
}
static bool powered_view(BattleView wide, float t) {
	bool burst = phase == BURST_BEAT;
	if (!burst && (phase != AFTER_MOVE || !fight.z_film)) {
		return false;
	}
	int actor = burst ? fight.actor : fight.z_actor;
	bool aura = burst || fight.z_kind == 2 || fight.z_serial == 702;
	int target = aura ? actor : fight.z_target;
	if (actor < 0 || target < 0) {
		return false;
	}
	Point from = lane_origin(actor), to = lane_origin(target);
	int user = unit_at(actor)->p.id, victim = unit_at(target)->p.id;
	float ha = model_height(user, body_scale(user)), hb = model_height(victim, body_scale(victim));
	from.y = .56f * ha;
	to.y = .52f * hb;
	float sweep = aura ? 0.f : shot_ramp(.34f, .70f, t);
	float framing = shot_ramp(0, .14f, t) * (1 - shot_ramp(.84f, 1, t));
	float size = ha + sweep * (hb - ha);
	Point aim = between(from, to, sweep);
	float sign = team_of(actor) ? -1.f : 1.f;
	float yaw = sign * (2.54f - 1.84f * sweep - .50f * t);
	if (sign < 0) {
		yaw += TAU * .5f;
	}
	float radius = fmaxf(2.85f, size * 2.35f) + 1.9f * sinf(sweep * TAU * .5f) + .8f * t;
	float shock = aura ? 0.f : sinf(38 * TAU * t) * shot_ramp(.63f, .69f, t) * (1 - shot_ramp(.69f, .82f, t));
	Point eye = pt(aim.x + sinf(yaw) * radius, aim.y + .24f + .68f * t + .08f * shock, aim.z + cosf(yaw) * radius);
	BattleView view = { between(wide.eye, eye, framing), between(wide.aim, aim, framing) };
	look_at(view, 3.73f - .55f * framing, framing * (.052f * sinf(t * TAU) + .018f * shock), -1, -1);
	return true;
}
static void battle_view(bool group, float u, float zoom) {
	if (arrival_samples) {
		// Custom trainer clips are staged separately from creature commands.
		pose(0, .74f, 0, 0, .195f, 4.95f, 2.28f);
		return;
	}
	int n = group ? fight.foes : 1;
	if (entering_single()) {
		bool player_side = phase == ARRIVE_PLAYER;
		int id = group ? unit_at(player_side ? 0 : FOES)->p.id : (player_side ? lead.id : enemy.id);
		LandingBounds shape = landing_bounds(group, player_side, id, u);
		if (!player_side && trainer_id < 0) {
			wild_view(u, id, shape);
		} else {
			entrance_view(player_side, u, id, shape);
		}
		return;
	}
	int near_id = group ? unit_at(0)->p.id : lead.id;
	int far_id = group ? unit_at(FOES)->p.id : enemy.id;
	if (n == 1 && phase == READY && menu == COMMAND && idle_view(near_id, far_id, clock_ms - command_start)) {
		return;
	}
	BattleView v = command_view(active_size(0), active_size(1), n);
	if (group && powered_view(v, u)) {
		return;
	}
	if (zoom > 0) {
		// Project throws, escapes and registration share the same target.
		v.eye = between(v.eye, pt(.33f, .97f, .48f), zoom);
		v.aim = between(v.aim, pt(0, .49f, -2.2f), zoom);
	}
	bool fit = n == 1 && phase != THROW && phase != BREAK_OUT && phase != REGISTER && !caught_rewards();
	look_at(v, 3.73205081f, 0, fit ? near_id : -1, fit ? far_id : -1);
}
#endif // BATTLE_CAMERA_H
