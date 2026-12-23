extends "res://tools/contest_e_body_review.gd"
## Fixed-camera A/B: same real mesh, light, skin tone and label. Only the
## production vascularity checkbox changes. Rows without training/high-fat
## are negative controls. Changing pixels exclude the overlay and its border.
var counts:={}
func _render_weight_sheets()->void:
	if RenderingServer.get_rendering_device()==null:push_error("Vulkan required");quit(2);return
	framing(36.,Vector3(.289,1.18,-.012),.68)
	var board:=Image.create(CELL.x*2,CELL.y*3,false,Image.FORMAT_RGBA8)
	for n in 3:
		var s:int=[0,6,6][n];var f:float=[9.,9.,26.][n];await neutral(s,f)
		var frames:Array[Image]=[]
		var label:="%s кг · %.0f%% жира"%[C.PREVIEW_KG[s],f]
		for v:int in 2:
			(actor.anatomical_model.material_slots[0] as ShaderMaterial).set_shader_parameter("veins_enabled",v==1)
			var im:Image=await _capture(label);frames.append(im)
			board.blit_rect(im,Rect2i(Vector2i.ZERO,CELL),Vector2i(v*CELL.x,n*CELL.y))
		var delta:float=0.;var high:int=0;var medium:int=0
		for y in range(63,CELL.y-1):
			for x in range(1,CELL.x-1):
				var aa:=frames[0].get_pixel(x,y);var bb:=frames[1].get_pixel(x,y)
				var d:=255.*maxf(absf(aa.r-bb.r),maxf(absf(aa.g-bb.g),absf(aa.b-bb.b)))
				delta+=d
				if d>=2.99:medium+=1
				if d>=7.99:high+=1
		counts[label]={"max_channel_change_sum":delta,"pixels_ge3":medium,"pixels_ge8":high}
	(actor.anatomical_model.material_slots[0] as ShaderMaterial).set_shader_parameter("veins_enabled",true)
	save_sheet(board,"vein-off-left_on-right")
func _render_profile_sheets()->void:pass
func _render_relief_comparison()->void:pass
func _report_summary()->void:
	var r:={"capture_revision":OS.get_environment("DVOR_E_SHA"),"E3_model_tree":"32e8b00b187cc84f6f19c17a2fa3f97a90525eb6","method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"device":RenderingServer.get_video_adapter_name(),"camera":"same neutral left arm, 36 degrees, 0.68m, unchanged original F2 lighting; left veins OFF, right veins ON; no pump","counts":counts}
	var file:=FileAccess.open(outdir.path_join("controls.json"),FileAccess.WRITE);_check(file!=null and counts.size()==3,"Missing real controls")
	if file!=null:file.store_string(JSON.stringify(r,"  "))
	specimen.free();print("VASCULAR CONTROL ",JSON.stringify(r))
