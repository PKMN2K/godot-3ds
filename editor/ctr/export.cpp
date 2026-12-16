/**************************************************************************/
/*  export.cpp                                                            */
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

// SPDX-License-Identifier: MIT
#include "animation_export.h"
#include "arm_program.h"
#include "core/config/project_settings.h"
#include "core/io/dir_access.h"
#include "core/io/file_access.h"
#include "core/os/os.h"
#include "ctr.h"
#include "editor/export/editor_export_preset.h"
#include "scene/3d/camera_3d.h"
#include "scene/3d/mesh_instance_3d.h"
#include "scene/resources/image_texture.h"
#include "scene/resources/material.h"
#include "scene/resources/packed_scene.h"

namespace {
// SMDH title metadata shared by Homebrew Launcher and CCI ExeFS.
bool write_smdh(const String &path, const String &title) {
	Ref<FileAccess> f = FileAccess::open(path, FileAccess::WRITE);
	if (f.is_null()) {
		return false;
	}
	f->store_32(0x48444d53);
	f->store_32(0);
	auto field = [&](const String &text, int capacity) {
		Char16String utf = text.utf16();
		int n = MIN(capacity - 1, utf.length());
		if (n && (utf[n - 1] & 0xfc00) == 0xd800) {
			--n;
		}
		for (int i = 0; i < capacity; ++i) {
			f->store_16(i < n ? utf[i] : 0);
		}
	};
	for (int i = 0; i < 16; ++i) {
		field(title, 64);
		field(title, 128);
		field("Godot CTR", 64);
	}
	for (int i = 0; i < 14; ++i) {
		f->store_32(i == 4 ? 0xffffffffu : i == 8 ? 1
												  : 0);
	}
	// Launcher icons use 8 by 8 Morton-ordered RGB565 tiles.
	for (int side : { 24, 48 }) {
		for (int i = 0; i < side * side; ++i) {
			int x = (i / 64 % (side / 8) * 8 + (i & 1) + ((i >> 1) & 2) + ((i >> 2) & 4)) * 24 / side;
			int y = (i / (side * 8) * 8 + ((i >> 1) & 1) + ((i >> 2) & 2) + ((i >> 3) & 4)) * 24 / side;
			bool body = x >= 2 && x < 22 && y >= 2 && y < 22 && y != 12;
			bool screen = (x >= 5 && x < 19 && y >= 4 && y < 10) || (x >= 8 && x < 16 && y >= 14 && y < 20);
			bool pad = (x == 5 && y >= 16 && y <= 18) || (x >= 4 && x <= 6 && y == 17);
			bool button = x >= 18 && x < 20 && y >= 16 && y < 18;
			f->store_16(button ? 0xfe93 : pad || screen ? 0x1188
							: body						? 0x669c
														: 0x0925);
		}
	}
	f->flush();
	return f->get_error() == OK && f->get_length() == 0x36c0;
}

struct CTRWriter {
	Ref<FileAccess> file;
	String problem;
	Vector3 eye, target, up;
	float fov = 0;
	int count = 0, players = 0, player_surfaces = 0, pickups = 0;
	int64_t budget = 12 * 1024 * 1024;
	AABB bounds;
	CTRProgram program;
	CTRAnimation animations;
	bool fail(const String &s) {
		problem = s;
		return false;
	}
	void vector(const Vector3 &v) {
		file->store_float(v.x);
		file->store_float(v.y);
		file->store_float(v.z);
	}
	static uint32_t dimension(int n) { return CLAMP(next_power_of_2(n), 8U, 512U); }

