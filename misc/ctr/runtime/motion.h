/**************************************************************************/
/*  motion.h                                                              */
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

#ifndef MOTION_H
#define MOTION_H

// The armature data tail is present only in version 3 scenes. Pose samples
// are row-major 3x4 matrices. Each vertex has four normalized byte weights.
typedef struct {
	float m[12];
} Joint;
typedef struct {
	u32 frames;
	float length;
	Joint *data;
} Clip;
typedef struct {
	u32 bones, player, mode;
	bool ready;
	float time, transition;
	Clip clips[CTR_RIG_CLIPS];
	Joint *now, *previous;
} Palette;
typedef struct {
	u8 joint[4], weight[4];
} Influence;
typedef struct {
	u32 count;
	Draw *draw;
	Palette *palette;
	Influence *weights;
	Vec *rest, *posed;
	u16 *indices;
	Vertex *other;
} SkinDraw;
static Palette palettes[CTR_RIG_MAX_PALETTES];
static SkinDraw skins[CTR_RIG_MAX_DRAWS];
static u32 palette_count, skin_count;
static float last_dx, last_dz;

static void free_motion(void) {
	for (u32 i = 0; i < skin_count; ++i) {
		SkinDraw *s = &skins[i];
		free(s->weights);
		free(s->rest);
		free(s->posed);
		free(s->indices);
		if (s->other) {
			linearFree(s->other);
		}
	}
	for (u32 i = 0; i < palette_count; ++i) {
		Palette *p = &palettes[i];
		free(p->now);
		free(p->previous);
		for (int c = 0; c < CTR_RIG_CLIPS; c++) {
			free(p->clips[c].data);
		}
	}
	skin_count = palette_count = 0;
}

static bool load_motion(FILE *f, unsigned budget) {
	if (scene.version == 2) {
		return true;
	}
	u32 header[3], corners = 0, samples = 0;
	if (fread(header, sizeof(header), 1, f) != 1 || header[0] != 0x33474952 ||
			!header[1] || header[1] > CTR_RIG_MAX_PALETTES || !header[2] || header[2] > CTR_RIG_MAX_DRAWS) {
		return false;
	}
	palette_count = header[1];
	skin_count = header[2];
	for (u32 i = 0; i < palette_count; i++) {
		Palette *p = &palettes[i];
		u32 meta[3];
		if (fread(meta, sizeof(meta), 1, f) != 1 || !meta[0] || meta[0] > CTR_RIG_MAX_BINDS ||
				meta[1] > 1 || !meta[2] || meta[2] > CTR_RIG_CLIPS) {
			return false;
		}
		p->bones = meta[0];
		p->player = meta[1];
		size_t bytes = sizeof(Joint) * p->bones;
		if (2 * bytes > budget) {
			return false;
		}
		budget -= 2 * bytes;
		p->now = malloc(bytes);
		p->previous = malloc(bytes);
		if (!p->now || !p->previous) {
			return false;
		}
		for (u32 c = 0; c < meta[2]; c++) {
			u32 mode;
			if (fread(&mode, 4, 1, f) != 1 || mode >= CTR_RIG_CLIPS || p->clips[mode].data) {
				return false;
			}
			Clip *clip = &p->clips[mode];
			if (fread(&clip->frames, 4, 1, f) != 1 || !clip->frames || clip->frames > CTR_RIG_MAX_FRAMES ||
					fread(&clip->length, 4, 1, f) != 1 || !isfinite(clip->length) || clip->length <= 0 || clip->length > 10.00001f) {
				return false;
			}
			unsigned size = bytes * clip->frames;
			samples += size;
			if (size > budget || samples > CTR_RIG_MAX_SAMPLES) {
				return false;
			}
			budget -= size;
			clip->data = malloc(size);
			if (!clip->data || fread(clip->data, size, 1, f) != 1) {
				return false;
			}
			for (u32 k = 0; k < p->bones * clip->frames; ++k) {
				for (int j = 0; j < 12; ++j) {
					if (!isfinite(clip->data[k].m[j])) {
						return false;
					}
				}
			}
		}
		if (!p->clips[0].data) {
			return false;
		}
	}
	bool used[384] = { false };
	for (u32 i = 0; i < skin_count; ++i) {
		SkinDraw *s = &skins[i];
		u32 meta[3];
		if (fread(meta, sizeof(meta), 1, f) != 1 || meta[0] >= scene.count || used[meta[0]] ||
				meta[1] >= palette_count || !meta[2] || meta[2] > draws[meta[0]].part.count) {
			return false;
		}
		used[meta[0]] = true;
		s->draw = &draws[meta[0]];
		s->palette = &palettes[meta[1]];
		s->count = meta[2];
		u32 n = s->draw->part.count;
		corners += n;
		unsigned size = s->count * (2 * sizeof(Vec) + sizeof(Influence)) + n * (sizeof(Vertex) + sizeof(u16));
		if (size > budget || corners > CTR_RIG_MAX_CORNERS || s->draw->part.type != s->palette->player) {
			return false;
		}
		budget -= size;
		s->weights = malloc(s->count * sizeof(Influence));
		s->rest = calloc(s->count, sizeof(Vec));
		s->posed = malloc(s->count * sizeof(Vec));
		s->indices = malloc(n * sizeof(u16));
		s->other = linearAlloc(n * sizeof(Vertex));
		if (!s->weights || !s->rest || !s->posed || !s->indices || !s->other ||
				fread(s->weights, sizeof(Influence), s->count, f) != s->count || fread(s->indices, sizeof(u16), n, f) != n) {
			return false;
		}
		memcpy(s->other, s->draw->vertices, n * sizeof(Vertex));
		for (u32 j = 0; j < s->count; j++) {
			int total_weight = 0;
			for (int slot = 0; slot < 4; slot++) {
				if (s->weights[j].joint[slot] >= s->palette->bones) {
					return false;
				}
				total_weight += s->weights[j].weight[slot];
			}
			if (total_weight != 255) {
				return false;
			}
		}
		for (u32 j = 0; j < n; ++j) {
			if (s->indices[j] >= s->count) {
				return false;
			}
			s->rest[s->indices[j]] = s->draw->vertices[j].pos;
		}
	}
	return true;
}

