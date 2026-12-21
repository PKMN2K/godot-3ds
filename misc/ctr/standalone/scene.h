/**************************************************************************/
/*  scene.h                                                               */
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

#ifndef SCENE_H
#define SCENE_H
#include <citro3d.h>

// The stock dual-screen startup reserves 4 MiB of GPU-visible linear memory.
// Request a larger share for this application only, before the SDK splits it.
extern u32 __ctru_linear_heap_size;
extern "C" void __real___system_allocateHeaps(void);
extern "C" void __wrap___system_allocateHeaps(void) {
	__ctru_linear_heap_size = 28 << 20;
	__real___system_allocateHeaps();
}

extern u32 _binary_build_field_shbin_start[], _binary_build_field_shbin_end[];
typedef struct {
	float x, y, z;
} Point;
typedef struct {
	Point p;
	float u, v;
	uint32_t rgba;
} WorldVertex;
typedef struct {
	int start, n;
	float height, radius, center_x, center_z;
	C3D_Tex *tex;
} Mesh;

static C3D_RenderTarget *screen;
static shaderProgram_s shader;
static int locModel, locCamera, locTint, locPaint;
static float cameraLens;
static WorldVertex *stream;
static int cursor3d, staticEnd, vertexLimit;
static C3D_Tex paper, overlay, texture[GRAPHICS_SLOTS];
static Mesh meshes[GRAPHICS_SLOTS];
static bool partners_ready;
typedef struct {
	const TrainerClip *clip;
	float sample;
	int start;
} SkinRange;
static SkinRange frame_skins[LANES];
static int skin_count;
static bool showHud;
static Pixel hud[400 * 240];
static float camX, camY, camZ, camRight, camSin, camCos, camElev, camDist;
#define CAPACITY 390000
#define TAU 6.28318530718f
static inline Point pt(float x, float y, float z) {
	return (Point){ x, y, z };
}
static inline uint32_t ink(uint32_t rgb) {
	return 0xff000000u | ((rgb & 255) << 16) | (rgb & 0xff00) | ((rgb >> 16) & 255);
}
static inline uint32_t light(uint32_t rgb, float f) {
	int r = (int)((rgb >> 16 & 255) * f), g = (int)((rgb >> 8 & 255) * f), b = (int)((rgb & 255) * f);
	return 0xff000000u | (uint32_t)(min2(255, b) << 16) | (min2(255, g) << 8) | min2(255, r);
}
static inline void vertex(Point p, float u, float v, uint32_t color) {
	stream[cursor3d++] = (WorldVertex){ p, u, v, color };
}
static inline void tri(Point p, Point q, Point r, uint32_t color) {
	if (cursor3d + 3 > vertexLimit) {
		return;
	}
	vertex(p, 0, 0, color);
	vertex(q, 0, 0, color);
	vertex(r, 0, 0, color);
}
static inline void quad(Point p, Point q, Point r, Point s, uint32_t color) {
	tri(p, q, r, color);
	tri(p, r, s, color);
}
static void textured(Point p, Point q, Point r, Point s, float u, float v, uint32_t color) {
	if (cursor3d + 6 > vertexLimit) {
		return;
	}
	vertex(p, 0, 0, color);
	vertex(q, u, 0, color);
	vertex(r, u, v, color);
	vertex(p, 0, 0, color);
	vertex(r, u, v, color);
	vertex(s, 0, v, color);
}

// PICA texture memory uses 8x8 Morton-ordered tiles.
static unsigned tileOffset(unsigned x, unsigned y, unsigned w) {
	return ((y & ~7u) * w) + ((x & ~7u) << 3) + (x & 1) + 2 * (y & 1) + 2 * (x & 2) + 4 * (y & 2) + 4 * (x & 4) + 8 * (y & 4);
}
static inline u16 rgba5551(Pixel c) {
	return c ? ((c & 0xffc0) | ((c & 31) << 1) | 1) : 0;
}
static int textureInit(C3D_Tex *tex, int w, int h, int smooth, GPU_TEXCOLOR format) {
	if (!C3D_TexInit(tex, w, h, format)) {
		return 0;
	}
	C3D_TexSetFilter(tex, smooth ? GPU_LINEAR : GPU_NEAREST, GPU_LINEAR);
	C3D_TexSetWrap(tex, GPU_CLAMP_TO_EDGE, GPU_CLAMP_TO_EDGE);
	return 1;
}
static C3D_Tex *sheet(int id, const Art *a) {
	if (!id) {
		return &paper;
	}
	C3D_Tex *tex = texture + id;
	if (tex->data) {
		return tex;
	}
	int w = 8, h = 8;
	while (w < a->w) {
		w *= 2;
	}
	while (h < a->h) {
		h *= 2;
	}
	bool impact = a->custom == 2 || a->custom == 3;
	if (!textureInit(tex, w, h, 1, impact ? GPU_RGBA4 : GPU_RGBA5551)) {
		return NULL;
	}
	u16 *data = static_cast<u16 *>(tex->data);
	for (int j = 0; j < h; j++) {
		for (int i = 0; i < w; i++) {
			Pixel c = a->pixels[(j * a->h / h) * a->w + (i * a->w / w)];
			data[tileOffset(i, h - 1 - j, w)] = impact ? c : rgba5551(c);
		}
	}
	C3D_TexFlush(tex);
	return tex;
}
static int prepare_meshes(void);
static int visible_map = -1;
static int previous[LANES];
static void drop_partners(void);
static int graphics_init(void) {
	if (!C3D_Init(0x80000)) {
		return 0;
	}
	screen = C3D_RenderTargetCreate(240, 400, GPU_RB_RGBA8, GPU_RB_DEPTH24);
	if (!screen) {
		return 0;
	}
	DVLB_s *program = DVLB_ParseFile(_binary_build_field_shbin_start, (uintptr_t)_binary_build_field_shbin_end - (uintptr_t)_binary_build_field_shbin_start);
	if (!program || !program->numDVLE) {
		return 0;
	}
	shaderProgramInit(&shader);
	if (R_FAILED(shaderProgramSetVsh(&shader, &program->DVLE[0]))) {
		return 0;
	}
	C3D_BindProgram(&shader);
	locModel = shaderInstanceGetUniformLocation(shader.vertexShader, "model");
	locCamera = shaderInstanceGetUniformLocation(shader.vertexShader, "camera");
	locTint = shaderInstanceGetUniformLocation(shader.vertexShader, "tint");
	locPaint = shaderInstanceGetUniformLocation(shader.vertexShader, "paint");
	if (locModel < 0 || locCamera < 0 || locTint < 0 || locPaint < 0) {
		return 0;
	}
	stream = static_cast<WorldVertex *>(linearAlloc(CAPACITY * sizeof(WorldVertex)));
	if (!stream || !textureInit(&paper, 8, 8, 0, GPU_RGBA5551) || !textureInit(&overlay, 512, 256, 0, GPU_RGBA5551)) {
		return 0;
	}
	memset(paper.data, 255, 8 * 8 * 2);
	memset(overlay.data, 0, 512 * 256 * 2);
	C3D_TexFlush(&paper);
	C3D_AttrInfo *attr = C3D_GetAttrInfo();
	AttrInfo_Init(attr);
	AttrInfo_AddLoader(attr, 0, GPU_FLOAT, 3);
	AttrInfo_AddLoader(attr, 1, GPU_FLOAT, 2);
	AttrInfo_AddLoader(attr, 2, GPU_UNSIGNED_BYTE, 4);
	C3D_BufInfo *buf = C3D_GetBufInfo();
	BufInfo_Init(buf);
	if (BufInfo_Add(buf, stream, sizeof(WorldVertex), 3, 0x210) < 0) {
		return 0;
	}
	C3D_TexEnv *env = C3D_GetTexEnv(0);
	C3D_TexEnvInit(env);
	C3D_TexEnvSrc(env, C3D_Both, GPU_TEXTURE0, GPU_PRIMARY_COLOR, GPU_PRIMARY_COLOR);
	C3D_TexEnvFunc(env, C3D_Both, GPU_MODULATE);
	C3D_CullFace(GPU_CULL_NONE);
	C3D_AlphaTest(true, GPU_GREATER, 10);
	return paged_world || prepare_meshes();
}
static inline void uniform(int id, float x, float y, float z, float w) {
	C3D_FVUnifSet(GPU_VERTEX_SHADER, id, x, y, z, w);
}
static void transform(float x, float y, float z, float angle, float size) {
	float c = size * cosf(angle), s = size * sinf(angle);
	uniform(locModel, c, 0, s, x);
	uniform(locModel + 1, 0, size, 0, y);
	uniform(locModel + 2, -s, 0, c, z);
}
static void banked_pose(float x, float y, float z, float yaw, float pitch, float distance, float lens, float bank) {
	camX = x;
	camY = y;
	camZ = z;
	float s = sinf(yaw), c = cosf(yaw), e = sinf(pitch), h = cosf(pitch);
	camRight = c;
	camSin = s;
	camElev = e;
	camCos = h;
	camDist = distance;
	cameraLens = lens;
	float a = lens, b = -lens * 0.6f;
	float dx = -s * h, dy = -e, dz = -c * h, dw = distance - dx * x - dy * y - dz * z;
	const float close = 0.23f, far = 65.0f, depth = close / (far - close);
	float cb = cosf(bank), sb = sinf(bank);
	Point up = pt(-s * e * cb - c * sb, h * cb, -c * e * cb + s * sb);
	Point right = pt(c * cb - s * e * sb, h * sb, -s * cb - c * e * sb);
	uniform(locCamera, up.x * a, up.y * a, up.z * a, -(up.x * x + up.y * y + up.z * z) * a);
	uniform(locCamera + 1, right.x * b, right.y * b, right.z * b, -(right.x * x + right.y * y + right.z * z) * b);
	uniform(locCamera + 2, depth * dx, depth * dy, depth * dz, depth * (dw - far));
	uniform(locCamera + 3, dx, dy, dz, dw);
}
static void pose(float x, float y, float z, float yaw, float pitch, float distance, float lens) {
	banked_pose(x, y, z, yaw, pitch, distance, lens, 0);
}
static void flatCamera(void) {
	uniform(locCamera, 0, -1, 0, 0);
	uniform(locCamera + 1, -1, 0, 0, 0);
	uniform(locCamera + 2, 0, 0, 0, -0.5f);
	uniform(locCamera + 3, 0, 0, 0, 1);
	transform(0, 0, 0, 0, 1);
}
static void draw(int start, int n, C3D_Tex *tex) {
	if (n <= 0) {
		return;
	}
	C3D_TexBind(0, tex);
	C3D_DrawArrays(GPU_TRIANGLES, start, n);
}
static void sendBatch(int first, C3D_Tex *tex) {
	draw(first, cursor3d - first, tex);
}
static void begin_scene(void) {
	C3D_FrameBegin(0);
	// FrameBegin waits for the previous draw before recycling GPU textures.
	if (mode != BATTLE && partners_ready) {
		drop_partners();
	}
	if (paged_world && (mode != TITLE || !cover) && visible_map != game.map) {
		if (partners_ready) {
			drop_partners();
		}
		if (!prepare_meshes()) {
			stream_error = true;
			return;
		}
		visible_map = game.map;
	}
	const Map *m = maps + game.map;
	bool interior = mode == BATTLE ? (m->backdrop == 2 || m->backdrop == 3) : !!(m->flags & INDOORS);
	C3D_RenderTargetClear(screen, C3D_CLEAR_ALL, interior ? 0x223047ff : 0x9adceaff, 0);
	C3D_FrameDrawOn(screen);
	C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
	static const float lights[][3] = {
		{ 1, 1, 1 }, { 1, .74f, .58f }, { .48f, .61f, .94f }, { .54f, .61f, .69f }, { 1, .88f, .71f }
	};
	static const float sky_light[][3] = {
		{ 1, 1, 1 }, { .68f, .78f, .89f }, { 1, .96f, .81f }, { .92f, .96f, 1 }, { 1, .82f, .59f }, { .82f, .92f, .92f }
	};
	const float *l = lights[m->lighting], *s = sky_light[weather[game.map]];
	float light = mode != BATTLE && dark_cave() && !illuminated ? .30f : 1.f;
	bool submerged = areas[game.map].underwater && mode != BATTLE;
	uniform(locTint, l[0] * s[0] * light * (submerged ? .65f : 1.f), l[1] * s[1] * light * (submerged ? .9f : 1.f), l[2] * s[2] * light, 1);
	transform(0, 0, 0, 0, 1);
	uniform(locPaint, 0, 0, 1.f / 255, 0);
	skin_count = 0;
	cursor3d = staticEnd;
	vertexLimit = CAPACITY - 6;
	showHud = true;
	memset(hud, 0, sizeof hud);
	top = hud;
}
static void end_scene(Pixel *lcd) {
	if (showHud) {
		vertexLimit = CAPACITY;
		u16 *dst = static_cast<u16 *>(overlay.data);
		for (int x = 0; x < 400; x++) {
			for (int y = 0; y < 240; y++) {
				dst[tileOffset(x, 255 - y, 512)] = rgba5551(hud[lcd_index(x, y)]);
			}
		}
		C3D_TexFlush(&overlay);
		flatCamera();
		uniform(locTint, 1, 1, 1, 1);
		C3D_DepthTest(false, GPU_ALWAYS, GPU_WRITE_COLOR);
		int start = cursor3d;
		textured(pt(-1, -1, 0), pt(1, -1, 0), pt(1, 1, 0), pt(-1, 1, 0), 400.f / 512, 240.f / 256, 0xffffffff);
		sendBatch(start, &overlay);
	}
	GSPGPU_FlushDataCache(stream + staticEnd, (cursor3d - staticEnd) * sizeof(WorldVertex));
	C3D_FrameEnd(GX_CMDLIST_FLUSH);
	C3D_SyncDisplayTransfer(static_cast<u32 *>(screen->frameBuf.colorBuf), GX_BUFFER_DIM(240, 400), (u32 *)lcd, GX_BUFFER_DIM(240, 400), GX_TRANSFER_IN_FORMAT(GX_TRANSFER_FMT_RGBA8) | GX_TRANSFER_OUT_FORMAT(GX_TRANSFER_FMT_RGB565));
	top = lcd;
}