	bool draw(MeshInstance3D *node, const Transform3D &world, int surface, int role, int actor) {
		Ref<Mesh> mesh = node->get_mesh();
		String where = String(node->get_name()) + ": ";
		if (mesh->surface_get_primitive_type(surface) != Mesh::PRIMITIVE_TRIANGLES || mesh->get_blend_shape_count()) {
			return fail(where + "Use triangle surfaces without blend shapes.");
		}
		Array a = mesh->surface_get_arrays(surface);
		if (a.size() != Mesh::ARRAY_MAX) {
			return fail(where + "Cannot read mesh geometry.");
		}
		PackedVector3Array pos = a[Mesh::ARRAY_VERTEX], normal = a[Mesh::ARRAY_NORMAL];
		PackedVector2Array uv = a[Mesh::ARRAY_TEX_UV];
		PackedInt32Array indices = a[Mesh::ARRAY_INDEX];
		PackedColorArray colors = a[Mesh::ARRAY_COLOR];
		int n = indices.is_empty() ? pos.size() : indices.size();
		if (!n || n % 3 || n > 180000 || ++count > 384) {
			return fail(where + "Invalid or oversized surface. Limit 60,000 triangles per surface and 384 surfaces per scene.");
		}
		if (a[Mesh::ARRAY_BONES].get_type() != Variant::NIL &&
				!animations.add_surface(node, world, count - 1, role, a, pos.size(), indices, n, budget)) {
			return fail(animations.error);
		}
		Ref<Material> material = node->get_active_material(surface);
		Ref<BaseMaterial3D> mat = material;
		if (material.is_valid() && mat.is_null()) {
			return fail(where + "Use StandardMaterial3D instead of a custom shader.");
		}
		Color tint = mat.is_valid() ? mat->get_albedo() : Color(1, 1, 1);
		bool use_colors = mat.is_valid() && mat->get_flag(BaseMaterial3D::FLAG_ALBEDO_FROM_VERTEX_COLOR);
		Ref<Image> image;
		if (mat.is_valid()) {
			Ref<Texture2D> tex = mat->get_texture(BaseMaterial3D::TEXTURE_ALBEDO);
			if (tex.is_valid()) {
				image = tex->get_image();
				if (image.is_null() || image->is_empty() || (image->is_compressed() && image->decompress() != OK)) {
					return fail(where + "Use a readable albedo texture with Lossless import.");
				}
				if (uv.size() != pos.size()) {
					return fail(where + "Textured geometry requires UVs.");
				}
				if (image->has_mipmaps()) {
					image->clear_mipmaps();
				}
				image->resize(dimension(image->get_width()), dimension(image->get_height()));
			}
		}
		int w = image.is_valid() ? image->get_width() : 8, h = image.is_valid() ? image->get_height() : 8;
		budget -= n * 36 + w * h * 4;
		if (budget < 0) {
			return fail("Scene exceeds the 12 MiB geometry and texture budget.");
		}
		AABB box = world.xform(node->get_aabb());
		if (count == 1) {
			bounds = box;
		} else {
			bounds.merge_with(box);
		}
		file->store_32(role);
		file->store_32(n);
		vector(box.get_center());
		vector(box.size * 0.5);
		file->store_32(w);
		file->store_32(h);
		file->store_32(actor);
		if (Math::is_zero_approx(world.basis.determinant())) {
			return fail(where + "Zero scale is unsupported.");
		}
		Basis transform_normal = world.basis.inverse().transposed();
		const Vector3 light = Vector3(-0.45, 0.85, 0.5).normalized();
		for (int j = 0; j < n; j++) {
			int i = indices.is_empty() ? j : indices[j];
			if (i < 0 || i >= pos.size()) {
				return fail(where + "Out-of-range vertex index.");
			}
			Vector3 p = world.xform(pos[i]);
			if (!p.is_finite()) {
				return fail(where + "Invalid position.");
			}
			vector(p);
			Color color = tint;
			if (use_colors && i < colors.size()) {
				color *= colors[i];
			}
			float value = 1.0f;
			if (i < normal.size() && !(mat.is_valid() && mat->get_shading_mode() == BaseMaterial3D::SHADING_MODE_UNSHADED)) {
				value = 0.58f + 0.42f * MAX(0.0f, (transform_normal.xform(normal[i])).normalized().dot(light));
			}
			file->store_float(color.r * value);
			file->store_float(color.g * value);
			file->store_float(color.b * value);
			file->store_float(color.a);
			file->store_float(i < uv.size() ? uv[i].x : 0);
			file->store_float(i < uv.size() ? 1.0f - uv[i].y : 0);
		}
		// V was inverted above. Keep image rows in source order when tiling for PICA200.
		PackedByteArray pixels;
		pixels.resize(w * h * 4);
		uint8_t *ptr = pixels.ptrw();
		for (int y = 0; y < h; y++) {
			for (int x = 0; x < w; x++) {
				unsigned morton = (x & 1) | ((y & 1) << 1) | ((x & 2) << 1) | ((y & 2) << 2) | ((x & 4) << 2) | ((y & 4) << 3);
				unsigned off = 4 * ((y / 8 * w / 8 + x / 8) * 64 + morton);
				uint32_t rgba = image.is_valid() ? image->get_pixel(x, y).to_rgba32() : 0xffffffffu;
				for (int k = 0; k < 4; k++) {
					ptr[off + k] = uint8_t(rgba >> (8 * k));
				}
			}
		}
		return file->store_buffer(pixels) || fail("Could not write the scene texture.");
	}

