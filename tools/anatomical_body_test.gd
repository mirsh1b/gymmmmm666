extends SceneTree
const P=preload("res://anatomical_physique.gd")
const A=preload("res://athlete.gd")
const Body=preload("res://body_model.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var g: Array=[0.6,0.3,0.5,0.7,0.4,0.3]
	var p:=P.clean({},g)
	check(p.groups.size()==16 and P.NAMES.size()==16,"Sixteen independent stored groups")
	var before: Array=p.groups.duplicate()
	P.growth_step(p,[3.0,0.0,0.0,4.0,0.0,1.0],0,2,false)
	check(p.groups[11]>before[11] and p.groups[0]==before[0],"Pull dose grows biceps not pecs")
	check(p.groups[11]!=p.groups[12],"Left and right grow independently")
	var pump:=P.zero6()
	P.charge(pump,[1,0,0,1,0,0],4.0)
	check(float(pump[0])>0.0 and float(pump[1])==0.0,"Local pump is selective")
	var charged:=float(pump[0])
	P.decay(pump,65.0)
	check(absf(float(pump[0])-charged*exp(-1.0))<0.00001,"Pump decays gradually")
	var data:=P.packet(p,pump,0.7)
	check(data.size()==25 and P.unpack(data,g)==p,"Network appearance roundtrip")
	var a:=A.new()
	var b:=A.new()
	root.add_child(a)
	root.add_child(b)
	var model: Body=a.anatomical_model
	var other: Body=b.anatomical_model
	a.walk(0.0,0.0,g)
	b.walk(0.0,0.0,g)
	check(model.body.mesh==other.body.mesh,"Appearance shares immutable mesh")
	for surface in range(1,model.faces.size()):
		for index in model.faces[surface]:
			check(model.tints[index].a==0.0,"Skin displacement pinned at clothing")
	var builds:=Body.mesh_build_count
	var old_rig:=model.rig.get_bone_count()
	for tone in range(8):
		p.tone=tone
		p.fat=9.0+tone*2.0
		model.set_physique(p,g)
		check(model.material_slots[0].get_shader_parameter("skin_filter")==P.TONES[tone],"Skin tone applied")
	model.set_physiology(pump,0.7)
	model.refresh_muscle_uniforms(true)
	check(float(other.material_slots[0].get_shader_parameter("sweat"))==0.0,"Sweat is per athlete")
	check(Body.mesh_build_count==builds and model.rig.get_bone_count()==old_rig,"No mesh or rig rebuild on appearance changes")
	a.pose(0,0.0,0.0,1.0,0.0,g)
	var straight:=float(model.muscle_flex[11])
	a.pose(0,1.0,0.0,1.0,0.0,g)
	check(float(model.muscle_flex[11])>straight,"Biceps flex on actual pullup")
	check(model.last_target_errors[0]<0.04 and model.last_target_errors[1]<0.04,"Grip remains stable")
	print("Anatomical body failures: ",failures)
	a.queue_free()
	b.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
