/**************************************************************************/
/*  animation_export.h                                                    */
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

#ifndef ANIMATION_EXPORT_H
#define ANIMATION_EXPORT_H

#include "core/io/file_access.h"
#include "misc/ctr/runtime/abi.h"
#include "scene/3d/mesh_instance_3d.h"
#include "scene/3d/skeleton_3d.h"
#include "scene/animation/animation_player.h"
#include "scene/resources/3d/skin.h"

// Sample Godot's bone tracks once at export. A palette maps the world-space
// rest vertex already in a draw into a posed world-space vertex. The runtime
// then applies the same outer actor transform used by static scene geometry.
struct CTRAnimation {
	struct Tracks {
		int pos = -1, rot = -1, scale = -1;
	};
	struct Clip {
		Ref<Animation> animation;
		Vector<Tracks> tracks;
		bool autoplay = false;
		String name;
	};
	struct Rig {
		Skeleton3D *skeleton = nullptr;
		Vector<Clip> clips;
		Vector<int> order;
		bool used = false;
	};
	struct Palette {
		int rig = -1;
		Ref<Skin> skin;
		Transform3D world;
		bool player = false;
	};
	struct Surface {
		int part = 0, palette = 0;
		PackedByteArray weights;
		Vector<uint16_t> remap;
	};
	Vector<Rig> rigs;
	Vector<Palette> palettes;
	Vector<Surface> surfaces;
	String error;
	int corners = 0, samples = 0;

	bool fail(const String &why) {
		error = why;
		return false;
	}
	int get_rig(Skeleton3D *sk) {
		for (int i = 0; i < rigs.size(); i++) {
			if (rigs[i].skeleton == sk) {
				return i;
			}
		}
		int n = sk->get_bone_count();
		if (n < 1 || n > CTR_RIG_MAX_BINDS) {
			fail(String(sk->get_name()) + ": use between 1 and 96 skeleton bones.");
			return -1;
		}
		Rig rig;
		rig.skeleton = sk;
		bool done[CTR_RIG_MAX_BINDS] = {};
		while (rig.order.size() < n) {
			int before = rig.order.size();
			for (int i = 0; i < n; i++) {
				int parent = sk->get_bone_parent(i);
				if (!done[i] && (parent == -1 || (parent >= 0 && parent < n && done[parent]))) {
					rig.order.push_back(i);
					done[i] = true;
				}
			}
			if (before == rig.order.size()) {
				fail("Invalid skeleton hierarchy.");
				return -1;
			}
		}
		rigs.push_back(rig);
		return rigs.size() - 1;
	}
	bool collect(AnimationPlayer *ap) {
		NodePath root_path = ap->get_root_node();
		Node *root = root_path.is_absolute() ? nullptr : ap->get_node_or_null(root_path);
		if (!root) {
			return fail("AnimationPlayer needs a relative path to its animation root.");
		}
		List<StringName> names;
		ap->get_animation_list(&names);
		for (const StringName &id : names) {
			String name = String(id).get_file().to_lower();
			if (name == "reset") {
				continue;
			}
			Ref<Animation> anim = ap->get_animation(id);
			HashMap<int, int> added;
			for (int i = 0; i < anim->get_track_count(); i++) {
				if (!anim->track_is_enabled(i) || anim->track_get_key_count(i) == 0) {
					continue;
				}
				NodePath path = anim->track_get_path(i);
				Skeleton3D *sk = path.is_absolute() ? nullptr : Object::cast_to<Skeleton3D>(root->get_node_or_null(path));
				int bone = sk && path.get_subname_count() == 1 ? sk->find_bone(path.get_subname(0)) : -1;
				String where = String(id) + " / " + String(path) + ": ";
				if (bone < 0) {
					return fail(where + "expected an existing Skeleton3D bone. Disable non-bone tracks before export.");
				}
				int r = get_rig(sk);
				if (r < 0) {
					return false;
				}
				Rig &rig = rigs.write[r];
				if (!added.has(r)) {
					Clip clip;
					clip.animation = anim;
					clip.tracks.resize(sk->get_bone_count());
					clip.name = name;
					clip.autoplay = ap->get_autoplay() == String(id);
					added[r] = rig.clips.size();
					rig.clips.push_back(clip);
				}
				Tracks &t = rig.clips.write[added[r]].tracks.write[bone];
				int *slot = nullptr;
				switch (anim->track_get_type(i)) {
					case Animation::TYPE_POSITION_3D:
						slot = &t.pos;
						break;
					case Animation::TYPE_ROTATION_3D:
						slot = &t.rot;
						break;
					case Animation::TYPE_SCALE_3D:
						slot = &t.scale;
						break;
					default:
						return fail(where + "use position, rotation or scale bone tracks.");
				}
				if (*slot != -1) {
					return fail(where + "duplicate bone track.");
				}
				*slot = i;
			}
		}
		return true;
	}

	bool scan(Node *node) {
		Node3D *spatial = Object::cast_to<Node3D>(node);
		if (spatial && !spatial->is_visible()) {
			return true;
		}
		AnimationPlayer *ap = Object::cast_to<AnimationPlayer>(node);
		if (ap && !collect(ap)) {
			return false;
		}
		for (int i = 0; i < node->get_child_count(); ++i) {
			if (!scan(node->get_child(i))) {
				return false;
			}
		}
		return true;
	}

