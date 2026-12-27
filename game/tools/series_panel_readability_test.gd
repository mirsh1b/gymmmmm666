extends SceneTree
# Exhaustive published unordered cards in a real CompetitionPanel rendering
# the actual Series backend, with no made-up UI state or scoreboard.
const Board=preload("res://competition_panel.gd")
const Series=preload("res://sport_series.gd")
const Rules=preload("res://sport_series_rules.gd")
class Desk:
	extends Node
	const PCSettings=preload("res://pc_desktop.gd")
	var hud_text_index:=1
	var meet:Series=Series.new()
	func competition_status()->Dictionary:return meet.display({},true,"Атлет")
	func register_competition(tier:int)->bool:return meet.enroll(tier,{},-1)
var checks:=0
var bad:=0
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<20:printerr("FAIL "+what)
func _initialize()->void:call_deferred("run")
func frames(n:=3):
	for k in range(n):await process_frame
func run():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	var desk:=Desk.new();desk.meet.seed_key="career:panel:1";root.add_child(desk)
	var ctl:=Control.new();root.add_child(ctl);ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);var board:=Board.new();board.setup(desk,ctl)
	var seen:Array=[{},{},{}];var events:Array=[]
	for event in range(1,1001):
		var useful:=false
		for tier in range(3):
			var ex:Array=[]
			for spec in Rules.cards(desk.meet.seed_key,event,tier):ex.append(spec.exercise)
			ex.sort();var key:=str(ex)
			if not seen[tier].has(key):seen[tier][key]=true;useful=true
		if useful:events.append(event)
		if seen[0].size()==4 and seen[1].size()==20 and seen[2].size()==35:break
	ck(seen[0].size()==4 and seen[1].size()==20 and seen[2].size()==35,"every unordered published card combination represented")
	for sz:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=sz;await frames(5)
		for index in [1,0,2]:
			desk.hud_text_index=index
			desk.meet.clock=0.
			ck(board.open_at_counter(),"real view backend opened")
			await frames();board.fit();await frames()
			for event in events:
				desk.meet.clock=float(event-1)*120.;board.refresh();await frames(2)
				var rect:Rect2=board.scroll.get_global_rect();var px:=root.get_stretch_transform().get_scale().y;var snapshot:=desk.competition_status()
				for tier in range(3):
					var row:Dictionary=board.tiers[tier];var wanted:Array=snapshot.tiers[tier].plan
					ck(rect.grow(2).encloses(row.root.get_global_rect()) and rect.grow(2).encloses(row.action.get_global_rect()),"complete card/CTA "+str(sz)+"/"+str(index)+" event "+str(event)+" tier "+str(tier)+" view "+str(rect)+" tile "+str(row.root.get_global_rect()))
					ck(row.plan.visible and row.plan.text.count("\n")==2 and row.plan.get_theme_font_size("font_size")*px>=13.3 and row.plan.get_global_rect().size.y>0.,"three readable real plan rows")
					for spec in wanted:
						ck(row.plan.tooltip_text.contains(str(spec.name)) and row.plan.tooltip_text.contains("макс."),"full real card title + mode")
					ck(row.action.disabled==(tier>0),"actual beginner / advanced eligibility")
			board.close()
	ck(desk.meet.registered==-1 and desk.meet.plan.is_empty(),"preview browsing never enrolls")
	ctl.queue_free();desk.queue_free();await frames()
	print("SERIES UI READABILITY ",checks," checks, ",bad," failures; ",events.size()," events cover ",seen[0].size(),"/",seen[1].size(),"/",seen[2].size()," distinct sets")
	quit(1 if bad else 0)
