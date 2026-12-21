@tool
extends RefCounted
## Standalone move properties. Keep the wire order in sync with standalone/game.cpp.
const Targets := {"select":"Select combatant","either":"Self or ally","ally":"Ally","foe":"One opponent","nearby":"Everyone except user","opponents":"All opponents","team":"Own team","self":"User","everyone":"Everyone","random":"Random foe","field":"Whole field","enemy_side":"Opponent side","side":"Own side","react":"Reactive"}
const PartySizes := {"single":"Single","double":"Double","horde":"Horde"}
# DllBattle selects individual scripts by bit. Double battles also use bit 7.
const TrainerAI := {"0":"Random moves","1":"Basic","3":"Basic + Strong","5":"Basic + Expert",
	"7":"Basic + Strong + Expert","256":"Lenient","257":"Basic + Lenient"}
const Stats := ["","atk","def","spa","spd","spe","accuracy","evasion"]
const Conditions := ["","paralysis","sleep","freeze","burn","poison"]
# Canonical project keys are fallback bindings. An explicit serial, including
# zero for custom behavior, always wins. Never infer identity from display text.
const FIELD_SERIAL := {"cut":15,"fly":19,"surf":57,"strength":70,"dig":91,"teleport":100,"waterfall":127,
	"flash":148,"sweet_scent":230,"rock_smash":249,"dive":291}

static func field_bindings(moves: Dictionary) -> void:
	for id in FIELD_SERIAL:
		if moves.has(id) and not moves[id].has("serial"):
			moves[id] = moves[id].duplicate()
			moves[id].serial = FIELD_SERIAL[id]

const Limits := {"routine":419,"serial":728,"flinch":100,"critical":6,"hits":102,"ailment":255,"flags":65535}
const Defaults := {
	0:"Custom / standard",7:"Self-destruct",8:"Dream drain",9:"Mirror last move",25:"Clear all stages",26:"Bide",27:"Rampage",
	28:"Force switch",30:"Adopt move type",32:"Recover",33:"Bad poison",34:"Scatter coins",35:"Light Screen",36:"Random status",
	37:"Rest",38:"One-hit KO",40:"Half current HP",41:"40 damage",42:"Binding",45:"Crash on miss",46:"Mist",47:"Focus Energy",
	49:"Confuse",57:"Transform",65:"Reflect",79:"Substitute",80:"Recharge",81:"Rage",82:"Mimic",83:"Metronome",84:"Leech Seed",
	85:"No effect",86:"Disable",87:"Level damage",88:"Variable level damage",89:"Physical counter",90:"Encore",91:"Pain Split",
	94:"Lock on",95:"Sketch",97:"Sleep Talk",98:"Destiny Bond",99:"Flail",100:"Cut PP",101:"Nonlethal",104:"Three rising hits",
	105:"Steal item",106:"Trap",107:"Nightmare",109:"Curse",111:"Protect",112:"Spikes",114:"Perish Song",115:"Sandstorm",
	116:"Endure",117:"Rollout",119:"Fury Cutter",120:"Attract",121:"Friendship power",124:"Safeguard",126:"Magnitude",
	127:"Baton Pass",128:"Pursuit",129:"Spin away hazards",130:"20 damage",132:"Weather recovery",135:"Hidden Power",136:"Rain",
	137:"Sun",142:"Belly Drum",143:"Psych Up",144:"Special counter",148:"Delayed strike",151:"Solar charge",153:"Flee",
	155:"Fly",158:"First-turn flinch",160:"Stockpile",161:"Spit Up",162:"Swallow",164:"Hail",165:"Torment",169:"Facade",
	170:"Focus Punch",172:"Redirect",174:"Charge",175:"Taunt",176:"Helping Hand",177:"Swap items",178:"Copy ability",179:"Wish",
	180:"Assist",181:"Ingrain",183:"Magic Coat",184:"Recycle",185:"Revenge",186:"Break screens",187:"Yawn",188:"Knock Off",
	189:"Endeavor",190:"HP-scaled eruption",191:"Skill Swap",192:"Imprison",193:"Refresh",194:"Grudge",195:"Snatch",
	196:"Heavy target",201:"Mud Sport",203:"Weather Ball",210:"Water Sport",214:"Roost",215:"Gravity",219:"Gyro Ball",
	220:"Healing Wish",221:"Brine",223:"Feint",225:"Tailwind",226:"Random stat boost",227:"Metal Burst",228:"Pivot",
	230:"Payback",231:"Assurance",232:"Embargo",233:"Fling",234:"Psycho Shift",235:"Trump Card",236:"Heal Block",
	238:"Power Trick",239:"Suppress ability",240:"Lucky Chant",241:"Me First",242:"Copycat",243:"Power Swap",244:"Guard Swap",
	245:"Punishment",246:"Last Resort",248:"Sucker Punch",249:"Toxic Spikes",250:"Heart Swap",251:"Aqua Ring",252:"Magnet Rise",
	255:"Dive",256:"Dig",258:"Defog",259:"Trick Room",266:"Stealth Rock",270:"Lunar Dance",272:"Vanish",278:"Wide Guard",
	279:"Guard Split",280:"Power Split",281:"Wonder Room",282:"Use physical defense",283:"Venoshock",285:"Telekinesis",
	286:"Magic Room",287:"Ground target",288:"Always critical",289:"Splash to adjacent foes",291:"Heavy user",293:"Electro Ball",
	294:"Soak",297:"Foul Play",299:"Pass ability",300:"After You",301:"Round",302:"Echoed Voice",303:"Ignore defenses",
	304:"Clear target stages",305:"Stored Power",306:"Quick Guard",307:"Ally Switch",308:"Shell Smash",309:"Heal Pulse",310:"Hex",
	311:"Sky Drop",313:"Damaging forced switch",314:"Burn berry",315:"Quash",316:"Growth",317:"Acrobatics",318:"Reflect Type",
	319:"Retaliate",320:"Final Gambit",323:"Bestow",324:"Water pledge",325:"Fire pledge",326:"Grass pledge",337:"Dual-type attack",
	339:"Rototiller",340:"Sticky Web",341:"KO boost",342:"Add Ghost type",344:"Ion Deluge",346:"Parting Shot",347:"Invert stages",
	349:"Crafty Shield",350:"Flower Shield",351:"Grassy Terrain",352:"Misty Terrain",353:"Electrify",354:"Fairy Lock",
	355:"King's Shield",361:"Spiky Shield",363:"Venom Drench",365:"Geomancy",367:"Happy Hour",368:"Electric Terrain",
	372:"Ground flying targets",373:"Trap on hit",375:"Add Grass type",376:"Mat Block",377:"Powder",379:"Freeze-Dry"
}

