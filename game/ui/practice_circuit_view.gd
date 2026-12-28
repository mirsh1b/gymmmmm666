extends RefCounted
## The optional circuit is an ordinary section of the real diary overview.
const Circuit:=preload("res://core/practice_circuit.gd")

static func redraw(book:Node,focus_name:String)->void:
	book.render_rows(false)
	var control:=book.list.find_child(focus_name,true,false) as Control
	if is_instance_valid(control):control.call_deferred("grab_focus")

static func start(book:Node,circuit:Circuit,id:String)->void:
	if circuit.begin(id):redraw(book,"CircuitCancel")

static func cancel(book:Node,circuit:Circuit)->void:
	circuit.cancel()
	redraw(book,"CircuitStart")

static func choose(index:int,book:Node)->void:
	book.circuit_choice=index
	redraw(book,"CircuitPicker")

static func render(book:Node,parent:Node,circuit:Circuit)->void:
	book.text_label(parent,"Личный круг",22)
	book.text_label(parent,"Добровольная последовательность для этой сессии. Без денежных призов, уровней и бонусов; зачёт только завершённых чистых подходов с указанным весом.",16,"#c2cecc")
	if circuit.selected.is_empty():
		# One compact program card instead of three tall repeated panels.
		# Choosing from the list changes only the preview, not the circuit.
		var panel:VBoxContainer=book.card(parent)
		var titles:Array=[]
		for program in Circuit.PROGRAMS:titles.append(str(program.title))
		var selection:=clampi(int(book.circuit_choice),0,Circuit.PROGRAMS.size()-1)
		var picker:OptionButton=book.choice(panel,titles,choose.bind(book))
		picker.name="CircuitPicker"
		picker.accessibility_name="Выбор программы личного круга"
		picker.select(selection)
		var preview:Dictionary=Circuit.PROGRAMS[selection]
		book.text_label(panel,str(preview.detail),15,"#c2cecc")
		for i in range(preview.steps.size()):book.text_label(panel,"%d. %s"%[i+1,str(preview.steps[i].title)],17)
		var enter:Button=book.action(panel,"Начать круг",start.bind(book,circuit,str(preview.id)),false)
		enter.name="CircuitStart"
		enter.accessibility_name="Начать круг: "+str(preview.title)
		return
	var item:=circuit.program()
	if item.is_empty():return
	var panel:VBoxContainer=book.card(parent)
	panel.name="CircuitStatus"
	book.text_label(panel,"%s · %d/3"%[str(item.title),circuit.completed.size()],21,"#ffc276")
	for i in range(item.steps.size()):
		var caption:=str(item.steps[i].title)
		if i<circuit.completed.size():
			var outcome:Dictionary=circuit.completed[i]
			var units:float=float(outcome.units)
			var result:="%.1f с"%(floorf(units*10.0+1.e-7)/10.0) if bool(outcome.timed) else "%d повт."%int(units)
			book.text_label(panel,"✓ %s · зачтено %s"%[caption,result],17,"#ffc276")
		elif i==circuit.completed.size():book.text_label(panel,"Сейчас: "+caption,18)
		else:book.text_label(panel,"Дальше: "+caption,17,"#c2cecc")
	if circuit.finished():
		book.text_label(panel,"Круг завершён. Обычная тренировка уже учтена; отдельной награды нет.",17,"#c2cecc")
		var again:Button=book.action(panel,"Повторить круг",start.bind(book,circuit,circuit.selected),true)
		again.name="CircuitRepeat"
		var clear:Button=book.action(panel,"Выбрать другой круг",cancel.bind(book,circuit))
		clear.name="CircuitCancel"
	else:
		var leave:Button=book.action(panel,"Отменить круг",cancel.bind(book,circuit))
		leave.name="CircuitCancel"