static void reset_motion(void) {
	last_dx = last_dz = 0;
	for (u32 i = 0; i < palette_count; ++i) {
		Palette *p = &palettes[i];
		p->mode = 0;
		p->ready = false;
		p->time = p->transition = 0;
	}
}

static void pose(Palette *p, float dt, bool moving, bool running, bool jump) {
	u32 mode = 0;
	if (p->player && moving) {
		mode = running && p->clips[2].data ? 2 : (p->clips[1].data ? 1 : 0);
	}
	if (p->player && p->clips[3].data && (jump || (p->mode == 3 && p->time + dt < p->clips[3].length))) {
		mode = 3;
	}
	if (mode != p->mode) {
		if (p->ready) {
			memcpy(p->previous, p->now, p->bones * sizeof(Joint));
			p->transition = 0.09f;
		}
		p->time = 0;
		p->mode = mode;
	}
	Clip *clip = &p->clips[mode];
	p->time += dt;
	if (p->time >= clip->length) {
		p->time = fmodf(p->time, clip->length);
	}
	float frame = (clip->frames - 1) * p->time / clip->length;
	u32 a = (u32)frame;
	if (a >= clip->frames) {
		a = clip->frames - 1;
	}
	u32 b = a + 1 < clip->frames ? a + 1 : a;
	float t = frame - a;
	p->transition = fmaxf(0, p->transition - dt);
	float blend = p->transition / 0.09f;
	for (u32 i = 0; i < p->bones; ++i) {
		const float *src = clip->data[a * p->bones + i].m;
		const float *dst = clip->data[b * p->bones + i].m;
		for (int j = 0; j < 12; j++) {
			float value = src[j] + (dst[j] - src[j]) * t;
			if (blend > 0) {
				value += (p->previous[i].m[j] - value) * blend;
			}
			p->now[i].m[j] = value;
		}
	}
	p->ready = true;
}

static inline float row(const float *m, Vec v) {
	return m[0] * v.x + m[1] * v.y + m[2] * v.z + m[3];
}
static void animate(float dt) {
	if (!skin_count) {
		return;
	}
	bool moving = fabsf(dx - last_dx) + fabsf(dz - last_dz) > 0.00001f;
	last_dx = dx;
	last_dz = dz;
	bool running = (hidKeysHeld() & KEY_B) != 0;
	bool jump = scene.actors && (hidKeysDown() & KEY_A) && !(hidKeysDown() & KEY_SELECT);
	for (u32 i = 0; i < palette_count; i++) {
		pose(&palettes[i], dt, moving, running, jump);
	}
	for (u32 i = 0; i < skin_count; i++) {
		SkinDraw *s = &skins[i];
		for (u32 v = 0; v < s->count; ++v) {
			Vec q = { 0, 0, 0 }, src = s->rest[v];
			Influence inf = s->weights[v];
			for (int k = 0; k < 4; ++k) {
				if (!inf.weight[k]) {
					continue;
				}
				const float *m = s->palette->now[inf.joint[k]].m;
				float w = inf.weight[k] * (1.0f / 255.0f);
				q.x += w * row(m, src);
				q.y += w * row(m + 4, src);
				q.z += w * row(m + 8, src);
			}
			s->posed[v] = q;
		}
		// Avoid rewriting a buffer the GPU is still reading.
		Vertex *dst = s->other;
		s->other = s->draw->vertices;
		s->draw->vertices = dst;
		for (u32 j = 0; j < s->draw->part.count; j++) {
			dst[j].pos = s->posed[s->indices[j]];
		}
		GSPGPU_FlushDataCache(dst, s->draw->part.count * sizeof(Vertex));
	}
}

#endif // MOTION_H
