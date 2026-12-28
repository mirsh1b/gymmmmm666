extends SceneTree
## Real game/counter and canonical event lifecycle using only a synthetic test career.
## This validates presentation of authoritative records, not physical scoring (series_career_test does that).
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Board=preload("res://competition_panel.gd")
const Meet=preload("res://sport_meet.gd")
const Series=preload("res://sport_series.gd")
const Rules=preload("res://sport_series_rules.gd")
const Layout=preload("res://station_layout.gd")
const Venue=preload("res://district_map.gd")
const PC=preload("res://pc_desktop.gd")
const Wallet=preload("res://economy.gd")
var checks:=0
var bad:=0
var baseline:=false
var screenshots:=""
func _initialize()->void:call_deferred("go")
func settle(n:=5)->void:
	for i in n:await process_frame
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",what)
func tap_enter()->void:
	for press in [true,false]:
		var k:=InputEventKey.new();k.keycode=KEY_ENTER;k.physical_keycode=KEY_ENTER;k.pressed=press
		root.push_input(k,true);await settle(2)
func field(g,ex:int,complete:bool)->Array:
	# Synthetic attempts accepted by the real event model. These are never written to user saves.
	# Use the actual named roster and a real tie/zero; no fabricated UI rows.
	var scores:Array=[9.4,9.4,0.] if Rules.is_hold(ex) else [9.,9.,0.]
	var out:Array=[]
	for i in range(3):out.append({"id":i,"name":str(g.npc_crowd.profiles[i].name),"score":scores[i],"done":complete or i<2,"attempted":true})
	return out
func station(ex:int)->int:
	for i in Layout.TYPES.size():
		if Layout.station_type(i)==Layout.family(ex):return i
	return -1
func fill_round(g,s:Series,complete:bool)->bool:
	var sid:=station(s.ex())
	if not s.accept_field(sid,field(g,s.ex(),complete)) or not s.start_attempt(sid):return false
	if not s.record_result(sid,s.ex(),s.kg(),0,7,10.75):return false
	return s.append_round(g.nickname) if complete else true
func fixture_series(g,wallet:RefCounted)->Series:
	var s:=g.sport_meet.meet as Series
	for i in 100:
		var key:="standings-density:%d"%i
		if Rules.cards(key,1,0).any(func(card):return Rules.is_hold(int(card.exercise))) and Rules.cards(key,2,0).any(func(card):return Rules.is_hold(int(card.exercise))):s.seed_key=key;break
	ck(s.enroll(0,{},-1),"real event enrolled in test fixture")
	s.clock=Meet.REGISTRATION+.1
	for i in 3:
		ck(fill_round(g,s,true),"canonical completed round %d"%(i+1))
		if i<2:s.next_round()
	ck(s.close_series(wallet,g.nickname,true),"canonical previous tournament receipt")
	ck(int(s.last.place)>0 and s.last.rounds.size()==3 and int(s.last.paid)>0,"actual completed series authority calculated place and award")
	ck(s.advance(Meet.CYCLE+.1-s.clock,wallet,g.nickname),"canonical next scheduled event")
	ck(s.enroll(0,{},-1),"next scheduled fixture event")
	s.clock=Meet.CYCLE+Meet.REGISTRATION+.1
	ck(fill_round(g,s,true),"current completed round")
	s.next_round();ck(fill_round(g,s,false),"current live round with partial field and actual player attempt")
	return s
func expected_rows(state:Dictionary,page:int)->Array:
	var chosen:Dictionary=state if page==1 else state.get("last",{})
	var out:Array=[]
	for row in chosen.get("standings",[]):out.append([row,str(chosen.get("units",""))])
	for round in chosen.get("rounds",[]):
		for row in round.get("standings",[]):out.append([row,str(round.get("units",""))])
	if page==1 and bool(chosen.get("series",false)) and chosen.get("phase")=="live":
		for row in chosen.get("round_standings",[]):out.append([row,str(chosen.get("round_units",""))])
	return out
func rows(board)->Array:
	var out:Array=[]
	for node in board.result_rows.get_children():
		if node is HBoxContainer and node.get_child_count()==3 and node.get_child(0) is Label and node.get_child(1) is Label and node.get_child(2) is Label:out.append(node)
	return out
func label_width(l:Label)->float:
	return l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x
func luminance(c:Color)->float:
	var q:=c.srgb_to_linear();return Vector3(q.r,q.g,q.b).dot(Vector3(.2126,.7152,.0722))
func contrast(a:Color,b:Color)->float:
	return (maxf(luminance(a),luminance(b))+.05)/(minf(luminance(a),luminance(b))+.05)