// Native meshes share one vertex stream. A reusable object changes only its
// transform and color, even when the player walks all the way around it.
// RGB stores the local extrusion vector for a painted character.
// Its length controls the nib width, with less ink on upward surfaces.
static inline uint32_t ink_vector(Point n) {
	int x = bound((int)(128 + n.x * 127), 0, 255);
	int y = bound((int)(128 + n.y * 127), 0, 255);
	int z = bound((int)(128 + n.z * 127), 0, 255);
	return 0xff000000u | (z << 16) | (y << 8) | x;
}
static inline Point read_vector(uint32_t c) {
	return pt(((int)(c & 255) - 128) * (1.f / 127), ((int)((c >> 8) & 255) - 128) * (1.f / 127), ((int)((c >> 16) & 255) - 128) * (1.f / 127));
}
static uint32_t ink_normal(const Vertex *v) {
	float x = (v->u >> 9) * (2.f / 127) - 1, y = (v->v >> 9) * (2.f / 127) - 1;
	float z = 1 - fabsf(x) - fabsf(y);
	if (z < 0) {
		x += copysignf(z, -x);
		y += copysignf(z, -y);
	}
	float unit = 1.f / sqrtf(x * x + y * y + z * z);
	float amount = unit * (.83f - .17f * y * unit);
	return ink_vector(pt(x * amount, y * amount, z * amount));
}
static int prepare_mesh(int id, C3D_Tex *material) {
	const Art *a = art + id;
	Mesh *m = meshes + id;
	m->tex = material ? material : sheet(id, a);
	if (!m->tex || cursor3d + 3 * a->count > 300000) {
		return 0;
	}
	m->start = cursor3d;
	m->radius = m->center_x = m->center_z = 0;
	m->height = a->count ? 0.f : (float)a->h / max2(a->w, a->h);
	for (int k = 0; k < a->count; k++) {
		const Face *f = a->faces + k;
		float bright = f->light / 256.f;
		uint32_t color = light(0xffffff, bright);
		for (int i = 0; i < 3; i++) {
			const Vertex *v = f->vertices + i;
			m->height = fmaxf(m->height, v->y / 1024.f);
			float x = v->x / 1024.f, z = v->z / 1024.f;
			m->radius = fmaxf(m->radius, x * x + z * z);
			m->center_x += v->x;
			m->center_z += v->z;
			vertex(pt(v->x / 1024.f, v->y / 1024.f, v->z / 1024.f), ((v->u & TEXEL_MASK) + .5f) / a->w, ((v->v & TEXEL_MASK) + .5f) / a->h, a->custom == ART_PAINTED ? ink_normal(v) : color);
		}
	}
	m->n = cursor3d - m->start;
	if (m->n) {
		// Average the rendered vertices so a long, narrow tail does
		// not pull the point of contact to the middle of empty space.
		m->radius = sqrtf(m->radius);
		m->center_x /= 1024.f * m->n;
		m->center_z /= 1024.f * m->n;
	}
	return 1;
}

static void release_texture(int id) {
	if (texture[id].data) {
		C3D_TexDelete(texture + id);
	}
	texture[id] = (C3D_Tex){ 0 };
}
static void release_mesh(int id) {
	release_texture(id);
	meshes[id] = (Mesh){ 0 };
}

// Slot ownership is independent of a map's palette order. Keep shared
// meshes across transitions, release stale textures before allocating more.
static uint16_t model_owner[MAP_MODELS], model_slot[MAP_MODELS], material_owner[MAP_MODELS];
static void select_objects(const Map *map) {
	bool keep[MAP_MODELS] = { false }, keep_texture[MAP_MODELS] = { false };
	for (int i = 0; i < map->model_count; i++) {
		unsigned owner = 1 + (map->palette[i].descriptor & 4095);
		model_slot[i] = 0;
		for (int j = 0; j < MAP_MODELS; j++) {
			if (material_owner[j] == 1 + object_assets[owner - 1].material) {
				keep_texture[j] = true;
			}
			if (model_owner[j] == owner) {
				keep[j] = true;
				model_slot[i] = ART_SLOTS + j;
			}
		}
	}
	for (int j = 0; j < MAP_MODELS; j++) {
		if (material_owner[j] && !keep_texture[j]) {
			release_texture(ART_SLOTS + j);
			material_owner[j] = 0;
		}
		if (model_owner[j] && !keep[j]) {
			meshes[ART_SLOTS + j] = (Mesh){ 0 };
			model_owner[j] = 0;
		}
	}
	int free_slot = 0;
	for (int i = 0; i < map->model_count; i++) {
		if (!model_slot[i]) {
			while (model_owner[free_slot]) {
				free_slot++;
			}
			model_owner[free_slot] = 1 + (map->palette[i].descriptor & 4095);
			model_slot[i] = ART_SLOTS + free_slot;
		}
	}
}
static int prepare_objects(const Map *map) {
	for (int i = 0; i < map->model_count; i++) {
		int id = model_slot[i];
		if (meshes[id].tex) {
			continue;
		}
		const ObjectAsset *source = object_assets + (map->palette[i].descriptor & 4095);
		Art *a = art + id;
		*a = (Art){ source->w, source->h, source->faces, 1, NULL, NULL };
		int slot = -1;
		for (int j = 0; j < MAP_MODELS; j++) {
			if (material_owner[j] == 1 + source->material) {
				slot = j;
				break;
			}
			if (slot < 0 && !material_owner[j]) {
				slot = j;
			}
		}
		if (slot < 0) {
			return 0;
		}
		if (!material_owner[slot]) {
			unsigned bytes = pixel_bytes(a);
			a->pixels = (const Pixel *)mesh_bytes(object_assets[source->material].start - bytes, bytes, true);
			if (!a->pixels || !sheet(ART_SLOTS + slot, a)) {
				return 0;
			}
			a->pixels = NULL;
			material_owner[slot] = 1 + source->material;
		}
		a->faces = (const Face *)mesh_bytes(source->start, source->faces * sizeof(Face), true);
		if (!a->faces || !prepare_mesh(id, texture + ART_SLOTS + slot)) {
			return 0;
		}
		a->faces = NULL;
	}
	return 1;
}
static int prepare_meshes(void) {
	bool used[256] = { false };
	if (paged_world) {
		const Map *map = &maps[game.map];
		select_objects(map);
		used[player] = true;
		for (int id : ride_wear) {
			if (id) {
				used[id] = true;
			}
		}
		for (const RideProfile &ride : rides) {
			if (ride.art) {
				used[ride.art] = true;
			}
		}
		for (int i = 0; i < num_species; i++) {
			if (mounts[i].art) {
				used[mounts[i].art] = true;
			}
		}
		used[5] = true; // The out-of-bounds water surface.
		if (ruby_terrain) {
			// Battle scenery may need brushes absent from this field page.
			for (int id = 1; id <= 11; id++) {
				used[id] = true;
			}
		}
		used[impact_art[0]] = used[impact_art[1]] = true;
		for (int i = 0; i < map->w * map->h; i++) {
			const Cell *c = map->cells + i;
			used[c->ground] = true;
			if (c->detail >= 7 && c->detail <= 11) {
				used[c->detail] = true;
			}
		}
		for (int i = 0; i < map->n; i++) {
			used[map->events[i].art] = true;
		}
		// Shared textures and weights survive a warp. Repack shared vertices
		// in their original memory order before loading any new geometry.
		for (int id = 1; id <= art_count; id++) {
			if (!used[id]) {
				release_mesh(id);
				free((void *)motions[id].weights);
				motions[id].weights = NULL;
			}
		}
		cursor3d = 0;
		int start = 0;
		for (;;) {
			Mesh *next = NULL;
			for (int id = 1; id < GRAPHICS_SLOTS; id++) {
				Mesh *m = meshes + id;
				if (m->n && m->start >= start && (!next || m->start < next->start)) {
					next = m;
				}
			}
			if (!next) {
				break;
			}
			start = next->start + next->n;
			memmove(stream + cursor3d, stream + next->start, next->n * sizeof(*stream));
			next->start = cursor3d;
			cursor3d += next->n;
		}
	}
	for (int id = 1; id <= art_count; id++) {
		if (id == cover || (paged_world && (!used[id] || meshes[id].tex))) {
			continue;
		}
		if ((paged_world && !load_art(id)) || !prepare_mesh(id, NULL)) {
			return 0;
		}
		TrainerMotion *rig = motions + id;
		if (paged_world && rig->bones) {
			unsigned vertices = 3 * art[id].count;
			unsigned bytes = vertices * sizeof(Influence);
			Influence *active = static_cast<Influence *>(malloc(bytes));
			if (!active || !stream_read(partner_data[id].weights, active, bytes) || !valid_weights(active, vertices, rig->bones)) {
				free(active);
				return 0;
			}
			rig->weights = active;
		}
	}
	if (paged_world && !prepare_objects(&maps[game.map])) {
		return 0;
	}
	staticEnd = cursor3d;
	if (staticEnd) {
		GSPGPU_FlushDataCache(stream, staticEnd * sizeof(WorldVertex));
	}
	return 1;
}
static inline float view_depth(float x, float y, float z) {
	return camDist - (x - camX) * camSin * camCos - (y - camY) * camElev - (z - camZ) * camRight * camCos;
}
static inline int visible(float x, float z, float radius) {
	float d = view_depth(x, 0, z);
	if (d < .4f - radius || d > 23 + radius) {
		return 0;
	}
	float h = (x - camX) * camRight - (z - camZ) * camSin;
	float v = -((x - camX) * camSin + (z - camZ) * camRight) * camElev - camY * camCos;
	return fabsf(h) < d * .86f + radius && v < d * .55f + radius && v > -d * .55f - radius * 1.7f;
}
// Both passes reuse the exact same animated vertices. Draw the painted
// interior first, then only the back faces of a slightly expanded hull.
// Godot supplies clockwise fronts. On the rotated LCD we keep CCW faces.
static void draw_model(int id, int start, float x, float y, float z, float size) {
	const Mesh *m = meshes + id;
	if (art[id].custom != ART_PAINTED) {
		draw(start, m->n, m->tex);
		return;
	}
	uniform(locPaint, 0, 0, 0, 1);
	draw(start, m->n, m->tex);
	float distance = view_depth(x, y + size * m->height * .5f, z);
	if (distance > .2f && size > .05f) {
		float units = distance / (120.f * cameraLens * size);
		float thickness = fminf(.022f, 1.5f * units);
		float amount = thickness / 127;
		uniform(locPaint, amount, -128 * amount, 0, .092f);
		C3D_CullFace(GPU_CULL_BACK_CCW);
		draw(start, m->n, m->tex);
		C3D_CullFace(GPU_CULL_NONE);
	}
	uniform(locPaint, 0, 0, 1.f / 255, 0);
}
static void place_mesh(int id, float x, float y, float z, float angle, float size) {
	const Mesh *m = meshes + id;
	if (m->n) {
		transform(x, y, z, angle, size);
		draw_model(id, m->start, x, y, z, size);
	} else {
		// A deliberately assigned 2D portrait is an upright cutout in the scene.
		float w = art[id].w, h = art[id].h, scale = size / fmaxf(w, h);
		float r = w * scale * .5f;
		h *= scale;
		int start = cursor3d;
		transform(x, y, z, atan2f(camSin, camRight), 1);
		textured(pt(-r, h, 0), pt(r, h, 0), pt(r, 0, 0), pt(-r, 0, 0), 1, 1, 0xffffffff);
		sendBatch(start, m->tex);
	}
}

#define SIDES 12
static const float circleX[13] = { 1, .8660254f, .5f, 0, -.5f, -.8660254f, -1, -.8660254f, -.5f, 0, .5f, .8660254f, 1 };
static const float circleZ[13] = { 0, .5f, .8660254f, 1, .8660254f, .5f, 0, -.5f, -.8660254f, -1, -.8660254f, -.5f, 0 };

