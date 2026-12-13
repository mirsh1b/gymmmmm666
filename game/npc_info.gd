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
	offset_right=408
	var style := StyleBoxFlat.new()
	style.bg_color=Color("#101b24f7")
	style.border_color=Color("#405360")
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
	make_label(box,"СПОРТСМЕН РЯДОМ",16,Color("#baf36a"))
	heading=make_label(box,"",23)
	activity=make_label(box,"",16,Color("#cadde8"))
	box.add_child(HSeparator.new())
	make_label(box,"Сила / выносливость · рост %",15,Color("#bed0de"))
	make_label(box,"Полосы показывают усталость",14,Color("#ffb371"))
	for i in range(6):
		rows.append(make_label(box,"",16))
		var bar := ProgressBar.new()
		bar.max_value=100.0
		bar.theme_type_variation = &"DvorFatigue"
		bar.show_percentage=false
		bar.custom_minimum_size.y=6.0
		bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		box.add_child(bar)
		bars.append(bar)
	box.add_child(HSeparator.new())
	extra=make_label(box,"",15,Color("#bfd2e0"))
	hide()

func render_player(profile: Dictionary,state: Array,role: String) -> void:
	var slot := 0 if role=="host" else 1
	render({"profile":profile,"state":state,"id":slot,"player":true},false)

func render(data: Dictionary,watching: bool) -> void:
	var profile_value: Variant=data.get("profile",{})
	var state_value: Variant=data.get("state",[])
	if data.is_empty() or not profile_value is Dictionary or not state_value is Array or state_value.size()!=19:
		hide()
		return
	var p: Dictionary=profile_value
	var s: Array=state_value
	var player: bool=bool(data.get("player",false))
	var display_name: String=str(p.get("nickname","")).strip_edges() if player else Origins.display_name(p)
	if display_name.is_empty():
		display_name="Игрок" if player else "Спортсмен"
	var style_id:=clampi(int(p.get("style",0)),0,Train.STYLES.size()-1)
	var fight_style: String="Игрок" if player else FightPersonalities.title(p,int(data.get("id",-1)))
	heading.text="%s · %.1f кг" % [display_name,Train.mass(p)]
	activity.text=str(p.get("role",Train.STYLES[style_id]))+" · %d см\n"%int(p.get("height_cm",178))+Dialogue.activity(s)+"\nСтиль боя: "+fight_style
	for i in range(6):
		rows[i].text="%s %d/%d · %.0f%%" % [Dialogue.MUSCLES[i],roundi(float(p.strength[i])),roundi(float(p.endurance[i])),float(p.growth[i])*62.5]
		bars[i].value=float(p.fatigue[i])
	var current := ""
	if s.size()==19 and int(s[4])==1:
		var ex := int(s[5])
		var mastery: Array=p.get("mastery",[])
		var value := float(s[18]) if Train.is_hold(ex) else float(s[17])
		current="\nПодход: "+Dialogue.result_text(ex,value)
		if ex>=0 and ex<mastery.size():
			current+=" · мастерство %.0f%%" % float(mastery[ex])
	var hint: String="Данные друга обновляются онлайн." if player else ("V / Esc — вернуться к себе" if watching else "G — разговор · V — наблюдать")
	extra.text="Хват %.0f / %.0f · взрыв %.0f\nУсталость хвата %.0f%% · падения %d%s\n%s" % [float(p.get("grip",0.0)),float(p.get("grip_endurance",0.0)),float(p.get("power",0.0)),float(p.get("grip_fatigue",0.0)),int(p.get("deaths",0)),current,hint]
	show()
