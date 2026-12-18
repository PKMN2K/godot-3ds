@tool
extends RefCounted
## Standalone only. Named instructions are shared by the form and the rule
## language. Both compile to the same bounded records in ability_data.h.
const MAX_RULES := 8
const MAX_LINES := 6
const EVENTS := {
	"enter":"Enter battle", "leave":"Switch out", "before":"Before using a move",
	"outgoing":"Calculate damage dealt", "incoming":"Calculate damage taken",
	"hit":"After dealing damage", "hurt":"After taking move damage", "ko":"Knock out a foe",
	"threshold":"HP falls to or below", "status":"Gain a status condition", "end":"End of turn",
	"weather":"Weather changes", "terrain":"Terrain changes", "map":"Enter a map",
	"step":"Complete a field step", "encounter":"Roll a wild encounter", "fishing":"Roll a fishing bite",
	"wild":"Generate a wild encounter"
}
const FIELD := ["map","step","encounter","fishing","wild"]
const GENERATION := ["attract","high_level","deter","synchronize","items","charm"]
const MOVES := ["before","outgoing","incoming","hit","hurt","ko"]
const LIMITS := {"every":"Every time","turn":"Once per turn","entry":"Once per entry","battle":"Once per battle"}
const TESTS := {
	"hp_le":["HP ≤ %","percent"],"hp_gt":["HP > %","percent"],
	"foe_hp_le":["Foe HP ≤ %","percent"],"foe_hp_gt":["Foe HP > %","percent"],
	"type":["Holder type","type"],"foe_type":["Foe type","type"],
	"status":["Holder status","health"],"foe_status":["Foe status","health"],
	"weather":["Weather","weather"],"terrain":["Terrain","terrain"],
	"battle":["Battle kind","battle"],"move":["Move type","type"],
	"category":["Category","category"],"contact":["Makes contact","yesno"],
	"critical":["Critical hit","yesno"],"match":["Effectiveness","match"],
	"time":["Time of day","time"]
}
const ACTIONS := {
	"raise":["Raise stat","target","stat","stages"],"lower":["Lower stat","target","stat","stages"],
	"inflict":["Inflict status","target","status"],"cure":["Cure status","target"],
	"heal":["Heal HP %","target","percent"],"chip":["Chip HP % (leave 1)","target","percent"],
	"weather":["Set weather","weather"],"terrain":["Set terrain","terrain"],
	"boost":["Boost damage %","percent"],"reduce":["Reduce damage %","percent"],
	"rate":["Encounter rate %","rate"],"pp":["Restore PP per move","points"],
	"attract":["Prefer wild type","type"],"high_level":["Raise wild levels"],
	"deter":["Avoid foes 5+ levels below"],"synchronize":["Copy lead nature"],
	"items":["Improve held item odds"],"charm":["Prefer opposite gender"]
}
const VALUES := {
	"target":{"self":"Holder","foe":"Opponent"},
	"stat":{"atk":"Attack","def":"Defense","spa":"Sp. Attack","spd":"Sp. Defense","spe":"Speed"},
	"health":{"healthy":"Healthy","sleep":"Sleep","paralysis":"Paralysis","freeze":"Freeze","burn":"Burn","poison":"Poison"},
	"weather":{"clear":"Clear","rain":"Rain","sun":"Sun","snow":"Snow","sand":"Sandstorm","fog":"Fog"},
	"terrain":{"lawn":"Lawn","path":"Path","sand":"Sand","stone":"Stone","water":"Water","bridge":"Bridge","grass":"Tall grass",
		"electric":"Electric","grassy":"Grassy","misty":"Misty","psychic":"Psychic"},
	"battle":{"wild":"Wild","trainer":"Trainer"},"category":{"physical":"Physical","special":"Special","status":"Status"},
	"yesno":{"no":"No","yes":"Yes"},"match":{"resisted":"Resisted","neutral":"Neutral","strong":"Super effective"},
	"time":{"day":"Day","night":"Night"}
}
const NUMBERS := {"percent":[1,100],"stages":[1,6],"rate":[0,200],"points":[1,99]}
const PRESETS := {
	"Intimidate":"on enter 100 every all\ndo lower foe atk 1",
	"Static Charge":"on hurt 30 turn all\nif contact yes\ndo inflict foe paralysis\ndo raise self spe 1",
	"Second Wind":"on threshold 100 battle all 33\ndo heal self 25\ndo cure self",
	"Rain Caller":"on enter 100 every all\ndo weather rain",
	"Rain Recovery":"on end 100 every all\nif weather rain\ndo heal self 6",
	"Grass Power":"on outgoing 100 every all\nif terrain grassy\nif move grass\ndo boost 50",
	"Illuminate / Arena Trap / No Guard":"on encounter 100 every all\ndo rate 200",
	"Stench / White Smoke / Quick Feet":"on encounter 100 every all\ndo rate 50",
	"Quiet Steps":"on encounter 100 every all\ndo rate 50",
	"Suction Cups / Sticky Hold":"on fishing 100 every all\ndo rate 200",
	"Static (field)":"on wild 50 every all\ndo attract electric",
	"Magnet Pull":"on wild 50 every all\ndo attract steel",
	"Pressure / Hustle / Vital Spirit":"on wild 50 every all\ndo high_level",
	"Intimidate / Keen Eye (field)":"on wild 50 every all\ndo deter",
	"Synchronize (field)":"on wild 50 every all\ndo synchronize",
	"Compound Eyes":"on wild 100 every all\ndo items",
	"Cute Charm (field)":"on wild 67 every all\ndo charm"
}