static void box(float x, float y, float z, float w, float h, float d, uint32_t c) {
	w *= .5f;
	d *= .5f;
	Point a = pt(x - w, y, z - d), b = pt(x + w, y, z - d), g = pt(x + w, y, z + d), l = pt(x - w, y, z + d);
	Point A = pt(x - w, y + h, z - d), B = pt(x + w, y + h, z - d), G = pt(x + w, y + h, z + d), L = pt(x - w, y + h, z + d);
	quad(a, b, B, A, light(c, .68f));
	quad(b, g, G, B, light(c, .7f));
	quad(g, l, L, G, light(c, .88f));
	quad(l, a, A, L, light(c, .94f));
	quad(A, B, G, L, ink(c));
	quad(a, b, g, l, light(c, .55f));
}
static void disc(float x, float y, float z, float w, float d, uint32_t rgba) {
	Point mid = pt(x, y, z), p = pt(x + w, y, z);
	for (int i = 1; i <= SIDES; i++) {
		Point q = pt(x + circleX[i] * w, y, z + circleZ[i] * d);
		tri(mid, p, q, rgba);
		p = q;
	}
}
static void ring(float x, float y, float z, float w, float d, float x2, float y2, float z2, float w2, float d2, uint32_t color, float value, int stride) {
	Point a = pt(x + w, y, z), b = pt(x2 + w2, y2, z2);
	for (int i = stride; i <= SIDES; i += stride) {
		Point q = pt(x + circleX[i] * w, y, z + circleZ[i] * d), r = pt(x2 + circleX[i] * w2, y2, z2 + circleZ[i] * d2);
		float shade = value * (.92f + .038f * (circleZ[i] + circleZ[i - stride]) - .065f * (circleX[i] + circleX[i - stride]));
		uint32_t col = light(color, shade);
		if (w > 0) {
			tri(a, q, r, col);
		}
		if (w2 > 0) {
			tri(a, r, b, col);
		}
		a = q;
		b = r;
	}
}
static void taper(float x, float y, float z, float w, float d, float h, float topWidth, uint32_t c) {
	ring(x, y, z, w, d, x, y + h, z, topWidth, w ? d * topWidth / w : 0, c, 1, 1);
	if (topWidth > 0) {
		disc(x, y + h, z, topWidth, d * topWidth / w, ink(c));
	}
}
static void puff(float x, float y, float z, float w, float h, float d, uint32_t c, int stride) {
	ring(x, y - h, z, 0, 0, x, y - h * .59f, z, w * .78f, d * .78f, c, .68f, stride);
	ring(x, y - h * .59f, z, w * .78f, d * .78f, x, y, z, w, d, c, .94f, stride);
	ring(x, y, z, w, d, x, y + h * .65f, z, w * .78f, d * .78f, c, 1.06f, stride);
	ring(x, y + h * .65f, z, w * .78f, d * .78f, x, y + h, z, 0, 0, c, 1.13f, stride);
}
static void shadow(float x, float y, float z, float radius) {
	disc(x + radius * .22f, y + .008f, z - radius * .14f, radius * 1.1f, radius * .77f, 0x33332016);
	disc(x, y + .012f, z, radius * .78f, radius * .54f, 0x3a3b221a);
}
static void pine(float x, float y, float z, float h) {
	float r = h * .26f;
	taper(x, y, z, r * .20f, r * .2f, h * .56f, r * .13f, 0x865131);
	taper(x, y + h * .14f, z, r, r, h * .52f, .01f, 0x128164);
	taper(x, y + h * .34f, z, r * .87f, r * .87f, h * .46f, .01f, 0x3da552);
	taper(x, y + h * .55f, z, r * .64f, r * .64f, h * .45f, 0, 0x82cd54);
}
static void detail_shape(int kind, float x, float y, float z) {
	if (kind == 7) {
		pine(x, y, z, 2.5f);
	} else if (kind == 8) {
		puff(x, y + .30f, z, .45f, .40f, .4f, 0x94abac, 2);
		puff(x - .27f, y + .15f, z + .2f, .22f, .18f, .21f, 0x7a8e90, 2);
	} else if (kind == 9) {
		box(x - .38f, y, z, .13f, .74f, .13f, 0x986038);
		box(x + .38f, y, z, .13f, .74f, .13f, 0x986038);
		box(x, y + .23f, z, 1, .11f, .09f, 0xd98847);
		box(x, y + .5f, z, 1, .14f, .09f, 0xf4b35a);
	} else if (kind == 10) {
		for (int j = -1; j <= 1; j++) {
			float xx = x + j * .25f, zz = z + (j == 0 ? .16f : -.13f);
			taper(xx, y, zz, .09f, .09f, .22f, .04f, 0x54a339);
			puff(xx, y + .23f, zz, .126f, .113f, .123f, j == 0 ? 0xffc433 : 0xff78a0, 3);
		}
	} else if (kind == 11) {
		for (int j = 0; j < 12; j++) {
			float xx = x - .37f + (j % 4) * .24f, zz = z - .36f + (j / 4) * .33f;
			float wave = .08f * sinf(frame * .085f + x + z);
			Point base = pt(xx, y, zz);
			tri(pt(xx - .18f, y, zz), pt(xx + .22f, y, zz), pt(xx + .13f + wave, y + .43f, zz - .12f), ink(j % 2 ? 0x459646 : 0x227346));
			tri(base, pt(xx, y, zz + .28f), pt(xx - .1f + wave, y + .32f, zz + .2f), ink(0x7cca46));
		}
	}
}

// The built-in rider shares the crank phase with both wheels. Keep all
// geometry local so heading, lean and the field camera work together.
static void bike_wheel(float z, float phase, uint32_t paint) {
	const float r = .276f;
	for (int i = 1; i <= SIDES; i++) {
		float a = circleX[i - 1], b = circleZ[i - 1], c = circleX[i], d = circleZ[i];
		for (int side = -1; side <= 1; side += 2) {
			float x = side * .044f;
			quad(pt(x, r + a * r, z + b * r), pt(x, r + c * r, z + d * r),
					pt(x, r + c * .22f, z + d * .22f), pt(x, r + a * .22f, z + b * .22f), ink(0x24253b));
			quad(pt(x, r + a * .22f, z + b * .22f), pt(x, r + c * .22f, z + d * .22f),
					pt(x, r + c * .194f, z + d * .194f), pt(x, r + a * .194f, z + b * .194f), ink(paint));
		}
		quad(pt(-.044f, r + a * r, z + b * r), pt(.044f, r + a * r, z + b * r),
				pt(.044f, r + c * r, z + d * r), pt(-.044f, r + c * r, z + d * r), light(0x41425b, .8f + .23f * a));
	}
	for (int i = 0; i < 6; i++) {
		float t = phase + i * TAU / 6;
		float a = cosf(t), b = sinf(t);
		tri(pt(0, r - b * .024f, z + a * .024f), pt(0, r + b * .024f, z - a * .024f), pt(0, r + a * .22f, z + b * .22f), ink(0xffedc0));
	}
	box(0, r - .044f, z, .18f, .088f, .088f, 0xf8c95f);
}
static void bicycle(void) {
	uint32_t paint = acro_bike ? 0x39edcd : 0xff5438;
	float span = acro_bike ? .39f : .46f;
	for (int side = -1; side <= 1; side += 2) {
		bike_wheel(side * span, walk.cycle * TAU * .5f, paint);
		float x = side * .072f;
		ring(x, .276f, -span, .032f, .043f, x, .61f, 0, .028f, .055f, paint, 1, 2);
		ring(x, .276f, span, .032f, .043f, x, .62f, .31f, .031f, .043f, 0xffe48e, 1, 2);
	}
	ring(0, .284f, .027f, .053f, .05f, 0, .66f, .31f, .049f, .077f, paint, 1, 2);
	taper(0, .28f, 0, .044f, .044f, .35f, .04f, 0x343655);
	puff(0, .637f, -.026f, .136f, .063f, .16f, 0x292746, 2);
	taper(0, .586f, .306f, .047f, .052f, .203f, .036f, paint);
	box(0, .776f, .31f, .58f, .046f, .055f, 0x343655);
}
static void surf_board(const Mount *mount) {
	float wave = sinf((clock_ms % 1500) * TAU / 1500);
	if (!walk.crossing) {
		disc(0, .012f, -.07f, .48f + .035f * wave, .86f, ink(0x8fe9ec));
		if (walk.moving && !walk.slow_water) {
			for (int side = -1; side <= 1; side += 2) {
				float edge = side * (.65f + .04f * wave);
				tri(pt(side * .30f, .025f, .27f), pt(edge, .025f, -.83f), pt(edge * .64f, .025f, -.53f), ink(0xe4fff3));
				disc(edge * 1.1f, .022f, -.97f, .062f, .09f, ink(0xd4fff5));
			}
		}
	}
	if (mount->art) {
		return;
	}
	// Shape-specific water silhouettes when no separate mount was supplied.
	if (mount->pose >= 1 && mount->pose <= 3) {
		float height = mount->seat * .001f;
		bool broad = mount->pose == 1, round = mount->pose == 3;
		puff(0, .03f, 0, round ? .71f : .48f, height, round ? .77f : 1.02f, 0x246e92, 2);
		if (!round) {
			for (int i = -1; i <= 1; i += 2) {
				puff(i * (broad ? .79f : .45f), .065f, -.15f, broad ? .76f : .35f, .106f, .39f, 0x154363, 2);
			}
		}
		if (mount->pose == 2) {
			taper(0, .24f, -.54f, .09f, .21f, .49f, .01f, 0x154363);
		}
		return;
	}
	taper(0, .03f, 0, .35f, .70f, .074f, .385f, 0x11729b);
	taper(0, .104f, 0, .385f, .77f, .05f, .344f, 0xfff1bf);
	disc(0, .158f, 0, .295f, .61f, ink(0x12b9c2));
	disc(0, .162f, .441f, .096f, .108f, ink(0xff853a));
}

