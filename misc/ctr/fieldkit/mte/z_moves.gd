extends RefCounted
## A signature is a held crystal ID, a required move serial and an output serial.
## Text and project record order never determine eligibility.
const Labels = preload("ultra_labels.gd")
const SIGNATURE := {
	"794":[344,658], "798":[662,695], "799":[663,696], "800":[664,697],
	"801":[717,698], "802":[712,699], "803":[85,700], "804":[416,701],
	"805":[387,702], "806":[94,703], "836":[85,719], "921":[713,724],
	"922":[714,725], "923":[722,723], "924":[583,726], "925":[444,727],
	"926":[691,728]
}
const BONUS := {
	0:"Power called move / no bonus",1:"Attack +1",2:"Attack +2",3:"Attack +3",
	4:"Defense +1",5:"Defense +2",6:"Defense +3",7:"Sp. Attack +1",8:"Sp. Attack +2",9:"Sp. Attack +3",
	10:"Sp. Defense +1",11:"Sp. Defense +2",12:"Sp. Defense +3",13:"Speed +1",14:"Speed +2",15:"Speed +3",
	16:"Accuracy +1",17:"Accuracy +2",18:"Accuracy +3",19:"Evasion +1",20:"Evasion +2",21:"Evasion +3",
	22:"All five stats +1",23:"All five stats +2",24:"All five stats +3",25:"Focus energy",
	26:"Reset lowered stats",27:"Restore full HP",28:"Restore replacement HP",29:"Draw attacks",30:"Curse (Ghost / other)"
}

static func choices(label: String) -> Dictionary:
	var options := {}
	options[""] = label
	for code in SIGNATURE:
		options[code] = "%s  /  %s" % [Labels.LOOKUP.items[int(code)],Labels.LOOKUP.moves[SIGNATURE[code][0]]]
	return options

static func templates() -> Dictionary:
	var items := {}
	for i in 18:
		var type: String = preload("battle_data.gd").TYPES[i]
		items["crystal_"+type] = {"name":Labels.LOOKUP.items[776+i],"effect":"hold","held":"z_crystal",
				"element":type,"price":0,"description":"Enables a "+type.capitalize()+" Z-Move once per battle."}
	for code in SIGNATURE:
		var pair: Array = SIGNATURE[code]
		items["signature_"+code] = {"name":Labels.LOOKUP.items[int(code)],"effect":"hold","held":"z_crystal",
				"z_signature":code,"price":0,"description":"Changes %s into %s for a compatible holder." % [
						Labels.LOOKUP.moves[pair[0]],Labels.LOOKUP.moves[pair[1]]]}
	return items

static func battle_items() -> Dictionary:
	var rows := templates()
	rows.adrenaline_orb = {"name":"Adrenaline Orb","effect":"orb","price":300,
		"description":"Encourages a lone wild opponent to call more allies."}
	return rows

static func item_issue(item: Dictionary) -> String:
	if item.get("held")=="memory" and (item.get("effect")!="hold" or not item.get("element","")):
		return "Set the Memory's held type."
	var code = item.get("z_signature","")
	if code!="":
		if not code is String or not SIGNATURE.has(code) or item.get("held")!="z_crystal" or item.get("effect")!="hold":
			return "Select a valid signature Z-Crystal."
		if item.get("element","")!="": return "A signature crystal cannot also be a type crystal."
	elif item.get("held","")=="z_crystal" and (item.get("effect")!="hold" or not item.get("element","")):
		return "Choose the Z-Crystal type."
	return ""

# A signature must resolve to one powered move. The base move is checked by
# serial at battle time, so users can keep several copies with different PP.
static func resolve(species: Dictionary, moves: Dictionary) -> Dictionary:
	var slots := {}
	var by_serial := {}
	var index := 0
	for row in moves.values():
		index += 1
		var serial := int(row.get("serial",0))
		by_serial[serial] = 0 if by_serial.has(serial) else index
	for mon in species.values():
		var code = mon.get("z_signature","")
		if code=="": continue
		if not code is String or not SIGNATURE.has(code): return {"error":"Unknown signature Z-Crystal."}
		var serial: int = SIGNATURE[code][1]
		if not by_serial.get(serial,0):
			return {"error":"%s needs exactly one %s record (move %d)." % [mon.name,Labels.LOOKUP.moves[serial],serial]}
		slots[code] = by_serial[serial]
	return slots
