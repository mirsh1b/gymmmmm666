extends SceneTree
## UI contract only. Runtime creation/removal and slot persistence are tested by the game integration.
const Count=preload("res://npc_count_panel.gd")
var state:={"min":1,"max":30,"current":30,"editable":true}
var mode:="apply"
var writes:Array[int]=[]
var checks:=0
var failures:=0
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(what)
func read()->Dictionary:return state
func write(n:int)->bool:
	writes.append(n)
	if mode=="pending":state.pending=n;return true
	if mode=="denied":state.reason="Идёт подход";return false
	state.erase("pending");state.current=n;return true
func _initialize()->void:call_deferred("go")
func go()->void:
	var p:=Count.new();p.setup(read,write);root.add_child(p)
	check(p.current_label.text.ends_with("30") and p.apply_button.disabled,"Initial actual count")
	check(p.plus_one.disabled and not p.minus_one.disabled,"Cannot select above the real maximum")
	p.minus_one.pressed.emit()
	check(int(p.slider.value)==29 and writes.is_empty() and state.current==30,"Mouse step changes draft by exactly one, never the world")
	p.plus_one.pressed.emit()
	check(int(p.slider.value)==30 and p.apply_button.disabled,"Reverse step cancels draft")
	p.slider.value=1
	check(p.minus_one.disabled,"Cannot select below the real minimum")
	check(writes.is_empty() and not p.apply_button.disabled and state.current==30,"Preview uses no writes")
	p.apply_button.pressed.emit()
	check(writes==[1] and p.current_label.text.ends_with("1") and p.note.text=="Применено: 1.","Applied count follows result")
	p.slider.value=17;mode="pending";p.apply_button.pressed.emit()
	check(writes==[1,17] and p.current_label.text.ends_with("1") and p.note.text.contains("Запрошено: 17"),"Pending != actual")
	state.current=17;state.erase("pending");p.refresh()
	check(p.current_label.text.ends_with("17") and p.apply_button.disabled,"Completion reconciles")
	state.pending=2;p.refresh()
	p.slider.value=17
	check(not p.apply_button.disabled,"Can cancel a postponed reduction without adding an extra resident")
	mode="apply";p.apply_button.pressed.emit()
	check(not state.has("pending") and int(state.current)==17 and p.apply_button.disabled,"Current population can replace the pending target")
	mode="denied";p.slider.value=9;p.apply_button.pressed.emit()
	check(state.current==17 and p.note.text=="Идёт подход","No success on rejection")
	state.erase("reason");state.editable=false;state.current=12;p.refresh(true)
	check(p.minus_one.disabled and p.plus_one.disabled and int(p.slider.value)==12 and not p.slider.editable and p.apply_button.disabled,"Guest reads the actual count")
	var old_count:=writes.size();p.apply_draft();check(writes.size()==old_count,"Read-only form issues no request")
	state={};p.refresh(true);check(p.apply_button.disabled and not p.slider.editable,"Absent runtime is not an applied setting")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	for viewport_size in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=viewport_size
		for i in 4:await process_frame
		var pixels:=root.get_stretch_transform().get_scale().y
		check(p.note.get_theme_font_size("font_size")*pixels>=13.0,"Readable physical note: "+str(viewport_size))
		check(p.slider.custom_minimum_size.y*pixels>=35.0,"Usable slider hit area: "+str(viewport_size))
	p.queue_free();await process_frame;print("NPC slider contract checks=",checks," failures=",failures);quit(int(failures>0))