static func options(kind: String, types: Dictionary, event: String) -> Dictionary:
	if kind=="type":
		var names := {}
		for key in types: names[key] = types[key].name
		return names
	if kind=="status":
		var states := VALUES.health.duplicate()
		states.erase("healthy")
		return states
	if kind=="target" and (event in FIELD or event=="ko"):
		return {"self":"Holder"}
	if kind=="terrain" and event in FIELD:
		var tiles := {}
		for key in VALUES.terrain.keys().slice(0,7): tiles[key] = VALUES.terrain[key]
		return tiles
	return VALUES[kind]

static func allowed(event: String, test: bool) -> Dictionary:
	var fields := {}
	for op in (TESTS if test else ACTIONS):
		if test:
			if op in ["move","category","contact","critical","match"] and event not in MOVES: continue
			if op in ["critical","match"] and event=="before": continue
			if event in FIELD and (op.begins_with("foe_") or op=="battle"): continue
		else:
			if event=="wild":
				if op not in GENERATION: continue
			elif op in GENERATION: continue
			elif event in FIELD:
				if op not in ["heal","cure","pp","rate"]: continue
				if (op=="rate") != (event in ["encounter","fishing"]): continue
			elif op in ["rate","pp"]: continue
			if op in ["boost","reduce"] and event not in ["outgoing","incoming"]: continue
		fields[op] = (TESTS if test else ACTIONS)[op][0]
	return fields

static func instruction(op: String, test: bool, types: Dictionary, event: String) -> Array:
	var line := [op]
	for kind in (TESTS if test else ACTIONS)[op].slice(1):
		if kind in NUMBERS:
			line.append({"percent":25,"rate":50}.get(kind,1))
		else:
			line.append(options(kind,types,event).keys()[0])
	return line

static func new_rule(event := "enter") -> Dictionary:
	var effect := ["raise","self","atk",1]
	if event=="encounter": effect = ["rate",50]
	elif event=="fishing": effect = ["rate",200]
	elif event=="wild": effect = ["synchronize"]
	elif event in FIELD: effect = ["heal","self",5]
	elif event in ["outgoing","incoming"]: effect = ["boost" if event=="outgoing" else "reduce",25]
	return {"event":event,"chance":100,"limit":"every","match":"all","threshold":33,
		"conditions":[],"effects":[effect]}

