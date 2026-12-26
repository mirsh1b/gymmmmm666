extends SceneTree
# View contract, not tournament logic. Attempts, dates and prizes must come
# from Game. A real integration test is responsible for exercise adjudication.
const Board=preload("res://competition_panel.gd")
class Desk:
	extends Node
	const PCSettings=preload("res://pc_desktop.gd")
	var hud_text_index:=0
	var entered:=false
	var phase:="registration"
	var registered:=-1
	var calls:Array=[]
	var ticks:=61.0
	var paid:=12
	func competition_status()->Dictionary:
		return {"id":5,"discipline":"Воркаут","phase":phase,"seconds_left":ticks,"next_in":7150.0,"entry":entered,"registered":registered,"attempt_available":phase=="live","exercise_name":"Подтягивания","exercise":0,"kg":0.0,"station":0,"units":"повт.","tiers":[{"id":0,"name":"Начинающие","eligible":true,"requirement":"Доступно всем","rewards":[60,30,10]},{"id":1,"name":"Средний уровень","eligible":true,"requirement":"Есть зачтённый результат","rewards":[100,50,20]},{"id":2,"name":"Сильнейшие","eligible":false,"requirement":"Установи личный рекорд","rewards":[200,100,35]}],"standings":[{"name":"Ира","score":18.0,"place":1,"player":false}],"last":{"id":4,"discipline":"Зал","paid":paid,"standings":[{"name":"Ты","score":5.0,"place":2,"player":true}]}}
	func register_competition(tier:int)->bool:calls.append(tier);registered=tier;return true
var n:=0
var bad:=0
func check(ok:bool,what:String)->void:
	n+=1
	if not ok:bad+=1;push_error(what)
func _initialize()->void:call_deferred("run")
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	var desk:=Desk.new();root.add_child(desk);var mount:=Control.new();root.add_child(mount);mount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);var board:=Board.new();board.setup(desk,mount)
	check(not board.open_at_counter() and desk.calls.is_empty(),"No registration away from board")
	desk.entered=true;check(board.open_at_counter(),"Actual board entry accepted")
	# Use the real preference list; the view reads the same contract on a live career.
	for scale_index in Desk.PCSettings.HUD_TEXT.size():
		desk.hud_text_index=scale_index
		for dimensions in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
			root.size=dimensions;board.fit();for i in 4:await process_frame
			check(board.get_global_rect().grow(2).encloses(board.frame.get_global_rect()),"Frame fits "+str(dimensions))
			check(board.frame.get_global_rect().grow(1).encloses(board.close_button.get_global_rect()),"Close remains visible")
			var px:=root.get_stretch_transform().get_scale().y;check(board.close_button.size.y*px>=34.0,"Close target legible")
			var expected:=roundi(float(board.close_button.get_meta("board_font"))*board.density*float(Desk.PCSettings.HUD_TEXT[scale_index]))
			check(board.close_button.get_theme_font_size("font_size")==expected,"Close uses selected text size")
	desk.hud_text_index=0;board.fit();await process_frame
	check(not board.tiers[0].action.disabled and board.tiers[2].action.disabled,"Must pass tier eligibility")
	board.register_tier(2);check(desk.calls.is_empty(),"Disabled tier never sends registration")
	board.select_page(1);board.select_page(2)
	check(desk.calls.is_empty() and board.notice.text.contains("12") and board.result_title.text.contains("Зал"),"Browsing past results cannot spend/register")
	desk.paid=0;board.refresh();check(board.notice.text.contains("2-е место") and board.notice.text.contains("Без денежного приза"),"A final placement without a payout is explicit")
	board.select_page(1);await process_frame
	var value:Label=board.result_rows.get_child(0).get_child(2)
	check(value.get_line_count()==1 and value.text.contains("повт."),"Score and unit remain on one horizontal line")
	board.select_page(0);board.tiers[0].action.grab_focus();desk.ticks=41;board.refresh()
	check(board.tiers[0].action.has_focus() and board.timing.text.contains("00:41"),"Clock tick preserves focused control")
	board.tiers[0].action.pressed.emit();board.register_tier(0);check(desk.calls==[0] and board.tiers[0].action.disabled,"Exactly one registration, no repeated attempts")
	desk.phase="live";board.refresh();board.register_tier(1);check(desk.calls.size()==1,"Registration closes during live event")
	check(Board.time_text(7200)=="2:00:00" and Board.score_text(4.5,"с")=="4.5 с","Clock and static scores keep units")
	desk.entered=false;board.refresh();check(not board.visible and not board.is_processing(),"Leaving counter closes stale view")
	mount.queue_free();desk.queue_free();await process_frame;print("Tournament board UI: ",n," checks; ",bad," failures");quit(int(bad>0))
