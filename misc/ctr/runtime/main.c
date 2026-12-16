/**************************************************************************/
/*  main.c                                                                */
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

// Small, standalone libctru scene player. All file fields are little-endian.
#include "abi.h"
#include "shader.h"
#include <3ds.h>
#include <citro3d.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { SCENERY,
	PLAYER,
	PICKUP,
	WALL };
typedef struct {
	float x, y, z;
} Vec;
typedef struct {
	Vec pos;
	float rgba[4], uv[2];
} Vertex;
typedef struct {
	char magic[4];
	u32 version, count;
	Vec eye, target, up;
	float fov;
	u32 background;
	char title[32];
	u32 actors, follow;
} Scene;
typedef struct {
	u32 type, count;
	Vec center, half;
	u32 w, h, actor;
} Part;
typedef struct {
	Part part;
	Vertex *vertices;
	C3D_Tex tex;
	bool taken;
} Draw;
typedef struct {
	Vec origin;
	float initial[CTR_TEMP - CTR_VARIABLES];
} Actor;
typedef float (*MathFn)(float);
extern void ctr_process(float *state, const MathFn *functions);
static const MathFn math_functions[] = { sinf, cosf };
static Actor actors[CTR_MAX_ACTORS];
static float state[CTR_MAX_ACTORS][CTR_STATE_FLOATS];
_Static_assert(sizeof(Actor) == 180 && sizeof(state[0]) == 512, "ARM ABI");
_Static_assert(sizeof(Scene) == 96 && sizeof(Part) == 44 && sizeof(Vertex) == 36, "Scene layout");
static Draw draws[384];
static Scene scene;
static int player = -1, total, score;
static float dx, dz, yaw, zoom = 1;
#include "motion.h"

static C3D_Mtx proj;
static int mvp;
static C3D_FVec vec(Vec a) {
	return FVec3_New(a.x, a.y, a.z);
}
static bool size_ok(u32 n) {
	return n >= 8 && n <= 512 && !(n & (n - 1));
}

