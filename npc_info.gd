extends PanelContainer
const Dialogue = preload("res://npc_dialogue.gd")
const Train = preload("res://npc_training.gd")
const Origins = preload("res://npc_origins.gd")
const FightPersonalities = preload("res://combat_personalities.gd")
var heading: Label
var activity: Label
var rows: Array[Label] = []
var bars: Array[ProgressBar] = []
var extra: Label

func make_label(parent: Node,value: String,size: int,color: Color=Color.WHITE) -> Label:
	var item := Label.new()
	item.text=value
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

func _ready() -> void:
	anchor_left=0.0
	anchor_top=0.0
	offset_left=16
	offset_top=16
	offset_right=300
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.055,0.055,0.055,0.94)
	style.border_color=Color("#414141")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left=12
	style.content_margin_right=12
	style.content_margin_top=10
	style.content_margin_bottom=10
	add_theme_stylebox_override("panel",style)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation",4)
	add_child(box)
	make_label(box,"СПОРТСМЕН РЯДОМ",11,Color("#ababab"))
	heading=make_label(box,"",20)
	activity=make_label(box,"",13,Color("#cccccc"))
	make_label(box,"Сила / выносливость · рост %",12,Color("#ababab"))
	for i in range(6):
		rows.append(make_label(box,"",13))
		var bar := ProgressBar.new()
		bar.max_value=100.0
		bar.show_percentage=false
		bar.custom_minimum_size.y=5.0
		bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		box.add_child(bar)
		bars.append(bar)
	extra=make_label(box,"",12,Color("#c5c5c5"))
	hide()

func render(data: Dictionary,watching: bool) -> void:
	if data.is_empty():
		hide()
		return
	var p: Dictionary=data.profile
	var s: Array=data.state
	heading.text="%s · %.1f кг" % [Origins.display_name(p),Train.mass(p)]
	activity.text=str(p.get("role",Train.STYLES[int(p.style)]))+" · %d см\n"%int(p.get("height_cm",178))+Dialogue.activity(s)+"\nСтиль боя: "+FightPersonalities.title(p,int(data.get("id",-1)))
	for i in range(6):
		rows[i].text="%s %d/%d · %.0f%%" % [Dialogue.MUSCLES[i],roundi(float(p.strength[i])),roundi(float(p.endurance[i])),float(p.growth[i])*100.0]
		bars[i].value=float(p.fatigue[i])
	var current := ""
	if s.size()==19 and int(s[4])==1:
		var ex := int(s[5])
		var mastery: Array=p.get("mastery",[])
		var value := float(s[18]) if Train.is_hold(ex) else float(s[17])
		current="\nПодход: "+Dialogue.result_text(ex,value)
		if ex>=0 and ex<mastery.size():
			current+=" · мастерство %.0f%%" % float(mastery[ex])
	extra.text="Хват %.0f / %.0f · взрыв %.0f\nУсталость хвата %.0f%% · падения %d%s\n%s" % [float(p.grip),float(p.grip_endurance),float(p.power),float(p.grip_fatigue),int(p.get("deaths",0)),current,"V / Esc — вернуться к себе" if watching else "G — разговор · V — наблюдать"]
	show()
