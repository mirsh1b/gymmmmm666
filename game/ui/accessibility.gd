extends RefCounted
## Desktop preferences are local to the device; don't put them in career or co-op saves.
const PC=preload("res://pc_desktop.gd")
static var values:Dictionary={}
static func load_once()->void:
	if values.is_empty():values=PC.load_values()
static func use_settings(data:Dictionary)->void:values=PC.clean(data)
static func reduced()->bool:
	load_once()
	return bool(values.get("ui_reduced_motion",0))
static func contrasted()->bool:
	load_once()
	return bool(values.get("ui_contrast",0))
static func apply_contrast(root:Node)->void:
	var high:=contrasted()
	for node in root.find_children("*","Control",true,false):
		var ctl:=node as Control
		if not (ctl is Label or ctl is BaseButton or ctl is LineEdit):continue
		if not ctl.has_meta("dvor_base_color"):
			ctl.set_meta("dvor_base_color",ctl.get_theme_color("font_color"))
			ctl.set_meta("dvor_had_color",ctl.has_theme_color_override("font_color"))
		if high:
			# The primary button uses a light accent fill and must retain dark lettering.
			ctl.add_theme_color_override("font_color",Color("#101317") if ctl.theme_type_variation==&"DvorPrimary" else Color.WHITE)
			ctl.add_theme_color_override("font_outline_color",Color("#121519"))
			if ctl is Label:ctl.add_theme_constant_override("outline_size",2)
		elif ctl.has_meta("dvor_app_high"):
			if bool(ctl.get_meta("dvor_had_color")):ctl.add_theme_color_override("font_color",ctl.get_meta("dvor_base_color"))
			else:ctl.remove_theme_color_override("font_color")
			ctl.remove_theme_color_override("font_outline_color")
			if ctl is Label:ctl.remove_theme_constant_override("outline_size")
		ctl.set_meta("dvor_app_high",high)
