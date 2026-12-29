extends RefCounted
## Real field projection: the energy/mass strip persists during training, and
## original editorial anatomy art identifies the strongest planned muscle load.
## Never grants, predicts or mutates a statistic; not a current-body preview.
const E=preload("res://ui/editorial/editorial_ui.gd")
const Shape=preload("res://anatomical_physique.gd")
const Shop=preload("res://campus_shop.gd")
const REGIONS=preload("res://assets/editorial/region_icons.webp")
static var icons:Dictionary={}

static func heading(label:Label,tone:=E.PAPER)->void:
	label.add_theme_font_override("font",E.FONT_DISPLAY)
	label.add_theme_color_override("font_color",tone)

static func vitals(g:Node,parent:VBoxContainer)->void:
	var strip:=HBoxContainer.new();strip.name="FieldVitals";strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation",6);parent.add_child(strip)
	var labels:Array[Label]=[]
	for i in 2:
		var card:=PanelContainer.new();card.mouse_filter=Control.MOUSE_FILTER_IGNORE;card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var box:=E.plate(E.CARD,E.LINE,1.,2.,true);box.content_margin_left=8.;box.content_margin_right=8.
		card.add_theme_stylebox_override("panel",box);strip.add_child(card)
		var l:=Label.new();l.name="BodyMass" if i==0 else "Energy";l.mouse_filter=Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;l.autowrap_mode=TextServer.AUTOWRAP_OFF
		heading(l,E.PAPER if i==0 else E.ACID);l.add_theme_font_size_override("font_size",18);card.add_child(l);labels.append(l)
	g.hud_tools.set_meta("editorial_vitals",strip)
	strip.set_meta("readouts",labels)

static func focus(g:Node,parent:VBoxContainer)->void:
	var card:=PanelContainer.new();card.name="TrainingRegionCard";card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel",E.plate(E.CARD,E.LINE,1.,5.,true));parent.add_child(card)
	var row:=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",8);card.add_child(row)
	var art:=TextureRect.new();art.name="RegionArt";art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art.custom_minimum_size=Vector2(52,52);art.size_flags_vertical=Control.SIZE_SHRINK_CENTER;row.add_child(art)
	var group:=VBoxContainer.new();group.mouse_filter=Control.MOUSE_FILTER_IGNORE;group.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	group.add_theme_constant_override("separation",2);row.add_child(group)
	var title:=g.label(group,"ЦЕЛЕВАЯ НАГРУЗКА",15) as Label;heading(title,E.ACID)
	g.exercise_focus=g.label(group,"",16);g.exercise_focus.add_theme_color_override("font_color",E.PAPER)
	g.exercise_focus.set_meta("editorial_region_card",card);card.set_meta("icon",art)

static func refresh(g:Node)->void:
	if not is_instance_valid(g.hud_tools):return
	var strip:=g.hud_tools.get_meta("editorial_vitals",null) as Control
	if is_instance_valid(strip):
		var labels:Array=strip.get_meta("readouts",[])
		# Refresh HUD may run every simulation tick. Only notify labels when
		# a displayed unit changes; do not query or round body mass twice.
		var mass_tenth:=roundi(g.body_mass()*10.0)
		var kcal:=roundi(g.nutrition.kcal)
		var fuel:=Shop.fuel_state(g.nutrition.kcal)
		if int(strip.get_meta(&"last_mass_tenth",-1))!=mass_tenth:
			strip.set_meta(&"last_mass_tenth",mass_tenth)
			var mass:=mass_tenth/10.0
			labels[0].text="%.1f кг · МАССА"%mass
			labels[0].accessibility_name="Масса тела: %.1f килограммов"%mass
		if int(strip.get_meta(&"last_kcal",-1))!=kcal or int(strip.get_meta(&"last_fuel",-1))!=fuel:
			strip.set_meta(&"last_kcal",kcal)
			strip.set_meta(&"last_fuel",fuel)
			labels[1].text="%d ккал"%kcal
			if fuel==2:labels[1].text+=" · МЫШЦЫ: ПАУЗА"
			elif fuel==1:labels[1].text+=" · МАЛО"
			labels[1].accessibility_name="Запас энергии: %d килокалорий. "%kcal+Shop.energy_guidance(g.nutrition_status())
	if not is_instance_valid(g.exercise_focus):return
	var card:=g.exercise_focus.get_meta("editorial_region_card",null) as Control
	if not is_instance_valid(card):return
	var art:=card.get_meta("icon",null) as TextureRect
	var activity:=Vector2i(g.exercise,g.grip)
	if card.get_meta(&"last_activity",Vector2i(-1,-1))==activity:return
	card.set_meta(&"last_activity",activity)
	var loads:Array=Shape.region_loads(g.exercise,g.grip);var idx:=-1;var peak:=0.
	for i in loads.size():
		if float(loads[i])>peak:idx=i;peak=float(loads[i])
	art.visible=idx>=0
	if idx>=0 and int(art.get_meta("region",-1))!=idx:
		if not icons.has(idx):
			var atlas:=AtlasTexture.new();atlas.atlas=REGIONS
			atlas.region=Rect2(float(idx%4)*418.,float(floori(idx/4.0))*470.5,418.,470.5);atlas.filter_clip=true;icons[idx]=atlas
		art.texture=icons[idx];art.set_meta("region",idx)
		art.accessibility_name="Иллюстрация основной нагрузки: "+Shape.REGION_NAMES[idx]
		art.tooltip_text=art.accessibility_name+". Не текущая внешность."

static func fit(g:Node,px:float,pref:float)->void:
	if not is_instance_valid(g.hud_tools):return
	var strip:=g.hud_tools.get_meta("editorial_vitals",null) as Control
	if is_instance_valid(strip):
		# Keep the persistent two figures legible even on the compact field.
		var pt:=maxi(18,roundi(13.0/maxf(.25,px)))*pref
		for l:Label in strip.get_meta("readouts",[]):
			if l.get_theme_font_size("font_size")!=roundi(pt):l.add_theme_font_size_override("font_size",roundi(pt))
