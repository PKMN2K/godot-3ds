extends SceneTree
## Exercise the real Studio controls and importer without credentials, internet or game files.
const Studio = preload("res://mte/studio.tscn")
const Manager = preload("res://mte/github_manager.gd")
const Source = preload("res://mte/github_source.gd")
const Assets = preload("res://mte/github_assets.gd")
const Archive = preload("res://mte/github_archive.gd")
const Context = preload("res://mte/context.gd")
const Store = preload("res://mte/project_store.gd")
const Registry = preload("res://mte/character_registry.gd")
const Builder = preload("res://mte/independent_build.gd")
const FILE := "GFX/NPCs/Visitors/Scout-Overworld.zip"
const MEMBER := "MTE/Scout-Overworld.png"
const ID := "npc.scout.overworld"
const SLOT := "actor:"+ID
const BUTTON := "or_5_0_0_41"
var failures := 0
var checks := 0

class Catalog:
	extends "res://mte/github_source.gd"
	var payload := PackedByteArray()
	var broken := false
	var truncated := false
	var downloads := 0
	var requests := 0

	func _fetch(endpoint: String, binary: bool) -> PackedByteArray:
		requests+=1
		var result := {}
		if binary:
			downloads+=1
			return PackedByteArray([42]) if broken else payload
		if endpoint=="git/ref/heads/feature/catalog":
			result = {"object":{"sha":"1".repeat(40)}}
		elif endpoint=="git/commits/"+"1".repeat(40):
			result = {"tree":{"sha":"2".repeat(40)}}
		elif endpoint=="git/trees/"+"2".repeat(40):
			result = {"tree":[{"type":"tree","path":"CustomAssets","sha":"3".repeat(40)}]}
		elif endpoint=="git/trees/"+"3".repeat(40)+"?recursive=1":
			var blob := {"type":"blob","mode":"100644","path":FILE,"sha":blob_id(payload),"size":payload.size()}
			var symlink := blob.duplicate()
			symlink.mode = "120000"
			symlink.path = "linked.zip"
			result = {"truncated":truncated,"tree":[blob,symlink,{"type":"tree","path":"GFX"}]}
		return JSON.stringify(result).to_utf8_buffer()

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func _initialize() -> void:
	run.call_deferred()

func package(path: String, color: Color, member := MEMBER) -> PackedByteArray:
	var image := Image.create(12,12,false,Image.FORMAT_RGBA8)
	image.fill(color)
	var zip := ZIPPacker.new()
	check(zip.open(path)==OK and zip.start_file(member)==OK and zip.write_file(image.save_png_to_buffer())==OK and zip.close_file()==OK and zip.close()==OK,"Make archive")
	return FileAccess.get_file_as_bytes(path)

# A one-line public test string packaged with libarchive, independent of the reader.
func encrypted_fixture(path: String) -> void:
	var payload := Marshalls.base64_to_raw("UEsDBBQACQBjAAAAIQAAAAAAAAAAAAAAAAALAAsAZXhhbXBsZS50eHQBmQcAAgBBRQMIAOPHDOyzv1q/MsxEq2/EMExIN8a2LyCpFYS0qbeG7i3aHeYZNnXv7NoLvpELss6AUuVQSwcIAAAAADEAAAATAAAAUEsBAhQDFAAJAGMAAAAhAAAAAAAxAAAAEwAAAAsACwAAAAAAAAAAAKSBAAAAAGV4YW1wbGUudHh0AZkHAAIAQUUDCABQSwUGAAAAAAEAAQBEAAAAdQAAAAAA")
	var zip := Archive.new()
	check(Source._write(path,payload) and zip.open(path),"Open AES-256 archive")
	if not zip.members.has("example.txt"): return
	check(zip.read("example.txt","").is_empty() and zip.read("example.txt","wrong").is_empty(),"Require correct ZIP password")
	check(zip.read("example.txt","public-test-vector").get_string_from_utf8()=="Local archive test\n","Decrypt and inflate libarchive fixture")
	var index: int = zip.members["example.txt"].offset+18
	payload[index] = payload[index]^1
	check(Source._write(path,payload) and zip.open(path) and zip.read("example.txt","public-test-vector").is_empty(),"Reject damaged member before importing")