	bool walk(Node *node, Transform3D parent, int role, int actor = 0) {
		String name = node->get_name();
		Ref<Script> script = node->get_script();
		bool root_space = parent.is_equal_approx(Transform3D());
		int inherited_role = role;
		Node3D *spatial = Object::cast_to<Node3D>(node);
		if (!spatial && node->get_class() != "Node" && !Object::cast_to<AnimationPlayer>(node)) {
			return fail(name + ": unsupported node type " + node->get_class() + ".");
		}
		if (spatial) {
			if (!spatial->is_visible()) {
				if (script.is_valid()) {
					return fail(name + ": scripted actors must be visible when exported.");
				}
				return true;
			}
			parent = spatial->is_set_as_top_level() ? spatial->get_transform() : parent * spatial->get_transform();
		}
		if (name == "Player") {
			if (++players > 1) {
				return fail("Only one Player is supported.");
			}
			role = 1;
		} else if (name.begins_with("Pickup")) {
			role = 2;
		} else if (name.begins_with("Wall")) {
			role = 3;
		}
		if (actor && (role != inherited_role || (spatial && spatial->is_set_as_top_level()))) {
			return fail(name + ": scripted actors cannot contain independent gameplay nodes or top-level children.");
		}
		if (script.is_valid()) {
			if (actor || inherited_role || role > 1 || !spatial || (!root_space && !spatial->is_set_as_top_level()) ||
					(node->get_class() != "Node3D" && node->get_class() != "MeshInstance3D") ||
					!parent.basis.is_equal_approx(Basis()) || !parent.origin.is_finite()) {
				return fail(name + ": attach a script to an unrotated, unscaled Node3D or MeshInstance3D in world space. Script the Player root or a scenery actor.");
			}
			if (!program.compile(script, parent.origin)) {
				return fail(name + ": " + program.error);
			}
			actor = program.actors.size();
		}
		if (actor && Object::cast_to<Camera3D>(node)) {
			return fail(name + ": place the camera outside the scripted actor.");
		}
		if (Camera3D *cam = Object::cast_to<Camera3D>(node)) {
			if (fov || cam->get_projection() != Camera3D::PROJECTION_PERSPECTIVE) {
				return fail("Use a single perspective Camera3D or omit it for automatic framing.");
			}
			eye = parent.origin;
			target = eye - parent.basis.get_column(2).normalized();
			up = parent.basis.get_column(1).normalized();
			fov = Math::deg_to_rad(cam->get_fov());
			if (cam->get_keep_aspect_mode() == Camera3D::KEEP_WIDTH) {
				fov = 2 * Math::atan(Math::tan(fov * 0.5) * 0.6);
			}
		} else if (MeshInstance3D *mi = Object::cast_to<MeshInstance3D>(node)) {
			if (mi->get_mesh().is_null()) {
				return fail(name + ": missing Mesh resource.");
			}
			int surfaces = mi->get_mesh()->get_surface_count();
			if (role == 1) {
				player_surfaces += surfaces;
			}
			if (role == 2) {
				pickups += surfaces;
			}
			for (int i = 0; i < surfaces; i++) {
				if (!draw(mi, parent, i, role, actor)) {
					return false;
				}
			}
		} else if (spatial && node->get_class() != "Node3D" && node->get_class() != "Marker3D" && node->get_class() != "DirectionalLight3D" && !Object::cast_to<Skeleton3D>(node)) {
			return fail(name + ": unsupported 3D node type " + node->get_class() + ".");
		}
		for (int i = 0; i < node->get_child_count(); i++) {
			if (!walk(node->get_child(i), parent, role, actor)) {
				return false;
			}
		}
		return true;
	}
	bool write(Node *root, const String &dest, Color background, bool follow, bool shadow) {
		file = FileAccess::open(dest, FileAccess::WRITE);
		if (file.is_null()) {
			return fail("Cannot create scene.bin.");
		}
		for (int j = 0; j < 96; j++) {
			file->store_8(0);
		}
		if (!animations.scan(root)) {
			return fail(animations.error);
		}
		if (!walk(root, Transform3D(), 0)) {
			return false;
		}
		if (!count) {
			return fail("The main scene contains no visible mesh.");
		}
		if (players && !player_surfaces) {
			return fail("Player needs a visible MeshInstance3D.");
		}
		if (!players && pickups) {
			return fail("Pickups require a Player mesh.");
		}
		Vector3 center = bounds.get_center();
		if (!fov) {
			fov = Math::deg_to_rad(50.0f);
			target = center;
			eye = target + Vector3(0, 0.8f, 1).normalized() * MAX(1.0f, bounds.size.length() * 1.35f);
			up = Vector3(0, 1, 0);
		} else if (!players) {
			float distance = MAX(0.1f, (center - eye).dot(target - eye));
			target = eye + (target - eye) * distance;
		}
		for (const auto &actor : program.actors) {
			vector(actor.origin);
			for (float value : actor.initial) {
				file->store_float(value);
			}
		}
		if (!animations.write(file, budget)) {
			return fail(animations.error);
		}
		file->seek(0);
		file->store_32(0x52544347);
		file->store_32(animations.palettes.is_empty() ? 2 : 3);
		file->store_32(count);
		vector(eye);
		vector(target);
		vector(up);
		file->store_float(fov);
		file->store_32(background.to_rgba32());
		String title = GLOBAL_GET("application/config/name");
		for (int i = 0; i < MIN(31, title.length()); i++) {
			file->store_8(title[i] >= 32 && title[i] < 127 ? title[i] : ' ');
		}
		file->seek(88);
		file->store_32(program.actors.size());
		file->store_32((follow ? 1 : 0) | (shadow ? 2 : 0));
		file->flush();
		if (file->get_error() != OK) {
			return fail("Failed to flush scene.bin.");
		}
		file.unref();
		return true;
	}
};
} //namespace

