@tool
extends RefCounted
## Blob autotiling. Bit zero is north, then clockwise through north-west.
## Only the two incident cardinal neighbours can enable a diagonal.
const Brush = preload("brush.gd")
const DIRECTIONS := [Vector2i.UP, Vector2i(1,-1), Vector2i.RIGHT, Vector2i(1,1),
	Vector2i.DOWN, Vector2i(-1,1), Vector2i.LEFT, Vector2i(-1,-1)]
const RULES := "res://addons/map_painter/road_masks.txt"
var families := {}
var pending := {}


static func normalize(mask: int) -> int:
	var sides := mask & 0x55
	var left := (sides << 1) & 255
	var right := (sides >> 1) | ((sides & 1) << 7)
	return sides | (mask & left & right)


# Each library is independent. Match labelled path brushes, never a file
# name or an assumed order. Partial sets stay fully manual.
func register(names: Dictionary) -> void:
	var variants := {}
	for line in FileAccess.get_file_as_string(RULES).split("\n", false):
		var name := line.substr(4).strip_edges().to_lower()
		if not names.has(name) or names[name] == "":
			return
		variants[line.left(3).to_int()] = names[name]
	if variants.size() != 47:
		return
	var family: String = variants[255]
	var table := PackedStringArray()
	for mask in 256:
		table.append(variants[normalize(mask)])
	for code in variants.values():
		families[code] = {"id":family, "tiles":table}


func same(a: String, b: String) -> bool:
	return a == b or (families.has(a) and families.has(b) and families[a].id == families[b].id)


func touch(p: Vector2i) -> void:
	pending[p] = true
	for delta in DIRECTIONS:
		pending[p + delta] = true


func apply(map: Dictionary) -> void:
	# Resolve after a whole brush segment or fill. Changing the variant does
	# not change membership, so iteration order cannot change the result.
	for p in pending:
		var code := Brush.read(map,"ground",p)
		if not families.has(code):
			continue
		var mask := 0
		for i in 8:
			if same(code, Brush.read(map,"ground",p + DIRECTIONS[i])):
				mask |= 1 << i
		Brush._write(map,"ground",p,families[code].tiles[mask])
	pending.clear()
