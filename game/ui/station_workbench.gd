extends ColorRect
## One preparation screen for existing equipment transactions; never edits a live or scored set.
const Plates=preload("res://plate_load.gd")
const Iron=preload("res://free_weights.gd")
const Readout=preload("res://ui/training_readout.gd")
const PC=preload("res://pc_desktop.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
const EQUIPMENT_ART=preload("res://assets/editorial/workbench_equipment.webp")
const ART_KINDS=["bench","squat","ez","db","belt","vest","body"]
static var plate_icons:Dictionary={}
static var equipment_cache:Dictionary={}
var game:Node
var trigger:=Button.new()
var panel:=PanelContainer.new()
var column:=VBoxContainer.new()
var topic:=Label.new()
var mass:=Label.new()
var detail:=Label.new()
var picker:=HFlowContainer.new()
var adjust:=HBoxContainer.new()
var down:=Button.new()
var up:=Button.new()
var previous:=Button.new()
var close:=Button.new()
var chips:Array[Button]=[]
var weight_kind:=""
var selected_ex:=-1
var pair_preview:=-1
var fonts:Dictionary={}
var layout:HBoxContainer
var art_box:PanelContainer
var art_large:TextureRect
var art_small:TextureRect
var art_caption:Label
var mass_frame:PanelContainer
var sleeve:SleeveDiagram
var capacity_row:HBoxContainer
var capacity_label:Label
var capacity_meter:ProgressBar
var style_unit:=1.
var style_pref:=1.
# Actual ordered plates on one side of the bar. Full bars use the exact
# authored millimetre widths/gaps; the EZ bar uses its own shorter sleeve.
# This is a read-only schematic, never a physics/capacity input.
class SleeveDiagram extends Control:
	const Load=preload("res://plate_load.gd")
	const Weights=preload("res://free_weights.gd")
	const EZArt=preload("res://world/scott_implement.gd")
	var stack:Array=[]
	var ez:=false
	var occupied:=0
	var capacity:=Load.SLEEVE_MM
	var drawn_widths:Array[float]=[]
	func _ready()->void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE;resized.connect(queue_redraw)
	func set_stack(values:Array,short_bar:bool)->void:
		stack=values.duplicate();ez=short_bar;occupied=Weights.scott_used_mm(stack) if ez else Load.used_mm(stack);capacity=Weights.SCOTT_SLEEVE_MM if ez else Load.SLEEVE_MM
		var names:=PackedStringArray()
		for value in stack:names.append(str(value).replace(".",","))
		accessibility_name=("Схема втулки EZ-грифа: %d / %d мм. " if ez else "Схема втулки от центра к краю: %d / %d мм. ")%[occupied,capacity]+("Пустой гриф" if stack.is_empty() else "Диски: "+" + ".join(names)+" кг с каждой стороны")
		tooltip_text=accessibility_name;queue_redraw()
	func _draw()->void:
		drawn_widths.clear()
		if size.x<10 or size.y<4:return
		var left:=maxf(2.,size.y*.13);var right:=size.x-left;var center:=size.y*.50;var width:=right-left
		var base:=Color("#101113");var metal:=Color("#535456");var edge:=Color("#c1beb5")
		draw_rect(Rect2(left,center-size.y*.13,width,size.y*.26),base);draw_rect(Rect2(left,center-size.y*.13,width,size.y*.26),metal,false,maxf(1.,size.y*.026))
		var cursor:=left;var scale:=width/float(capacity)
		for value in stack:
			var id:=Load.VALUES.find(float(value));if id<0:continue
			var mm:=int(Weights.SCOTT_WIDTH_MM[id]) if ez else roundi(float(Load.WIDTHS[id])*1000.)
			var radii:Array=EZArt.RADII if ez else Load.RADII;var pigment:=Color(EZArt.PIGMENT[id] if ez else Load.COLORS[id])
			var plate_width:=float(mm)*scale;var height:=size.y*.84*float(radii[id])/float(radii.back());var box:=Rect2(cursor,center-height*.5,plate_width,height)
			draw_rect(box,pigment);draw_rect(box,edge,false,maxf(1.,size.y*.023));drawn_widths.append(plate_width);cursor+=(mm+(Weights.SCOTT_GAP_MM if ez else Load.GAP_MM))*scale
		draw_line(Vector2(left,center-size.y*.46),Vector2(left,center+size.y*.46),Color("#dcf44e"),maxf(1.5,size.y*.046),true)
		draw_line(Vector2(right,center-size.y*.33),Vector2(right,center+size.y*.33),metal,maxf(1.5,size.y*.046),true)

static func plate_icon(value:float)->Texture2D:
	if plate_icons.has(value):return plate_icons[value]
	var id:=Plates.VALUES.find(value);if id<0:return null
	var radius:=7.0+4.0*float(Plates.RADII[id])/float(Plates.RADII.back());var shade:=str(Plates.COLORS[id])
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 24 24"><circle cx="12" cy="12" r="%s" fill="%s" stroke="#d5d3c8" stroke-width="1.25"/><circle cx="12" cy="12" r="2.6" fill="#101113" stroke="#f4eddd" stroke-width="1.05"/></svg>'%[str(radius),shade]
	var img:=Image.new();if img.load_svg_from_string(svg)!=OK:return null
	var tex:=ImageTexture.create_from_image(img);plate_icons[value]=tex;return tex

func equipment_texture(id:String)->Texture2D:
	var i:=ART_KINDS.find(id);if i<0:i=ART_KINDS.size()-1
	if equipment_cache.has(i):return equipment_cache[i]
	var tex:=AtlasTexture.new();tex.atlas=EQUIPMENT_ART;tex.region=Rect2(Vector2(i%4,floori(i/4.0))*Vector2(256,288),Vector2(256,288));tex.filter_clip=true
	equipment_cache[i]=tex;return tex

func art_control(parent:Control)->TextureRect:
	var result:=TextureRect.new();result.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;result.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter=Control.MOUSE_FILTER_IGNORE;result.accessibility_name="Иллюстрация снаряда, не фактическая нагрузка";parent.add_child(result);return result

func blocked()->bool:
	return not game.mounted or game.active or game.failed or game.dismounting or game.death_time>0.0 or game.sport_meet.locked() or str(game.npc_crowd.duel.get("phase",""))=="player"
func kind()->String:
	if game.exercise==6:return "bench"
	if game.exercise==23:return "ez"
	if Iron.is_dumbbell(game.exercise):return "db"
	if game.exercise==game.Balance.SQUAT:return "squat"
	if game.exercise==29:return "belt"
	if game.exercise<6:return "vest" if game.exercise==1 else "belt"
	return "body"
func setup(session:Node,parent:Control)->void:
	game=session;name="StationWorkbench";hide();color=Color(.012,.012,.017,.93);mouse_filter=Control.MOUSE_FILTER_STOP;parent.add_child(self);set_process(false);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	trigger.text="Настроить нагрузку";trigger.accessibility_name="Рабочая нагрузка на этом снаряде";trigger.focus_mode=FOCUS_ALL;trigger.add_theme_font_size_override("font_size",17);var list:Node=game.station_heading.get_parent();list.add_child(trigger);list.move_child(trigger,game.station_heading.get_index()+1);trigger.pressed.connect(open)
	add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER);layout=HBoxContainer.new();panel.add_child(layout)
	art_box=PanelContainer.new();layout.add_child(art_box);var art_stack:=VBoxContainer.new();art_box.add_child(art_stack)
	var art_title:=Label.new();art_title.text="СНАРЯД  /  ДВОР";art_title.set_meta("editorial_display",true);fonts[art_title]=17;art_stack.add_child(art_title)
	art_large=art_control(art_stack);art_large.size_flags_vertical=Control.SIZE_EXPAND_FILL
	art_caption=Label.new();art_caption.text="Иллюстрация · фактическая нагрузка в панели справа";art_caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;art_caption.add_theme_color_override("font_color",Editorial.MUTED);fonts[art_caption]=13;art_stack.add_child(art_caption)
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL;layout.add_child(column)
	var top:=HBoxContainer.new();column.add_child(top);fonts[topic]=22;topic.set_meta("editorial_display",true);topic.size_flags_horizontal=Control.SIZE_EXPAND_FILL;topic.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;top.add_child(topic)
	close.text="Готово [Esc]";fonts[close]=15;Editorial.mark_button(close,"primary","next");top.add_child(close);close.pressed.connect(dismiss)
	mass_frame=PanelContainer.new();column.add_child(mass_frame);var mass_row:=HBoxContainer.new();mass_frame.add_child(mass_row)
	art_small=art_control(mass_row);art_small.size_flags_vertical=Control.SIZE_SHRINK_CENTER;art_small.tooltip_text="Иллюстрация снаряда, не текущий вес"
	mass.add_theme_color_override("font_color",Editorial.ACID);mass.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;mass.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mass.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;mass.set_meta("editorial_display",true);fonts[mass]=31;mass_row.add_child(mass)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;detail.add_theme_color_override("font_color",Editorial.PAPER);fonts[detail]=15;column.add_child(detail)
	capacity_row=HBoxContainer.new();column.add_child(capacity_row);capacity_label=Label.new();capacity_label.add_theme_color_override("font_color",Editorial.MUTED);fonts[capacity_label]=14;capacity_row.add_child(capacity_label)
	capacity_meter=ProgressBar.new();capacity_meter.show_percentage=false;capacity_meter.size_flags_horizontal=Control.SIZE_EXPAND_FILL;capacity_meter.size_flags_vertical=Control.SIZE_SHRINK_CENTER;capacity_row.add_child(capacity_meter)
	sleeve=SleeveDiagram.new();column.add_child(sleeve);sleeve.hide()
	column.add_child(picker);column.add_child(adjust)
	for pair in [[down,"−  Меньше",-1],[up,"Больше  +",1]]:
		var button:Button=pair[0];button.text=pair[1];button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;fonts[button]=17;Editorial.mark_button(button,"card","plus" if pair[2]>0 else "back");adjust.add_child(button);button.pressed.connect(change.bind(pair[2]))
	previous.text="Снять крайнюю пару";fonts[previous]=16;Editorial.mark_button(previous,"card","back");column.add_child(previous);previous.pressed.connect(remove_pair)
	resized.connect(fit)
