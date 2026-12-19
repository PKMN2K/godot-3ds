extends RefCounted
## A private gameplay copy must have the complete, matching Rev 2 brush set.
## These hashes cover MTB1 headers, geometry, texture bytes and internal checksums.
const Project = preload("independent.gd")
const Context = preload("context.gd")
const Maps = preload("map_tools.gd")
const Store = preload("project_store.gd")
const DIGESTS := {
	"g":"c406e372ffd2e2d99a561ea42da3494806ac3513d2ada94863451f415cc9b3b9",
	"p":"92ce24beaa8789f0557d07efe093ada42f0425281cf0bf368a484b9136daa4ce",
	"s":"49b96f423eb197ff7a75fe5f672b6603c94c10644e7ca7bead05d7d1c5390d87",
	"c":"6957d6c2e9ece9611d226cbf1f8d3d99f19cbcfeaf9fd29a1899e56c0849776b",
	"w":"16607cf559248e9c5a71c5ae9c6ea57e9d389ff9be12546a4eef3f08c36564ea",
	"b":"8ad5a89236c17819b84e8c7efae672bf82b493dbea40922f9c2b691376dc269e",
	"t":"c940d0ed0ae9c09ea70885850e639be8bc4ca921fedd1fd61456cba286597ea5",
	"r":"bc8f95f694ee22e980b907280a487fbf209f2e7f6d139e61e8a4bb25273aff18",
	"f":"d1112c3b7fed40674e4933ad364bd3440755aab8f7b63a228ab472ee8811cbf4",
	"x":"4a090d576e42dc2bf70dd67d09e17896c020c10d02cb38a6afbef5ba5e820fa3",
	"h":"f11afd68551c46b0ed07438070c6a2381146996266cdbbeabb63e6c99df9482e",
}

static func verify(data: Dictionary) -> String:
	for i in Project.TERRAIN.length():
		var code := Project.TERRAIN[i]
		var binding: Dictionary = data.assets.get("tile:"+code,{})
		var path := str(binding.get("file",""))
		if path!="models/"+DIGESTS[code]+".mtetiles" or binding.get("brush",0)!=0 or FileAccess.get_sha256(Context.root.path_join(path))!=DIGESTS[code]:
			return "Missing or changed Omega Ruby "+Project.TILE_NAMES[i]+" terrain. Supply the original .3ds or set MTE_OR_RUBY_IMAGE."
	return ""

static func prepare(store: Store, image: String, folder: String) -> String:
	var prior := Context.read_table("adventure")
	var cfg := prior.duplicate(true)
	var data: Dictionary = cfg.standalone
	if not image.is_empty():
		var result := Maps.run("ruby-terrain",[image,folder])
		var error: String = "" if result.ok else result.message
		for code in Project.TERRAIN:
			var file := folder.path_join(code+".mtetiles")
			if error.is_empty():
				if FileAccess.get_sha256(file)!=DIGESTS[code]:
					error = "Wrong brush for tile:"+code+". Use an unmodified Omega Ruby Rev 2 terrain source."
				else:
					var asset := Project.add_asset(file)
					if asset.has("error"): error = asset.error
					else: data.assets["tile:"+code] = {"file":asset.path}
			if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
		DirAccess.remove_absolute(folder)
		if error: return error
	var problem := verify(data)
	if problem: return problem
	data.ruby_terrain = true
	if not store.save_independent(cfg,prior): return store.error
	var saved := Context.read_table("adventure")
	if not saved.get("standalone",{}).get("ruby_terrain",false): return "The saved terrain assignments changed."
	print("Verified all ",DIGESTS.size()," Omega Ruby terrain brushes in the private copy.")
	return verify(saved.standalone)
