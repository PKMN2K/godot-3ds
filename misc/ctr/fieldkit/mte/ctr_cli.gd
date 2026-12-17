extends SceneTree
## Headless entry point for the same source-backed target as Studio.
const Card = preload("ctr_image.gd")
const Store = preload("project_store.gd")
const Context = preload("context.gd")
var last := -10

func _progress(value: int, message: String) -> void:
	if value >= last + 10 or value == 100:
		print(value, "%  ", message)
		last = value

func _run(args: PackedStringArray) -> String:
	var card := Card.new()
	var store := Store.new()
	if args.size() in [3, 4] and args[0] == "import":
		var plan := card.inspect(args[1], _progress)
		if plan.is_empty():
			return card.error
		if args.size() == 4:
			plan.english_title = args[3]
		if not store.create_card(args[2], plan):
			return store.error
		print("Created ", Context.root, " with ", card.files.size(), " RomFS files in the source.")
		return ""
	if (args.size() == 4 and args[0] == "build") or (args.size() == 3 and args[0] == "checkpoint"):
		if not store.activate(args[1]):
			return store.error
		if not store.is_card():
			return "Select a 3DS source project."
		if args[0] == "checkpoint":
			return "" if store.pack(args[2]) else store.error
		if not card.build(args[2], args[3], Context.read_table("cartridge"), _progress):
			return card.error
		print("Built ", args[3], "  SHA-256 ", card.digest)
		return ""
	return "Use absolute paths after -- with import SOURCE.3ds NEW_DIRECTORY [ENGLISH_TITLE] or build project.mteproj SOURCE.3ds NEW_OUTPUT.3ds or checkpoint project.mteproj NEW_FILE.mtepack"

func _initialize() -> void:
	print(ProjectSettings.get_setting("application/config/name"), " (", Context.EDITION, ")")
	var error := _run(OS.get_cmdline_user_args())
	if not error.is_empty():
		printerr(error)
	quit(0 if error.is_empty() else 1)