String CTRExport::tool(const String &file) const {
	String base = OS::get_singleton()->get_executable_path().get_base_dir().path_join("ctr");
#ifdef WINDOWS_ENABLED
	if (file == "makerom" || file == "3dsxtool") {
		return base.path_join(file + ".exe");
	}
#endif
	return base.path_join(file);
}
Ref<Texture2D> CTRExport::get_logo() const {
	Ref<Image> img = Image::create_empty(32, 32, false, Image::FORMAT_RGBA8);
	img->fill(Color(0, 0, 0, 0));
	img->fill_rect(Rect2i(3, 2, 26, 13), Color::html("69c6dc"));
	img->fill_rect(Rect2i(7, 4, 18, 9), Color::html("142e45"));
	img->fill_rect(Rect2i(3, 16, 26, 13), Color::html("69c6dc"));
	img->fill_rect(Rect2i(10, 18, 12, 9), Color::html("142e45"));
	img->fill_rect(Rect2i(5, 21, 4, 2), Color::html("142e45"));
	img->fill_rect(Rect2i(6, 20, 2, 4), Color::html("142e45"));
	img->fill_rect(Rect2i(24, 20, 3, 3), Color::html("faec9a"));
	return ImageTexture::create_from_image(img);
}
void CTRExport::get_export_options(List<ExportOption> *out) const {
	out->push_back(ExportOption(PropertyInfo(Variant::BOOL, "scene/follow_player"), false));
	out->push_back(ExportOption(PropertyInfo(Variant::BOOL, "scene/player_shadow"), false));
	out->push_back(ExportOption(PropertyInfo(Variant::COLOR, "scene/background"), Color::html("142e45")));
	out->push_back(ExportOption(PropertyInfo(Variant::INT, "application/unique_id", PROPERTY_HINT_RANGE, "1,1048575,1"), 0xf5a12));
}
bool CTRExport::has_valid_export_configuration(const Ref<EditorExportPreset> &, String &reason, bool &missing, bool debug) const {
	missing = false;
	for (const char *file : { "makerom", "game.rsf", "runtime.elf", "3dsxtool" }) {
		if (!FileAccess::exists(tool(file))) {
			missing = true;
			reason += "Missing " + tool(file) + "\n";
		}
	}
	return !missing;
}
bool CTRExport::has_valid_project_configuration(const Ref<EditorExportPreset> &preset, String &reason) const {
	String main = GLOBAL_GET("application/run/main_scene");
	if (main.is_empty()) {
		reason = "Choose a 3D main scene in Project Settings.";
		return false;
	}
	int id = preset->get("application/unique_id");
	if (id < 1 || id > 0xfffff) {
		reason = "Choose a 20-bit nonzero Unique ID.";
		return false;
	}
	return true;
}
Error CTRExport::export_project(const Ref<EditorExportPreset> &preset, bool debug, const String &path, BitField<DebugFlags> flags) {
	auto fail = [&](String why) {
		add_message(EXPORT_MESSAGE_ERROR, "3DS", why);
		return FAILED;
	};
	String ext = path.get_extension().to_lower();
	if (ext != "3ds" && ext != "cci" && ext != "3dsx") {
		return fail("Choose a .3ds, .cci or .3dsx destination.");
	}
	String reason;
	bool missing = false;
	if (!has_valid_export_configuration(preset, reason, missing, debug) || !has_valid_project_configuration(preset, reason)) {
		return fail(reason);
	}
	if (!ProjectSettings::get_singleton()->get_autoload_list().is_empty()) {
		return fail("Autoloads cannot run on the 3DS scene runtime.");
	}
	Error temp_error = OK;
	Ref<DirAccess> staging = DirAccess::create_temp("godot-ctr", false, &temp_error);
	if (staging.is_null() || staging->make_dir("romfs") != OK) {
		return fail("Cannot create temporary export folder.");
	}
	String work = staging->get_current_dir();
	if (work.contains("'")) {
		return fail("The temporary folder path contains an apostrophe. Choose another TEMP directory.");
	}
	String assets = work.path_join("romfs");
	Ref<PackedScene> scene = ResourceLoader::load(GLOBAL_GET("application/run/main_scene"), "PackedScene");
	if (scene.is_null()) {
		return fail("Main scene failed to load.");
	}
	Node *root = scene->instantiate();
	if (!root) {
		return fail("Main scene could not be instantiated.");
	}
	CTRWriter writer;
	bool ok = writer.write(root, assets.path_join("scene.bin"), preset->get("scene/background"), preset->get("scene/follow_player"), preset->get("scene/player_shadow"));
	memdelete(root);
	if (!ok) {
		return fail(writer.problem);
	}
	String executable = work.path_join("game.elf");
	if (!writer.program.link(tool("runtime.elf"), executable)) {
		return fail(writer.program.error);
	}
	String icon = work.path_join("game.smdh");
	if (!write_smdh(icon, GLOBAL_GET("application/config/name"))) {
		return fail("Could not prepare 3DS title and icon.");
	}
	bool launcher = ext == "3dsx";
	String temp = work.path_join(launcher ? "game.3dsx" : "game.3ds");
	String packer = launcher ? "3dsxtool" : "makerom";
	List<String> args;
	if (launcher) {
		args.push_back(executable);
		args.push_back(temp);
		args.push_back("--smdh=" + icon);
		args.push_back("--romfs=" + assets.replace("\\", "/"));
	} else {
		for (const char *arg : { "-f", "cci", "-target", "t", "-desc", "app:4", "-rsf" }) {
			args.push_back(arg);
		}
		args.push_back(tool("game.rsf"));
		args.push_back("-icon");
		args.push_back(icon);
		args.push_back("-elf");
		args.push_back(executable);
		args.push_back("-DAPPID=0x" + String::num_int64(int64_t(preset->get("application/unique_id")), 16));
		args.push_back("-DASSETS=" + assets.replace("\\", "/"));
		args.push_back("-o");
		args.push_back(temp);
	}
	int code = -1;
	String output;
	Error e = OS::get_singleton()->execute(tool(packer), args, &output, &code, true);
	if (e != OK || code != 0) {
		return fail(packer + " failed (" + itos(code) + "). " + output);
	}
	Ref<FileAccess> rom = FileAccess::open(temp, FileAccess::READ);
	if (rom.is_null() || rom->get_length() < 0x4200) {
		return fail(packer + " did not produce a complete output.");
	}
	if (launcher) {
		if (rom->get_32() != 0x58534433 || rom->get_16() < 44) {
			return fail("Invalid 3DSX header.");
		}
		rom->seek(40);
		uint64_t romfs = rom->get_32();
		if (!romfs || romfs + 40 > rom->get_length()) {
			return fail("Missing 3DSX RomFS.");
		}
	} else {
		rom->seek(0x100);
		if (rom->get_32() != 0x4453434e) {
			return fail("NCSD header missing.");
		}
		rom->seek(0x120);
		uint64_t ncch = uint64_t(rom->get_32()) * 512;
		uint64_t length = uint64_t(rom->get_32()) * 512;
		if (ncch < 0x4000 || length < 512 || ncch + length > rom->get_length()) {
			return fail("Invalid application partition.");
		}
		rom->seek(ncch + 0x100);
		if (rom->get_32() != 0x4843434e) {
			return fail("NCCH header missing.");
		}
		for (int area : { 0x1a0, 0x1b0 }) {
			rom->seek(ncch + area);
			uint64_t offset = uint64_t(rom->get_32()) * 512;
			uint64_t size = uint64_t(rom->get_32()) * 512;
			if (!offset || !size || offset + size > length) {
				return fail("Invalid ExeFS or RomFS extent.");
			}
			rom->seek(ncch + offset);
			if (rom->get_32() != (area == 0x1a0 ? 0x646f632eu : 0x43465649u)) {
				return fail("Missing .code or IVFC header.");
			}
		}
	}
	rom.unref();
	String dest = ProjectSettings::get_singleton()->globalize_path(path);
	if (dest.is_relative_path()) {
		dest = ProjectSettings::get_singleton()->get_resource_path().path_join(dest);
	}
	if (DirAccess::copy_absolute(temp, dest) != OK) {
		return fail("Cannot write " + dest);
	}
	add_message(EXPORT_MESSAGE_INFO, "3DS", vformat("Exported %d surfaces (%d skinned), %d native scripts and %d ARM bytes to %s", writer.count, writer.animations.surfaces.size(), writer.program.actors.size(), writer.program.words.size() * 4, dest));
	return OK;
}