static bool load_scene(FILE *f) {
	if (!f || fread(&scene, sizeof(scene), 1, f) != 1 || memcmp(scene.magic, "GCTR", 4) || (scene.version != 2 && scene.version != 3) || scene.follow > 3 || scene.actors > CTR_MAX_ACTORS || scene.count < 1 || scene.count > 384) {
		return false;
	}
	scene.title[31] = 0;
	unsigned budget = 12 * 1024 * 1024;
	for (unsigned i = 0; i < scene.count; i++) {
		Draw *d = &draws[i];
		Part *p = &d->part;
		if (fread(p, sizeof(*p), 1, f) != 1 || !p->count || p->count > 180000 || p->count % 3 ||
				p->type > WALL || p->actor > scene.actors || (p->actor && p->type > PLAYER) || !size_ok(p->w) || !size_ok(p->h)) {
			return false;
		}
		unsigned bytes = p->count * sizeof(Vertex) + p->w * p->h * 4;
		if (bytes > budget) {
			return false;
		}
		budget -= bytes;
		d->vertices = linearAlloc(p->count * sizeof(Vertex));
		if (!d->vertices || fread(d->vertices, sizeof(Vertex), p->count, f) != p->count ||
				!C3D_TexInit(&d->tex, p->w, p->h, GPU_RGBA8) ||
				fread(d->tex.data, 4, p->w * p->h, f) != p->w * p->h) {
			return false;
		}
		C3D_TexSetFilter(&d->tex, GPU_LINEAR, GPU_NEAREST);
		C3D_TexSetWrap(&d->tex, GPU_REPEAT, GPU_REPEAT);
		C3D_TexFlush(&d->tex);
		if (p->type == PLAYER && player < 0) {
			player = (int)i;
		}
		if (p->type == PICKUP) {
			++total;
		}
	}
	return fread(actors, sizeof(Actor), scene.actors, f) == scene.actors && load_motion(f, budget) && fgetc(f) == EOF;
}
static void reset(void) {
	reset_motion();
	dx = dz = yaw = 0;
	score = 0;
	zoom = 1;
	for (unsigned i = 0; i < scene.count; ++i) {
		draws[i].taken = false;
	}
	memset(state, 0, sizeof(state));
	for (unsigned i = 0; i < scene.actors; ++i) {
		memcpy(state[i], &actors[i].origin, sizeof(Vec));
		state[i][4] = 1;
		memcpy(state[i] + CTR_VARIABLES, actors[i].initial, sizeof(actors[i].initial));
	}
}
// The lower LCD is RGB565, column-major, with the origin at bottom left.
static PrintConsole *lower;
static void rect(int x, int y, int w, int h, u16 color) {
	int x0 = x < 0 ? 0 : x, y0 = y < 0 ? 0 : y;
	for (int i = x0; i < x + w && i < 320; ++i) {
		for (int j = y0; j < y + h && j < 240; ++j) {
			lower->frameBuffer[i * 240 + 239 - j] = color;
		}
	}
}
static void label(int x, int y, const char *text, u16 ink, int scale) {
	for (; *text && x < 320; ++text, x += 8 * scale) {
		unsigned c = (unsigned char)*text - lower->font.asciiOffset;
		if (c >= lower->font.numChars) {
			continue;
		}
		const u8 *glyph = lower->font.gfx + 8 * c;
		for (int j = 0; j < 8; ++j) {
			for (int i = 0; i < 8; ++i) {
				if (glyph[j] & (128 >> i)) {
					rect(x + scale * i, y + scale * j, scale, scale, ink);
				}
			}
		}
	}
}
static void diamond(int x, int y, int r, u16 color) {
	for (int i = -r; i <= r; ++i) {
		int width = r - abs(i);
		rect(x - width, y + i, 2 * width + 1, 1, color);
	}
}
static void hud(void) {
	const u16 navy = 0x0925, water = 0x11eb, grid = 0x122c, aqua = 0x5e9b;
	const u16 white = 0xf7de, gold = 0xfe68, coral = 0xfb28;
	rect(0, 0, 320, 240, navy);
	int scale = strlen(scene.title) <= 13 ? 2 : 1;
	label(14, 20 - 4 * scale, scene.title, white, scale);
	if (total) {
		char progress[24];
		snprintf(progress, sizeof(progress), "%d/%d", score, total);
		int left = 304 - 8 * strlen(progress);
		diamond(left - 13, 19, 5, gold);
		label(left, 16, progress, gold, 1);
	}
	rect(12, 39, 296, 162, water);
	if (player >= 0) {
		for (int x = 16; x < 308; x += 12) {
			for (int y = 43; y < 201; y += 12) {
				rect(x, y, 1, 1, grid + 0x0820);
			}
		}
		Vec center = draws[player].part.center;
		float px = center.x + dx, pz = center.z + dz;
		float min_x = px - 0.5f, max_x = px + 0.5f, min_z = pz - 0.5f, max_z = pz + 0.5f;
		for (unsigned i = 0; i < scene.count; ++i) {
			Part p = draws[i].part;
			if (p.type != WALL && p.type != PICKUP) {
				continue;
			}
			min_x = fminf(min_x, p.center.x - p.half.x);
			min_z = fminf(min_z, p.center.z - p.half.z);
			max_x = fmaxf(max_x, p.center.x + p.half.x);
			max_z = fmaxf(max_z, p.center.z + p.half.z);
		}
		float k = fminf(268.f / (max_x - min_x), 140.f / (max_z - min_z));
		float cx = min_x * 0.5f + max_x * 0.5f, cz = min_z * 0.5f + max_z * 0.5f;
		for (unsigned i = 0; i < scene.count; ++i) {
			Part p = draws[i].part;
			if (p.type != WALL && p.type != PICKUP) {
				continue;
			}
			int x = 160 + (int)((p.center.x - cx) * k);
			int y = 120 + (int)((p.center.z - cz) * k);
			if (p.type == WALL) {
				int w = (int)(p.half.x * k + 0.5f), h = (int)(p.half.z * k + 0.5f);
				rect(x - w, y - h, w * 2 + 1, h * 2 + 1, 0x2c32);
			} else if (draws[i].taken) {
				diamond(x, y, 2, aqua);
			} else {
				diamond(x, y, 5, navy);
				diamond(x, y, 4, gold);
				diamond(x - 1, y - 1, 1, white);
			}
		}
		int x = 160 + (int)((px - cx) * k), y = 120 + (int)((pz - cz) * k);
		diamond(x, y, 7, navy);
		diamond(x, y, 6, white);
		diamond(x, y, 4, coral);
		if (score && score == total) {
			rect(104, 109, 112, 22, navy);
			label(124, 116, "Complete!", gold, 1);
		}
	} else {
		label(80, 99, "Left / Right   Orbit", aqua, 1);
		label(80, 132, "Up / Down      Zoom", white, 1);
	}
	label(14, 217, scene.actors ? "SELECT  Reset" : "A  Reset", aqua, 1);
	label(218, 217, "START  Exit", white, 1);
	GSPGPU_FlushDataCache(lower->frameBuffer, 320 * 240 * 2);
}
static bool touches(Part p, float x, float z) {
	Part me = draws[player].part;
	return fabsf(me.center.x + x - p.center.x) < p.half.x + me.half.x &&
			fabsf(me.center.z + z - p.center.z) < p.half.z + me.half.z;
}
static bool blocked(float x, float z) {
	for (unsigned i = 0; i < scene.count; i++) {
		if (draws[i].part.type == WALL && touches(draws[i].part, x, z)) {
			return true;
		}
	}
	return false;
}
static void update(float dt) {
	u32 k = hidKeysHeld();
	u32 down = hidKeysDown();
	if (down & (scene.actors ? KEY_SELECT : KEY_A)) {
		reset();
		hud();
		return;
	}
	circlePosition stick;
	hidCircleRead(&stick);
	float x = (!!(k & KEY_DRIGHT)) - (!!(k & KEY_DLEFT)), z = (!!(k & KEY_DDOWN)) - (!!(k & KEY_DUP));
	if (abs(stick.dx) > 20 || abs(stick.dy) > 20) {
		x = stick.dx / 150.f;
		z = -stick.dy / 150.f;
	}
	float divisor = fmaxf(1, sqrtf(x * x + z * z));
	x /= divisor;
	z /= divisor;
	if (scene.actors) {
		const u32 key[8] = { KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_B, KEY_X, KEY_Y };
		float strengths[4] = { fmaxf(0, -x), fmaxf(0, x), fmaxf(0, -z), fmaxf(0, z) };
		for (unsigned i = 0; i < scene.actors; ++i) {
			state[i][5] = dt;
			for (int j = 0; j < 8; ++j) {
				state[i][CTR_HELD + j] = j < 4 ? strengths[j] : !!(k & key[j]);
				state[i][CTR_PRESSED + j] = !!(down & key[j]);
			}
		}
		ctr_process(state[0], math_functions);
		for (unsigned i = 0; i < scene.actors; ++i) {
			for (int j = 0; j < 5; ++j) {
				if (!isfinite(state[i][j])) {
					reset();
					hud();
					return;
				}
			}
		}
	}
	if (player < 0) {
		yaw += x * dt * 2;
		zoom = fminf(4, fmaxf(0.15f, zoom + z * dt));
		return;
	}
	u32 actor = draws[player].part.actor;
	float step = dt * ((k & KEY_B) ? 5 : 3);
	float tx = dx + x * step, tz = dz + z * step;
	if (actor) {
		tx = state[actor - 1][0] - actors[actor - 1].origin.x;
		tz = state[actor - 1][2] - actors[actor - 1].origin.z;
	}
	if (!blocked(tx, dz)) {
		dx = tx;
	}
	if (!blocked(dx, tz)) {
		dz = tz;
	}
	if (actor) {
		state[actor - 1][0] = actors[actor - 1].origin.x + dx;
		state[actor - 1][2] = actors[actor - 1].origin.z + dz;
	}
	for (unsigned i = 0; i < scene.count; i++) {
		Draw *d = &draws[i];
		if (d->part.type == PICKUP && !d->taken && touches(d->part, dx, dz)) {
			d->taken = true;
			++score;
			hud();
		}
	}
}
// Optional soft contact shadow for a level walking surface. The rest-pose
// footprint fixes its height, so the shadow remains on the ground on jumps.
#define SHADOW_SIDES 20
static Vertex *shadow;
static void make_shadow(void) {
	if (player < 0 || !(scene.follow & 2)) {
		return;
	}
	shadow = linearAlloc(SHADOW_SIDES * 3 * sizeof(Vertex));
	if (!shadow) {
		return;
	}
	for (int i = 0; i < SHADOW_SIDES; ++i) {
		for (int j = 0; j < 3; ++j) {
			float angle = 6.2831853f * (i + j - 1) / SHADOW_SIDES;
			Vertex v = { { 0, 0, 0 }, { 0.09f, 0.045f, 0.125f, 0.61f }, { 0, 0 } };
			if (j) {
				v.pos.x = sinf(angle);
				v.pos.z = cosf(angle) * 0.81f;
				v.rgba[3] = 0;
			}
			shadow[i * 3 + j] = v;
		}
	}
	GSPGPU_FlushDataCache(shadow, SHADOW_SIDES * 3 * sizeof(Vertex));
}

