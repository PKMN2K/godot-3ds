// SPDX-License-Identifier: MIT
#include "bch_reader.h"
#include "core/io/file_access.h"
#include "ctr.h"
#include "scene/3d/importer_mesh_instance_3d.h"
#include "scene/resources/3d/importer_mesh.h"
#include "scene/resources/image_texture.h"
#include "scene/resources/material.h"
#include "scene/resources/surface_tool.h"

Node *BCHSceneImporter::import_scene(const String &path, uint32_t flags, const HashMap<StringName, Variant> &options,
		List<String> *missing, Error *error) {
	if (error) {
		*error = ERR_FILE_CORRUPT;
	}
	Ref<FileAccess> file = FileAccess::open(path, FileAccess::READ);
	ERR_FAIL_COND_V_MSG(file.is_null() || file->get_length() > 64 * 1024 * 1024, nullptr, "Cannot open BCH or exceeds 64 MiB.");
	PackedByteArray bytes = file->get_buffer(file->get_length());
	ctr_bch::Reader reader;
	ERR_FAIL_COND_V_MSG(!reader.parse(bytes.ptr(), bytes.size()), nullptr, path + ": " + String::utf8(reader.error.c_str()));
	Node3D *root = memnew(Node3D);
	root->set_name(path.get_file().get_basename().validate_node_name());
	HashMap<String, Ref<ImageTexture>> textures;
	for (const auto &tex : reader.textures) {
		PackedByteArray pixels;
		pixels.resize(tex.pixels.size());
		memcpy(pixels.ptrw(), tex.pixels.data(), tex.pixels.size());
		Ref<Image> img = Image::create_from_data(tex.width, tex.height, false, Image::FORMAT_RGBA8, pixels);
		textures[String::utf8(tex.name.c_str())] = ImageTexture::create_from_image(img);
	}
	bool skinned = false, missing_texture = reader.skipped_textures;
	for (const auto &s : reader.surfaces) {
		skinned |= s.skinned;
		String name = String::utf8(s.name.c_str()).validate_node_name();
		Ref<SurfaceTool> st;
		st.instantiate();
		st->begin(Mesh::PRIMITIVE_TRIANGLES);
		for (auto index : s.indices) {
			const auto &v = s.vertices[index];
			if (s.has_uv) {
				st->set_uv(Vector2(v.uv[0], v.uv[1]));
			}
			if (s.has_color) {
				st->set_color(Color(v.rgba[0], v.rgba[1], v.rgba[2], v.rgba[3]));
			}
			if (s.has_normal) {
				st->set_normal(Vector3(v.normal[0], v.normal[1], v.normal[2]).normalized());
			}
			st->add_vertex(Vector3(v.xyz[0], v.xyz[1], v.xyz[2]));
		}
		if (!s.has_normal) {
			st->generate_normals();
		}
		if ((flags & IMPORT_GENERATE_TANGENT_ARRAYS) && s.has_uv) {
			st->generate_tangents();
		}
		st->index();
		Ref<StandardMaterial3D> material;
		material.instantiate();
		material->set_flag(BaseMaterial3D::FLAG_ALBEDO_FROM_VERTEX_COLOR, s.has_color);
		material->set_cull_mode(BaseMaterial3D::CULL_DISABLED);
		String tex = String::utf8(s.texture.c_str());
		if (textures.has(tex)) {
			material->set_texture(BaseMaterial3D::TEXTURE_ALBEDO, textures[tex]);
		} else if (!tex.is_empty()) {
			missing_texture = true;
		}
		Ref<ImporterMesh> mesh;
		mesh.instantiate();
		mesh->set_name(name);
		mesh->add_surface(Mesh::PRIMITIVE_TRIANGLES, st->commit_to_arrays(), TypedArray<Array>(), Dictionary(), material, name);
		ImporterMeshInstance3D *node = memnew(ImporterMeshInstance3D);
		node->set_mesh(mesh);
		node->set_name(name);
		const float *m = s.matrix;
		Basis basis(m[0], m[1], m[2], m[4], m[5], m[6], m[8], m[9], m[10]);
		if (!Math::is_zero_approx(basis.determinant())) {
			node->set_transform(Transform3D(basis, Vector3(m[3], m[7], m[11])));
		}
		root->add_child(node, true);
		node->set_owner(root);
	}
	if (skinned) {
		WARN_PRINT(path + ": imported raw static geometry. Bone transforms and animations are unsupported.");
	}
	if (missing_texture) {
		WARN_PRINT(path + ": one or more textures could not be resolved. Check the materials.");
	}
	if (error) {
		*error = OK;
	}
	return root;
}