static func advanced(maps: Dictionary,species: Dictionary,trainers: Dictionary,moves: Dictionary,items: Dictionary) -> bool:
	for item in items.values():
		if item.get("element",""): return true
	for m in maps.values():
		for e in m.get("encounters",[]):
			if e.get("formation","single")!="single": return true
	for t in trainers.values():
		if t.has("ai") or not t.get("bag",[]).is_empty() or t.get("double",false) or t.party.any(func(p): return p.get("held","")!=""): return true
	for p in species.values():
		if p.get("mega","") or p.get("song_form","") or not p.get("egg",[]).is_empty(): return true
	for m in moves.values():
		if m.has("aim") or m.has("changes") or m.has("sure"): return true
		for k in Limits:
			if m.has(k): return true
	return false

static func valid(row: Dictionary) -> bool:
	if row.has("z_bonus"):
		var bonus = row.z_bonus
		if row.get("category")!="status" or not (bonus is float or bonus is int) or bonus!=floor(bonus) or bonus<0 or bonus>30:
			return false
	var power = row.get("z_power",0)
	if not (power is float or power is int) or power!=floor(power) or power<0 or power>255: return false
	if not Targets.has(row.get("aim","select")) or not row.get("sure",false) is bool: return false
	for key in Limits:
		var n=row.get(key,0)
		if not (n is float or n is int) or n!=floor(n) or n<0 or n>Limits[key]: return false
	if not int(row.get("hits",0)) in [0,34,51,82,102]: return false
	var changes=row.get("changes",[])
	if not changes is Array or changes.size()>3: return false
	for c in changes:
		if not c is Array or c.size()!=3: return false
		for n in c:
			if not (n is float or n is int) or n!=floor(n): return false
		if c[0]<1 or c[0]>8 or abs(c[1])>6 or c[2]<1 or c[2]>100: return false
	return true

static func write(move: Dictionary, word: Callable) -> void:
	for key in Limits: word.call(move.get(key,0))
	var aim := "self" if move.get("skill","") in ["guard","recover","rain","sun","hail","sand"] or (move.category=="status" and move.get("self",false)) else "select"
	word.call(Targets.keys().find(move.get("aim",aim)))
	word.call(int(move.get("sure",false)))
	var changes: Array=move.get("changes",[])
	word.call(changes.size())
	for change in changes:
		for v in change: word.call(v)