static float rod_lift(void);
// Built-in field characters have articulated feet and arms. Everything is
// generated in local space so the same geometry works from any viewpoint.
static void traveler(int style, float gait, float lift) {
	bool hero = style == 0;
	bool bun = style == 1 || style == 3;
	uint32_t coat = hero ? 0xffaa25 : style == 2 ? 0x3497ab
			: style == 3						 ? 0xefece3
												 : 0xe86f78;
	uint32_t band = hero ? 0x098898 : style == 2 ? 0xf24f40
												 : 0x5e499b;
	uint32_t hair = hero ? 0x353151 : bun ? 0x883f40
										  : 0x614137;
	uint32_t skin = 0xffc496, trouser = 0x334865, boot = 0x343655;
	bool bike = hero && travel == 3;
	float bounce = bike ? .257f : lift * .046f, sway = gait * .022f;
	for (int side = -1; side <= 1; side += 2) {
		float x = side * .102f, phase = side * gait;
		float heel = fmaxf(0, phase);
		float rise = lift * heel * .088f, foot = phase * .2f, knee = .04f + phase * .1f;
		float joint = .28f + rise * .6f;
		if (bike) {
			float angle = walk.cycle * TAU * .5f;
			x = side * .146f;
			rise = .213f + side * .093f * cosf(angle);
			foot = .035f + side * .093f * sinf(angle);
			knee = .184f + foot * .49f;
			joint = .423f + rise * .47f;
			box(x, rise - .016f, foot, .128f, .035f, .124f, 0x27263e);
		}
		ring(x, rise + .10f, foot, .078f, .084f, x, joint, knee, .069f, .073f, trouser, .9f, 2);
		ring(x, joint, knee, .07f, .075f, x, .49f + bounce, 0, .09f, .093f, trouser, 1, 2);
		taper(x, .018f + rise, foot + .031f, .10f, .147f, .04f, .10f, 0xf7deaa);
		ring(x, .058f + rise, foot + .035f, .104f, .147f, x, .126f + rise, foot, .084f, .103f, boot, 1.03f, 2);
		taper(x, .12f + rise, foot, .086f, .108f, .05f, .087f, hero ? 0xb06031 : band);
	}
	float waist = .41f + bounce, neck = .829f + bounce;
	taper(0, waist - .015f, 0, .196f, .142f, .368f, .158f, coat);
	taper(0, waist + .003f, 0, .2f, .15f, .045f, .203f, band);
	if (bun) {
		taper(0, waist - .089f, 0, .252f, .199f, .25f, .16f, band);
	}
	for (int i = -1; i <= 1; i += 2) {
		float x = i * .209f, z = bike ? .285f : -gait * i * .122f;
		if (hero && mode == FISHING && i == 1) {
			float grip = .66f + rod_lift() * .35f;
			puff(x, .725f, 0, .087f, .09f, .09f, coat, 2);
			ring(x, .74f, 0, .08f, .08f, .24f, .55f, .14f, .067f, .07f, coat, 1, 2);
			ring(.24f, .55f, .14f, .067f, .07f, .22f, grip, .31f, .059f, .059f, band, 1, 2);
			puff(.22f, grip, .31f, .075f, .075f, .075f, skin, 2);
			continue;
		}
		if (bike) {
			puff(x * 1.18f, .797f, .308f, .077f, .079f, .082f, skin, 2);
			ring(x * 1.18f, .805f, .302f, .072f, .083f, x, .727f + bounce, 0, .091f, .11f, coat, 1, 2);
			continue;
		}
		ring(x * 1.18f, .516f + bounce, z, .07f, .078f, x, .727f + bounce, 0, .086f, .096f, coat, 1, 2);
		puff(x, .724f + bounce, 0, .09f, .095f, .095f, coat, 2);
		taper(x * 1.18f, .505f + bounce, z, .073f, .08f, .049f, .077f, band);
		puff(x * 1.21f, .479f + bounce, z + .013f, .062f, .075f, .065f, skin, 2);
	}
	if (hero || style == 2) {
		box(0, waist + .035f, -.156f, .335f, .332f, .169f, 0x784030);
		box(0, waist + .188f, -.185f, .356f, .135f, .164f, 0xc96539);
		box(0, waist + .142f, -.28f, .064f, .073f, .022f, 0xffcb62);
		for (int j = -1; j <= 1; j += 2) {
			box(j * .117f, waist + .127f, .102f, .047f, .229f, .055f, 0x934a30);
		}
	}
	box(0, waist + .063f, .137f, .026f, .256f, .028f, 0xffde9f);
	puff(0, neck - .052f, 0, .233f, .075f, .194f, band, 1);
	tri(pt(-.11f, neck - .064f, .165f), pt(.11f, neck - .064f, .165f), pt(.05f, neck - .206f, .17f), ink(band));

	float y = neck + .238f;
	puff(sway, y + .055f, -.053f, .354f, .344f, .31f, hair, 1);
	if (bun) {
		puff(sway - .14f, y + .333f, -.143f, .173f, .153f, .165f, hair, 1);
		puff(sway - .207f, y + .294f, -.02f, .096f, .077f, .074f, 0xffb74c, 2);
	} else if (!hero) {
		puff(sway + .08f, y + .315f, 0, .217f, .126f, .16f, hair, 1);
	}
	for (int side = -1; side <= 1; side += 2) {
		puff(sway + side * .30f, y - .02f, .018f, .057f, .079f, .07f, skin, 2);
	}
	puff(sway, y - .012f, .049f, .307f, .28f, .285f, skin, 1);
	for (int side = -1; side <= 1; side += 2) {
		float x = sway + side * .125f;
		puff(sway + side * .272f, y + .104f, .156f, .065f, .148f, .07f, hair, 2);
		puff(sway + side * .151f, y + .202f, .188f, .165f, .125f, .134f, hair, 1);
		bool blink = (frame + style * 97) % 209 < 4;
		puff(x, y - .009f, .301f, .042f, blink ? .012f : .075f, .029f, 0x27213a, 2);
		if (!blink) {
			puff(x, y - .033f, .318f, .032f, .037f, .016f, hero ? 0x137683 : 0x65334a, 2);
			puff(x - .012f, y + .019f, .33f, .014f, .021f, .007f, 0xfff9e8, 2);
		}
		puff(sway + side * .193f, y - .075f, .247f, .048f, .022f, .018f, 0xff8a75, 2);
	}
	puff(sway, y - .105f, .299f, .036f, .011f, .011f, 0x8a3d39, 2);
	if (hero) {
		puff(sway, y + .277f, -.038f, .366f, .222f, .367f, 0xeb7125, 1);
		taper(sway, y + .25f, -.041f, .37f, .366f, .077f, .363f, 0xffba2b);
		puff(sway, y + .233f, .185f, .352f, .055f, .258f, 0xffba2b, 1);
		puff(sway, y + .364f, .283f, .078f, .075f, .036f, 0xffefbc, 1);
		puff(sway, y + .369f, .314f, .041f, .049f, .02f, 0x197c84, 2);
	} else {
		puff(sway - .056f, y + .16f, .228f, .129f, .108f, .092f, hair, 1);
	}
}
// Rotate the whole assembly about the rear axle during a hop, then bank
// it into the turn. The player GLB origin sits at pedal height.
static void bike_transform(float x, float y, float z, float yaw, float scale, float pedals) {
	float lift = walk.trick ? sinf((float)step * TAU * .5f / stepTicks) : 0;
	float pitch = walk.trick ? lift * (walk.trick == HOP ? .43f : .18f) : .49f * fminf(1.f, walk.wheelie * .25f);
	float up = sinf(pitch), front = cosf(pitch);
	float c = cosf(walk.lean), s = sinf(walk.lean);
	float a = cosf(yaw), b = sinf(yaw);
	float h = pedals * front + .39f * up + .276f * (1 - front);
	float d = .39f * (front - 1) - (pedals - .276f) * up;
	uniform(locModel, scale * a * c, scale * (a * s * front - b * up), scale * (a * s * up + b * front), x + a * s * h + b * d);
	uniform(locModel + 1, -scale * s, scale * c * front, scale * c * up, y + c * h + lift * .28f);
	uniform(locModel + 2, -scale * b * c, -scale * (b * s * front + a * up), scale * (a * front - b * s * up), z - b * s * h + a * d);
}
#define TRAINER_SCALE 1.54f
#include "trainer_skin.h"
static int field_clip(const TrainerMotion *rig, bool hero, bool speaking) {
	int slot = speaking ? 2 : 1;
	if (hero) {
		if (mode == FISHING) {
			int phase = fishing.bite ? FISH_BITE : fishing_ticks() < CAST_TICKS ? FISH_CAST
																				: FISH_WAIT;
			if (travel == 4) {
				int water = phase + (SURF_CAST - FISH_CAST);
				if (rig->slot[water].samples) {
					return water;
				}
				if (rig->slot[SURF_WAIT].samples) {
					return SURF_WAIT;
				}
			}
			if (rig->slot[phase].samples) {
				return phase;
			}
			if (rig->slot[FISH_WAIT].samples) {
				return FISH_WAIT;
			}
		}
		if (travel == 3) {
			slot = acro_bike ? ACRO_RIDE : MACH_RIDE;
			if (walk.trick == HOP && walk.wheelie >= 16 && rig->slot[BUNNY_HOP].samples) {
				slot = BUNNY_HOP;
			} else if (!walk.trick && walk.wheelie) {
				if (walk.moving && rig->slot[MOVING_WHEELIE].samples) {
					slot = MOVING_WHEELIE;
				} else if (rig->slot[WHEELIE].samples) {
					slot = WHEELIE;
				}
			} else if (walk.trick && rig->slot[ACRO_HOP].samples) {
				slot = ACRO_HOP;
			}
		} else if (riding()) {
			// SUN_PLAYER slots in motion_data.gd. Glide changes maps without a walking pose.
			static const int idle[] = { 1, 5, 6, 7, 1, 8, 15, 16 };
			static const int move[] = { 1, 17, 18, 19, 1, 20, 21, 22 };
			static const int action[] = { 0, 23, 24, 0, 0, 0, 25, 0 };
			int id = pager.active;
			slot = idle[id];
			if (walk.moving && rig->slot[move[id]].samples) {
				slot = move[id];
			}
			if (pager.action && action[id] && rig->slot[action[id]].samples) {
				slot = action[id];
			}
		} else if (travel == 4) {
			int pose = mount_for(surf_rider)->pose;
			int ride = (int[]){ SURF_RIDE, KYOGRE_RIDE, SHARPEDO_RIDE, WAILMER_RIDE, CUSTOM_RIDE }[pose];
			if (areas[game.map].underwater) {
				ride = pose == 1 ? KYOGRE_DIVE : pose == 2 ? SHARPEDO_DIVE
														   : DIVE_RIDE;
			}
			slot = rig->slot[ride].samples ? ride : SURF_RIDE;
		} else if (walk.moving) {
			slot = running && rig->slot[3].samples ? 3 : 2;
			if (walk.sneaking && rig->slot[SNEAK].samples) {
				slot = SNEAK;
			}
		}
	}
	return rig->slot[slot].samples ? slot : 1;
}
// Both the mesh and the rod sample the same phase of the field clock.
static float fishing_sample(int slot, int n) {
	if (slot == FISH_WAIT || slot == SURF_WAIT) {
		return max2(0, fishing_ticks() - (fishing.bite ? 0 : CAST_TICKS)) % (n - 1);
	}
	int duration = slot == FISH_CAST || slot == SURF_CAST ? CAST_TICKS : fishing.window;
	return (n - 1) * fminf(1.f, (float)fishing_ticks() / max2(1, duration - 1));
}
static Point rod_grip(const TrainerClip *clip, float sample) {
	int first = min2((int)sample, clip->samples - 1);
	float points[6];
	const float *a;
	if (clip->grip_at) {
		int n = first + 1 < clip->samples ? 6 : 3;
		if (!stream_read(clip->grip_at + first * 3 * sizeof(float), points, n * sizeof(float))) {
			return pt(0, 0, 0);
		}
		for (int i = 0; i < n; i++) {
			if (!(points[i] >= -100000 && points[i] <= 100000)) {
				stream_error = true;
				return pt(0, 0, 0);
			}
		}
		a = points;
	} else {
		a = clip->grip + first * 3;
	}
	const float *b = a + (first + 1 < clip->samples ? 3 : 0);
	float t = sample - first;
	return pt((a[0] + (b[0] - a[0]) * t) * TRAINER_SCALE,
			(a[1] + (b[1] - a[1]) * t) * TRAINER_SCALE, (a[2] + (b[2] - a[2]) * t) * TRAINER_SCALE);
}
static void draw_person(int id, int style, float x, float y, float z, float facing, float gait, float swing, bool speaking) {
	if (id && motions[id].bones) {
		int slot = field_clip(motions + id, style == 0, speaking);
		if (style && gait && motions[id].slot[4].samples) {
			slot = 4;
		}
		int n = motions[id].slot[slot].samples;
		if (n) {
			uint64_t elapsed = speaking && slot == 2 ? motion_clock - speaker_start : motion_clock;
			float sample = (float)(elapsed % ((uint64_t)(n - 1) * SYSCLOCK_ARM11)) / SYSCLOCK_ARM11;
			if (slot >= FISH_CAST && slot <= SURF_BITE) {
				sample = fishing_sample(slot, n);
			} else if (!riding() && (slot == ACRO_HOP || slot == BUNNY_HOP)) {
				sample = (n - 1) * (1.f - (float)step / stepTicks);
			} else if (!riding() && style == 0 && slot != 1 && slot != SURF_RIDE && slot < KYOGRE_RIDE && slot != WHEELIE) {
				sample = .5f * (n - 1) * walk.cycle;
			}
			if (draw_skinned(id, slot, sample, x, y, z, facing, TRAINER_SCALE)) {
				return;
			}
		}
	}
	if (id) {
		if (style == 0 && travel == 3 && meshes[id].n) {
			bike_transform(x, y, z, facing, 1.54f, .245f);
			draw_model(id, meshes[id].start, x, y, z, 1.54f);
		} else {
			float offset = style == 0 && travel == 3 ? .245f : swing * .042f;
			place_mesh(id, x, y + offset, z, facing, 1.54f);
		}
		return;
	}
	int start = cursor3d;
	traveler(style, gait, swing);
	transform(x, y, z, facing, 1);
	sendBatch(start, &paper);
}

