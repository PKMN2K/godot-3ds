@tool
extends RefCounted
## These wire indices match standalone/field_data.h. Keys survive renames.
const HABITATS := {"grass":"Tall grass","cave":"Cave floor","surf":"Surfing","fish":"Old Rod","good_rod":"Good Rod","super_rod":"Super Rod","seaweed":"Underwater seaweed","rock_smash":"Rock Smash","sand":"Deep sand"}
const ITEMS := {"heal":"Restore HP","catch":"Capture","hold":"Held or key item","cure":"Cure status","revive":"Revive","repel":"Repel","orb":"Adrenaline Orb"}
const BALLS := {"normal":"Standard","great":"Great • 1.5×","ultra":"Ultra • 2×","net":"Net • Water or Bug","dive":"Dive • water","nest":"Nest • low level","repeat":"Repeat • owned","timer":"Timer • long battle","quick":"Quick • first turn","dusk":"Dusk • night or cave","master":"Always catches","heal":"Heal after capture"}
const HELD := {"none":"None","leftovers":"Recover 1/16 each turn","oran":"Restore 10 HP once","sitrus":"Restore 1/4 HP once","lum":"Cure status once","band":"Boost physical power","glasses":"Boost special power","sash":"Survive at full HP once","cleanse":"Cleanse Tag / Pure Incense (2/3 encounter rate)","z_crystal":"Z-Crystal (Ultra Sun)","memory":"Memory (RKS System)"}
const CURES := {"any":"Any major condition","sleep":"Sleep","paralysis":"Paralysis","freeze":"Freeze","burn":"Burn","poison":"Poison"}
const SKILLS := {"normal":"Standard","swift":"Never miss","crit":"High critical rate","mercy":"Leave at least 1 HP","guard":"Protect this turn","recover":"Restore half HP","barrage":"Hit 2–5 times","toxic":"Badly poison","rain":"Call rain","sun":"Bring sunlight","sand":"Raise sandstorm","hail":"Start hail"}
const STAGES := ["","atk","def","spa","spd","spe","accuracy","evasion"]

# The low two bits remain the original habitat. Reserve the high word
# for the rod so battle formation and the guest species stay independent.
static func habitat_code(method: String) -> int:
	var index := HABITATS.keys().find(method)
	return index if index <= 3 else 3 | ((index - 3) << 16)

static func slot_weights(pool: String) -> Array:
	match pool:
		"grass","cave","sand","seaweed": return [10,10,10,10,10,10,10,10,10,5,4,1]
		"surf","rock_smash": return [50,30,15,4,1]
		"fish","good_rod","super_rod","grass_horde","cave_horde": return [60,35,5]
	return []

static func parameter(row: Dictionary) -> int:
	match row.effect:
		"heal": return int(row.get("amount",20))
		"catch": return BALLS.keys().find(row.get("ball","normal"))
		"hold": return HELD.keys().find(row.get("held","none"))
		"cure": return CURES.keys().find(row.get("cure","any"))
		"revive": return int(row.get("amount",50))
		"repel": return int(row.get("amount",100))
		"orb": return 0
	return -1

static func needs_rules(maps: Dictionary, species: Dictionary, items: Dictionary, moves: Dictionary, data: Dictionary) -> bool:
	if not data.get("pokedex",{}).is_empty(): return true
	for map in maps.values():
		for row in map.get("encounters",[]):
			if row.get("method","grass")!="grass": return true
	for row in species.values():
		# The species form writes explicit zeros when saving an unrelated edit.
		if row.get("growth",0)!=0: return true
		if row.get("ev",{}).values().any(func(v): return v!=0): return true
		if row.get("wild",[]).any(func(id): return id!=""): return true
	for row in items.values():
		if ITEMS.keys().find(row.effect)>2 or parameter(row)!=(20 if row.effect=="heal" else 0): return true
	for row in moves.values():
		if row.get("skill","normal")!="normal" or row.get("stage","") in ["accuracy","evasion"]: return true
	return false
