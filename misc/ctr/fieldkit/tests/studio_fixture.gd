extends "res://mte/rom_session.gd"
## Component tests inject a blank source in place of the ROM reader. The
## packaged application does not include this script or any test data.
static func instantiate():
	var studio = preload("res://mte/studio.tscn").instantiate()
	studio.rom = new()
	return studio

func valid() -> bool: return true
func title() -> String: return "Omega Ruby Rev 2"
func check_project(_target: String) -> String: return ""
func populate(_tables: Dictionary) -> String: return ""
