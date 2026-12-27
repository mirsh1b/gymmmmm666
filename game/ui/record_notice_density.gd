extends RefCounted
## Short-lived record toast on a narrow bar HUD. Presentation only: keep the
## same nodes, text, record history, timer, alpha, focus and input handlers.
const S=preload("res://core/session_state.gd")
const STASH:=&"record_notice_original_layout"
const COMPACT:=&"record_notice_compact_text_floor"
static func apply(g:S)->void:
	if not is_instance_valid(g.record_popup) or not is_instance_valid(g.bottom_panel) or not is_instance_valid(g.readiness_panel):return
	var notice:=g.record_popup
	var bottom:=g.bottom_panel.get_parent() as VBoxContainer
	var side:=g.readiness_panel.get_parent() as VBoxContainer
	if bottom==null or side==null or not is_instance_valid(g.hud_top):return
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var pref:=float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var eligible:=g.mounted and g.station==0 and notice.visible and g.record_popup_time>0.0 and g.readiness_panel.visible and not g.duel_panel.visible and px<.40
	if not eligible or pref<=1.0:
		if notice.has_meta(STASH):
			var old:Dictionary=notice.get_meta(STASH)
			if notice.get_parent()==side:
				notice.reparent(g.hud_top,false)
				g.hud_top.move_child(notice,mini(int(old.index),g.hud_top.get_child_count()-1))
			bottom.offset_left=old.left;bottom.offset_right=old.right
			if old.side_override:side.add_theme_constant_override("separation",int(old.separation))
			else:side.remove_theme_constant_override("separation")
			S.UI.scale_text(notice,pref)
			notice.remove_meta(STASH)
		# Compact type still fits its original centered panel. Do not move it.
		if eligible:
			fit_floor(g,px,pref,11.0)
			if not notice.has_meta(COMPACT):notice.set_meta(COMPACT,true)
		elif notice.has_meta(COMPACT):
			notice.remove_meta(COMPACT)
			S.UI.scale_text(notice,pref)
		return
	if notice.has_meta(COMPACT):notice.remove_meta(COMPACT)
	if not notice.has_meta(STASH):
		if notice.get_parent()!=g.hud_top:return
		notice.set_meta(STASH,{"index":notice.get_index(),"left":bottom.offset_left,"right":bottom.offset_right,"side_override":side.has_theme_constant_override("separation"),"separation":side.get_theme_constant("separation")})
		notice.reparent(side,false)
	# The right column is reserved for readiness when mounted. Use the clear
	# space below it, not the much taller exercise selector on the left.
	var gap:=ceili(6.0/px)
	if side.get_theme_constant("separation")!=gap:side.add_theme_constant_override("separation",gap)
	if pref>=1.25:
		var font_base:=float(g.record_popup_text.get_meta(S.UI.FONT_BASE_META,18))
		var text_factor:=maxf(pref,14.0/maxf(1.0,font_base*px))
		if g.record_popup_text.get_theme_font_size("font_size")!=roundi(font_base*text_factor):S.UI.scale_text(notice,text_factor)
	else:
		# 115%: the long static exercise notice collides in the central lane.
		fit_floor(g,px,pref,12.0)
	var center:=g.hud_root.get_global_rect().get_center().x
	var free_half:=minf(center-g.left_panel.get_global_rect().end.x,g.readiness_panel.get_global_rect().position.x-center)-12.0
	var old:Dictionary=notice.get_meta(STASH)
	var normal:=float(old.right)
	var half:=clampf(free_half,normal,normal*1.29) if pref>=1.25 else normal
	if not is_equal_approx(bottom.offset_left,-half) or not is_equal_approx(bottom.offset_right,half):bottom.offset_left=-half;bottom.offset_right=half

static func fit_floor(g:S,px:float,pref:float,target_px:float)->void:
	var base:=float(g.record_popup_text.get_meta(S.UI.FONT_BASE_META,18))
	var logical:=maxi(roundi(base*pref),ceili(target_px/px))
	if g.record_popup_text.get_theme_font_size("font_size")!=logical:S.UI.scale_text(g.record_popup,float(logical)/maxf(1.0,base))
