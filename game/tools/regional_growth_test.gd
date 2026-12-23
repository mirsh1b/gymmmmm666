extends SceneTree
# Reduce each comparison to one owner-facing training group, not body mass,
# complexion, height, strength, pump or camera. Inspect REAL mesh positions.
const Athlete=preload("res://athlete.gd")
const Physique=preload("res://anatomical_physique.gd")
const Balance=preload("res://training_balance.gd")
const Body=preload("res://body_model.gd")
const GROUPS=[[0],[1,2],[9,10],[3,4],[11,12],[13,14],[15],[5,6,7,8]]
const LABEL=["chest","back","shoulders","abs","biceps","triceps","forearms","legs"]
var fails:=0
func _initialize()->void:call_deferred("run")
func ck(v:bool,msg:String)->void:
	if not v:fails+=1;push_error(msg)
func run()->void:
	var a:=Athlete.new();root.add_child(a)
	var g:Array=[0.7,0.7,0.7,0.7,0.7,0.7]
	var base:Array=[];base.resize(16);base.fill(0.5)
	a.set_height_cm(178);a.walk(0,0,g)
	var m:=a.anatomical_model
	m.set_physique({"fat":14.0,"tone":3,"groups":base},g)
	var mesh0:ArrayMesh=m.source_body_mesh
	var v0:PackedVector3Array=mesh0.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bind:=m.rig.get_bone_rest(2)
	var bi:=PackedFloat32Array();bi.resize(v0.size())
	for region in 8:
		var variant:Array=base.duplicate()
		for i:int in GROUPS[region]:variant[i]=1.60
		m.set_physique({"fat":14.0,"tone":3,"groups":variant},g)
		var v:PackedVector3Array=m.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var peak:=0.0;var moved:=0;var remote_peak:=0.0;var off_arm:=0.0;var shared_peak:=0.0
		for i in v.size():
			var p:=m.base_vertices[i];var dist:=v0[i].distance_to(v[i]);peak=maxf(peak,dist)
			if dist>0.001:moved+=1
			var x:=absf(p.x)
			if p.y>1.515 or p.y<0.053 or x>0.502:remote_peak=maxf(remote_peak,dist)
			if region in [0,1,2,4,5,6] and p.y<0.97:off_arm=maxf(off_arm,dist)
			if region==4:bi[i]=dist
			if region==5:shared_peak=maxf(shared_peak,minf(bi[i],dist))
		ck(remote_peak<0.00002 and off_arm<0.00002,"head, hands, feet and distant regions are pinned for "+LABEL[region])
		if region!=3:ck(peak>0.010 and moved>36,"real independent native surface "+LABEL[region])
		else:ck(m.source_body_mesh!=mesh0 and moved>=20 and peak>0.003 and peak<0.012 and m.material_slots[0].get_shader_parameter("core_definition").x>0.9,"earned rectus changes real source mesh while fat, tone and pump stay independent")
		if region==5:ck(shared_peak<0.003,"biceps and triceps must not enlarge the same cylinder")
		ck(is_equal_approx(Balance.body_mass(g),85.0) and m.rig.get_bone_rest(2)==bind,"mass and rig unchanged")
		print(LABEL[region],": ",moved," actual vertices >1 mm, peak=",snappedf(peak*1000.0,0.01)," mm, distant leak=",remote_peak)
		m.set_physique({"fat":14.0,"tone":3,"groups":base},g);ck(m.source_body_mesh==mesh0,"repeat profile from cache "+LABEL[region])
	var fixed:=m.source_body_mesh
	for tone in 8:
		for fat:float in [9.0,14.0,26.0,28.0]:
			m.set_physique({"fat":fat,"tone":tone,"groups":base},g)
			ck(m.source_body_mesh==fixed and m.material_slots[0].get_shader_parameter("skin_filter")==Physique.TONES[tone],"local growth doesn't multiply skin colors; geometry is shared")
			ck(is_equal_approx(float(m.material_slots[0].get_shader_parameter("body_fat")),fat),"retain exact saved fat")
	var n:=Body.mesh_build_count
	for i in 30:m.set_physiology([0.6,0.2,0.4,0.1,0.8,0.9],0.5);a.walk(1.0/60,0,g)
	ck(n==Body.mesh_build_count,"moving, pump and sweat do not rebuild lasting shape")
	print("Regional silhouettes: 8 independent groups; 8 tones x 4 fats; failures=",fails)
	a.queue_free();await process_frame;quit(0 if fails==0 else 1)
