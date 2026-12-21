extends RefCounted
## Bake local P3A or embedded GLB joint transforms into model-space skinning matrices for ARM.
## Only requested rigs are processed. Ordinary artwork stays on the static path.
const Motion = preload("motion_data.gd")
const Art = preload("independent_art.gd")
const Context = preload("context.gd")
# The handheld places a 1.54-tile trainer 0.245 tiles above the road.
const BIKE_CENTER := Vector3(0,0.776-0.245,0.31)/1.54
const ROD_TRACK := 0x100
const WORLD_LIMIT := 20*1024*1024
var error := ""
var names := PackedStringArray()
var parents := PackedInt32Array()
var rest: Array[Transform3D] = []
var skeleton_world := Transform3D.IDENTITY
var inverse := {}
var influences := PackedByteArray()
var battle := false
var actions := {}
var player_defaults := {}
var sun_field := false

func _fail(message: String) -> bool:
	error = message
	return false

func load_model(ref: Dictionary, folder := "", embedded := false) -> Dictionary:
	battle = embedded
	var path: String = ref.get("file","")
	if not Art.Project.media_path(path) or not path.ends_with(".glb"):
		_fail("Assign a rigged GLB in Assets → Game artwork first.")
		return {}
	var art := Art.new()
	var model := art._glb(path,self,folder,Art.Project.character_watercolor(ref))
	if model.is_empty(): error = art.error
	return model

func _bind(part: Dictionary, rig: Skeleton3D) -> bool:
	var obj: MeshInstance3D = part.instance
	var skin := obj.skin
	if not skin or obj.get_node_or_null(obj.skeleton)!=rig or not part.transform.basis.determinant():
		return _fail("Every visible mesh must be skinned to the same armature.")
	var bind_ids := PackedInt32Array()
	for b in skin.get_bind_count():
		var id := skin.get_bind_bone(b)
		if id<0: id = rig.find_bone(skin.get_bind_name(b))
		if id<0 or id>=names.size(): return _fail("Skin references an unknown joint.")
		var pose: Transform3D = skin.get_bind_pose(b)*part.transform.affine_inverse()
		if not pose.is_finite() or (inverse.has(id) and not pose.is_equal_approx(inverse[id])):
			return _fail("Use consistent inverse bind poses across all meshes.")
		inverse[id] = pose
		bind_ids.append(id)
	var arrays: Array = part.arrays
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var idx = arrays[Mesh.ARRAY_INDEX]
	var size: int = arrays[Mesh.ARRAY_VERTEX].size()
	var count: int = idx.size() if idx!=null else size
	if bones==null or weights==null or bones.size()!=size*4 or weights.size()!=size*4 or count+influences.size()/8>24576:
		return _fail("Use up to four weights per vertex and 8,192 triangles per model.")
	for i in count:
		var vertex: int = idx[i] if idx!=null else i
		if vertex<0 or vertex>=size: return _fail("Invalid skin vertex.")
		var base := vertex*4
		var total := 0.0
		for j in range(base,base+4):
			if weights[j]<0 or not is_finite(weights[j]) or bones[j]<0 or bones[j]>=bind_ids.size():
				return _fail("Invalid skin weight or joint.")
			influences.append(bind_ids[bones[j]])
			total += weights[j]
		if total<0.0001 or not is_finite(total): return _fail("Bind every vertex to a joint.")
		var sum := 0.0
		var written := 0
		for j in range(base,base+4):
			sum += weights[j]
			var upto := roundi(sum/total*255.0)
			influences.append(upto-written)
			written = upto
	return true

