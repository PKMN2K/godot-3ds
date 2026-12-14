// SPDX-License-Identifier: MIT
#pragma once
#include "editor/export/editor_export_platform.h"
#include "editor/import/3d/resource_importer_scene.h"

class BCHSceneImporter : public EditorSceneFormatImporter {
	GDCLASS(BCHSceneImporter, EditorSceneFormatImporter);

public:
	void get_extensions(List<String> *extensions) const override { extensions->push_back("bch"); }
	Node *import_scene(const String &path, uint32_t flags, const HashMap<StringName, Variant> &options,
			List<String> *missing, Error *error) override;
};

class CTRExport : public EditorExportPlatform {
	GDCLASS(CTRExport, EditorExportPlatform);
	String tool(const String &file) const;

public:
	String get_name() const override { return "Nintendo 3DS"; }
	String get_os_name() const override { return "Nintendo 3DS"; }
	Ref<Texture2D> get_logo() const override;
	void get_preset_features(const Ref<EditorExportPreset> &, List<String> *out) const override { out->push_back("arm32"); }
	void get_platform_features(List<String> *out) const override { out->push_back("ctr"); }
	List<String> get_binary_extensions(const Ref<EditorExportPreset> &) const override {
		List<String> r;
		r.push_back("3ds");
		r.push_back("cci");
		r.push_back("3dsx");
		return r;
	}
	void get_export_options(List<ExportOption> *out) const override;
	bool has_valid_export_configuration(const Ref<EditorExportPreset> &, String &reason, bool &missing, bool debug = false) const override;
	bool has_valid_project_configuration(const Ref<EditorExportPreset> &, String &reason) const override;
	Error export_project(const Ref<EditorExportPreset> &preset, bool debug, const String &path, BitField<DebugFlags> flags = 0) override;
};