static func decode(b: PackedByteArray, id: int, title: String) -> Dictionary:
	# Gen 7 stores its Z fields at 30..35. Contact and other flags moved to 36.
	var flags := b.decode_u16(36 if b.size()==40 else 32)
	var recoil := b.decode_s8(18)
	var status := int(b[8])
	var row := {"name":title,"type":preload("battle_data.gd").CARD_TYPES[b[0]],"category":["status","physical","special"][b[2]],
		"power":b[3],"pp":b[5],"accuracy":clampi(b[4],1,100),"sure":b[4]==101,"priority":b.decode_s8(6),
		"serial":id,"routine":b.decode_u16(16),"hits":b[7],"critical":b[14],"flinch":b[15],"flags":flags,
		"ailment":status,"contact":bool(flags&1),"aim":Targets.keys()[b[20]],"chance":maxi(1,b[10]) if b[10] else 100}
	# 33 is the status bonus. The following bytes are unrelated field metadata.
	if b.size()==40 and b[2]==0 and id!=702:
		row.z_bonus = b[33]
	if b.size()==40 and b[2]!=0 and b.decode_u16(30) in range(622,658):
		row.z_power = b[32]
	if status>0 and status<6: row.status=Conditions[status]
	if recoil<0: row.recoil=-recoil/100.0
	if recoil>0: row.drain=recoil/100.0
	if b[1]==7: row.self=true
	var changes := []
	for i in 3:
		if b[21+i]: changes.append([b[21+i],b.decode_s8(24+i),b[27+i] if b[27+i] else 100])
	if changes.size()==1 and changes[0][0]<8 and not status:
		row.stage=Stats[changes[0][0]]
		row.change=changes[0][1]
		row.chance=changes[0][2]
	elif not changes.is_empty(): row.changes=changes
	return row

static func from_sun(reader) -> Dictionary:
	var labels: Array = preload("ultra_labels.gd").LOOKUP.moves
	var table: Dictionary = reader.sun.tables.rows.moves
	if table.size()!=728 or labels.size()<=728:
		return {"error":"The complete Ultra Sun move archive is required."}
	var result := {}
	for id in range(1,729):
		var b: PackedByteArray = table[str(id)][1]
		if b.size()!=40 or b[0]>=18 or b[2]>2 or b[20]>=Targets.size():
			return {"error":"Invalid Ultra Sun move %d." % id}
		var move := decode(b,id,labels[id])
		if not valid(move): return {"error":"Unsupported Ultra Sun move %d." % id}
		result["move_%03d" % id] = move
	return result

static func from_image(path: String, sun_only := false) -> Dictionary:
	var source:=FileAccess.open(path,FileAccess.READ)
	var reader:=preload("ctr_image.gd").new()
	if not source or not reader._scan(source): return {"error":reader.error if reader.error else "Choose Omega Ruby Rev 2 or Ultra Sun."}
	if reader.sun: return from_sun(reader)
	if sun_only: return {"error":"Ultra Sun projects require the Gen 7 move table from Ultra Sun."}
	var card:=preload("pokemon_card.gd").new()
	var error:=card.read(path,reader._records)
	if error: return {"error":error}
	return from_ruby(source,reader,card.tables.moves)

# Both generations share the first 621 move IDs. Use the bundled English
# labels on new projects, so startup needs no external map companion.
static func from_ruby(source: FileAccess,reader,names := {}) -> Dictionary:
	if not source: return {"error":"The source ROM is no longer available."}
	var labels: Array = preload("ultra_labels.gd").LOOKUP.moves
	var file: Array=reader.files.get("a/1/8/9",[])
	if file.size()!=2 or file[1]!=24972: return {"error":"Unexpected move archive."}
	source.seek(reader._data+file[0])
	var raw:=source.get_buffer(file[1])
	if raw.size()!=file[1] or raw.decode_u32(16)!=84 or raw.decode_u16(84)!=0x4457 or raw.decode_u16(86)!=622:
		return {"error":"Unsupported move record layout."}
	var result:={}
	for id in range(1,622):
		var p:=84+raw.decode_u32(88+4*id)
		if p!=84+2496+36*id or p+36>raw.size() or raw[p]>=18 or raw[p+2]>2 or raw[p+20]>=Targets.size():
			return {"error":"Check the original image. Invalid move %d."%id}
		var move:=decode(raw.slice(p,p+36),id,names.get(str(id),labels[id]))
		if not valid(move): return {"error":"Unsupported move profile %d."%id}
		result["move_%03d"%id]=move
	return result
