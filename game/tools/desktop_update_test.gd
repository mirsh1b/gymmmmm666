extends SceneTree
const Update=preload("res://desktop_update.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,reason: String) -> void:
	if not ok:
		failures+=1
		push_error(reason)
func feed(updater: Node,data: Dictionary) -> void:
	updater.checked(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(data).to_utf8_buffer())
func _run() -> void:
	var updater:=Update.new()
	root.add_child(updater)
	updater.set_process(false)
	updater.build_number=10
	var sha: String="a".repeat(40)
	var assets: Array=[{"name":"DVOR-Windows-x64.zip"},{"name":"update.json"}]
	feed(updater,{"tag_name":"dvor-win-9-"+sha,"assets":assets})
	check(updater.pending_tag.is_empty(),"Never offer older build")
	feed(updater,{"tag_name":"dvor-win-11-"+sha,"assets":assets,"draft":true})
	check(updater.pending_tag.is_empty(),"Draft cannot be installed")
	feed(updater,{"tag_name":"dvor-win-11-"+sha,"assets":[{"name":"DVOR-Windows-x64.zip"}]})
	check(updater.pending_tag.is_empty(),"Manifest is required")
	feed(updater,{"tag_name":"dvor-win-11-"+sha,"assets":assets})
	check(updater.pending_tag=="dvor-win-11-"+sha,"Offer published newer build")
	updater.queue_free()
	await process_frame
	print("Desktop updater checks: ",failures," failures")
	quit(0 if failures==0 else 1)