func open()->void:
	if not game.session_ready or game.returning_to_menu or blocked() or game.modal_ui_open():return
	weight_kind=kind();selected_ex=game.exercise;populate();show();refresh();fit();set_process(true);close.grab_focus()
func dismiss()->void:
	if not visible:return
	hide();set_process(false);selected_ex=-1
	if trigger.is_inside_tree() and trigger.is_visible_in_tree():trigger.grab_focus()
	game.sync_menu_keys()
func _process(_dt:float)->void:
	if not game.session_ready or game.returning_to_menu or blocked() or selected_ex!=game.exercise:dismiss()
func _input(e:InputEvent)->void:
	if not is_visible_in_tree() or not e is InputEventKey or not e.pressed or e.echo:return
	var overlay:=get_node_or_null("../AthleteDashboard") as Control
	if is_instance_valid(overlay) and overlay.visible:return
	var key:int=e.physical_keycode if e.physical_keycode else e.keycode
	if key in [KEY_ESCAPE,KEY_E]:dismiss();get_viewport().set_input_as_handled()
	elif key in [KEY_KP_ADD,KEY_KP_SUBTRACT]:change(1 if key==KEY_KP_ADD else -1);get_viewport().set_input_as_handled()
func populate()->void:
	# Fixed for the whole open session; a click never rebuilds the picker or steals its focus.
	for old in chips:fonts.erase(old);picker.remove_child(old);old.queue_free()
	chips.clear();pair_preview=-1
	if weight_kind not in ["bench","ez","squat"]:return
	var values:Array=Iron.SCOTT_VALUES if weight_kind=="ez" else Plates.VALUES
	for ix in values.size():
		var b:=Button.new();b.text="2 × "+Readout.kg(values[ix]);b.tooltip_text="Надеть пару: два диска по %s кг"%Readout.kg(values[ix]);b.accessibility_name=b.tooltip_text;fonts[b]=15;b.set_meta("plate_nominal",float(values[ix]));Editorial.mark_button(b,"card");picker.add_child(b);chips.append(b);b.pressed.connect(add_pair.bind(ix))
		b.mouse_entered.connect(preview_pair.bind(ix))
		b.focus_entered.connect(preview_pair.bind(ix))