static func whole(value, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and floor(value)==value and value>=low and value<=high

static func line_error(line, test: bool, types: Dictionary, event: String) -> String:
	if not line is Array or line.is_empty() or not line[0] is String or not allowed(event,test).has(line[0]):
		return "Choose a supported "+("condition" if test else "effect")+" for "+EVENTS[event]+"."
	var spec: Array = (TESTS if test else ACTIONS)[line[0]]
	if line.size()!=spec.size(): return "Expected "+line[0]+" "+ " ".join(spec.slice(1))+"."
	for i in range(1,spec.size()):
		var kind: String = spec[i]
		if kind in NUMBERS:
			var bounds: Array = NUMBERS[kind]
			if not whole(line[i],bounds[0],bounds[1]):
				return "Use a whole number from %d to %d for %s." % [bounds[0],bounds[1],spec[0]]
		elif not line[i] is String or not options(kind,types,event).has(line[i]):
			return "Unknown "+kind+" for "+line[0]+"."
	return ""

static func rule_error(r, types: Dictionary) -> String:
	if not r is Dictionary or r.size()!=7 or not r.get("event") is String or not EVENTS.has(r.event):
		return "Choose an ability trigger."
	if not whole(r.get("chance"),1,100) or not whole(r.get("threshold"),1,99):
		return "Use 1–100% chance and a 1–99% HP threshold."
	if not r.get("limit") is String or not LIMITS.has(r.limit) or (r.event in FIELD and r.limit!="every"):
		return "Check the activation limit. Field rules use Every time."
	if r.get("match") not in ["any","all"]: return "Choose All or Any."
	for group in ["conditions","effects"]:
		if not r.get(group) is Array or r[group].size()>MAX_LINES or (group=="effects" and r.effects.is_empty()):
			return "Use up to %d conditions and 1–%d effects." % [MAX_LINES,MAX_LINES]
		for line in r[group]:
			var issue := line_error(line,group=="conditions",types,r.event)
			if issue: return issue
	return ""

static func validate(rules, types: Dictionary) -> String:
	if not rules is Array or rules.size()>MAX_RULES: return "Use up to %d rules." % MAX_RULES
	for i in rules.size():
		var issue := rule_error(rules[i],types)
		if issue: return "Rule %d • %s" % [i+1,issue]
	return ""

# The script is an alternative editor for the rule list. No project code is executed.
static func source(rules: Array) -> String:
	var lines := PackedStringArray()
	for r in rules:
		if not lines.is_empty(): lines.append("")
		var start := "on %s %d %s %s" % [r.event,r.chance,r.limit,r.match]
		if r.event=="threshold": start += " "+str(int(r.threshold))
		lines.append(start)
		for group in ["conditions","effects"]:
			for line in r[group]:
				var tokens := PackedStringArray()
				for token in line: tokens.append(token if token is String else str(int(token)))
				lines.append(("if " if group=="conditions" else "do ")+" ".join(tokens))
	return "\n".join(lines)

static func parse(program: String, types: Dictionary) -> Dictionary:
	if program.length()>16384: return {"error":"Limit ability scripts to 16,384 characters."}
	var result := []
	var current := {}
	var index := 0
	for raw in program.split("\n"):
		index += 1
		var prefix := "Line %d • " % index
		var line := raw.strip_edges().replace("\t"," ")
		if line.is_empty(): continue
		var words := Array(line.split(" ",false))
		for word in words:
			if word.length()>3 and word.is_valid_int(): return {"error":prefix+"Enter a number with up to three digits."}
		var command: String = words.pop_front()
		if command=="on":
			if not current.is_empty() and current.effects.is_empty(): return {"error":prefix+"Add an effect to the previous rule."}
			if result.size()>=MAX_RULES: return {"error":prefix+"Too many rules."}
			if words.size()<4 or not EVENTS.has(words[0]) or not words[1].is_valid_int() or words.size()!=(5 if words[0]=="threshold" else 4):
				return {"error":prefix+"Use on <trigger> <chance> <limit> <all|any> and add HP % for threshold."}
			current = new_rule(words[0])
			current.chance = int(words[1])
			current.limit = words[2]
			current.match = words[3]
			if current.event=="threshold":
				if not words[4].is_valid_int(): return {"error":prefix+"Enter an HP percentage."}
				current.threshold = int(words[4])
			var issue := rule_error(current,types)
			if issue: return {"error":prefix+issue}
			current.effects = []
			result.append(current)
		elif command in ["if","do"] and not current.is_empty():
			var test := command=="if"
			if test and not current.effects.is_empty(): return {"error":prefix+"Place conditions before effects."}
			var items: Array = current.conditions if test else current.effects
			if items.size()>=MAX_LINES: return {"error":prefix+"Too many instructions in this rule."}
			for i in range(1,words.size()):
				if words[i].is_valid_int(): words[i] = int(words[i])
			var issue := line_error(words,test,types,current.event)
			if issue: return {"error":prefix+issue}
			items.append(words)
		else:
			return {"error":prefix+"Start with on, then use if or do."}
	var error := validate(result,types)
	return {"error":error} if error else {"rules":result}

static func extended(abilities: Dictionary, moves: Dictionary) -> bool:
	for a in abilities.values():
		if not a.get("rules",[]).is_empty(): return true
	for move in moves.values():
		if move.get("contact",false): return true
	return false

static func write(buffer: StreamPeerBuffer, rules: Array, types: Array) -> void:
	buffer.put_u32(rules.size())
	for r in rules:
		for n in [EVENTS.keys().find(r.event),r.chance,LIMITS.keys().find(r.limit),int(r.match=="any"),
				r.threshold,r.conditions.size(),r.effects.size(),0]:
			buffer.put_u8(int(n))
		for group in ["conditions","effects"]:
			var ops: Dictionary = TESTS if group=="conditions" else ACTIONS
			for line in r[group]:
				buffer.put_u8(ops.keys().find(line[0]))
				for i in range(1,4):
					var value := 0
					if i<line.size():
						var kind: String = ops[line[0]][i]
						if kind in NUMBERS: value = int(line[i])
						elif kind=="type": value = types.find(line[i])
						elif kind=="status": value = VALUES.health.keys().find(line[i])
						elif kind=="stat": value = VALUES.stat.keys().find(line[i])+1
						else: value = VALUES[kind].keys().find(line[i])
					buffer.put_u8(value)