static inline int land(const Map *m, int x, int z) {
	if (x < 0 || z < 0 || x >= m->w || z >= m->h) {
		return 5;
	}
	return cell(m, x, z)->ground;
}
static inline float base_y(int id) {
	int ground = ground_kind[id];
	return ground == 5 ? -.39f : ground == 6 ? .045f
											 : 0;
}
static float mesh_height(int id, float u, float v) {
	float result = 0;
	// Reuse the mesh in GPU-visible linear memory for height tests. The raw
	// CPU copy was already released after preparing the texture.
	const Mesh *mesh = meshes + id;
	for (int i = 0; i < mesh->n; i += 3) {
		Point p[3];
		for (int j = 0; j < 3; j++) {
			Point v = stream[mesh->start + i + j].p;
			p[j] = pt(v.x * 1024.f, v.y * 1024.f, v.z * 1024.f);
		}
		float ax = p[1].x - p[0].x, az = p[1].z - p[0].z;
		float bx = p[2].x - p[0].x, bz = p[2].z - p[0].z;
		float dx = u * 1024 - p[0].x, dz = v * 1024 - p[0].z, det = ax * bz - az * bx;
		if (fabsf(det) < .01f) {
			continue;
		}
		float b = (dx * bz - dz * bx) / det, c = (dz * ax - dx * az) / det;
		if (b >= -.001f && c >= -.001f && b + c <= 1.001f) {
			float y = p[0].y + (p[1].y - p[0].y) * b + (p[2].y - p[0].y) * c;
			result = fmaxf(result, y / 1024.f);
		}
	}
	return base_y(id) + result;
}
static float surface(int id, float u, float v) {
	// One world is loaded per process. All repeated props share the same
	// tile-center height, even when the author imports a dense terrain mesh.
	static bool sampled[256];
	static float centers[256];
	if (u != 0 || v != 0) {
		return mesh_height(id, u, v);
	}
	if (!sampled[id]) {
		centers[id] = mesh_height(id, 0, 0);
		sampled[id] = true;
	}
	return centers[id];
}
#define DECK_Y 2.02f
// Ramps span the dry bank. Only the upper path samples the sloped
// planks, so orbit and camera changes cannot switch the occupied layer.
static int ramp_direction(const Map *m, int x, int z) {
	if (cell(m, x, z)->reserved || cell(m, x, z)->wall) {
		return -1;
	}
	for (int i = 0; i < 4; i++) {
		int u = x + face_dx[i], v = z + face_dz[i];
		if (u >= 0 && v >= 0 && u < m->w && v < m->h && cell(m, u, v)->reserved == (i % 2 ? 2 : 3)) {
			return i;
		}
	}
	return -1;
}
static float height_at(const Map *m, float x, float z, bool water = travel == 4) {
	int i = floorf(x + .5f), j = floorf(z + .5f);
	float y = surface(land(m, i, j), x - i, z - j);
	if (i >= 0 && j >= 0 && i < m->w && j < m->h) {
		if (!water) {
			if (cell(m, i, j)->reserved >= 2) {
				return DECK_Y;
			}
			int dir = ramp_direction(m, i, j);
			if (dir >= 0) {
				float u = .5f + (x - i) * face_dx[dir] + (z - j) * face_dz[dir];
				return y + u * (DECK_Y - y);
			}
		}
		int tag = cell(m, i, j)->detail;
		y += rail(tag) ? .30f : slope(tag) ? .056f
										   : 0;
	}
	return y;
}
static void track_shape(int tag, float x, float y, float z) {
	if (rail(tag)) {
		bool ns = tag == RAIL_NS;
		box(x, y, z, .28f, .15f, .28f, 0x75422c);
		box(x, y + .11f, z, ns ? .64f : .19f, .09f, ns ? .19f : .64f, 0xbe8449);
		box(x, y + .2f, z, ns ? .32f : 1, .08f, ns ? 1 : .32f, 0x435677);
		box(x, y + .28f, z, ns ? .22f : 1, .02f, ns ? 1 : .22f, 0xc8e5ed);
		return;
	}
	// Twin chevrons point uphill. Draw in the same ground batch as the tile.
	int dx = (tag == SLIP_W) - (tag == SLIP_E), dz = (tag == SLIP_N) - (tag == SLIP_S);
	box(x, y, z, 1, .05f, 1, 0xa25b38);
	y += .056f;
	for (int i = -1; i <= 1; i += 2) {
		float cx = x + dx * (i * .25f + .16f), cz = z + dz * (i * .25f + .16f);
		for (int j = -1; j <= 1; j += 2) {
			float ax = cx + dz * j * .37f - dx * .24f, az = cz - dx * j * .37f - dz * .24f;
			quad(pt(cx, y, cz), pt(ax, y, az), pt(ax - dx * .10f, y, az - dz * .10f), pt(cx - dx * .10f, y, cz - dz * .10f), ink(0xffcf76));
		}
	}
}
static void shore(int x, int z, int dx, int dz, int id) {
	float cx = x + dx * .5f, cz = z + dz * .5f;
	float ax = cx - dz * .5f, az = cz + dx * .5f, bx = cx + dz * .5f, bz = cz - dx * .5f;
	if (ruby_terrain) {
		// Expose the rock material between the field and water planes.
		textured(pt(ax, -.43f, az), pt(bx, -.43f, bz), pt(bx, base_y(id), bz), pt(ax, base_y(id), az), 1, .55f, 0xffffffff);
		return;
	}
	id = ground_kind[id];
	float brightness = .86f - .14f * dx + .08f * dz;
	if (id != 6) {
		uint32_t lip = id == 3 ? 0xffda91 : id == 1 ? 0x94d252
													: 0xcf8c53;
		quad(pt(ax, 0, az), pt(bx, 0, bz), pt(bx, -.112f, bz), pt(ax, -.112f, az), light(lip, brightness));
		quad(pt(ax, -.112f, az), pt(bx, -.112f, bz), pt(bx, -.29f, bz), pt(ax, -.29f, az), light(0xcf8959, brightness));
		quad(pt(ax, -.29f, az), pt(bx, -.29f, bz), pt(bx, -.62f, bz), pt(ax, -.62f, az), light(0x926751, brightness));
		float wave = .075f + .035f * sinf(.07f * frame + cx + cz);
		quad(pt(ax, -.372f, az), pt(bx, -.372f, bz), pt(bx + dx * wave, -.372f, bz + dz * wave), pt(ax + dx * wave, -.372f, az + dz * wave), 0xc9f4e49d);
	} else {
		quad(pt(ax, .045f, az), pt(bx, .045f, bz), pt(bx, -.12f, bz), pt(ax, -.12f, az), light(0x844628, brightness));
		taper(cx, -.59f, cz, .066f, .066f, .79f, .058f, 0x825036);
		taper(cx, .172f, cz, .068f, .068f, .03f, .068f, 0xfce6ae);
	}
}
static void shore_edges(const Map *m, int x, int z, int id) {
	if (ground_kind[land(m, x - 1, z)] == 5) {
		shore(x, z, -1, 0, id);
	}
	if (ground_kind[land(m, x + 1, z)] == 5) {
		shore(x, z, 1, 0, id);
	}
	if (ground_kind[land(m, x, z - 1)] == 5) {
		shore(x, z, 0, -1, id);
	}
	if (ground_kind[land(m, x, z + 1)] == 5) {
		shore(x, z, 0, 1, id);
	}
}
static void tile(int id, int x, int z) {
	Mesh *m = meshes + id;
	float y = base_y(id);
	if (m->n) {
		if (cursor3d + m->n > vertexLimit) {
			return;
		}
		for (int i = m->start; i < m->start + m->n; i++) {
			WorldVertex v = stream[i];
			if (ruby_terrain && id < 6) {
				// Sample a continuous patch across neighboring painted cells.
				int period = id == 3 ? 2 : 4;
				v.u = (v.u + x % period) / period;
				v.v = (v.v + period - 1 - z % period) / period;
			}
			v.p.x += x;
			v.p.y += y;
			v.p.z += z;
			stream[cursor3d++] = v;
		}
	} else {
		textured(pt(x - .5f, y, z - .5f), pt(x + .5f, y, z - .5f), pt(x + .5f, y, z + .5f), pt(x - .5f, y, z + .5f), 1, 1, 0xffffffff);
	}
}
static void grass_blade(float x, float y, float z, float h, float w) {
	tri(pt(x - w, y, z), pt(x + .026f, y + h, z + .02f), pt(x + w, y, z), ink(0x619e3e));
	tri(pt(x, y, z - w), pt(x - .066f, y + h * .65f, z), pt(x, y, z + w), ink(0x97d44a));
}
static void sky(void) {
	int start = cursor3d;
	// Far silhouettes and a graded horizon remain behind the playable island.
	float far = 31, low = -.454f;
	Point prev = pt(camX - 45, low, camZ - 45);
	for (int i = 0; i <= 24; i++) {
		float angle = i * TAU / 24.f;
		Point p = pt(camX + far * sinf(angle), low, camZ + far * cosf(angle));
		if (i) {
			Point a = pt(prev.x, 15, prev.z), b = pt(p.x, 15, p.z);
			uint32_t deep = ink(0x65bff2), pale = ink(0xfff4ca);
			vertex(prev, 0, 0, pale);
			vertex(p, 0, 0, pale);
			vertex(a, 0, 0, deep);
			vertex(a, 0, 0, deep);
			vertex(p, 0, 0, pale);
			vertex(b, 0, 0, deep);
		}
		prev = p;
	}
	for (int i = 0; !ruby_terrain && i < 15; i++) {
		float angle = i * TAU / 15.f + .23f;
		float h = (i * 7 % 12) * .29f + 1.23f;
		float x = camX + 25.5f * sinf(angle), z = camZ + 25.5f * cosf(angle);
		if (view_depth(x, 0, z) < 5) {
			continue;
		}
		ring(x, -.52f, z, 5.7f, 5.7f, x + 1.3f, h * .57f, z, 3.4f, 3.1f, 0x82bcb5, 1.07f, 2);
		ring(x + 1.3f, h * .57f, z, 3.4f, 3.1f, x, h, z + .25f, 1.0f, .9f, 0x98c8b1, 1.07f, 2);
		disc(x, h, z + .25f, 1, .9f, ink(0xc8df8e));
		if (i % 3) {
			float xx = camX + 17 * sinf(angle), zz = camZ + 17 * cosf(angle);
			ring(xx, -.6f, zz, 3.6f, 3.2f, xx, 1.2f, zz, 1.7f, 1.8f, 0x55a191, 1.0f, 2);
			ring(xx, 1.2f, zz, 1.7f, 1.8f, xx - .23f, h * .49f + 1.03f, zz, .13f, .1f, 0x7cb868, 1, 2);
		}
		float h2 = 4.8f + (i * 13 % 7) * .51f;
		for (int j = -1; j <= 1; j++) {
			float u = x + cosf(angle) * j * 1.78f, v = z - sinf(angle) * j * 1.78f;
			float altitude = h2 + ((j == 0) ? .52f : 0);
			ring(u, altitude - .56f, v, 1.4f, .7f, u, altitude, v, 2.15f, 1.75f, 0xe9f6ff, 1.22f, 2);
			ring(u, altitude, v, 2.15f, 1.75f, u, altitude + (j == 0 ? 1.3f : .73f), v, .49f, .55f, 0xfffcfa, 1.32f, 2);
		}
	}
	sendBatch(start, &paper);
}
// Repeat the selected native ground sheet beyond the field or battle camera.
static void ruby_surface(int id, float cx, float cz, float y, int radius) {
	int start = cursor3d;
	transform(0, 0, 0, 0, 1);
	for (int z = -radius; z < radius; z++) {
		for (int x = -radius; x < radius; x++) {
			float px = cx + 4 * x, pz = cz + 4 * z;
			textured(pt(px, y, pz + 4), pt(px + 4, y, pz + 4), pt(px + 4, y, pz), pt(px, y, pz), 1, 1, 0xffffffff);
		}
	}
	sendBatch(start, meshes[id].tex);
}
static void ocean(void) {
	if (ruby_terrain) {
		ruby_surface(5, 4 * floorf(camX / 4), 4 * floorf(camZ / 4), -.417f, 8);
		return;
	}
	int start = cursor3d;
	// A continuous water surface extends beyond the finite map.
	float y = -.417f;
	for (int i = 0; i < 10; i++) {
		float k = TAU * i / 10.f, l = TAU * (i + 1) / 10.f;
		uint32_t deep = ink(0x539bca), lagoon = ink(0x25a8a9);
		vertex(pt(camX, y, camZ), 0, 0, lagoon);
		vertex(pt(camX + 29 * sinf(k), y, camZ + 29 * cosf(k)), 0, 0, deep);
		vertex(pt(camX + 29 * sinf(l), y, camZ + 29 * cosf(l)), 0, 0, deep);
	}
	for (int i = 0; i < 106; i++) {
		float x = floorf(camX) - 15 + (i * 13 % 31) + .015f * (i % 9), z = floorf(camZ) - 14 + (i * 113 % 29) + .012f * (i % 12);
		if (view_depth(x, 0, z) < 2) {
			continue;
		}
		float t = .19f + .14f * sinf(i * 7 + .047f * frame);
		quad(pt(x - t, y + .009f, z), pt(x, y + .009f, z - .022f), pt(x + t, y + .009f, z), pt(x, y + .009f, z + .022f), 0x8ff8ffbd);
	}
	sendBatch(start, &paper);
}
// Briefly cut away scenery between the camera and the player's head.
static bool obstructs(float x, float z, float radius, float height) {
	float px = mode == TITLE ? game.x : walk.x, pz = mode == TITLE ? game.y : walk.z;
	float front = (x - px) * camSin + (z - pz) * camRight;
	float side = (x - px) * camRight - (z - pz) * camSin;
	return front > .27f && front < camDist * camCos + radius && fabsf(side) < radius + .27f && height > camY + (front - radius) * camElev / camCos;
}
static const float propSize[] = { 0, 0, 0, 0, 0, 0, 0, 2.53f, 1.38f, 2.78f, .86f, .61f };
static const float propWidth[] = { 0, 0, 0, 0, 0, 0, 0, .65f, .26f, .93f, .2f, .24f };

