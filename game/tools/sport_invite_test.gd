extends SceneTree
const Card=preload("res://npc_dialogue.gd")
var checks:=0
var fails:=0
var sent:Array=[]
var released:Array=[]
func expect(ok:bool,what:String) -> void:
	checks+=1
	if not ok:fails+=1;push_error(what)
func _initialize()->void:call_deferred("run")
func run()->void:
	var p:=Card.new();root.add_child(p)
	var athlete:={"name":"Марк","records":{"0:0:0":7,"4:0":5.86,"6:120":9}}
	var data:=func(): return {"profile":athlete}
	p.duel_requested.connect(func(id:int,ex:int,kg:float):sent.append([id,ex,kg]))
	p.dialogue_closed.connect(func(id:int):released.append(id))
	for ex in [0,4,6]:
		p.open_for(7,data,true);expect(p.send.disabled,"Cannot submit another seat's pending offer")
		p.sports[2].pressed.emit();p.submit();expect(sent.is_empty() and p.selected_ex==0,"Blocked input while waiting")
		p.confirm_ready();expect(not p.send.disabled,"Ready invite has explicit confirmation")
		p.sports[[0,4,6].find(ex)].pressed.emit();expect(p.selected_ex==ex and sent.is_empty(),"Selecting never starts")
		if ex==6:
			p.bench_input.value=60;expect(p.weight_row.visible and p.mark.text.contains("9 повт."),"Exact bench load mark")
		else:expect(not p.weight_row.visible and (p.mark.text.contains("7 повт.") if ex==0 else p.mark.text.contains("5.8 с")),"Correct units and conditions")
		p.send.pressed.emit();p.submit();expect(sent==[[7,ex,60.0 if ex==6 else 0.0]],"One legal workout request, no double start: "+str(sent))
		p.show_error("Снаряд занят");expect(p.visible and not p.send.disabled and p.status_text.text=="Снаряд занят","Refused attempt remains editable")
		p.back.pressed.emit();p.submit();expect(not p.visible and p.target_id==-1 and sent.size()==1,"Back leaves without further request")
		sent.clear()
	expect(released==[7,7,7],"Each reservation released exactly once")
	p.close_dialogue();expect(released.size()==3,"Repeated close is idempotent")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=0.85
	for s in [Vector2i(800,600),Vector2i(1050,760),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=s;p.open_for(2,data);p.select_sport(6)
		for k in range(3):await process_frame
		var area:=p.get_global_rect().grow(1.0);expect(area.encloses(p.dialogue_shell.get_global_rect()),"Card fits display")
		var frame:=p.dialogue_shell.get_global_rect().grow(1.0)
		for widget in [p.send,p.back,p.body_scroll,p.heading]:expect(frame.encloses(widget.get_global_rect()),"Inside card: "+str(widget.name))
		expect(not p.send.get_global_rect().intersects(p.back.get_global_rect()),"Cancel and confirm never overlap")
		var screen:=root.get_final_transform()
		var bounds:=screen*p.dialogue_shell.get_global_rect()
		var submit:=screen*p.send.get_global_rect()
		expect(bounds.size.x>=530,"Readable card width in physical pixels: "+str(bounds.size.x))
		expect(submit.size.y>=34,"Readable action height in physical pixels: "+str(submit.size.y))
		expect(p.body_scroll.get_global_rect().grow(1.0).encloses(p.mark.get_global_rect()),"Default bench record is fully visible at "+str(s))
		p.close_dialogue()
	p.queue_free();await process_frame;print("Sport invite card: %d checks, %d failures"%[checks,fails]);quit(1 if fails else 0)
