extends SceneTree
## Optional private fixture: pass the path to the extracted MTE/moves.json.
const Profiles = preload("res://mte/move_profiles.gd")

func _initialize() -> void:
	var allowed := 0
	for id in range(622, 729):
		var expected := (id >= 659 and id <= 694) or (id >= 704 and id <= 718) or (id >= 720 and id <= 722)
		assert(Profiles.valid({"serial":id}) == expected)
		if expected: allowed += 1
	assert(allowed == 54)
	var packet := PackedByteArray()
	packet.resize(32820)
	packet.encode_u32(0, 0x3158464d)
	packet.encode_u32(4, 60)
	packet.encode_u32(8, 1)
	packet.encode_u32(24, 20)
	packet.encode_u16(32802, 30)
	assert(Profiles.valid_presentation(packet))
	for offset in [0,4,8,12,16,20,24,28,32800,32804,32808]:
		var broken := packet.duplicate()
		broken.encode_u32(offset, 0xffffffff)
		assert(not Profiles.valid_presentation(broken))
	var args := OS.get_cmdline_user_args()
	if args.size():
		var rows := Profiles.from_pack(args[0], {})
		assert(rows.size() == 54, str(rows.get("error","")))
		for id in range(622, 729):
			assert(Profiles.valid({"serial":id}) == rows.has("move_%03d" % id))
		assert(Profiles.from_pack(args[0], rows) == rows)
		assert(Profiles.from_pack(args[0], {"other":{"serial":662}}).has("error"))
		assert(Profiles.from_pack(args[0], {"move_662":{"serial":0}}).has("error"))
		print("Verified 54 imported moves and both conflict guards.")
	print("Move ID and animation validation passed.")
	quit()