	bool add_surface(MeshInstance3D *mesh, const Transform3D &world, int part, int role, const Array &arrays, int vertex_count, const PackedInt32Array &indices, int count, int64_t &budget) {
		String where = String(mesh->get_name()) + ": ";
		if (role > 1 || surfaces.size() >= CTR_RIG_MAX_DRAWS || corners + count > CTR_RIG_MAX_CORNERS) {
			return fail(where + "skins require a Player or scenery mesh. Limit 64 skinned surfaces and 36000 triangle corners in total.");
		}
		NodePath path = mesh->get_skeleton_path();
		Skeleton3D *sk = path.is_absolute() ? nullptr : Object::cast_to<Skeleton3D>(mesh->get_node_or_null(path));
		if (!sk || Math::is_zero_approx(world.basis.determinant())) {
			return fail(where + "use a valid Skeleton3D path and a nonzero mesh scale.");
		}
		int r = get_rig(sk);
		if (r < 0) {
			return false;
		}
		rigs.write[r].used = true;
		Ref<Skin> skin = mesh->get_skin();
		int binds = skin.is_valid() ? skin->get_bind_count() : sk->get_bone_count();
		if (binds < 1 || binds > CTR_RIG_MAX_BINDS) {
			return fail(where + "a skin requires 1 to 96 bind poses.");
		}
		int index = 0;
		for (; index < palettes.size(); index++) {
			const Palette &p = palettes[index];
			if (p.rig == r && p.skin == skin && p.world == world && p.player == (role == 1)) {
				break;
			}
		}
		if (index == palettes.size()) {
			if (index >= CTR_RIG_MAX_PALETTES) {
				return fail("Only 16 distinct skin palettes fit in one scene.");
			}
			palettes.push_back({ r, skin, world, role == 1 });
		}
		corners += count;
		PackedInt32Array bones = arrays[Mesh::ARRAY_BONES];
		PackedFloat32Array weights = arrays[Mesh::ARRAY_WEIGHTS];
		if (!vertex_count || vertex_count > 65535 || bones.size() != vertex_count * 4 || weights.size() != bones.size()) {
			return fail(where + "export up to 65535 vertices per surface with four joint slots per vertex.");
		}
		Surface surface;
		surface.part = part;
		surface.palette = index;
		surface.remap.resize(count);
		Vector<int> table;
		table.resize(vertex_count);
		table.fill(-1);
		for (int i = 0; i < count; i++) {
			int v = indices.is_empty() ? i : indices[i];
			if (v < 0 || v >= vertex_count) {
				return fail(where + "invalid skin vertex index.");
			}
			if (table[v] < 0) {
				table.write[v] = surface.weights.size() / 8;
				double sum = 0;
				for (int j = v * 4; j < v * 4 + 4; j++) {
					if (!Math::is_finite(weights[j]) || weights[j] < 0 || (weights[j] > 0 && (bones[j] < 0 || bones[j] >= binds))) {
						return fail(where + "invalid joint index or weight.");
					}
					sum += weights[j];
					surface.weights.push_back(weights[j] > 0 ? bones[j] : 0);
				}
				if (sum <= 0) {
					return fail(where + "unweighted vertex.");
				}
				// Quantize cumulative weights so the four bytes always sum to 255.
				int last = 0;
				double accumulated = 0;
				for (int j = v * 4; j < v * 4 + 4; j++) {
					accumulated += weights[j];
					int end = int(accumulated * 255.0 / sum + 0.5);
					surface.weights.push_back(end - last);
					last = end;
				}
			}
			surface.remap.write[i] = table[v];
		}
		// Unique input and output positions, joint data, remap and second GPU buffer.
		budget -= (surface.weights.size() / 8) * 32 + count * 38;
		if (budget < 0) {
			return fail("Skin data exceeds the 12 MiB scene budget.");
		}
		surfaces.push_back(surface);
		return true;
	}
	bool bake(const Ref<FileAccess> &file, const Palette &p, int64_t &budget) {
		const Rig &rig = rigs[p.rig];
		Skeleton3D *sk = rig.skeleton;
		Ref<Skin> skin = p.skin;
		int n = sk->get_bone_count();
		int binds = skin.is_valid() ? skin->get_bind_count() : n;
		int joints[CTR_RIG_MAX_BINDS];
		Transform3D rest[CTR_RIG_MAX_BINDS], inverse[CTR_RIG_MAX_BINDS], global[CTR_RIG_MAX_BINDS];
		for (int b : rig.order) {
			rest[b] = sk->get_bone_rest(b);
			if (!rest[b].is_finite() || Math::is_zero_approx(rest[b].basis.determinant())) {
				return fail("Use finite, invertible bone rests.");
			}
			int parent = sk->get_bone_parent(b);
			global[b] = parent < 0 ? rest[b] : global[parent] * rest[b];
		}
		const Transform3D inv_world = p.world.affine_inverse();
		for (int i = 0; i < binds; i++) {
			int joint = i;
			if (skin.is_valid()) {
				StringName name = skin->get_bind_name(i);
				joint = name == StringName() ? skin->get_bind_bone(i) : sk->find_bone(name);
			}
			if (joint < 0 || joint >= n) {
				return fail(String(sk->get_name()) + ": skin bind does not reference a valid bone.");
			}
			joints[i] = joint;
			inverse[i] = (skin.is_valid() ? skin->get_bind_pose(i) : global[joint].affine_inverse()) * inv_world;
		}

		const Clip *chosen[CTR_RIG_CLIPS] = {};
		const Clip *fallback = nullptr;
		for (const Clip &clip : rig.clips) {
			if (!fallback || clip.autoplay) {
				fallback = &clip;
			}
			int mode = -1;
			if (clip.name == "idle" || clip.name == "stand") {
				mode = 0;
			} else if (p.player && clip.name == "walk") {
				mode = 1;
			} else if (p.player && clip.name == "run") {
				mode = 2;
			} else if (p.player && (clip.name == "jump" || clip.name == "hop")) {
				mode = 3;
			}
			if (mode >= 0) {
				if (chosen[mode]) {
					return fail("Use unique movement clip names for each skeleton.");
				}
				chosen[mode] = &clip;
			}
		}
		if (!chosen[0] || (!p.player && fallback && fallback->autoplay)) {
			chosen[0] = fallback;
		}
		int clips = 1;
		for (int i = 1; i < CTR_RIG_CLIPS; ++i) {
			if (chosen[i]) {
				++clips;
			}
		}
		file->store_32(binds);
		file->store_32(p.player ? 1 : 0);
		file->store_32(clips);
		budget -= binds * 48 * 2;
		for (int mode = 0; mode < CTR_RIG_CLIPS; mode++) {
			const Clip *clip = chosen[mode];
			if (!clip && mode != 0) {
				continue;
			}
			double length = clip ? double(clip->animation->get_length()) : 1.0;
			if (!Math::is_finite(length) || length <= 0 || length > 10.00001) {
				return fail("Use positive movement clips of at most 10 seconds.");
			}
			int frames = clip ? MIN(CTR_RIG_MAX_FRAMES, MAX(2, int(Math::ceil(length * CTR_RIG_HZ)) + 1)) : 1;
			int bytes = frames * binds * 48;
			samples += bytes;
			budget -= bytes;
			if (samples > CTR_RIG_MAX_SAMPLES || budget < 0) {
				return fail("Bone matrices exceed the 2 MiB sample or 12 MiB scene budget.");
			}
			file->store_32(mode);
			file->store_32(frames);
			file->store_float(length);
			for (int frame = 0; frame < frames; frame++) {
				double time = frames == 1 ? 0.0 : length * frame / (frames - 1);
				for (int b : rig.order) {
					Transform3D local = rest[b];
					if (clip) {
						const Tracks &t = clip->tracks[b];
						const Ref<Animation> &anim = clip->animation;
						if (t.pos >= 0) {
							local.origin = anim->position_track_interpolate(t.pos, time);
						}
						if (t.rot >= 0 || t.scale >= 0) {
							Quaternion q = t.rot < 0 ? local.basis.get_rotation_quaternion() : anim->rotation_track_interpolate(t.rot, time);
							Vector3 scale = t.scale < 0 ? local.basis.get_scale() : anim->scale_track_interpolate(t.scale, time);
							if (!q.is_finite() || q.length_squared() < 0.000001) {
								return fail("Invalid joint rotation in movement clip.");
							}
							local.basis = Basis(q.normalized()).scaled_local(scale);
						}
					}
					int parent = sk->get_bone_parent(b);
					global[b] = parent < 0 ? local : global[parent] * local;
				}
				for (int i = 0; i < binds; ++i) {
					Transform3D m = p.world * global[joints[i]] * inverse[i];
					if (!m.is_finite()) {
						return fail("Non-finite bone transform.");
					}
					for (int row = 0; row < 3; ++row) {
						for (int col = 0; col < 3; ++col) {
							file->store_float(m.basis[row][col]);
						}
						file->store_float(m.origin[row]);
					}
				}
			}
		}
		return true;
	}
	bool write(const Ref<FileAccess> &file, int64_t &budget) {
		for (const Rig &rig : rigs) {
			if (!rig.used) {
				return fail(String(rig.skeleton->get_name()) + ": animated skeleton needs a visible skinned mesh.");
			}
		}
		if (palettes.is_empty()) {
			return true;
		}
		file->store_32(0x33474952); // RIG3
		file->store_32(palettes.size());
		file->store_32(surfaces.size());
		for (const Palette &p : palettes) {
			if (!bake(file, p, budget)) {
				return false;
			}
		}
		for (const Surface &s : surfaces) {
			file->store_32(s.part);
			file->store_32(s.palette);
			file->store_32(s.weights.size() / 8);
			file->store_buffer(s.weights);
			for (uint16_t v : s.remap) {
				file->store_16(v);
			}
		}
		return true;
	}
};

#endif // ANIMATION_EXPORT_H
