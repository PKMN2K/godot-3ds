extends Node
## Public repositories only. The transport never sees an archive password.
const Archive = preload("github_archive.gd")
const API := "https://api.github.com/repos/"
static func defaults() -> Dictionary:
	var config = JSON.parse_string(FileAccess.get_file_as_string("res://mte/github_default.json"))
	return config if config is Dictionary and valid(config) else {"repo":"owner/project","folder":"CustomAssets","branch":"main"}

const EXTRA_FORMATS := ["zip","mteui","moflex","mkv"]
const LIMIT := 24*1024*1024
var source := {}
var revision := ""
var entries := {}
var error := ""
var request: HTTPRequest
var cancelled := false

static func hash_id(id) -> bool:
	return id is String and id.length()==40 and id[0] not in ["+","-"] and id==id.to_lower() and id.is_valid_hex_number(false)

static func valid(config: Dictionary) -> bool:
	for field in ["repo","branch","folder"]:
		if not config.get(field) is String or not Archive.safe_path(config[field]) or config[field].length()>256:
			return false
	var slug: String = config.repo
	if slug.count("/")!=1: return false
	for letter in slug:
		if not letter in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._/": return false
	return not ".." in config.branch and not " " in config.branch

static func identity(config: Dictionary) -> String:
	return ("\n".join([config.repo,config.branch,config.folder])).sha256_text()

static func blob_id(body: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA1)
	digest.update(("blob "+str(body.size())).to_ascii_buffer())
	digest.update(PackedByteArray([0]))
	digest.update(body)
	return digest.finish().hex_encode()

static func _write(path: String, data: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK: return false
	var temp := path+"."+Crypto.new().generate_random_bytes(8).hex_encode()
	var output := FileAccess.open(temp,FileAccess.WRITE)
	if not output: return false
	output.store_buffer(data)
	output.close()
	if FileAccess.get_file_as_bytes(temp)==data and DirAccess.rename_absolute(temp,path)==OK: return true
	DirAccess.remove_absolute(temp)
	return false

func _index() -> String:
	return "user://github-assets/"+identity(source)+"/catalog.json"

func select(config: Dictionary) -> bool:
	error = ""
	if not valid(config):
		error = "Check the owner/repository, branch and folder."
		return false
	source = {"repo":config.repo,"branch":config.branch,"folder":config.folder}
	entries = {}
	revision = ""
	cancelled = false
	if FileAccess.file_exists(_index()):
		var cached = JSON.parse_string(FileAccess.get_file_as_string(_index()))
		if cached is Dictionary and hash_id(cached.get("revision")) and cached.get("entries") is Dictionary:
			revision = cached.revision
			for path in cached.entries:
				var e = cached.entries[path]
				if e is Dictionary and hash_id(e.get("sha")) and Archive.safe_path(path) and e.get("size") is float and e.size>0 and e.size==floor(e.size):
					entries[path] = e
	return true

func cancel() -> void:
	cancelled = true
	if request and is_instance_valid(request):
		request.cancel_request()
		request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED,0,PackedStringArray(),PackedByteArray())

func _url(endpoint: String) -> String:
	return API+source.repo+"/"+endpoint

func _fetch(endpoint: String, binary: bool) -> PackedByteArray:
	var empty := PackedByteArray()
	request = HTTPRequest.new()
	request.max_redirects = 0
	request.timeout = 90.0 if binary else 20.0
	request.body_size_limit = Archive.MAX_ARCHIVE if binary else LIMIT
	request.use_threads = true
	add_child(request)
	var accept := "application/vnd.github.raw+json" if binary else "application/vnd.github+json"
	var headers := PackedStringArray(["Accept: "+accept,"User-Agent: MTE-OR-Asset-Manager","X-GitHub-Api-Version: 2022-11-28"])
	if request.request(_url(endpoint),headers)!=OK:
		request.queue_free()
		request = null
		error = "Could not start GitHub request."
		return empty
	var response: Array = await request.request_completed
	request.queue_free()
	request = null
	if response[0]!=HTTPRequest.RESULT_SUCCESS or response[1]!=200:
		error = "Cannot reach GitHub. Cached assets are still available."
		if response[1] in [403,429]: error = "GitHub request limit reached. Try again later or use the cache."
		if response[1]==404: error = "Public repository, branch or file not found."
		if response[1] in [301,302,307,308]: error = "Repository moved. Update the repository name."
		if cancelled: error = "Cancelled."
		return empty
	return response[3]