# Read-only projection of the next legal transaction from the real
# current mass, sleeve rule and selected plate. No hypothetical plate is
# placed until the original actual action receives a press.
func preview_pair(ix:int)->void:
	if visible and ix>=0 and ix<chips.size():
		pair_preview=ix
		refresh()
func pair_hint(values:Array)->String:
	if pair_preview<0 or pair_preview>=values.size():return "Выбери пару — предварительный итог появится здесь."
	var nominal:=float(values[pair_preview])
	if chips[pair_preview].disabled:return "Пара %s кг не помещается."%Readout.kg(nominal)
	return "2 × %s кг  ·  +%s кг  →  %s кг целиком"%[Readout.kg(nominal),Readout.kg(2.*nominal),Readout.kg(game.mass+2.*nominal)]

func change(direction:int)->void:
	if not visible or blocked() or selected_ex!=game.exercise or weight_kind in ["bench","ez","body"]:return
	var original:Button=game.plus if direction>0 else game.minus
	if original.disabled or not original.is_visible_in_tree():return
	original.pressed.emit();refresh()
func add_pair(ix:int)->void:
	if not visible or blocked() or selected_ex!=game.exercise or ix<0 or ix>=chips.size() or chips[ix].disabled:return
	game.bench_plate_select.select(ix);game.refresh_hud()
	if not game.bench_add.disabled:game.bench_add.pressed.emit()
	refresh()
