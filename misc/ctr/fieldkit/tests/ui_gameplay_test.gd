extends SceneTree
## Same private integration run as the shipped gameplay-check command.
func _initialize() -> void:
	var error:=preload("res://mte/gameplay_check.gd").new().run(OS.get_cmdline_user_args())
	if error: printerr(error)
	quit(int(not error.is_empty()))
