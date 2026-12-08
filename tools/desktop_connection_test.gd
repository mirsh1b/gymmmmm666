extends SceneTree
const C=preload("res://desktop_connection.gd")
var failures:=0
func check(ok: bool,reason: String) -> void:
	if not ok:
		failures+=1
		push_error(reason)
func _initialize() -> void:
	var token: String="a".repeat(32)
	var direct: Dictionary=C.parse_link("http://127.0.0.1:8080/#key="+token)
	check(direct.get("url")=="ws://127.0.0.1:8080/ws" and direct.get("key")==token,"Native LAN link parser")
	check(C.parse_link("https://test.example/#key="+token).get("url")=="wss://test.example/ws","Native HTTPS link parser")
	check(C.parse_link("http://bad.example:99999/#key="+token).is_empty() and C.parse_link("file:///bad/#key="+token).is_empty(),"Reject invalid private links")
	check(C.valid_revision("a".repeat(40)) and not C.valid_revision("latest"),"Require exact native revision")
	print("Desktop connection failures=",failures)
	quit(0 if failures==0 else 1)