func remove_pair()->void:
	if not visible or blocked() or selected_ex!=game.exercise or game.bench_remove.disabled:return
	game.bench_remove.pressed.emit();refresh()
func refresh()->void:
	topic.text=game.NAMES[game.exercise];topic.tooltip_text=topic.text
	var bar:=weight_kind in ["bench","ez","squat"]
	picker.visible=bar;previous.visible=bar;sleeve.visible=bar;capacity_row.visible=bar;adjust.visible=(not bar and weight_kind!="body") or weight_kind=="squat"
	var art:=equipment_texture(weight_kind);art_large.texture=art;art_small.texture=art
	var amount:String=Readout.kg(game.mass)
	match weight_kind:
		"bench","ez","squat":
			var ez:=weight_kind=="ez";var stack:Array=game.scott_stack if ez else (game.squat_stack if weight_kind=="squat" else game.bench_stack);var available:Array=Iron.SCOTT_VALUES if ez else Plates.VALUES
			mass.text="%s кг  ·  штанга целиком"%amount
			var room:="%d/%d мм"%[Iron.scott_used_mm(stack),Iron.SCOTT_SLEEVE_MM] if ez else "%d/%d мм"%[Plates.used_mm(stack),Plates.SLEEVE_MM]
			sleeve.set_stack(stack,ez);capacity_label.text=room;capacity_meter.max_value=sleeve.capacity;capacity_meter.value=sleeve.occupied
			for i in chips.size():chips[i].disabled=blocked() or not (Iron.can_add_scott(stack,available[i]) if ez else Plates.can_add(stack,available[i]))
			detail.text="Гриф %s кг   ·   %s   ·   достижимо до %s кг\n%s"%[Readout.kg(Iron.SCOTT_BAR if ez else Plates.BAR),room,Readout.kg(Iron.SCOTT_MAX if ez else Plates.MAX_TOTAL),pair_hint(available)]
			previous.disabled=blocked() or stack.is_empty();previous.text="Снять крайнюю пару → %s кг"%Readout.kg(game.mass-2.*float(stack.back())) if not stack.is_empty() else "Крайних дисков нет"
		"db":
			mass.text="%s кг  ·  одна гантель"%amount;detail.text="%d номиналов от %s до %s кг. Вес указан за одну гантель, не за пару."%[Iron.DB_LOADS.size(),Readout.kg(Iron.DB_LOADS.front()),Readout.kg(Iron.DB_LOADS.back())]
		"belt","vest":
			mass.text="+%s кг  ·  %s"%[amount,"жилет" if weight_kind=="vest" else "дополнительный груз"];detail.text="Сверх массы тела. Шаг 2,5 кг, предел +%s кг."%Readout.kg(game.Balance.max_weight(game.exercise)) if game.weight_available() or game.exercise==29 else "Нагрузка пока закрыта: сначала освой упражнение без веса."
		_:mass.text="Собственный вес";detail.text="У этого упражнения нет регулируемого отягощения."
	down.disabled=game.minus.disabled or blocked();up.disabled=game.plus.disabled or blocked()