static void draw_objects(const Map *m, int left, int right, int back, int front) {
	// Binary search for the first anchor whose footprint can reach the view.
	int first = 0, end = m->placement_count;
	unsigned start_row = max2(0, back - m->max_depth + 1);
	while (first < end) {
		int mid = (first + end) / 2;
		if ((m->placements[mid] >> 16) < start_row) {
			first = mid + 1;
		} else {
			end = mid;
		}
	}
	for (int i = first; i < m->placement_count; i++) {
		unsigned v = m->placements[i];
		int row = v >> 16, col = (v >> 8) & 255, local = v & 255;
		if (row > front) {
			break;
		}
		const ObjectBrush *brush = m->palette + local;
		int w = object_width(brush->descriptor), d = object_depth(brush->descriptor);
		if (col + w <= left || col > right || row + d <= back) {
			continue;
		}
		int id = model_slot[local];
		float x = col + (w - 1) * .5f, z = row + (d - 1) * .5f;
		float width = meshes[id].radius * brush->scale, height = meshes[id].height * brush->scale;
		// A visible arch can have an offscreen anchor. Keep its mesh in the
		// depth buffer so the lintel occludes only the parts behind it.
		if (extended_object(brush->descriptor) || (visible(x, z, fmaxf(width, height)) && !obstructs(x, z, width, height))) {
			place_mesh(id, x, height_at(m, x, z), z, 0, brush->scale);
		}
	}
}
static void bridge_piece(const Map *m, const Cell *c, int x, int z) {
	int dir = c->reserved >= 2 ? (c->reserved == 2 ? 1 : 0) : ramp_direction(m, x, z);
	if (dir < 0) {
		return;
	}
	int dx = face_dx[dir], dz = face_dz[dir];
	float low = c->reserved ? DECK_Y : surface(c->ground, 0, 0) + .01f;
	for (int k = 0; k < 4; k++) {
		float a = k * .25f, b = a + .246f;
		float ya = low + a * (DECK_Y - low), yb = low + b * (DECK_Y - low);
		float ax = x + (a - .5f) * dx, az = z + (a - .5f) * dz, bx = x + (b - .5f) * dx, bz = z + (b - .5f) * dz;
		quad(pt(ax - .49f * dz, ya, az + .49f * dx), pt(ax + .49f * dz, ya, az - .49f * dx), pt(bx + .49f * dz, yb, bz - .49f * dx), pt(bx - .49f * dz, yb, bz + .49f * dx), ink(k % 2 ? 0xd9985b : 0xf2c783));
	}
	for (int i = -1; i <= 1; i += 2) {
		float u = x + i * .46f * dz, v = z + i * .46f * dx;
		float y = (low + DECK_Y) * .5f;
		box(u, y - .14f, v, .076f, .54f, .076f, 0x724739);
		ring(u - dx * .50f, low + .34f, v - dz * .50f, .044f, .044f, u + dx * .50f, DECK_Y + .34f, v + dz * .50f, .044f, .044f, 0x895238, 1, 3);
	}
	if (c->reserved >= 2) {
		box(x, DECK_Y - .13f, z, dx ? 1 : .97f, .12f, dz ? 1 : .97f, 0x79533a);
	}
}
static void field_props(const Map *m) {
	for (int i = 0; i < areas[game.map].count; i++) {
		const Feature *f = active_objects + i;
		if (f->kind < 0 || f->kind == HIDDEN_ITEM) {
			continue;
		}
		float x = f->x, z = f->y;
		if (f->kind == FALLS) {
			for (int j = f->to; j <= f->y; j++) {
				if (!visible(x, j, 2)) {
					continue;
				}
				float h = height_at(m, x, j) + .035f;
				box(x, h, j, .95f, .04f, 1, 0x338fc3);
				for (int n = -1; n <= 1; n++) {
					float wave = (clock_ms % 900) / 900.f;
					disc(x + n * .285f, h + .06f, j + wave - .5f, .118f, .16f, ink(0xaceaf6));
				}
			}
			continue;
		}
		if (!visible(x, z, 2)) {
			continue;
		}
		float y = height_at(m, x, z);
		if (f->kind == TREE) {
			taper(x, y, z, .12f, .12f, .55f, .10f, 0x8a5737);
			puff(x, y + .66f, z, .42f, .5f, .42f, 0x64ad52, 2);
			puff(x, y + .98f, z, .28f, .33f, .28f, 0xa6d764, 2);
		} else if (f->kind == ROUGH_GROUND) {
			for (int i = -1; i <= 1; i++) {
				for (int j = -1; j <= 1; j++) {
					float h = .09f + .036f * ((i + j + 3) % 3);
					puff(x + .32f * i, y + .035f, z + .32f * j, .18f, h, .17f, i == j ? 0xab8055 : 0x886753, 1);
				}
			}
		} else if (f->kind == ROCK || f->kind == BOULDER || f->kind == JET_ROCK) {
			bool large = f->kind == BOULDER;
			puff(x, y + .23f, z, .44f, large ? .56f : .30f, .42f, large ? 0x797586 : 0xb98a65, 2);
			if (!large) {
				puff(x - .18f, y + .42f, z, .17f, .22f, .18f, 0xe0b581, 2);
			}
		} else {
			disc(x, y + .04f, z, .49f, .49f, ink(0x205686));
			for (int j = 0; j < 3; j++) {
				disc(x + .2f * sinf(frame * .05f + j * 2), y + .06f, z + .2f * cosf(frame * .05f + j * 2), .06f, .06f, ink(0x95e5eb));
			}
		}
	}
}
static void scenery(const Map *m) {
	enum { RADIUS = 21,
		SIDE = RADIUS * 2 + 1 };
	int left = max2(0, (int)camX - RADIUS), right = min2(m->w - 1, (int)camX + RADIUS);
	int back = max2(0, (int)camZ - RADIUS), front = min2(m->h - 1, (int)camZ + RADIUS);
	// Group tiles by material. Simple floor meshes are batched, larger meshes
	// are instanced from immutable vertex memory, so UVs and relief survive.
	int start = cursor3d;
	if (!(m->flags & INDOORS)) {
		sky();
		ocean();
	}
	// Bucket visible cells once per frame, independent of palette size.
	// A one-based link fits in 16 bits for the entire camera window.
	static uint16_t next[SIDE * SIDE];
	uint16_t heads[256] = { 0 };
	for (int z = front; z >= back; z--) {
		for (int x = right; x >= left; x--) {
			if (visible(x, z, 1.5f)) {
				int id = land(m, x, z);
				int offset = (z - back) * SIDE + x - left;
				next[offset] = heads[id];
				heads[id] = offset + 1;
			}
		}
	}
	for (int id = 1; id <= art_count; id++) {
		if (!heads[id]) {
			continue;
		}
		start = cursor3d;
		Mesh *mesh = meshes + id;
		for (int link = heads[id]; link; link = next[link - 1]) {
			int x = left + (link - 1) % SIDE, z = back + (link - 1) / SIDE;
			if (mesh->n <= 48) {
				tile(id, x, z);
			} else {
				place_mesh(id, x, base_y(id), z, 0, 1);
			}
		}
		transform(0, 0, 0, 0, 1);
		sendBatch(start, mesh->tex);
	}
	if (ruby_terrain) {
		start = cursor3d;
		for (int z = back; z <= front; z++) {
			for (int x = left; x <= right; x++) {
				int id = land(m, x, z);
				if (ground_kind[id] != 5 && visible(x, z, 1.5f)) {
					shore_edges(m, x, z, id);
				}
			}
		}
		sendBatch(start, meshes[8].tex);
	}
	start = cursor3d;
	for (int z = back; z <= front; z++) {
		for (int x = left; x <= right; x++) {
			const Cell *c = cell(m, x, z);
			if (!visible(x, z, 2.9f)) {
				continue;
			}
			int id = c->ground;
			bridge_piece(m, c, x, z);
			int ord = (x * 731 + z * 73 + x * z * 11) % 19;
			if (!ruby_terrain && ground_kind[id] != 5) {
				shore_edges(m, x, z, id);
			} else if (ground_kind[id] == 5) {
				float wave = .12f * sinf(frame * .058f + ord), px = x + ord * .031f - .27f + wave, pz = z + ord * .04f - .34f;
				float w = .16f + wave;
				quad(pt(px - w, -.37f, pz), pt(px, -.37f, pz - .031f), pt(px + w, -.37f, pz), pt(px, -.37f, pz + .024f), 0xabe4eed3);
			}
			int prop = c->detail;
			if (prop == 12) {
				float y = surface(id, 0, 0);
				for (int k = 0; k < 3; k++) {
					puff(x + .18f * k - .2f, y + .015f, z + .15f * (k % 2), .18f, .036f, .09f, 0xd9ac66, 1);
				}
				continue;
			}
			if (rail(prop) || slope(prop)) {
				track_shape(prop, x, surface(id, 0, 0), z);
			} else if (prop) {
				if (obstructs(x, z, propWidth[prop], propSize[prop])) {
					continue;
				}
				float y = surface(id, 0, 0);
				if (prop != 11) {
					shadow(x, y, z, prop == 7 ? .66f : prop == 9 ? .81f
									: prop == 10				 ? .25f
																 : .28f);
				}
				if (!art[prop].custom) {
					detail_shape(prop, x, y, z);
				}
			} else if (!ruby_terrain && id == 1 && ord % 4 == 0) {
				grass_blade(x + .16f, .001f, z - .25f, .13f, .06f);
				grass_blade(x + .26f, .001f, z - .22f, .085f, .04f);
			}
		}
	}
	sendBatch(start, &paper);

	for (int id = 7; id <= 11; id++) {
		if (!art[id].custom) {
			continue;
		}
		for (int z = back; z <= front; z++) {
			for (int x = left; x <= right; x++) {
				const Cell *c = cell(m, x, z);
				if (c->detail != id || !visible(x, z, propSize[id]) || obstructs(x, z, propWidth[id], propSize[id])) {
					continue;
				}
				float size = propSize[id];
				if (ruby_terrain) {
					if (id == 9) {
						size = 1.f;
					}
					if (id == 11) {
						size = 1.12f;
					}
				}
				place_mesh(id, x, surface(c->ground, 0, 0) + (ruby_terrain && id == 10 ? .004f : 0), z, 0, size);
			}
		}
	}
	draw_objects(m, left, right, back, front);
	transform(0, 0, 0, 0, 1);
}
static void event_shapes(const Map *m, float player_x, float player_z) {
	int start = cursor3d;
	field_props(m);
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		float advance = (j == alert_event && (mode == APPROACH || mode == MESSAGE)) ? approach_offset() : 0;
		float x = v->x + v->sx * advance, z = v->y + v->sy * advance;
		if (j == alert_event && mode == APPROACH && advance == 0) {
			float h = height_at(m, x, z, event_layer(v) == 2 || (event_layer(v) == 3 && travel == 4)) + 1.82f;
			taper(x, h + .13f, z, .036f, .036f, .34f, .09f, 0xff5538);
			puff(x, h, z, .067f, .067f, .067f, 0xff5538, 2);
		}
		if (!visible(x, z, 1.8f)) {
			continue;
		}
		float y = height_at(m, x, z, event_layer(v) == 2 || (event_layer(v) == 3 && travel == 4));
		if (v->kind == WARP) {
			taper(x, y, z, .438f, .438f, .052f, .43f, 0x305672);
			disc(x, y + .06f, z, .374f, .374f, ink(0x66efd2));
			disc(x, y + .063f, z, .277f, .277f, ink(0x215972));
			float k = y + .3f + .048f * sinf(frame * .08f);
			ring(x, k - .16f, z, 0, 0, x, k, z, .103f, .103f, 0x45e7d8, .99f, 2);
			ring(x, k, z, .103f, .103f, x, k + .16f, z, 0, 0, 0xb0ffff, 1.12f, 2);
		} else if (v->kind == PICKUP) {
			if (!picked(j) && !hidden_pickup(v)) {
				shadow(x, y, z, .31f);
				box(x, y, z, .36f, .32f, .34f, 0xff9f31);
				box(x, y + .26f, z, .41f, .08f, .39f, 0xffd864);
				box(x, y, z, .071f, .35f, .405f, 0xffffff);
				box(x, y, z, .42f, .352f, .07f, 0xfffbeb);
				puff(x, y + .372f, z, .113f, .067f, .042f, 0xee5449, 2);
			}
		} else {
			shadow(x, y, z, .354f);
		}
	}
	if (travel != 4) {
		shadow(player_x, height_at(m, player_x, player_z), player_z, .371f);
	}
	sendBatch(start, &paper);
	for (int j = 0; j < m->n; j++) {
		const Event *v = m->events + j;
		if (v->kind == WARP || v->kind == PICKUP || (j != alert_event && !visible(v->x, v->y, 1.74f))) {
			continue;
		}
		int style = v->kind == HEAL ? 3 : (v->kind == TALK ? 1 : 2);
		bool speaking = mode == MESSAGE && j == speaker_event;
		bool alert = j == alert_event && (mode == APPROACH || speaking);
		float offset = alert ? approach_offset() : 0;
		float x = v->x + offset * v->sx, z = v->y + offset * v->sy;
		float yaw = speaking || alert ? atan2f(player_x - x, player_z - z) : (v->sx || v->sy ? atan2f(v->sx, v->sy) : 0);
		if (!speaking && !alert && obstructs(x, z, .24f, 1.45f)) {
			continue;
		}
		float phase = alert && mode == APPROACH && offset > 0 ? sinf(offset * 3.14159265f) + .0001f : 0;
		draw_person(v->art, style, x, height_at(m, x, z, event_layer(v) == 2 || (event_layer(v) == 3 && travel == 4)), z, yaw, phase, fabsf(phase), speaking);
	}
}
// Two crossed strips keep a thin rod or line visible as the camera turns.
static void strand(Point a, Point b, float w, uint32_t color) {
	quad(pt(a.x - w, a.y, a.z), pt(a.x + w, a.y, a.z), pt(b.x + w, b.y, b.z), pt(b.x - w, b.y, b.z), ink(color));
	quad(pt(a.x, a.y - w, a.z - w), pt(a.x, a.y + w, a.z + w), pt(b.x, b.y + w, b.z + w), pt(b.x, b.y - w, b.z - w), ink(color));
}
static float cast_fraction(void) {
	return fishing.bite ? 1.f : fminf(1.f, (float)fishing_ticks() / float(CAST_TICKS));
}
static float rod_lift(void) {
	if (fishing.bite) {
		return -.13f - .06f * sinf(fishing_ticks() * .74f);
	}
	float t = cast_fraction();
	return .32f * sinf(t * 3.14159265f) + .018f * sinf(fishing_ticks() * .23f);
}
static void fishing_gear(const Map *m, float x, float height, float z) {
	// Work in the player's local coordinates, ending at the center of the
	// water tile even when the Circle Pad stopped partway across the bank.
	float dx = face_dx[face], dz = face_dz[face];
	float gx = game.x + dx * fishing.distance, gz = game.y + dz * fishing.distance;
	float tx = (gx - x) * dz - (gz - z) * dx, tz = (gx - x) * dx + (gz - z) * dz;
	float water = height_at(m, gx, gz) - height;
	float t = cast_fraction(), lift = rod_lift();
	float flex = fishing.bite ? .20f : .07f;
	float angle = .57f + lift * 2.f + (1 - t) * .48f;
	float arc = fminf(1.20f, tz * .77f);
	float forward = arc * cosf(angle), up = arc * sinf(angle);
	Point grip = pt(.22f, .66f + lift * .35f, .31f);
	const TrainerMotion *rig = motions + field_player();
	const int slot = field_clip(rig, true, false);
	const TrainerClip *clip = rig->slot + slot;
	if (clip->grip || clip->grip_at) {
		grip = rod_grip(clip, fishing_sample(slot, clip->samples));
	}
	Point last = grip;
	int start = cursor3d;
	strand(pt(grip.x, grip.y - .12f, grip.z - .16f), grip, .04f, 0x41364c);
	puff(grip.x, grip.y - .07f, grip.z + .03f, .068f, .068f, .06f, 0xffae36, 2);
	for (int i = 1; i <= 6; ++i) {
		float f = i / 6.f;
		Point next = pt(grip.x, grip.y + up * f - flex * f * f, grip.z + forward * f);
		strand(last, next, .035f - .020f * f, i % 3 ? 0x294353 : 0xff9825);
		last = next;
	}
	Point tip = last;
	float h = water + .084f + .028f * sinf(fishing_ticks() * .32f);
	if (fishing.bite) {
		h -= .11f + .06f * sinf(fishing_ticks() * .78f);
	}
	float flight = fmaxf(0, (t - .35f) / .65f);
	Point bob = pt(tip.x + flight * (tx - tip.x), tip.y + (h - tip.y) * flight * flight, tip.z + flight * (tz - tip.z));
	for (int i = 1; i <= 6; ++i) {
		float f = i / 6.f;
		Point next = pt(tip.x + (bob.x - tip.x) * f, tip.y + (bob.y - tip.y) * f - .24f * f * (1.f - f), tip.z + (bob.z - tip.z) * f);
		strand(last, next, .012f, 0xfff4ba);
		last = next;
	}
	puff(bob.x, bob.y, bob.z, .117f, .11f, .117f, 0xfff6d8, 2);
	taper(bob.x, bob.y, bob.z, .116f, .116f, .095f, .062f, 0xfa4539);
	taper(bob.x, bob.y + .09f, bob.z, .029f, .029f, .109f, .024f, 0xffbc3b);
	if (t >= 1) {
		float wave = (fishing_ticks() % 19) / 19.f;
		float r = .17f + .33f * wave;
		ring(tx, water + .013f, tz, r, r, tx, water + .013f, tz, r + .035f, r + .035f, 0xc0faff, 1, 1);
		if (fishing.bite) {
			for (int i = 0; i < SIDES; i += 2) {
				float u = fmodf(wave + i * .24f, 1.f);
				float spread = .12f + .36f * u;
				puff(tx + spread * circleX[i], water + 1.6f * u * (1 - u), tz + spread * circleZ[i], .042f, .076f, .042f, 0xd3ffff, 3);
			}
		}
	}
	transform(x, height, z, walk.heading, 1);
	sendBatch(start, &paper);
}
static void draw_ride(const RideProfile &profile, float x, float y, float z, float angle, bool moving, bool fast, bool action) {
	int id = profile.art;
	const TrainerMotion &rig = motions[id];
	int slot = 1;
	if (moving && rig.slot[2].samples) {
		slot = 2;
	}
	if (fast && rig.slot[3].samples) {
		slot = 3;
	}
	if (action && rig.slot[4].samples) {
		slot = 4;
	}
	int count = rig.slot[slot].samples;
	float size = profile.size * .001f;
	if (count > 1) {
		float sample = (float)(motion_clock % ((uint64_t)(count - 1) * SYSCLOCK_ARM11)) / SYSCLOCK_ARM11;
		if (draw_skinned(id, slot, sample, x, y, z, angle, size)) {
			return;
		}
	}
	place_mesh(id, x, y, z, angle, size);
}
// One normalized time also supports a rider and mount baked at different
// sample densities. Clamp at the last pose instead of looping in midair.
static float glide_sample(int id, int slot, float t) {
	return t * max2(0, motions[id].slot[slot].samples - 1);
}
static void world_view(void) {
	const Map *m = maps + game.map;
	float x = mode == TITLE ? game.x : walk.x, z = mode == TITLE ? game.y : walk.z;
	float height = height_at(m, x, z);
	if (walk.crossing) {
		float t = (float)(stepTicks - step) / stepTicks;
		float from = height_at(m, walk.start_x, walk.start_z);
		float to = height_at(m, game.x + walk.dx, game.y + walk.dz);
		height = from + t * (to - from);
	}
	bool flight = mode == GLIDE && (glide.slot == 4 || glide.rider);
	float t = mode == GLIDE ? glide.fraction(clock_ms) : 0;
	if (flight) {
		// Follow the flight arc in camera space without rotating the field
		// controls. Both skins use this origin even during a bank.
		float along = (t - .5f) * 6.f;
		float arc = sinf(t * TAU * .5f);
		x += along * cosf(orbit);
		z -= along * sinf(orbit);
		height += 1.58f + 2.45f * arc;
		pose(x, height + .12f, z, orbit, .44f + .14f * arc, 10.4f, 3.28f);
	} else if (mode == TITLE) {
		pose(x, height + .77f, z, .24f + sinf(frame * .009f) * .48f, .563f, 7.27f, 2.14f);
	} else {
		float pitch = walk.view.pitch * (TAU / 360.f);
		float offset = walk.view.shift / 18.f;
		float back = offset * sinf(pitch);
		float pan = mode == FISHING ? cast_fraction() * fishing.distance * .38f : 0;
		pose(walk.focus_x + pan * face_dx[face] - back * sinf(orbit), height + offset * cosf(pitch), walk.focus_z + pan * face_dz[face] - back * cosf(orbit),
				orbit, pitch, walk.view.distance / 18.f, 3.73205081f);
	}
	// Reserve geometry for the lead and interface even on saturated maps.
	int rider = flight ? glide.rider : field_player();
	int reserve = motions[rider].bones ? max2(12500, meshes[rider].n + 6) : 12500;
	int mount_art = rides[mode == GLIDE ? CHARIZARD : pager.active].art;
	if (mount_art && motions[mount_art].bones) {
		reserve += meshes[mount_art].n;
	}
	if (travel) {
		reserve += 2400;
	}
	if (mode == FISHING) {
		reserve += 2300;
	}
	vertexLimit = CAPACITY - reserve - 11500;
	scenery(m);
	vertexLimit = CAPACITY - reserve;
	event_shapes(m, x, z);
	if (search.active && search.timer.visible()) {
		// An NPC draw leaves its local transform bound. The marker uses map coordinates.
		transform(0, 0, 0, 0, 1);
		int start = cursor3d;
		float tx = search.x, tz = search.y, h = height_at(m, tx, tz) + .94f + .08f * sinf(frame * .13f);
		disc(tx, h - .4f, tz, .44f, .44f, ink(0xffc54f));
		taper(tx, h, tz, .03f, .03f, .32f, .15f, 0xffb739);
		puff(tx, h + .46f, tz, .12f, .12f, .12f, 0xffed98, 2);
		sendBatch(start, &paper);
	}
	vertexLimit = CAPACITY - 6;
	if (flight) {
		const RideProfile &profile = rides[CHARIZARD];
		float angle = orbit + 1.26f + .92f * t * t * (3.f - 2.f * t);
		float offset = profile.forward * .001f;
		float mx = x + sinf(angle) * offset, mz = z + cosf(angle) * offset;
		float my = height + profile.lift * .001f, size = profile.size * .001f;
		if (!glide.slot || !draw_skinned(mount_art, glide.slot, glide_sample(mount_art, glide.slot, t), mx, my, mz, angle, size)) {
			place_mesh(mount_art, mx, my, mz, angle, size);
		}
		if (rider) {
			draw_skinned(rider, GLIDE_RIDER, glide_sample(rider, GLIDE_RIDER, t), x, height + profile.seat * .001f, z, angle, TRAINER_SCALE);
		}
		return;
	}
	if (mode == GLIDE) {
		float rise = t * t * (3.f - 2.f * t);
		float along = (t - .28f) * 4.f;
		draw_ride(rides[CHARIZARD], x + along * cosf(orbit), height + .1f + rise * 4.f, z - along * sinf(orbit), orbit + 1.97f, true, false, false);
		return;
	}
	if (riding()) {
		const RideProfile &profile = rides[pager.active];
		bool water = water_ride(pager.active);
		if (walk.crossing) {
			height += .36f * sinf((float)step * TAU * .5f / stepTicks);
		}
		if (water) {
			int start = cursor3d;
			Mount wake = generic_mount;
			wake.art = profile.art;
			surf_board(&wake);
			transform(x, height, z, walk.heading, 1);
			sendBatch(start, &paper);
			height += .03f * sinf(clock_ms * .004f);
		}
		if (profile.art) {
			if (!water && walk.moving) {
				height += .035f * fabsf(sinf(walk.cycle * TAU));
			}
			bool fast = pager.action && (pager.active == TAUROS || pager.active == SHARPEDO);
			float shift = profile.forward * .001f;
			draw_ride(profile, x + sinf(walk.heading) * shift, height + profile.lift * .001f, z + cosf(walk.heading) * shift, walk.heading, walk.moving, walk.moving && fast, pager.action || mode == FISHING);
			if (profile.paired) {
				if (mode == FISHING) {
					fishing_gear(m, x, height + profile.seat * .001f, z);
				}
				return;
			}
			height += profile.seat * .001f;
		} else if (water) {
			height += .16f;
		}
	} else if (travel == 4) {
		if (walk.crossing) {
			height += .36f * sinf((float)step * TAU * .5f / stepTicks);
		}
		int start = cursor3d;
		const Mount *mount = mount_for(surf_rider);
		surf_board(mount);
		transform(x, height, z, walk.heading, 1);
		sendBatch(start, &paper);
		if (mount->art) {
			place_mesh(mount->art, x, height - .08f, z, walk.heading, mount->size * .001f);
		}
		height += mount->seat * .001f;
	} else if (travel == 3) {
		int start = cursor3d;
		bicycle();
		if (!player) {
			traveler(0, 0, 0);
		}
		bike_transform(x, height, z, walk.heading, 1, 0);
		sendBatch(start, &paper);
		if (!player) {
			return;
		}
	}
	if (mode == FISHING) {
		fishing_gear(m, x, height, z);
	}
	float stride = !riding() && !travel && walk.moving ? sinf(walk.cycle * TAU * .5f) : 0;
	draw_person(rider, 0, x, height, z, walk.heading, stride, fabsf(stride), false);
}

