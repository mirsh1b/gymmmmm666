extends RefCounted
# Existing private invitation links can be pasted directly in the desktop app.
# Never persist or print their credentials. External invitations must use TLS.
static func parse(value: String) -> Dictionary:
	var source: String=value.strip_edges()
	if source.length()>512 or source.contains("\n") or source.contains("\r") or source.contains(" "):
		return {}
	var parts: PackedStringArray=source.split("#",false,2)
	if parts.size()!=2 or not parts[1].begins_with("key="):
		return {}
	var token: String=parts[1].trim_prefix("key=")
	var regex:=RegEx.new()
	regex.compile("^[A-Za-z0-9_-]{24,128}$")
	if regex.search(token)==null:
		return {}
	var origin: String=parts[0].trim_suffix("/")
	var origin_pattern:=RegEx.new()
	origin_pattern.compile("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?$|^http://(localhost|127\\.0\\.0\\.1)(:[0-9]{1,5})?$")
	if origin_pattern.search(origin)==null:
		return {}
	return {"url":origin.replace("https://","wss://").replace("http://","ws://")+"/ws","key":token}

static func valid_build(value: String) -> bool:
	var regex:=RegEx.new()
	regex.compile("^[a-f0-9]{40}$")
	return regex.search(value)!=null

static func build_id() -> String:
	# Exported builds embed the actual commit in the PCK. A source checkout
	# can explicitly provide the same commit, never a guessed web version.
	if FileAccess.file_exists("res://assets/desktop_build.txt"):
		var value:=FileAccess.get_file_as_string("res://assets/desktop_build.txt").strip_edges()
		if valid_build(value):
			return value
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--desktop-build="):
			var value:=arg.trim_prefix("--desktop-build=")
			if valid_build(value):
				return value
	return ""