func fit()->void:
	if not visible or not is_inside_tree():return
	var px:=maxf(.01,get_viewport().get_stretch_transform().get_scale().y);var pref:=float(PC.HUD_TEXT[game.hud_text_index]);var available:=size*px
	style_unit=1./px;style_pref=pref
	var bar:=weight_kind in ["bench","ez","squat"]
	var wide:=available.x>=1000. and available.y>=550.
	var height:=minf(available.y-16.,(480. if wide else 432.) if bar else (330. if wide else 290.))
	var extent:=Vector2(minf(930. if wide else 790.,available.x-18.),height)/px
	panel.offset_left=-extent.x/2;panel.offset_right=extent.x/2;panel.offset_top=-extent.y/2;panel.offset_bottom=extent.y/2
	panel.add_theme_stylebox_override("panel",Editorial.plate(Color(.055,.055,.064,.985),Editorial.LINE,style_unit,9. if wide else 6.))
	layout.add_theme_constant_override("separation",roundi(12./px));column.add_theme_constant_override("separation",roundi((4. if wide else 3.)/px))
	art_box.visible=wide;art_box.custom_minimum_size.x=238./px;art_small.visible=not wide
	art_box.add_theme_stylebox_override("panel",Editorial.plate(Editorial.CARD,Editorial.LINE,style_unit,7.))
	art_small.custom_minimum_size=Vector2.ONE*38.*pref/px
	mass_frame.add_theme_stylebox_override("panel",Editorial.plate(Editorial.CARD,Editorial.LINE,style_unit,5. if wide else 3.))
	capacity_row.add_theme_constant_override("separation",roundi(6./px));capacity_meter.custom_minimum_size.y=(7. if wide else 5.)/px
	capacity_meter.add_theme_stylebox_override("background",Editorial.plate(Editorial.LINE,Color(0,0,0,0),style_unit,0.))
	capacity_meter.add_theme_stylebox_override("fill",Editorial.plate(Editorial.ACID,Color(0,0,0,0),style_unit,0.))
	sleeve.custom_minimum_size.y=(43. if wide else 26.)*pref/px
	picker.add_theme_constant_override("h_separation",roundi(5./px));picker.add_theme_constant_override("v_separation",roundi((4. if wide else 3.)/px))
	for item:Control in fonts:
		if item is Label:Editorial.label(item,float(fonts[item]),style_unit,pref)
		elif item is Button:
			Editorial.fit_button(item,style_unit,pref);item.add_theme_font_size_override("font_size",roundi(float(fonts[item])*pref/px))
			item.custom_minimum_size.y=(36. if wide else 33.)*pref/px
	for b in chips:
		b.icon=plate_icon(float(b.get_meta("plate_nominal")));b.expand_icon=false
		b.custom_minimum_size=Vector2(70.*pref,29.*pref)/px
		for k in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:b.add_theme_color_override(k,Color.WHITE)
		b.add_theme_color_override("icon_disabled_color",Color(1,1,1,.43))
