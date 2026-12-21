extends RefCounted
## A checkpoint cannot enable network access on a second machine.
const Source = preload("github_source.gd")
const Context = preload("context.gd")
static var session := {}

static func scope(source: Dictionary) -> String:
	return (Context.root+"\n"+Context.project_id+"\n"+Source.identity(source)).sha256_text()

static func local_path(source: Dictionary) -> String:
	return "user://github-assets/settings/"+scope(source)+".json"

static func options(source: Dictionary) -> Dictionary:
	var path := local_path(source)
	if FileAccess.file_exists(path):
		var settings = JSON.parse_string(FileAccess.get_file_as_string(path))
		if settings is Dictionary: return settings
	return {}

static func _dpapi(value: String, protect: bool) -> String:
	if OS.get_name()!="Windows" or value.is_empty() or value.length()>3000: return ""
	var exe := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	if not FileAccess.file_exists(exe): return ""
	# Fixed script, no arguments from the user. Pass even encoded secrets only via pipes.
	var op := "Protect" if protect else "Unprotect"
	var script := "$ErrorActionPreference='Stop';Add-Type -AssemblyName System.Security;"
	script += "$bytes=[Convert]::FromBase64String([Console]::ReadLine());"
	script += "$out=[System.Security.Cryptography.ProtectedData]::"+op+"($bytes,$null,[System.Security.Cryptography.DataProtectionScope]::CurrentUser);"
	script += "[Console]::WriteLine([Convert]::ToBase64String($out))"
	var child := OS.execute_with_pipe(exe,["-NoLogo","-NonInteractive","-NoProfile","-Command",script])
	if not child.has("stdio"): return ""
	var io: FileAccess = child.stdio
	io.store_line(Marshalls.utf8_to_base64(value) if protect else value)
	var result := io.get_line().strip_edges()
	io.close()
	return result if protect or result.is_empty() else Marshalls.base64_to_utf8(result)

static func password(source: Dictionary) -> String:
	var id := scope(source)
	if not session.has(id):
		session[id]=_dpapi(options(source).get("protected",""),false)
	return session[id]

static func configure(source: Dictionary, on_open: bool, secret: String, remember: bool) -> bool:
	var settings := {"on_open":on_open}
	if remember and not secret.is_empty():
		settings.protected = _dpapi(secret,true)
		if settings.protected.is_empty(): return false
	if not Source._write(local_path(source),JSON.stringify(settings).to_utf8_buffer()): return false
	session[scope(source)] = secret
	return true