func capture(node: Node3D, parts: Array, folder: String) -> bool:
	var rigs := node.find_children("*","Skeleton3D",true,false)
	if node is Skeleton3D: rigs.push_front(node)
	if rigs.size()!=1 or not rigs[0].get_bone_count() or rigs[0].get_bone_count()>Motion.MAX_BONES:
		return _fail("Use a GLB with one armature and 1–96 bones.")
	var rig: Skeleton3D = rigs[0]
	var parent: Node = rig
	while parent:
		if parent is Node3D: skeleton_world = parent.transform*skeleton_world
		parent = parent.get_parent()
	for i in rig.get_bone_count():
		var key := rig.get_bone_name(i)
		if key.is_empty() or "\t" in key or "\n" in key or "\r" in key or names.has(key) or rig.get_bone_parent(i)>=i:
			return _fail("Use unique joint names and place parents before children.")
		names.append(key)
		parents.append(rig.get_bone_parent(i))
		rest.append(rig.get_bone_rest(i))
	for part in parts:
		if not _bind(part,rig): return false
	if battle or not player_defaults.is_empty():
		for player in node.find_children("*","AnimationPlayer",true,false):
			for title in player.get_animation_list():
				var slots := []
				if battle:
					var number := Motion.battle_slot(title)
					if number: slots.append(number)
				else:
					for id in player_defaults:
						if player_defaults[id]==title: slots.append(id)
				if slots.is_empty(): continue
				var anim: Animation = player.get_animation(title)
				if not is_finite(anim.length) or anim.length<=0 or anim.length>10.0001:
					return _fail("Use an action up to 10 seconds long for "+title+".")
				var tracks := _tracks(anim)
				if tracks.is_empty(): return _fail("No matching skeletal tracks in "+title+".")
				for slot in slots:
					if actions.has(slot): return _fail("Duplicate action. Check "+title+".")
					actions[slot] = {"animation":anim,"tracks":tracks,"title":title}
		if battle and not actions.has(1): return _fail("Include 01 Idle in the GLB or disable battle animations.")
		if not battle and actions.size()!=player_defaults.size(): return _fail("Missing player GLB action.")
	elif not folder.is_empty(): return _studio(node,folder)
	return true

func _tracks(anim: Animation) -> Dictionary:
	var tracks := {}
	if anim:
		for i in anim.get_track_count():
			var key := anim.track_get_path(i)
			if key.get_subname_count()!=1 or not anim.track_is_enabled(i) or not anim.track_get_key_count(i): continue
			if anim.track_get_type(i) not in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D]: continue
			var id := names.find(key.get_subname(0))
			if id<0: continue
			if not tracks.has(id): tracks[id]=[]
			tracks[id].append(i)
	return tracks

func _sample(anim: Animation, tracks: Dictionary, i: int, t: float) -> Transform3D:
	if not tracks.has(i): return rest[i]
	var pos := rest[i].origin
	var rot := rest[i].basis.get_rotation_quaternion()
	var size := rest[i].basis.get_scale()
	for track in tracks[i]:
		match anim.track_get_type(track):
			Animation.TYPE_POSITION_3D: pos=anim.position_track_interpolate(track,t)
			Animation.TYPE_ROTATION_3D: rot=anim.rotation_track_interpolate(track,t)
			Animation.TYPE_SCALE_3D: size=anim.scale_track_interpolate(track,t)
	return Transform3D(Basis(rot) * Basis.from_scale(size),pos)

func _export(path: String, title: String, samples: int, anim: Animation = null) -> bool:
	var output := FileAccess.open(path,FileAccess.WRITE)
	if not output: return _fail("Could not write model data for Animation Studio.")
	output.store_line("P3A\t1\t%d\t30\t%s" % [samples,title.validate_filename()])
	var tracks := _tracks(anim)
	for i in names.size():
		for f in samples:
			var pose := _sample(anim,tracks,i,anim.length*f/(samples-1) if anim else 0.0)
			var pos := pose.origin
			var rot := pose.basis.get_rotation_quaternion()
			var size := pose.basis.get_scale()
			var rot_xyz := Basis(rot).get_euler(EULER_ORDER_ZYX)
			output.store_line("%s\t%d\t%.9f\t%.9f\t%.9f\t%.9f\t%.9f\t%.9f\t%.9f\t%.9f\t%.9f" % [
				names[i],f,size.x,size.y,size.z,rot_xyz.x,rot_xyz.y,rot_xyz.z,pos.x,pos.y,pos.z])
	output.flush()
	return output.get_error()==OK or _fail("Could not finish writing the clip.")

func _studio(node: Node3D, folder: String) -> bool:
	var file := FileAccess.open(folder.path_join("parents.txt"),FileAccess.WRITE)
	if not file: return _fail("Cannot prepare the animation workspace.")
	for p in parents: file.store_line(str(p))
	file.close()
	if not _export(folder.path_join("rest.p3a"),"Rest",2): return false
	var index := 0
	for player in node.find_children("*","AnimationPlayer",true,false):
		for key in player.get_animation_list():
			if key=="RESET": continue
			var anim: Animation = player.get_animation(key)
			if anim.length>10.0001 or anim.length<=0: continue
			if index>=64: return true
			if not _export(folder.path_join("clip-%03d.p3a" % index),key,maxi(2,roundi(anim.length*30)+1),anim): return false
			index+=1
	return true