static float unit(float t) {
	return fmaxf(0.f, fminf(1.f, t));
}
#include "battle_motion.h"
// Creatures without assigned art have a small procedural model of their own.
static void companion(int index, BattlePose pose, float x, float y, float z, float angle, float size) {
	int id = species[index].art;
	if (id) {
		if (pose.slot && draw_skinned(id, pose.slot, pose.sample, x, y, z, angle, size)) {
			return;
		}
		place_mesh(id, x, y, z, angle, size);
		return;
	}
	int start = cursor3d;
	bool mega = false;
	if (arena_active) {
		for (int k = 0; k < LANES; k++) {
			if (unit_at(k)->p.id == index && unit_at(k)->base != index && unit_at(k)->index >= 0 && !unit_at(k)->transformed) {
				mega = true;
			}
		}
	}
	uint32_t body = mega ? 0xad8dff : index % 2 ? 0x52d19d
												: 0x68aff2;
	uint32_t tip = mega ? 0x7549cc : index % 2 ? 0x199777
											   : 0x316baf;
	puff(0, .39f, 0, .435f, .354f, .37f, body, 1);
	puff(0, .33f, .21f, .346f, .252f, .19f, 0xfff3cb, 1);
	puff(0, .21f, -.39f, .16f, .16f, .18f, tip, 1);
	for (int k = -1; k <= 1; k += 2) {
		float side = k;
		if (mega) {
			ring(side * .22f, .38f, -.15f, .125f, .08f, side * .57f, .78f, -.25f, 0, 0, 0xffd677, 1, 1);
			ring(side * .14f, .64f, -.15f, .094f, .075f, side * .18f, 1.12f, -.2f, 0, 0, 0x72ffe0, 1, 1);
		}
		puff(side * .28f, .082f, .079f, .13f, .081f, .19f, tip, 1);
		ring(side * .215f, .58f, 0, .087f, .06f, side * .29f, .812f, -.04f, .124f, .089f, body, 1, 1);
		ring(side * .29f, .812f, -.04f, .124f, .089f, side * .337f, 1, -.082f, 0, 0, tip, 1, 1);
		puff(side * .153f, .443f, .341f, .039f, .069f, .026f, 0x18273b, 1);
		puff(side * .155f, .477f, .359f, .014f, .02f, .012f, 0xfff8e4, 2);
		puff(side * .252f, .368f, .288f, .055f, .029f, .027f, 0xf88f82, 1);
	}
	puff(0, .346f, .399f, .044f, .02f, .019f, 0x794a46, 2);
	transform(x, y, z, angle, size);
	sendBatch(start, &paper);
}
// Ballistic throw, a short bounce and one rock per visible shake. Effects
// live in world space so a moving camera uses the same depth as the actors.
static void burst(float x, float y, float z, float t, uint32_t color, float size) {
	if (t <= 0 || t >= 1) {
		return;
	}
	for (int k = 0; k < 10; k++) {
		float a = TAU * k / 10, r = size * (.16f + t * .78f), w = sqrtf(size) * .092f * (1 - t);
		puff(x + cosf(a) * r, y + sinf(a) * r + size * t * (1 - t), z + size * .16f * sinf(2 * a), w, 1.5f * w, w, k & 1 ? color : 0xfffbd2, 2);
	}
}
static void sparks(float x, float y, float z, float t, uint32_t color) {
	burst(x, y, z, t, color, 1.f);
}
static void capsule(float x, float z) {
	static const uint32_t shells[] = { 0x0cafae, 0x3197f2, 0x37466b, 0x2ce6bd, 0x70cdff, 0x9bca47, 0xff8454, 0xf6f4e7, 0x3f81cf, 0x7451b9, 0xb04398, 0xf997ad };
	float t = phase == REGISTER ? 2700.f : (float)(clock_ms - beat_start);
	float u = unit(t / 490);
	float cx = -.5f + u * (x + .5f), cz = 1.74f + u * (z - 1.74f);
	float y = 1.47f - .36f * u + 4.f * 1.36f * u * (1.f - u);
	if (t >= 490) {
		float fall = unit((t - 620) / 280), bounce = unit((t - 900) / 200);
		y = 1.11f - .8f * fall * fall + .18f * 4.f * bounce * (1.f - bounce);
	}
	float rock = (t - 1040) / 440;
	if (rock > 0 && rock < attempt.shakes) {
		float arc = rock - floorf(rock);
		cx += .18f * sinf(arc * TAU);
		y += .045f * fabsf(sinf(arc * TAU));
	}
	if (attempt.critical && t < 490) {
		cx += .085f * sinf(3 * TAU * u);
	}
	uint32_t light_color = phase == REGISTER ? 0x67fdb5 : 0xffcd59;
	shadow(cx, .019f, cz, .32f);
	puff(cx, y, cz, .309f, .307f, .309f, 0xeaf4f3, 1);
	puff(cx, y + .085f, cz, .296f, .233f, .296f, shells[items[attempt.item].param], 1);
	taper(cx, y - .045f, cz, .316f, .316f, .085f, .316f, 0x18243f);
	puff(cx - .085f, y, cz + .29f, .108f, .108f, .064f, 0x152447, 1);
	puff(cx - .092f, y, cz + .335f, .071f, .071f, .047f, light_color, 1);
	sparks(x, 1.1f, z, unit((t - 467) / 315), 0x8cfff0);
	if (phase == REGISTER) {
		sparks(x, .54f, z, unit(progress() * 2.6f), 0xffc650);
	}
}
// The importer normalizes the longest axis. A long tail can make the
// mesh much shorter than its selected battle size. Aim from the actual pose.
static float model_height(int species_id, float size) {
	int id = species[species_id].art;
	return size * (id ? meshes[id].height : 1.f);
}
static Point contact_point(int species_id, float size, float x, float y, float z, float angle) {
	const Mesh *m = meshes + species[species_id].art;
	float c = size * cosf(angle), s = size * sinf(angle);
	x += c * m->center_x + s * m->center_z;
	z += c * m->center_z - s * m->center_x;
	return pt(x, y + .52f * model_height(species_id, size), z);
}
// Submit transparent bursts after opaque actors. Project art is selected
// by damage category. Every target of a spread move gets its own center.
static struct {
	Point center;
	float radius;
	uint32_t color;
} impacts[LANES];
static int num_impacts;

static void draw_impacts(void) {
	if (!num_impacts) {
		return;
	}
	int id = impact_art[last_category], start = cursor3d;
	transform(0, 0, 0, 0, 1);
	for (int i = 0; i < num_impacts; i++) {
		Point center = impacts[i].center;
		float r = impacts[i].radius / max2(art[id].w, art[id].h);
		float w = r * art[id].w, h = r * art[id].h;
		Point v[4];
		for (int j = 0; j < 4; j++) {
			float x = j == 1 || j == 2 ? w : -w, y = j < 2 ? -h : h;
			v[j] = pt(center.x + camRight * x - camSin * camElev * y, center.y + camCos * y, center.z - camSin * x - camRight * camElev * y);
		}
		textured(v[0], v[1], v[2], v[3], 1, 1, impacts[i].color);
	}
	C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_COLOR);
	sendBatch(start, meshes[id].tex);
	C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
}