func _json(endpoint: String) -> Dictionary:
	var raw := await _fetch(endpoint,false)
	if raw.is_empty(): return {}
	var value = JSON.parse_string(raw.get_string_from_utf8())
	if value is Dictionary: return value
	error = "Unexpected GitHub response."
	return {}

func _fail(reason: String) -> bool:
	if not error: error = reason
	return false

# Resolve once, then use immutable tree and blob IDs even if the branch advances.
func refresh() -> bool:
	cancelled = false
	error = ""
	if not valid(source): return _fail("Connect a public repository first.")
	var pieces: PackedStringArray = source.branch.split("/")
	for i in pieces.size(): pieces[i]=pieces[i].uri_encode()
	var ref := await _json("git/ref/heads/"+"/".join(pieces))
	if not ref.get("object") is Dictionary: return _fail("Invalid branch response.")
	var commit = ref.object.get("sha")
	if not hash_id(commit): return _fail("Branch not found.")
	var head := await _json("git/commits/"+commit)
	if not head.get("tree") is Dictionary: return _fail("Invalid commit response.")
	var tree = head.tree.get("sha")
	for part in source.folder.split("/"):
		if not hash_id(tree): return _fail("Missing tree in GitHub response.")
		var folder := await _json("git/trees/"+tree)
		if not folder.get("tree") is Array or folder.get("truncated",false): return _fail("Incomplete GitHub folder listing.")
		tree = ""
		for item in folder.tree:
			if item is Dictionary and item.get("path")==part and item.get("type")=="tree":
				tree = item.get("sha")
				break
		if not hash_id(tree): return _fail("Asset folder not found on this branch.")
	var listing := await _json("git/trees/"+tree+"?recursive=1")
	if not listing.get("tree") is Array or listing.get("truncated",false):
		return _fail("Incomplete catalog. Choose a narrower folder.")
	var found := {}
	for item in listing.tree:
		if not item is Dictionary or not item.get("path") is String: continue
		var path: String = item.path
		if item.get("type")!="blob" or item.get("mode") not in ["100644","100755"]: continue
		if not Archive.safe_path(path) or path.to_lower()=="readme.md": continue
		if not path.get_extension().to_lower() in EXTRA_FORMATS and not Archive.Catalog.group(path): continue
		if not hash_id(item.get("sha")) or not item.get("size") is float or item.size<=0 or item.size!=floor(item.size): continue
		found[path]={"sha":item.sha,"size":int(item.size)}
	if cancelled: return _fail("Cancelled.")
	if not _write(_index(),JSON.stringify({"revision":commit,"entries":found}).to_utf8_buffer()):
		return _fail("Cannot save the local catalog.")
	entries = found
	revision = commit
	return true

func cache_path(id: String) -> String:
	return "user://github-assets/files/"+id if hash_id(id) else ""

func download(path: String) -> String:
	error = ""
	cancelled = false
	if not valid(source) or not entries.has(path):
		error = "Refresh the catalog to locate this file."
		return ""
	var item: Dictionary = entries[path]
	var dest := cache_path(item.sha)
	if dest.is_empty() or item.size>Archive.MAX_ARCHIVE:
		error = "Choose an asset of at most 100 MiB."
		return ""
	if FileAccess.file_exists(dest):
		var f := FileAccess.open(dest,FileAccess.READ)
		if f and f.get_length()==item.size and blob_id(f.get_buffer(item.size))==item.sha: return dest
		if f: f.close()
	var body := await _fetch("git/blobs/"+item.sha,true)
	if cancelled or error: return ""
	if body.size()!=item.size or blob_id(body)!=item.sha:
		error = "Download failed the Git blob check. The project is unchanged."
		return ""
	if body.size()<1024 and body.slice(0,42).get_string_from_ascii().begins_with("version https://git-lfs"):
		error = "Git LFS pointers need the original file."
		return ""
	if not _write(dest,body):
		error = "Could not save the download in the local cache."
		return ""
	return dest