func write(buffer: StreamPeerBuffer, model: Dictionary, id: int, files: Array, stream = null) -> bool:
	var size: Vector3 = model.size
	var center: Vector3 = model.low+Vector3(size.x*0.5,0,size.z*0.5)
	var normalize := Transform3D(Basis.IDENTITY,-center).scaled(Vector3.ONE/maxf(0.00001,maxf(size.x,maxf(size.y,size.z))))
	var denormalize := normalize.affine_inverse()
	if influences.size()!=model.faces.size()/16*24: return _fail("Skin and mesh vertex order differ.")
	buffer.put_u32(id)
	buffer.put_u32(names.size())
	var assignments := actions.keys()
	assignments.sort()
	if not battle: assignments.append_array(files)
	buffer.put_u32(assignments.size())
	if stream:
		if not stream.append(influences): return _fail(stream.error)
	else:
		buffer.put_data(influences)
	var global: Array[Transform3D] = []
	global.resize(names.size())
	# Paired hand sockets allow the compiler to remove baked jump travel.
	# The game moves the bicycle and its rider together, including the hop.
	var left := names.find("BikeGripL")
	var right := names.find("BikeGripR")
	if left<0 and right<0:
		left = names.find("LHandEX")
		right = names.find("RHandEX")
	var rod := names.find("FishingGrip")
	if rod<0: rod = names.find("LHandEX")
	if rod<0 and sun_field: rod = names.find("RHand")
	for assignment in assignments:
		var id_slot: int
		var path: String
		var samples: int
		var clip: Array
		var anim: Animation
		var tracks: Dictionary
		if assignment is int:
			id_slot = assignment
			var action: Dictionary = actions[id_slot]
			anim = action.animation
			tracks = action.tracks
			path = action.title
			samples = maxi(2,roundi(anim.length*30)+1)
		else:
			path = assignment
			id_slot = Motion.parse_path(path).id
			clip = Motion.read_clip(Context.root.path_join(path),names)
			if clip.is_empty(): return _fail("Invalid samples or mismatched joints in "+path+". Reassign the action to this model.")
			samples = clip.size()/names.size()
		var bike := not sun_field and not battle and id_slot in [5,6,8,16,17,18] and left>=0 and right>=0
		var fishing := not battle and id_slot>=9 and id_slot<=14 and rod>=0
		var extra := samples*12 if fishing else 0
		if not stream and buffer.get_size()+samples*names.size()*48+8+extra>WORLD_LIMIT: return _fail("Shorten the clips to fit the 20 MiB world limit.")
		buffer.put_u32(id_slot | (ROD_TRACK if fishing else 0))
		buffer.put_u32(samples)
		var frames := StreamPeerBuffer.new() if stream else buffer
		var grips := PackedVector3Array()
		for frame in samples:
			var t := anim.length*frame/(samples-1) if anim else 0.0
			for j in names.size():
				var base := skeleton_world if parents[j]<0 else global[parents[j]]
				global[j] = base*(_sample(anim,tracks,j,t) if anim else clip[frame*names.size()+j])
			var shift := Vector3.ZERO
			if bike:
				var hands := (global[left].origin+global[right].origin)*0.5
				shift = BIKE_CENTER-normalize*hands
			if fishing:
				var grip := normalize*global[rod].origin
				if not grip.is_finite() or grip.length()>100000:
					return _fail("Invalid rod attachment in "+path)
				grips.append(grip)
			for j in names.size():
				var m: Transform3D = normalize*global[j]*inverse.get(j,Transform3D.IDENTITY)*denormalize
				m.origin += shift
				if not m.is_finite(): return _fail("Invalid joint transform in "+path)
				for r in 3:
					for v in [m.basis.x[r],m.basis.y[r],m.basis.z[r],m.origin[r]]:
						if absf(v)>100000: return _fail("Joint transform out of range in "+path)
						frames.put_float(v)
		for pos in grips:
			frames.put_float(pos.x)
			frames.put_float(pos.y)
			frames.put_float(pos.z)
		if stream and not stream.append(frames.data_array): return _fail(stream.error)
	return true
