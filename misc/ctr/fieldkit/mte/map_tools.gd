extends RefCounted
## Only the installed companion may run. A project can supply data, never a launcher.
const WORLD := "data/world.tsv"
const DELTA := "data/field.mted"
const PENDING := "MapWork/pending"
const INDEX := "MapWork/zones.tsv"
const FINISH := "Close the map window and use World → Sync map changes before continuing."

static func validate(root: String, fingerprint: String) -> String:
	var file := root.path_join(DELTA)
	if not FileAccess.file_exists(file):
		return ""
	var stream := FileAccess.open(file, FileAccess.READ)
	if not stream or stream.get_length() < 74 or stream.get_length() > 64 * 1024 * 1024:
		return "Invalid map change file."
	var data := stream.get_buffer(stream.get_length() - 32)
	if data.slice(0, 4).hex_encode() != "4d544401" or data.slice(4, 36).hex_encode() != fingerprint:
		return "Map changes belong to a different image or format."
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(data)
	if sha.finish() != stream.get_buffer(32):
		return "The map change file is damaged. Restore an intact checkpoint."
	return ""

static func run(mode: String, args: Array) -> Dictionary:
	var home := OS.get_environment("MTE_MAP_HOME")
	if home.is_empty():
		home = ProjectSettings.globalize_path("res://").path_join("../MapWorkshop").simplify_path()
	var launcher := home.path_join("Porymap3D.exe")
	var command := PackedStringArray()
	var jar := home.path_join("app/Porymap3D.jar")
	if not FileAccess.file_exists(jar):
		return {"ok":false, "message":"Install the MTE-OR MapWorkshop folder beside fieldkit or set MTE_MAP_HOME."}
	if OS.has_feature("windows"):
		if not FileAccess.file_exists(launcher):
			return {"ok":false, "message":"Extract the entire MTE-OR Windows package including MapWorkshop."}
	else:
		launcher = "java"
		command.append_array(["-Xmx1536m", "-cp", jar + ":" + home.path_join("app/lib/*"), "ctrmap.setup.MteMaps"])
	var receipt := ProjectSettings.globalize_path("user://map-" + Crypto.new().generate_random_bytes(16).hex_encode() + ".txt")
	command.append_array([mode, receipt])
	command.append_array(PackedStringArray(args))
	var log_output := []
	var code := OS.execute(launcher, command, log_output, true)
	if FileAccess.file_exists(receipt):
		var result := FileAccess.get_file_as_string(receipt)
		DirAccess.remove_absolute(receipt)
		return {"ok":code == 0 and result.begins_with("OK\n"), "message":result.get_slice("\n", 1)}
	if code == 0 and mode == "edit":
		return run("sync", args.slice(0, 3))
	return {"ok":false, "message":"Map tool stopped (exit %d). Check the installation and sync again. %s" % [code, "\n".join(log_output).right(260)]}