func run() -> void:
	root.size = Vector2i(1280,720)
	var nonce := Crypto.new().generate_random_bytes(8).hex_encode()
	var base := ProjectSettings.globalize_path("user://github-test-"+nonce)
	DirAccess.make_dir_recursive_absolute(base)
	var config := {"repo":"test/editor-"+nonce,"branch":"feature/catalog","folder":"CustomAssets"}
	check(Source.valid(config) and Source.valid(Source.defaults()),"Valid nested branch")
	check(not Source.valid({"repo":"other/url?a=b","folder":"data","branch":"main"}),"Reject URL syntax")
	check(not Archive.safe_path("../a") and not Archive.safe_path("dir/CON.txt") and not Archive.safe_path("/abs"),"Safe relative paths")
	check(Registry.suggest(FILE)==ID and not Registry.valid("npc..user") and not Registry.valid("npc.a/../b"),"Stable IDs")
	check(Assets.Motion.parse_path("animations/mte/actor-"+ID+"-4.p3a").get("art")==SLOT,"Dynamic Walk slot")
	var path := base.path_join("test.zip")
	encrypted_fixture(path)
	package(path,Color.RED,"../escape.png")
	check(not Archive.new().open(path),"Reject traversal before reading")
	var store := Store.new()
	var studio := Studio.instantiate()
	root.add_child(studio)
	check(not studio.nav.available("github"),"Project required")
	check(store.create_independent(base.path_join("Original"),"Archive tests"),"Create project")
	studio._opened_project("")
	check(Assets.suggest_target("GFX/Battlers/Species/Dewling/Model.zip","partner.glb",Assets.targets("glb"))=="species:dew","Match species display name to database ID")
	check(Assets.suggest_target("GFX/Overworld/Trees/Tree.zip","tree.glb",Assets.targets("glb"))==Assets.OBJECT,"Recognize scenery")
	check(Assets.suggest_target("GFX/UI/Battle.zip",BUTTON+".png",Assets.targets("png"))=="ui:"+BUTTON,"Match UI slot")
	check(Assets.suggest_target("Audio/Cries/sound.wav","sound.wav",Assets.targets("wav"))=="audio:Cry","Recognize cry bank")
	studio._navigate("github")
	var ui: Manager = studio.workspace
	var client := Catalog.new()
	ui.remove_child(ui.client)
	ui.client.free()
	ui.client = client
	ui.add_child(client)
	ui.repo.text = config.repo
	ui.folder.text = config.folder
	ui.branch.text = config.branch
	client.payload = package(path,Color.SEA_GREEN)
	await ui.refresh()
	check(client.requests==4 and client.downloads==0 and client.entries.keys()==[FILE],"List before downloading and skip symlinks")
	check(Assets.connection()==config and not Manager.check_on_open(),"Network access requires local opt-in")
	client.truncated = true
	check(not await client.refresh() and client.entries.has(FILE),"Incomplete responses preserve the last catalog")
	client.truncated = false
	var cached := client.cache_path(client.entries[FILE].sha)
	if FileAccess.file_exists(cached): DirAccess.remove_absolute(cached)
	client.broken = true
	check((await client.download(FILE)).is_empty() and not FileAccess.file_exists(cached),"Verify downloaded bytes")
	client.broken = false
	ui.listing.get_root().get_first_child().select(0)
	await ui.load_selected()
	await process_frame
	await process_frame
	ui._lock(true)
	studio._navigate("settings")
	check(studio.active_page=="github" and not studio._can_leave(),"Protect project during a transfer")
	client.cancel()
	ui._lock(false)
	await ui._preview()
	check(ui.preview.texture!=null,"Preview after cancellation")
	check(ui.selected_member==MEMBER and ui.actor_id.text==ID,"Choose member and suggest an ID")
	check(ui.size.x<=1260 and ui.size.y<=596 and ui.get_combined_minimum_size().x<=1260,"Studio layout")
	var count := client.downloads
	check(await client.download(FILE)==cached and client.downloads==count,"Reuse cached file")
	ui.password.text = nonce+"-local"
	ui.on_open.button_pressed = true
	ui._preferences()
	check(Manager.check_on_open() and not FileAccess.get_file_as_string(Manager.Settings.local_path(config)).contains(ui.password.text),"Local opt-in and no cleartext secret on disk")
	ui.actor_name.text = "Scout"
	await ui._install(false)
	var first: Dictionary = Assets.data().assets.get(SLOT,{})
	check(not first.is_empty() and Assets.data().characters[ID]=="Scout","Register and assign new NPC")
	if first.is_empty():
		printerr(ui.notice.text)
		quit(1)
		return
	check(Assets.suggest_target(FILE,MEMBER,Assets.targets("png"))==SLOT,"Resolve an existing assignment from an archive name")
	check(not JSON.stringify(Assets.data()).contains(ui.password.text),"No secret in project data")
	check(not ui.service.install(client,FILE,MEMBER,client.payload,Assets.NEW,"notify",ID,"Conflict"),"No silent duplicate")
	studio._navigate("registry")
	check(studio.nav.active=="registry" and ui.pages.current_tab==2 and ui.roster.get_root().get_child_count()==1,"Registry menu")
	check(ui.service.character(ID,"Visitor"),"Rename character")
	var maps := Context.read_table("maps")
	maps.start.events = [{"kind":"talk","at":[10.5,8.5],"id":"speaker","name":"Visitor","actor":ID,"text":"Hello."}]
	store._json(Context.table_path("maps"),maps)
	check(not ui.service.character(ID,"",true),"Protect referenced character")
	client.payload = package(path,Color.AZURE)
	count = client.downloads
	await ui.refresh()
	check(Assets.data().assets[SLOT]==first and client.downloads==count and "1 updates available" in ui.notice.text,"Notify only")
	check(ui.service.set_policy(SLOT,"pin"),"Pin")
	await ui.refresh()
	check(Assets.data().assets[SLOT].file==first.file and client.downloads==count,"Locked assignment")
	check(ui.service.set_policy(SLOT,"auto"),"Opt in to automatic replacement")
	await ui.refresh()
	var second: Dictionary = Assets.data().assets[SLOT]
	check(second.file!=first.file and second.github.previous.file==first.file,"Apply verified update and retain old artwork")
	client.payload = package(path,Color.GREEN,"different.png")
	await ui.refresh()
	check(Assets.data().assets[SLOT]==second and not ui.busy,"Missing member preserves current version")
	var art := Assets.Ui.new()
	var png := Assets.Ui.guide(art.slots[BUTTON]).save_png_to_buffer()
	check(ui.service.install(client,FILE,"button.png",png,"ui:"+BUTTON,"notify"),"Custom UI import")
	check(art.open_project(Context.root,false) and art.edits.has(BUTTON),"UI slot persisted")
	ui._forget()
	check(Manager.Settings.password(config).is_empty(),"Forget password")
	studio.free()
	var pack := base.path_join("snapshot.mtepack")
	check(store.pack(pack) and store.restore(pack,base.path_join("Restored")),"Portable checkpoint "+store.error)
	check(not Manager.check_on_open(),"Checkpoint cannot enable network")
	var service := Assets.new()
	check(service.rollback(SLOT) and Assets.data().assets[SLOT].file==first.file and Assets.data().assets[SLOT].github.policy=="pin","Offline rollback "+service.error)
	check(service.rollback(SLOT) and Assets.data().assets[SLOT].file==second.file,"Undo rollback")
	var builder := Builder.new()
	check(builder.compile_world() and builder.asset_ids.has(SLOT),"Compile registered artwork "+builder.error)
	print("GitHub assets and dynamic characters • %d checks • %d failures"%[checks,failures])
	quit(int(failures>0))
