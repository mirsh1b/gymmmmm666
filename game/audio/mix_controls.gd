extends RefCounted
const Mixer=preload("res://audio/sport_mixer.gd")
var labels:Dictionary={}
var sliders:Dictionary={}
func build(parent:Control,callback:Callable)->void:
	for key:String in Mixer.BUSES:
		var row:=HBoxContainer.new();parent.add_child(row)
		var caption:=Label.new();caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		caption.add_theme_font_size_override("font_size",18);row.add_child(caption)
		var control:=HSlider.new();control.min_value=0;control.max_value=100;control.step=1
		control.custom_minimum_size=Vector2(190,36);control.focus_mode=Control.FOCUS_ALL
		control.tooltip_text=Mixer.LABELS[key];row.add_child(control)
		control.value_changed.connect(func(value:float):callback.call(int(value),key))
		labels[key]=caption;sliders[key]=control
func refresh(values:Dictionary)->void:
	for key in sliders:
		var value:int=values.get(key,100)
		sliders[key].set_value_no_signal(value)
		labels[key].text="%s   %d%%"%[Mixer.LABELS[key],value]
