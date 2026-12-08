extends RefCounted
# Native clients use the same private invitation and WebSocket endpoint.
# Exported builds carry an immutable commit ID, not a user-entered version.
const BUILD_PATH="res://desktop_build.txt"
static func version() -> String:
	if FileAccess.file_exists(BUILD_PATH):
		return FileAccess.get_file_as_string(BUILD_PATH).strip_edges()
	return ""
static func valid_build(value: String) -> bool:
	var regex:=RegEx.new()
	regex.compile("^[a-f0-9]{40}$")
	return regex.search(value)!=null
static func parse_invite(raw: String) -> Dictionary:
	var parts:=raw.strip_edges().split("#",false,1)
	if parts.size()!=2 or not parts[1].begins_with("key="):
		return {}
	var token:=parts[1].substr(4)
	var key_pattern:=RegEx.new()
	key_pattern.compile("^[A-Za-z0-9_-]{16,128}$")
	if key_pattern.search(token)==null:
		return {}
	var origin_pattern:=RegEx.new()
	origin_pattern.compile("^(https://[A-Za-z0-9.-]+(?::[0-9]{1,5})?|http://(?:127\\.0\\.0\\.1|localhost)(?::[0-9]{1,5})?)(?:/[^?#]*)?$")
	var match_value:=origin_pattern.search(parts[0])
	if match_value==null:
		return {}
	var origin:=match_value.get_string(1)
	var ws:=origin.replace("https://","wss://").replace("http://","ws://")+"/ws"
	return {"url":ws,"key":token}