static void draw_shadow(C3D_Mtx vp) {
	if (!shadow) {
		return;
	}
	Part p = draws[player].part;
	if (p.actor && state[p.actor - 1][4] == 0) {
		return;
	}
	Vec center = p.actor ? actors[p.actor - 1].origin : p.center;
	float height = p.actor ? fmaxf(0, state[p.actor - 1][1] - center.y) : 0;
	float radius = fmaxf(0.01f, p.half.x + p.half.z) * 0.61f / (1 + height * 0.45f);
	Mtx_Translate(&vp, center.x + dx, p.center.y - p.half.y + 0.015f, center.z + dz, true);
	Mtx_Scale(&vp, radius, 1, radius);
	C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, mvp, &vp);
	C3D_TexEnv *env = C3D_GetTexEnv(0);
	C3D_TexEnvSrc(env, C3D_Both, GPU_PRIMARY_COLOR, 0, 0);
	C3D_TexEnvFunc(env, C3D_Both, GPU_REPLACE);
	C3D_AlphaTest(false, GPU_ALWAYS, 0);
	C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA, GPU_ONE, GPU_ZERO);
	C3D_DepthTest(true, GPU_GEQUAL, GPU_WRITE_COLOR);
	C3D_BufInfo *buf = C3D_GetBufInfo();
	BufInfo_Init(buf);
	BufInfo_Add(buf, shadow, sizeof(Vertex), 3, 0x210);
	C3D_DrawArrays(GPU_TRIANGLES, 0, SHADOW_SIDES * 3);
	C3D_DepthTest(true, GPU_GEQUAL, GPU_WRITE_ALL);
	C3D_AlphaTest(true, GPU_GREATER, 127);
	C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_ONE, GPU_ZERO, GPU_ONE, GPU_ZERO);
	// The shadow draw cleared the dirty flag. Mark stage 0 for the next draw.
	env = C3D_GetTexEnv(0);
	C3D_TexEnvSrc(env, C3D_Both, GPU_TEXTURE0, GPU_PRIMARY_COLOR, 0);
	C3D_TexEnvFunc(env, C3D_Both, GPU_MODULATE);
}

