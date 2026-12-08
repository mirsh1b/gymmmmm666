extends SceneTree
const Book=preload("res://record_book.gd")
const Progress=preload("res://progression.gd")
var failures: int=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var book:=Book.new()
	root.add_child(book)
	var records: Dictionary={"0:0:0":8.0,"0:0:2":12.0,"0:20:0":4.0,"5:0":12.0,"6:120":5.0,"6:160":2.0,"9:0":20.0,"1:0":24.0,"4:0":3.0}
	for i in range(20):
		records["6:%d"%(40+i*5)]=float(1+i%6)
	var advanced: Dictionary={"0":{"sets":14,"quality":0.95,"reps":90,"fastest":0.8},"6":{"sets":8,"relative":1.5}}
	var before: Dictionary=records.duplicate(true)
	var goals: Array=Book.goal_rows(records)
	check(goals.size()==52,"All original achievements retained")
	for entry in goals:
		check(bool(entry.done)==bool(Progress.completed(records)[entry.id]),"Achievement eligibility unchanged")
	check(Book.next_goals(goals).size()<=3,"Overview limits recommendations")
	book.open_book(records,advanced,[{"name":"Ты","records":records}],[],[],{"mass":64.5,"training":5400.0})
	check(book.page==Book.OVERVIEW and book.completed_count>0,"Overview initial")
	check(book.by_ex.size()==6,"One group per exercise")
	book.select_page(Book.RECORDS)
	check(book.list.get_child_count()==6,"One row per exercise")
	book.change_search("жим")
	check(book.list.get_child_count()==2,"Substring search finds bench and push-ups")
	book.change_search("жим лёжа")
	check(book.list.get_child_count()==1,"Specific exercise search")
	book.change_search("")
	for row_button in book.list.get_children():
		if row_button is Button and row_button.tooltip_text.begins_with("Жим лёжа"):
			row_button.pressed.emit()
			break
	check(book.detail_ex==6,"Whole record row opens bench details")
	book.open_exercise(6)
	check(book.detail_ex==6 and book.by_ex[6].size()>12,"All weight variants retained")
	var featured: Dictionary=Book.featured_row(book.by_ex[6],6)
	check(float(featured.kg)==80.0 and float(featured.value)==2.0,"Bench summary preserves weight and reps")
	book.page_offset=12
	book.render_rows()
	check(book.page_offset==12,"Record paging")
	book.select_page(Book.ACHIEVEMENTS)
	book.change_status(2)
	book.page_offset=36
	book.render_rows()
	check(book.page_offset==36,"All achievement pages accessible")
	book.toggle_goal("bench180")
	check(bool(book.expanded_goals.get("bench180",false)),"Goal detail toggles")
	check(not book.reward_names("bench180").is_empty(),"Clothing reward retained")
	book.change_status(1)
	check(book.page_offset==0,"Filter resets pagination")
	book.select_page(Book.RANKING)
	check(book.load_options.size()>0,"Ranking retained")
	var board: Dictionary=Book.compact_rankings([{"name":"А","records":{"0:0:0":8.0,"0:0:2":99.0,"0:20:0":50.0,"6:120":5.0,"6:160":1.0}},{"name":"Б","records":{"0:0:0":10.0,"6:140":20.0}}])
	var bodyweight_pullups: Array=[]
	for row in board[0]:
		if is_zero_approx(float(row["kg"])) and int(row["grip"])==0:
			bodyweight_pullups.append(row)
	check(bodyweight_pullups.size()==2 and str(bodyweight_pullups[0]["name"])=="Б" and float(bodyweight_pullups[1]["value"])==8.0,"Compact pull-up board compares same load and grip")
	check(board[6][0].name=="А" and float(board[6][0].value)==80.0,"Bench board compares max weight, not repetitions")
	check(not book.metric.visible and book.load_filter.visible and not book.filter.visible and book.rank_exercise.visible,"Exercise and load selectors appear on compact board")
	check(book.rank_exercise.item_count==Book.EXERCISES.size()+1,"Every exercise and body-mass ranking is selectable")
	var many: Array=[]
	for i in range(10):
		many.append({"name":"Спортсмен %d"%i,"records":{"0:0:0":float(20-i)}})
	many.append({"name":"Ты","records":{"0:0:0":1.0}})
	book.set_competitors(many)
	var shown: int=0
	var self_visible: bool=false
	for item in book.list.find_children("*","Label",true,false):
		if item.text.begins_with("Спортсмен ") or item.text=="Ты":
			shown+=1
			self_visible=self_visible or item.text=="Ты"
	check(shown==Book.BOARD_LIMIT+1 and self_visible,"Ranking shows top five and own place outside top five")
	for frame in range(3):
		await process_frame
	var cells:=book.list.find_children("RankingValue","Label",true,false)
	check(cells.size()==Book.BOARD_LIMIT+1,"All ranking result cells exist")
	for cell in cells:
		check(cell.autowrap_mode==TextServer.AUTOWRAP_OFF and cell.size.x>=155.0,"Ranking result cannot collapse to vertical text")
		check(cell.get_parent().size.y<=64.0,"Ranking row remains compact")
		check(cell.get_parent().get_global_rect().grow(1.0).encloses(cell.get_global_rect()),"Result stays inside row")
	var co_op_people: Array=[
		{"name":"Ты","records":{"0:0:0":12.0},"mass":75.0,"human":true},
		{"name":"Друг · слот 1","records":{"0:10:0":7.0},"mass":82.0,"human":true}
	]
	for i in range(7):
		co_op_people.append({"name":"Спортсмен %d"%i,"records":{"0:10:0":float(20-i)},"human":false})
	book.set_competitors(co_op_people)
	var partner_on_bodyweight: bool=false
	var no_record_label: bool=false
	for item in book.list.find_children("*","Label",true,false):
		partner_on_bodyweight=partner_on_bodyweight or item.text=="Друг · слот 1"
		no_record_label=no_record_label or item.text=="Нет рекорда"
	check(partner_on_bodyweight and no_record_label,"Partner remains visible in the bodyweight table without a matching set")
	var weighted_option: int=-1
	for i in range(book.load_options.size()):
		if is_equal_approx(float(book.load_options[i][0]),5.0):
			weighted_option=i
	check(weighted_option>=0,"Partner's added-weight category is selectable")
	if weighted_option>=0:
		book.load_filter.select(weighted_option)
		book.render_rows()
	var partner_below_top_five: bool=false
	var partner_weight_result: bool=false
	for item in book.list.find_children("*","Label",true,false):
		partner_below_top_five=partner_below_top_five or item.text=="Друг · слот 1"
		partner_weight_result=partner_weight_result or item.text=="7 повт."
	check(partner_below_top_five and partner_weight_result,"Partner remains visible below the top five in their weighted record table")
	book.rank_exercise.select(book.rank_exercise.item_count-1)
	book.rebuild_loads()
	var partner_in_mass_table: bool=false
	for item in book.list.find_children("*","Label",true,false):
		partner_in_mass_table=partner_in_mass_table or item.text=="Друг · слот 1"
	check(partner_in_mass_table,"Partner is present in the body-mass leaderboard")
	book.select_page(Book.HISTORY)
	check(book.history_metric.visible,"History controls retained")
	for resolution in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size=resolution
		for page in range(5):
			book.select_page(page)
			for i in range(3):
				await process_frame
			check(book.get_global_rect().grow(2).encloses(book.shell.get_global_rect()),"Journal fits viewport %s shell=%s bounds=%s"%[str(resolution),str(book.shell.get_global_rect()),str(book.get_global_rect())])
			check(book.shell.get_global_rect().grow(2).encloses(book.scroll.get_global_rect()),"Scroll fits shell")
			check(book.scroll.size.y>100.0,"Readable content region %s page=%d scroll=%s"%[str(resolution),page,str(book.scroll.size)])
			if page==Book.RANKING:
				for cell in book.list.find_children("RankingValue","Label",true,false):
					check(cell.size.x>=155.0 and cell.get_parent().size.y<=64.0,"Compact ranking at %s"%str(resolution))
	book.hide()
	check(is_equal_approx(book.modulate.a,1.0),"Closing during fade restores opacity immediately")
	check(records==before,"Journal never mutates records")
	book.open_book({}, {}, [], [], [])
	check(book.page==Book.OVERVIEW and book.completed_count==0,"Empty save state")
	book.queue_free()
	await process_frame
	print("Journal regression failures=",failures)
	quit(0 if failures==0 else 1)