func inspect(board,snapshot:Dictionary,page:int,wh:Vector2i,pref:float)->void:
	var expected:=expected_rows(snapshot,page);var displayed:=rows(board);var view:Rect2=board.scroll.get_global_rect()
	var px:=root.get_stretch_transform().get_scale().y;var visible:=0;var hsum:=0.;var min_font:=1000.;var value_edge:=-1.;var rank_width:=-1.;var own_count:=0;var actual_own:=0
	ck(displayed.size()==expected.size() and not displayed.is_empty(),"one real displayed row per canonical result, including past rounds")
	ck(board.frame.get_global_rect().grow(2.).encloses(view) and board.frame.get_global_rect().grow(2.).encloses(board.close_button.get_global_rect()),"scroll/close within real board")
	for i in mini(displayed.size(),expected.size()):
		var r:HBoxContainer=displayed[i];var data:Dictionary=expected[i][0];var unit:String=expected[i][1]
		var rank:Label=r.get_child(0);var name:Label=r.get_child(1);var score:Label=r.get_child(2);var rect:=r.get_global_rect()
		var rr:=int(data.get("place",0));var own:bool=data.get("player",false)==true;var name_text:=str(data.get("name","Спортсмен"))
		actual_own+=1 if own else 0;hsum+=rect.size.y*px
		if view.grow(1.).encloses(rect):visible+=1
		ck(rank.text==("%02d"%rr if rr>0 else "—") and score.text==Board.score_text(float(data.score),unit),"exact authoritative place, tied result and score unit")
		ck(name.text==(name_text+("  ·  ВЫ" if own and not baseline else "")),"name unchanged; own mark only actual flag")
		for label in [rank,name,score]:
			min_font=minf(min_font,label.get_theme_font_size("font_size")*px)
			if not baseline:ck(rect.grow(2.).encloses(label.get_global_rect()),"label inside row")
		ck(score.autowrap_mode==TextServer.AUTOWRAP_OFF and score.get_line_count()==1 and label_width(score)<=score.size.x+1.,"score and unit not split or clipped")
		if baseline:continue
		own_count+=1 if bool(r.get("own")) else 0
		ck(bool(r.get("own"))==own and not name.text.contains("ПАРТНЁР"),"no inferred partner or fake player mark")
		ck(r.focus_mode==Control.FOCUS_ALL and r.accessibility_name.contains(name_text) and r.accessibility_name.contains(score.text) and r.tooltip_text==r.accessibility_name,"read-only row accessible with full caption")
		ck(name.get_global_rect().end.x<=score.get_global_rect().position.x+1.,"name/score columns do not overlap")
		if value_edge<0.:value_edge=score.get_global_rect().end.x;rank_width=rank.size.x
		ck(absf(score.get_global_rect().end.x-value_edge)<=2. and absf(rank.size.x-rank_width)<=2.,"common measured columns across all rounds")
		ck(label_width(rank)<=rank.size.x+1.,"full place visible")
		if name.get_line_count()==1:ck(label_width(name)<=name.size.x+1.,"full athlete caption visible")
		var skin:=r.get("skin") as StyleBoxFlat;var focus_skin:=r.get("focus_skin") as StyleBoxFlat
		ck(skin!=null,"row backing")
		if skin!=null:
			for label in [rank,name,score]:ck(contrast(label.get_theme_color("font_color"),skin.bg_color)>=4.5,"text contrast")
		ck(focus_skin!=null and not focus_skin.draw_center,"visible focus treatment")
	if not baseline:
		ck(own_count==actual_own and actual_own>0,"exact number of real own marks")
		var header=board.result_header;ck(header.visible and header.get_child(0).text=="МЕСТО" and header.get_child(1).text=="АТЛЕТ" and header.get_child(2).text=="РЕЗУЛЬТАТ","actual clear three-column header")
		ck(absf(header.get_child(0).size.x-rank_width)<=2. and absf(header.get_child(2).get_global_rect().end.x-value_edge)<=2.,"header aligned to results")
		ck(min_font>=12.5 and visible>=2,"legible text and visible results")
	print("TOURNAMENT_STANDINGS ","BEFORE" if baseline else "AFTER"," px=",wh," pref=",pref," page=",page," rows=",displayed.size()," visible=",visible," avg_row=",hsum/maxi(1,displayed.size())," scroll_px=",view.size.y*px," font_min=",min_font)
	if not screenshots.is_empty() and (wh.x==800 and pref==1.3 or wh.x==1280 and pref==1.0):
		await settle(15);await RenderingServer.frame_post_draw;var im:=root.get_texture().get_image();var key:="%s-%d-%d-%d.png"%["before" if baseline else "after",wh.x,roundi(pref*100.),page]
		ck(im!=null and not im.is_empty() and im.get_size()==wh and im.save_png(screenshots.path_join(key))==OK,"native screenshot "+key)
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":baseline=true
		if arg.begins_with("--png="):screenshots=arg.trim_prefix("--png=")
	if not screenshots.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(screenshots)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(329847);var app:=Start.new();var d:="user://density-meet-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json")
	root.add_child(app);await settle();await app.start_slot(0,"Мария Соколова");var g=app.game
	ck(is_instance_valid(g) and g.session_ready,"real game startup")
	if not is_instance_valid(g) or not g.session_ready:quit(1);return
	g.set_process(false);g.set_physics_process(false);var wallet:=Wallet.new();var s:=fixture_series(g,wallet)
	var before:Dictionary=s.snapshot();var coins:int=g.economy.balance;var records:Dictionary=g.records.duplicate(true);var actual_paid:int=wallet.balance
	g.walk_pos=Venue.EVENT_ENTRY;g.athlete.position=g.walk_pos;g.refresh_hud();var board=g.competition_panel
	for wh:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=wh;await settle()
		for idx in [1,0,2]:
			g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await settle();ck(board.open_at_counter(),"physical real tournament counter");await settle()
			for page in [1,2]:
				board.tabs[page].grab_focus();await tap_enter();ck(board.page==page,"real Enter navigates authentic current/past result tab")
				await settle();await inspect(board,g.competition_status(),page,wh,PC.HUD_TEXT[idx])
				if not baseline and page==1 and wh.x==800:
					var full:String=board.notice.text;ck(board.rules_toggle.visible and not board.notice.visible and board.rules_toggle.tooltip_text==full,"narrow results retain full expandable live rules")
					board.rules_toggle.grab_focus();await tap_enter();ck(board.notice.visible and board.notice.text==full,"keyboard reveals exact rule text")
					await tap_enter();ck(not board.notice.visible,"keyboard restores compact table")
				if not baseline:
					var row=rows(board)[0];row.grab_focus();await settle(2);ck(row.has_focus(),"read-only athlete row reachable by keyboard");await tap_enter();ck(board.page==page and s.snapshot()==before,"Enter on score row does not enroll or alter data")
			board.close_button.grab_focus();await tap_enter();ck(not board.visible,"close board from keyboard");await settle()
	ck(s.snapshot()==before and g.economy.balance==coins and g.records==records and wallet.balance==actual_paid,"browsing never changes score, wallet, receipt or records")
	if not baseline:
		# An authentic score update alters only the fixture model. The same row
		# identity remains focused across the resulting live presentation rebuild.
		ck(board.open_at_counter(),"reopen physical counter");board.select_page(1);await settle()
		var live:Control=null
		for row in rows(board):
			if str(row.stable_key).contains(":live:") and str(row.stable_key).ends_with(":0"):live=row;break
		ck(live!=null,"actual athlete zero in current live round")
		if live!=null:
			var key:String=live.get("stable_key");live.grab_focus();await settle(3)
			var updated:=field(g,s.ex(),false);updated[0].score=11.0;s.observe(updated);board.refresh();await settle(8)
			var focus=root.gui_get_focus_owner();ck(focus!=null and focus.get("stable_key")==key and focus.get_child(2).text==Board.score_text(11.,str(s.current().units)),"live changed score/reorder preserves exact focused athlete and round")
		board.close();await settle()
	var legacy:=Meet.new();var sid:=station(legacy.ex());ck(legacy.enroll(0,{},sid),"legacy fixture actual enrollment")
	legacy.clock=Meet.REGISTRATION+.1;legacy.observe(field(g,legacy.ex(),true));ck(legacy.start_attempt(sid) and legacy.record_set(sid,legacy.ex(),legacy.kg(),0,7),"legacy fixture submitted through model")
	ck(legacy.settle(wallet,g.nickname,true),"legacy receipt settled by model");g.sport_meet.meet=legacy
	root.size=Vector2i(800,600);await settle();g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud();ck(board.open_at_counter(),"actual counter legacy receipt");board.select_page(2);await settle();var legacy_before:=legacy.snapshot()
	await inspect(board,g.competition_status(),2,Vector2i(800,600),1.3);ck(legacy.snapshot()==legacy_before and g.economy.balance==coins and g.records==records,"legacy result also remains read-only")
	board.close();app.queue_free();await settle();print("TOURNAMENT_STANDINGS_DENSITY ",checks," checks, ",bad," failures");quit(1 if bad else 0)
