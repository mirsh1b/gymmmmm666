extends SceneTree
const D=preload("res://desktop_connection.gd")
func _initialize() -> void:
	var key: String="abcdefghijklmnopqrstuv"
	var local: Dictionary=D.parse_invite("http://127.0.0.1:8765/#key="+key)
	var remote: Dictionary=D.parse_invite("https://yard.trycloudflare.com/build/abc/index.html#key="+key)
	var ok: bool=local.get("url")=="ws://127.0.0.1:8765/ws" and remote.get("url")=="wss://yard.trycloudflare.com/ws" and remote.get("key")==key
	for value in ["http://evil.example/#key="+key,"https://a.example/#key=x","https://a.example@evil.example/#key="+key,"https://a.example/","https://a.example/#key="+key+"&a=1"]:
		ok=ok and D.parse_invite(value).is_empty()
	ok=ok and D.valid_build("a".repeat(40)) and not D.valid_build("latest")
	print("Desktop invitation validation: ",ok)
	quit(0 if ok else 1)