static void render(float seconds) {
	C3D_Mtx view, vp;
	C3D_FVec target = vec(scene.target), eye = vec(scene.eye), up = vec(scene.up);
	if (player < 0) {
		float a = eye.x - target.x, b = eye.z - target.z;
		eye.x = target.x + zoom * (a * cosf(yaw) + b * sinf(yaw));
		eye.y = target.y + zoom * (eye.y - target.y);
		eye.z = target.z + zoom * (b * cosf(yaw) - a * sinf(yaw));
	}
	if (player >= 0 && (scene.follow & 1)) {
		eye.x += dx;
		target.x += dx;
		eye.z += dz;
		target.z += dz;
	}
	Mtx_LookAt(&view, eye, target, up, false);
	Mtx_Multiply(&vp, &proj, &view);
	for (unsigned i = 0; i < scene.count; i++) {
		Draw *d = &draws[i];
		Part p = d->part;
		if (d->taken) {
			continue;
		}
		C3D_Mtx m = vp;
		if (p.actor) {
			float *a = state[p.actor - 1];
			Vec origin = actors[p.actor - 1].origin;
			if (a[4] == 0) {
				continue;
			}
			Mtx_Translate(&m, a[0], a[1], a[2], true);
			Mtx_RotateY(&m, a[3], true);
			Mtx_Translate(&m, -origin.x, -origin.y, -origin.z, true);
		} else if (p.type == PLAYER) {
			Mtx_Translate(&m, dx, 0, dz, true);
		}
		if (p.type == PICKUP) {
			Mtx_Translate(&m, p.center.x, 0.08f * sinf(seconds * 3 + i), p.center.z, true);
			Mtx_RotateY(&m, seconds * 1.8f, true);
			Mtx_Translate(&m, -p.center.x, 0, -p.center.z, true);
		}
		C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, mvp, &m);
		C3D_BufInfo *b = C3D_GetBufInfo();
		BufInfo_Init(b);
		BufInfo_Add(b, d->vertices, sizeof(Vertex), 3, 0x210);
		C3D_TexBind(0, &d->tex);
		C3D_DrawArrays(GPU_TRIANGLES, 0, p.count);
	}
	draw_shadow(vp);
}
int main(void) {
	gfxInitDefault();
	lower = consoleInit(GFX_BOTTOM, NULL);
	C3D_Init(C3D_DEFAULT_CMDBUF_SIZE);
	Result mount = romfsInit();
	FILE *f = fopen("romfs:/scene.bin", "rb");
	if (R_FAILED(mount) || !load_scene(f)) {
		printf("Scene load failed (%08lx)\nSTART to close.", (unsigned long)mount);
		while (aptMainLoop()) {
			hidScanInput();
			if (hidKeysDown() & KEY_START) {
				break;
			}
			gspWaitForVBlank();
		}
		return 1;
	}
	fclose(f);
	make_shadow();
	C3D_RenderTarget *screen = C3D_RenderTargetCreate(240, 400, GPU_RB_RGBA8, GPU_RB_DEPTH24_STENCIL8);
	C3D_RenderTargetSetOutput(screen, GFX_TOP, GFX_LEFT, GX_TRANSFER_IN_FORMAT(GX_TRANSFER_FMT_RGBA8) | GX_TRANSFER_OUT_FORMAT(GX_TRANSFER_FMT_RGB8));
	DVLB_s *bin = DVLB_ParseFile((u32 *)shader, sizeof(shader));
	shaderProgram_s program;
	shaderProgramInit(&program);
	shaderProgramSetVsh(&program, &bin->DVLE[0]);
	C3D_BindProgram(&program);
	mvp = shaderInstanceGetUniformLocation(program.vertexShader, "mvp");
	C3D_AttrInfo *a = C3D_GetAttrInfo();
	AttrInfo_Init(a);
	AttrInfo_AddLoader(a, 0, GPU_FLOAT, 3);
	AttrInfo_AddLoader(a, 1, GPU_FLOAT, 4);
	AttrInfo_AddLoader(a, 2, GPU_FLOAT, 2);
	C3D_TexEnv *e = C3D_GetTexEnv(0);
	C3D_TexEnvInit(e);
	C3D_TexEnvSrc(e, C3D_Both, GPU_TEXTURE0, GPU_PRIMARY_COLOR, 0);
	C3D_TexEnvFunc(e, C3D_Both, GPU_MODULATE);
	C3D_CullFace(GPU_CULL_NONE);
	C3D_DepthTest(true, GPU_GEQUAL, GPU_WRITE_ALL);
	C3D_AlphaTest(true, GPU_GREATER, 127);
	Mtx_PerspTilt(&proj, scene.fov, 400.f / 240.f, 0.05f, 1000.f, false);
	reset();
	hud();
	u64 prev = osGetTime();
	float elapsed = 0;
	float map_x = 0, map_z = 0;
	unsigned frame = 0;
	while (aptMainLoop()) {
		hidScanInput();
		if (hidKeysDown() & KEY_START) {
			break;
		}
		u64 t = osGetTime();
		float dt = fminf((t - prev) * 0.001f, 0.05f);
		prev = t;
		elapsed += dt;
		update(dt);
		if (++frame % 4 == 0 && (dx != map_x || dz != map_z)) {
			hud();
			map_x = dx;
			map_z = dz;
		}
		C3D_FrameBegin(C3D_FRAME_SYNCDRAW);
		animate(dt);
		C3D_RenderTargetClear(screen, C3D_CLEAR_ALL, scene.background, 0);
		C3D_FrameDrawOn(screen);
		render(elapsed);
		C3D_FrameEnd(0);
	}
	C3D_FrameSync();
	free_motion();
	if (shadow) {
		linearFree(shadow);
	}
	for (unsigned i = 0; i < scene.count; i++) {
		linearFree(draws[i].vertices);
		C3D_TexDelete(&draws[i].tex);
	}
	shaderProgramFree(&program);
	DVLB_Free(bin);
	romfsExit();
	C3D_Fini();
	gfxExit();
	return 0;
}
