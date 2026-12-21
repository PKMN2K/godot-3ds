extends RefCounted
## One verified image per Studio session. Its path never goes into a project.
const Card = preload("ctr_image.gd")
const Context = preload("context.gd")
const Project = preload("independent.gd")
const Maps = preload("map_tools.gd")
const Moves = preload("move_profiles.gd")
const Terrain = preload("ultra_terrain.gd")
const REQUIRED := "Choose an Omega Ruby Rev 2 or Ultra Sun ROM first."
var path := ""
var plan := {}
var card := Card.new()
var error := ""
var modified := 0

func inspect(image: String, archive: String, report: Callable) -> bool:
	if not archive.is_empty():
		var result := Maps.run("unpack",[archive,image])
		if not result.ok:
			error = result.message
			return false
	if image.get_extension().to_lower() not in ["3ds","cci"]:
		error = "Choose a complete .3ds or .cci file. Extract split archives first."
		return false
	modified = FileAccess.get_modified_time(image)
	plan = card.inspect(image,report)
	if plan.is_empty():
		error = card.error if card.error else "Could not verify this game card."
		return false
	path = image
	if not valid():
		error = "The ROM changed during verification. Choose it again."
		return false
	return true

func valid() -> bool:
	if plan.is_empty() or not FileAccess.file_exists(path) or FileAccess.get_modified_time(path)!=modified:
		return false
	var file := FileAccess.open(path,FileAccess.READ)
	return file != null and file.get_length()==card.card_size

static func title_for(product: String) -> String:
	return "Ultra Sun" if product==Card.Sun.PRODUCT else "Omega Ruby Rev 2"

func title() -> String:
	return title_for(plan.product) if not plan.is_empty() else ""

func check_project(target: String) -> String:
	if not valid(): return REQUIRED
	if target==Card.TARGET:
		var saved := Context.read_table("cartridge")
		if saved.product!=plan.product:
			return "This ROM hack needs "+title_for(saved.product)+". Choose Change ROM."
		if saved.source_sha256!=plan.source_sha256:
			return "The ROM differs from this project's original. Choose the exact original image."
	elif target==Project.TARGET:
		var settings: Dictionary = Context.read_table("adventure").standalone
		# Existing standalone projects predate the product tag. MTE-OR defaults to Gen 6.
		var base: String = settings.get("base_product",Card.Sun.PRODUCT if settings.get("battle_generation",6)==7 else Card.PRODUCT)
		if base!=plan.product:
			return "This standalone project needs "+title_for(base)+". Choose Change ROM."
	return ""

func populate(tables: Dictionary) -> String:
	if not valid(): return REQUIRED
	var data: Dictionary = tables.adventure.standalone
	data.base_product = plan.product
	data.battle_generation = 7 if card.sun else 6
	var moves := Moves.from_sun(card) if card.sun else Moves.from_ruby(FileAccess.open(path,FileAccess.READ),card)
	if moves.has("error"): return moves.error
	tables.moves.merge(moves)
	if card.sun:
		tables.items.merge(preload("z_moves.gd").templates())
		var issue := Terrain.assign(data,path)
		if issue: return issue
	return "" if valid() else "The ROM changed while importing data. Choose it again."
