// Small, standalone libctru scene player. All file fields are little-endian.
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
} Scene;
typedef struct {
	u32 type, count;
	Vec center, half;
	u32 w, h;
} Part;
typedef struct {
	Part part;
	Vertex *vertices;
	C3D_Tex tex;
	bool taken;
} Draw;
_Static_assert(sizeof(Scene) == 88 && sizeof(Part) == 40 && sizeof(Vertex) == 36, "Scene layout");
static Draw draws[384];
static Scene scene;
static int player = -1, total, score;
static float dx, dz, yaw, zoom = 1;
static C3D_Mtx proj;
static int mvp;
static C3D_FVec vec(Vec a) {
	return FVec3_New(a.x, a.y, a.z);
}
static bool size_ok(u32 n) {
	return n >= 8 && n <= 512 && !(n & (n - 1));
}

static bool load_scene(FILE *f) {
	if (!f || fread(&scene, sizeof(scene), 1, f) != 1 || memcmp(scene.magic, "GCTR", 4) || scene.version != 1 || scene.count < 1 || scene.count > 384) {
		return false;
	}
	scene.title[31] = 0;
	unsigned budget = 12 * 1024 * 1024;
	for (unsigned i = 0; i < scene.count; i++) {
		Draw *d = &draws[i];
		Part *p = &d->part;
		if (fread(p, sizeof(*p), 1, f) != 1 || !p->count || p->count > 180000 || p->count % 3 ||
				p->type > WALL || !size_ok(p->w) || !size_ok(p->h)) {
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
	return true;
}
static void hud(void) {
	consoleClear();
	printf("\x1b[3;3H%s", scene.title);
	if (player >= 0) {
		printf("\x1b[8;3HCollected   %d / %d", score, total);
		printf("\x1b[11;3H%s", total && score == total ? "Complete!  Press A to replay." : "Circle Pad / D-pad    Move");
		printf("\x1b[17;3HB   Run");
	} else {
		printf("\x1b[8;3HLeft / Right   Orbit\x1b[11;3HUp / Down      Zoom");
	}
	printf("\x1b[20;3HA   Reset\x1b[23;3HSTART   Exit");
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
	if (hidKeysDown() & KEY_A) {
		score = 0;
		dx = dz = yaw = 0;
		zoom = 1;
		for (unsigned i = 0; i < scene.count; i++) {
			draws[i].taken = false;
		}
		hud();
	}
	circlePosition stick;
	hidCircleRead(&stick);
	float x = (!!(k & KEY_DRIGHT)) - (!!(k & KEY_DLEFT)), z = (!!(k & KEY_DDOWN)) - (!!(k & KEY_DUP));
	if (abs(stick.dx) > 20 || abs(stick.dy) > 20) {
		x = stick.dx / 150.f;
		z = -stick.dy / 150.f;
	}
	if (player < 0) {
		yaw += x * dt * 2;
		zoom = fminf(4, fmaxf(0.15f, zoom + z * dt));
		return;
	}
	float step = dt * ((k & KEY_B) ? 5 : 3) / fmaxf(1, sqrtf(x * x + z * z));
	if (!blocked(dx + x * step, dz)) {
		dx += x * step;
	}
	if (!blocked(dx, dz + z * step)) {
		dz += z * step;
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
static void render(float seconds) {
	C3D_Mtx view, vp;
	C3D_FVec target = vec(scene.target), eye = vec(scene.eye), up = vec(scene.up);
	if (player < 0) {
		float a = eye.x - target.x, b = eye.z - target.z;
		eye.x = target.x + zoom * (a * cosf(yaw) + b * sinf(yaw));
		eye.y = target.y + zoom * (eye.y - target.y);
		eye.z = target.z + zoom * (b * cosf(yaw) - a * sinf(yaw));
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
		if (p.type == PLAYER) {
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
}
int main(void) {
	gfxInitDefault();
	consoleInit(GFX_BOTTOM, NULL);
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
	hud();
	u64 prev = osGetTime();
	float elapsed = 0;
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
		C3D_FrameBegin(C3D_FRAME_SYNCDRAW);
		C3D_RenderTargetClear(screen, C3D_CLEAR_ALL, scene.background, 0);
		C3D_FrameDrawOn(screen);
		render(elapsed);
		C3D_FrameEnd(0);
	}
	C3D_FrameSync();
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