static void impact(float a, Point from, Point to, float height) {
	if (a <= 0 || a >= 1) {
		return;
	}
	static const uint32_t palette[] = { 0xfff3bb, 0xff7d49, 0x55bdff, 0xffda36, 0x95ee59, 0xbfedff, 0xff804c, 0xd790ff, 0xf6be76, 0xb9cbff, 0xf68bbb, 0xd3f65a, 0xc5b98a, 0xb38efa, 0x8886ff, 0xa48095, 0xd2e1eb, 0xffaddc };
	uint32_t c = (unsigned)last_type < 18 ? palette[last_type] : 0xffe0a0;
	float size = fminf(1.1f, fmaxf(.48f, height));
	if (last_category == 1 && a < .52f) {
		for (int i = 0; i < 6; i++) {
			float u = unit(a / .52f - i * .052f), w = (.195f - i * .024f) * sqrtf(size);
			float x = from.x + u * (to.x - from.x), z = from.z + u * (to.z - from.z);
			float y = from.y + u * (to.y - from.y) + .26f * sinf(u * TAU * .5f);
			puff(x, y, z, w, w, w, i == 0 ? 0xfffbd4 : c, 2);
		}
	}
	float t = unit((a - .44f) / .55f);
	if (last_category < 2 && impact_art[last_category]) {
		if (t > 0 && t < 1 && num_impacts < LANES) {
			float front = .32f * size;
			impacts[num_impacts].center = pt(to.x + front * camSin * camCos, to.y + front * camElev, to.z + front * camRight * camCos);
			impacts[num_impacts].radius = (.28f + .7f * t) * size;
			impacts[num_impacts].color = (ink(c) & 0xffffffu) | ((uint32_t)(255 * (1 - t * t)) << 24);
			num_impacts++;
		}
	} else {
		burst(to.x, to.y, to.z + .22f * size, t, c, size);
	}
}
#include "arena_scene.h"
static void drop_partners(void) {
	for (int i = 0; i < LANES; i++) {
		int id = previous[i];
		if (id) {
			release_mesh(id);
			motions[id].weights = NULL;
			previous[i] = 0;
		}
	}
	partners_ready = false;
}
// Reserve the immutable field geometry. Reuse the next range until the
// combatants change or a field frame uses that range for scenery.
static bool prepare_partners(bool group, int near_id, int far_id) {
	static int end;
	static Influence *weights;
	int ids[LANES] = { 0 };
	if (group) {
		for (int k = 0; k < LANES; k++) {
			const Unit *u = unit_at(k);
			if (u->index >= 0) {
				ids[k] = species[u->p.id].art;
			}
		}
	} else {
		ids[0] = species[near_id].art;
		ids[1] = species[far_id].art;
	}
	for (int i = 0; i < LANES; i++) {
		for (int j = 0; j < i; j++) {
			if (ids[i] == ids[j]) {
				ids[i] = 0;
			}
		}
	}
	if (partners_ready && !memcmp(ids, previous, sizeof ids)) {
		cursor3d = end;
		return true;
	}
	drop_partners();
	if (!weights) {
		weights = static_cast<Influence *>(malloc(LANES * 3 * 8192 * sizeof(Influence)));
		if (!weights) {
			return false;
		}
	}
	unsigned used = 0;
	for (int i = 0; i < LANES; i++) {
		int id = ids[i];
		if (!id) {
			continue;
		}
		if (id <= art_count || !load_art(id) || !prepare_mesh(id, NULL)) {
			return false;
		}
		TrainerMotion *rig = motions + id;
		if (!rig->bones) {
			continue;
		}
		int n = 3 * art[id].count;
		if (!stream_read(partner_data[id].weights, weights + used, n * sizeof(Influence)) || !valid_weights(weights + used, n, rig->bones)) {
			return false;
		}
		rig->weights = weights + used;
		used += n;
	}
	memcpy(previous, ids, sizeof ids);
	end = cursor3d;
	partners_ready = true;
	return true;
}

// Reuse the field materials on the existing battle stage. Do not put
// props between the orbiting camera and either side of the battle.
static void ruby_stage(int scene, bool water) {
	static const int ground[] = { 1, 3, 4, 4, 4 };
	int id = water ? 5 : ground[scene];
	ruby_surface(id, 0, 0, 0, 6);
	float center = view_depth(0, 0, 0);
	for (int k = 0; k < 26; k++) {
		float angle = k * TAU / 26;
		float x = cosf(angle) * 6.4f, z = -sinf(angle) * 6.4f;
		if (view_depth(x, 0, z) < center + 1 || !visible(x, z, 3)) {
			continue;
		}
		if (scene == 3) {
			place_mesh(9, x, 0, z, angle - TAU * .25f, 1.58f);
		} else if (scene != 0) {
			place_mesh(8, x, water ? -.72f : 0, z, angle, 1.45f + (k % 3) * .32f);
		} else {
			place_mesh(7, x, 0, z, angle, 3.8f + (k % 3) * .51f);
			if (k % 4 == 0) {
				place_mesh(8, x * .78f, 0, z * .78f, angle, 1.42f);
			} else {
				place_mesh(11, x * .78f, 0, z * .78f, angle, 1.75f);
			}
			if (k % 3 == 1) {
				place_mesh(10, x * .64f, .006f, z * .64f, angle, 1.18f);
			}
		}
	}
	transform(0, 0, 0, 0, 1);
}
static void duel_scene(void) {
	num_impacts = 0;
	float t = (clock_ms % 110000u) * (TAU / 1100.f);
	float u = progress(), strike = 0;
	if (phase == ACT && move_hits) {
		float fraction = unit(u * 1.32f) * move_hits;
		strike = fraction - floorf(fraction);
	}
	float lunge = (last_category == 1 ? .30f : 1.f) * sinf(TAU * .5f * unit(strike * 1.5f));
	float a = activeSide ? 0 : lunge, b = activeSide ? lunge : 0;
	float player_yaw = 3.14f + .09f * sinf(t * .7f), foe_yaw = .12f * cosf(t * .8f);
	// The close-up for a throw follows the acting partner, including any
	// temporary form. The roster retains its original species until battle ends.
	const Partner *thrower = arena_active && fight.actor >= 0 && fight.actor < FOES ? &unit_at(fight.actor)->p : &lead;
	bool show_group = arena_active && !arrival_samples && phase != THROW && phase != REGISTER && phase != BREAK_OUT;
	if (last_art > art_count && !prepare_partners(show_group, thrower->id, enemy.id)) {
		stream_error = true;
		return;
	}
	BattlePose near_pose = { 0 }, far_pose = { 0 };
	if (!show_group && !arrival_samples) {
		near_pose = duel_motion(thrower, 0, u);
		far_pose = duel_motion(&enemy, 1, u);
		if (near_pose.slot) {
			player_yaw = 3.14f;
		}
		if (far_pose.slot) {
			foe_yaw = 0;
		}
	}
	float px = 0, pz = 2.f - .78f * a, fx = 0, fz = -2.2f + .96f * b;
	float py = .042f + (near_pose.slot ? 0 : .052f * fabsf(sinf(t))) + (near_pose.attack ? 0 : .18f * a);
	float fy = .043f + (far_pose.slot ? 0 : .063f * fabsf(cosf(t))) + (far_pose.attack ? 0 : .2f * b);
	float ally = 1.f, foe = 1.f, zoom = 0;
	if (phase == ARRIVE_FOE && !arrival_samples) {
		ally = 0;
		foe = unit(u * 3);
	}
	if (phase == ARRIVE_NEXT || phase == BREAK_OUT) {
		foe = unit(u * 3);
	}
	if (phase == ARRIVE_PLAYER || phase == SWITCH_IN) {
		ally = unit(u * 3);
	}
	if (phase == FAINT) {
		if (!thrower->hp) {
			ally = faint_scale(near_pose, u, 1.65f);
		}
		if (!enemy.hp) {
			foe = faint_scale(far_pose, u, 1.65f);
		}
	} else if (phase != ACT && phase != RESIDUAL) {
		if (!thrower->hp) {
			ally = 0;
		}
		if (!enemy.hp) {
			foe = 0;
		}
	}
	if (phase == THROW) {
		float ms = clock_ms - beat_start;
		foe = 1 - unit((ms - 475) / 200);
		zoom = unit((ms - 530) / 510);
	}
	if (phase == REGISTER) {
		foe = 0;
		zoom = 1;
	}
	if (phase == BREAK_OUT) {
		foe = unit(u * 4);
		zoom = 1 - unit(u * 2);
	}
	if (caught_rewards()) {
		foe = 0;
	}
	if (phase == ACT && strike > .48f) {
		float bump = .16f * sinf((strike - .48f) * TAU * 3);
		if (flash_side) {
			fx += bump;
		} else {
			px -= bump;
		}
	}
	battle_view(show_group, u, zoom);
	int scene = maps[game.map].backdrop;
	bool water = trainer_id < 0 && (wild_kind == SURF || wild_kind == FISH);
	if (trainer_id < 0 && wild_kind == CAVE) {
		scene = 2;
	}
	if (water) {
		scene = 1;
	}
	static const uint32_t floors[] = { 0x8cca66, 0xeac47d, 0x727688, 0x9b714b, 0xc9edfc };
	static const uint32_t pads[] = { 0x78c762, 0xf4da90, 0x8990a1, 0xd7b674, 0xf1fbff };
	if (scene != 2 && scene != 3) {
		sky();
		if (!ruby_terrain) {
			ocean();
		}
	}
	int start = cursor3d;
	if (ruby_terrain) {
		ruby_stage(scene, water);
		start = cursor3d;
	} else {
		taper(0, -.50f, 0, 6.1f, 6.1f, .42f, 5.93f, 0x967758);
		taper(0, -.08f, 0, 5.93f, 5.93f, .08f, 5.82f, water ? 0x439ec5 : floors[scene]);
		// A tall model can push the orbit far enough back for a foreground
		// rock to clear the near cutoff. Keep scenery behind stage center too.
		float backdrop_depth = fmaxf(3.f, view_depth(0, 0, 0));
		for (int k = 0; k < 13; k++) {
			float ang = k * TAU / 26;
			float x = cosf(ang) * 5.18f, z = -sinf(ang) * 5.18f;
			if (view_depth(x, 0, z) < backdrop_depth) {
				continue;
			}
			if (scene == 3) {
				taper(x, 0, z, .22f, .22f, 2.7f, .2f, 0xb88a54);
				continue;
			}
			if (scene == 2 || scene == 1) {
				detail_shape(8, x, 0, z);
				continue;
			}
			if (k < 5 || k > 8) {
				pine(x, 0, z, 1.62f + (k * 7 % 5) * .3f);
			} else {
				detail_shape(8, x, 0, z);
			}
			for (int j = 0; j < 4; j++) {
				grass_blade(x * .84f + j * .14f, 0, z * .83f, .21f + (j % 2) * .11f, .07f);
			}
		}
	}
	if (show_group) {
		arena_scene(start, t, water ? 0x74cbe2 : pads[scene]);
		return;
	}
	for (int k = 0; !ruby_terrain && k < 2; k++) {
		float x = 0, z = k ? -2.2f : 2.f;
		disc(x, .003f, z, 1.41f, 1.17f, ink(0xc5e580));
		disc(x, .006f, z, 1.33f, 1.11f, ink(0x68b65e));
		disc(x, .009f, z, 1.10f, .91f, ink(water ? 0x74cbe2 : pads[scene]));
	}
	if (arrival_samples) {
		if (trainer_id >= 0 && motions[opponent_actor].slot[3].samples) {
			shadow(1.23f, .016f, -.95f, .62f);
		}
		if (motions[player].slot[4].samples) {
			shadow(-.98f, .016f, 1.03f, .55f);
		}
	} else {
		if (ally > 0) {
			shadow(px, .016f, pz, (.79f - .08f * a) * ally);
		}
		if (foe > 0) {
			shadow(fx, .016f, fz, (.83f - .08f * b) * foe);
		}
	}
	if (!arrival_samples) {
		if (phase == THROW || phase == REGISTER) {
			capsule(fx, fz);
		}
		if (phase == ARRIVE_PLAYER || phase == SWITCH_IN) {
			sparks(px, .74f, pz, unit(u * 1.8f), 0x64eff5);
		}
		if (phase == BREAK_OUT || phase == ARRIVE_NEXT) {
			sparks(fx, .77f, fz, unit(u * 1.8f), 0xffcf6a);
		}
		if (strike > 0) {
			Point near = contact_point(thrower->id, body_scale(thrower->id), px, py, pz, player_yaw);
			Point far = contact_point(enemy.id, body_scale(enemy.id), fx, fy, fz, foe_yaw);
			int target = flash_side ? enemy.id : thrower->id;
			impact(strike, flash_side ? near : far, flash_side ? far : near, model_height(target, body_scale(target)));
		}
	}
	sendBatch(start, &paper);
	if (arrival_samples) {
		float sample = (float)(motion_clock - arrival_start) / SYSCLOCK_ARM11;
		if (trainer_id >= 0) {
			draw_skinned(opponent_actor, 3, sample, 1.23f, .02f, -.95f, -.72f, 2.02f);
		}
		draw_skinned(player, 4, sample, -.98f, .02f, 1.03f, 2.25f, 1.75f);
		return;
	}
	if (ally > .01f) {
		companion(thrower->id, near_pose, px, py, pz, player_yaw, body_scale(thrower->id) * ally);
	}
	if (foe > .01f) {
		companion(enemy.id, far_pose, fx, fy, fz, foe_yaw, body_scale(enemy.id) * foe);
	}
	draw_impacts();
}

#endif // SCENE_H
