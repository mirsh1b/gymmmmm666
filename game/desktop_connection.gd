extends RefCounted
# Exact revision handshake is preserved.
static func valid_revision(value: String) -> bool:
	var regex:=RegEx.new()
	regex.compile("^[0-9a-f]{40}$")
	return regex.search(value)!=null

static func revision() -> String:
	var override:=OS.get_environment("DVOR_BUILD_SHA").strip_edges()
	if OS.has_feature("editor") and valid_revision(override): return override
	var result:=FileAccess.get_file_as_string("res://desktop_version.txt").strip_edges() if FileAccess.file_exists("res://desktop_version.txt") else OS.get_environment("DVOR_BUILD_SHA").strip_edges()
	return result if valid_revision(result) else ""

static func parse_link(raw: String) -> Dictionary:
	var value:=raw.strip_edges()
	if value.length()>2048:
		return {}
	var regex:=RegEx.new()
	regex.compile("^(https?)://(\\[[0-9a-fA-F:]+\\]|[a-zA-Z0-9.-]+)(:[0-9]{1,5})?(?:/[^#?]*)?/?#key=([a-zA-Z0-9_-]{24,128})$")
	var match_result:=regex.search(value)
	if match_result==null:
		return {}
	var port:=match_result.get_string(3)
	if not port.is_empty() and (int(port.substr(1))<1 or int(port.substr(1))>65535):
		return {}
	var hostname: String=match_result.get_string(2).to_lower()
	var secure: bool=match_result.get_string(1)=="https"
	if not secure and not trusted_plain_host(hostname):
		return {}
	var scheme: String="wss" if secure else "ws"
	return {"url":scheme+"://"+match_result.get_string(2)+port+"/ws","key":match_result.get_string(4)}

# Match the integrated LAN/Radmin host address rules without a cyclic preload.
static func trusted_plain_host(value: String) -> bool:
	if value in ["localhost","[::1]"]:
		return true
	if not value.is_valid_ip_address() or value.contains(":"):
		return false
	var fields:=value.split(".")
	if fields.size()!=4:
		return false
	var a:=int(fields[0])
	var b:=int(fields[1])
	return a in [10,26,127] or (a==172 and b>=16 and b<=31) or (a==192 and b==168) or (a==100 and b>=64 and b<=127) or (a==169 and b==254)
