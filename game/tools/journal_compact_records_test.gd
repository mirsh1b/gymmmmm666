extends SceneTree
## Real journal controls inside the normal game, synthetic isolated record fixture.
## --before records baseline geometry; --png=<dir> requires a real Forward+ viewport.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
const Book=preload("res://record_book.gd")
var checks:=0
var failures:=0
var baseline:=false
var screenshots:=""
func _initialize()->void:call_deferred("go")
func settle(n:=5)->void:
	for i in n:await process_frame
func require(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",msg)
func tap_enter()->void:
	for down in [true,false]:
		var k:=InputEventKey.new();k.keycode=KEY_ENTER;k.physical_keycode=KEY_ENTER;k.pressed=down
		root.push_input(k,true);await settle(2)
func open_records(bk)->void:
	if bk.jump_to_page.visible:
		bk.jump_to_page.select(Book.RECORDS);bk.jump_to_page.item_selected.emit(Book.RECORDS)
	else:bk.tabs[Book.RECORDS].pressed.emit()
	bk.category.select(7);bk.category.item_selected.emit(7)
	await settle()
func luminance(c:Color)->float:
	var linear:=c.srgb_to_linear()
	return Vector3(linear.r,linear.g,linear.b).dot(Vector3(.2126,.7152,.0722))
func contrast(a:Color,b:Color)->float:
	var hi:=maxf(luminance(a),luminance(b));var lo:=minf(luminance(a),luminance(b))
	return (hi+.05)/(lo+.05)
func check_rows(bk,wh:Vector2i,pref:float)->void:
	var visible_rows:=0;var wide_rows:=0;var narrow_rows:=0;var avg_height:=0.;var min_font:=1000.;var value_edge:=-1.
	var view:Rect2=bk.scroll.get_global_rect();var px:=root.get_stretch_transform().get_scale().y
	require(bk.list.get_child_count()==Book.EXERCISES.size(),"all canonical exercise rows %s %.2f"%[wh,pref])
	require(bk.shell.get_global_rect().grow(2.).encloses(view),"scroll inside shell")
	for i in bk.list.get_child_count():
		var b:=bk.list.get_child(i) as Button
		if b==null:require(false,"row is real button");continue
		var rr:=b.get_global_rect();avg_height+=rr.size.y*px
		if rr.position.y>=view.position.y-1 and rr.end.y<=view.end.y+1:visible_rows+=1
		require(b.focus_mode==Control.FOCUS_ALL and b.tooltip_text.begins_with(Book.EXERCISES[i]),"focus/tooltip "+Book.EXERCISES[i])
		var ls:=b.find_children("*","Label",true,false)
		for l in ls:
			min_font=minf(min_font,l.get_theme_font_size("font_size")*px)
			if not baseline:require(rr.grow(2.).encloses(l.get_global_rect()),"label inside row "+Book.EXERCISES[i]+" / "+l.name+" "+str(l.get_global_rect())+" in "+str(rr))
		if baseline:continue
		var description:=b.find_child("RecordDescription",true,false) as BoxContainer
		var title:=b.find_child("RecordTitle",true,false) as Label
		var load:=b.find_child("RecordLoad",true,false) as Label
		var value:=b.find_child("RecordValue",true,false) as Label
		require(description!=null and title!=null and load!=null and value!=null,"structured real row")
		if description==null or title==null or load==null or value==null:continue
		if description.vertical:narrow_rows+=1
		else:wide_rows+=1
		require(title.text==Book.EXERCISES[i] and not value.text.is_empty() and not load.text.is_empty(),"real record captions")
		require(b.accessibility_name.contains(title.text) and b.accessibility_name.contains(value.text) and b.accessibility_name.contains(load.text),"accessible complete record row")
		require(not title.get_global_rect().intersects(value.get_global_rect()) and not load.get_global_rect().intersects(value.get_global_rect()),"no collision with value")
		require(value.get_theme_font("font").get_string_size(value.text,HORIZONTAL_ALIGNMENT_LEFT,-1,value.get_theme_font_size("font_size")).x<=value.size.x+1.,"value never clipped")
		if description.vertical:require(title.get_global_rect().end.y<=load.get_global_rect().position.y+1.,"two-line narrow layout")
		else:require(title.get_global_rect().end.x<=load.get_global_rect().position.x+1.,"aligned title and load columns")
		if title.autowrap_mode==TextServer.AUTOWRAP_OFF:
			require(title.get_theme_font("font").get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,title.get_theme_font_size("font_size")).x<=title.size.x+1.,"full exercise title visible "+title.text)
		require(load.get_theme_font("font").get_string_size(load.text,HORIZONTAL_ALIGNMENT_LEFT,-1,load.get_theme_font_size("font_size")).x<=load.size.x+1.,"full load caption visible "+load.text)
		if value_edge<0.:value_edge=value.get_global_rect().end.x
		require(absf(value.get_global_rect().end.x-value_edge)<=2.,"common right-aligned value edge")
		var focus:=b.get_theme_stylebox("focus") as StyleBoxFlat
		var normal:=b.get_theme_stylebox("normal") as StyleBoxFlat
		var hover:=b.get_theme_stylebox("hover") as StyleBoxFlat
		var pressed:=b.get_theme_stylebox("pressed") as StyleBoxFlat
		require(focus!=null and not focus.draw_center and focus.border_width_left>=2,"visible non-obscuring focus treatment")
		for l in [title,load,value]:
			for box in [normal,hover,pressed]:require(contrast(l.get_theme_color("font_color"),box.bg_color)>=4.5,"text contrast in every interactive state")
	avg_height/=maxi(1,bk.list.get_child_count())
	print("JOURNAL_RECORDS ","BEFORE" if baseline else "AFTER"," px=",wh," pref=",pref," scroll_height=",view.size.y*px," avg_row=",avg_height," visible=",visible_rows," font_min=",min_font," wide=",wide_rows," narrow=",narrow_rows)
	if not baseline:
		require(min_font>=12.5,"minimum physical text stays readable")
		require(visible_rows>=(4 if wh.x==800 else 8),"at least one extra compact real record vs measured original")
		require((narrow_rows==Book.EXERCISES.size()) if wh.x==800 else wide_rows>0,"responsive layout mode")
	if not screenshots.is_empty() and (pref==1.30 and wh.x==800 or pref==1.0 and wh.x>=1280):
		await settle(15);await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image();var key:="%s-%d-%d.png"%["before" if baseline else "after",wh.x,roundi(pref*100.)]
		require(im!=null and not im.is_empty() and im.get_size()==wh and im.save_png(screenshots.path_join(key))==OK,"native screenshot "+key)
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":baseline=true
		if arg.begins_with("--png="):screenshots=arg.trim_prefix("--png=")
	if not screenshots.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(screenshots)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(481997);var app:=Start.new();var d:="user://journal-records-%d"%Time.get_ticks_usec()
	app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await settle();await app.start_slot(0,"Мария")
	var g=app.game;require(is_instance_valid(g) and g.session_ready,"real game startup")
	g.set_process(false);g.set_physics_process(false)
	var fixture:Dictionary={"6:120":5.0,"0:20:2":8.0,"22:40":5.0,"23:26":5.0,"24:12":5.0,"25:12":5.0,"26:4":5.0,"27:12":5.0,"28:0":3.0,"29:10":3.0,"30:0":1.0,"31:0":1.0,"32:0":3.0,"33:0":5.25}
	for i in range(22):
		if i!=6:fixture["%d:0"%i]=4.0+float(i)
	g.records=fixture.duplicate(true);var before:Dictionary=g.records.duplicate(true);var before_coins:int=g.economy.balance;var before_body:Dictionary=g.physique.duplicate(true)
	for wh:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=wh;await settle()
		for idx in [1,0,2]:
			g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await settle();g.toggle_record_book();await settle()
			var bk=g.record_book;await open_records(bk);await check_rows(bk,wh,PC.HUD_TEXT[idx])
			var first:=bk.list.get_child(0) as Button;first.grab_focus();await settle(2)
			require(first.has_focus(),"whole record row keyboard focus")
			await tap_enter();require(bk.detail_ex==0 and bk.page==Book.RECORDS,"Enter opens actual details")
			bk.select_page(Book.RECORDS);bk.change_category(7);bk.search.text="жим лёжа";bk.search.text_changed.emit("жим лёжа");await settle()
			require(bk.list.get_child_count()==1 and (bk.list.get_child(0) as Button).tooltip_text.begins_with("Жим лёжа"),"real search remains working")
			for page in range(5):
				bk.select_page(page);await settle(2);require(bk.page==page and bk.scroll.is_visible_in_tree(),"all five pages remain reachable")
			bk.hide();await settle()
	if not baseline:
		# Resize the same open, populated record page in place; no close/reopen or replacement.
		g.toggle_record_book();await settle();var live=g.record_book;await open_records(live)
		var original_id:int=live.list.get_child(0).get_instance_id()
		root.size=Vector2i(800,600);await settle(8)
		require(live.list.get_child(0).get_instance_id()==original_id,"same open row survives wide-to-narrow resize")
		await check_rows(live,Vector2i(800,600),1.30)
		root.size=Vector2i(1280,720);await settle(8)
		require(live.list.get_child(0).get_instance_id()==original_id,"same row survives narrow-to-wide resize")
		await check_rows(live,Vector2i(1280,720),1.30)
		live.hide()
	require(before==g.records and before_coins==g.economy.balance and before_body==g.physique,"journal display/inputs never mutate records, money or body")
	app.queue_free();await settle();print("JOURNAL_COMPACT_RECORDS ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
