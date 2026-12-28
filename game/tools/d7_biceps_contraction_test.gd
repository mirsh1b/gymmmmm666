extends SceneTree
## Actual D7 POSITION/NORMAL keys, real exercise poses and held Scott bar.
## Compare *the same frame* with and without only its two transient weights.
const Athlete=preload("res://athlete.gd")
const D=preload("res://tools/d7_render_contract.gd")
const P=preload("res://anatomical_physique.gd")
class ScottYard extends "res://yard.gd":
	func _ready()->void:
		set_process(false);set_process_unhandled_input(false)
		specialty.build(self,0,Vector3.ZERO,23);specialty.occupancy([0],[]);build_bar(Vector3.ZERO,1)
var a;var m;var cz;var skin:MeshInstance3D;var bench;var pad:MeshInstance3D
var keys:PackedInt32Array;var owners:Array[String];var checks:=0;var bad:=0
var max_raw:=0.;var max_outside:=0.;var max_worse_pad:=0.;var max_worse_bar:=0.
var overhead:MeshInstance3D;var free_grip_clear:=INF;var free_grip_regression:=0.;var bell_clear:=INF
func _initialize()->void:call_deferred("go")
func ck(ok:bool,reason:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<12:push_error(reason)
func weights()->Vector2:
	return Vector2(skin.get_blend_shape_value(keys[0]),skin.get_blend_shape_value(keys[1]))
func sample(ex:int,p:float,g:Array,n:int)->void:
	for tick in n:
		if ex<0:a.walk(1./60.,0.,g)
		else:a.pose(ex,p,0.,1.,18.,g,0,false,1.,1./60.)
		m.finish_pose_frame()
	var w:=weights()
	for i in 2:
		var act:float=m.muscle_activation[11+i]
		var expect:=0. if ex==23 else .25*act
		ck(w[i]>=0. and w[i]<=.25 and absf(w[i]-expect)<.00026,"actual side-specific activation or protected pad")
func box_clearance(x:Vector3,limits:AABB)->float:
	var q:Vector3=(x-limits.get_center()).abs()-.5*limits.size
	return q.max(Vector3.ZERO).length()+minf(maxf(q.x,maxf(q.y,q.z)),0.)
func shaft_clearance(x:Vector3,shaft:MeshInstance3D)->float:
	var q:=shaft.to_local(x);var c:=shaft.mesh as CylinderMesh
	var d:=Vector2(Vector2(q.x,q.z).length()-c.top_radius,absf(q.y)-.5*c.height)
	return d.max(Vector2.ZERO).length()+minf(maxf(d.x,d.y),0.)
func geometry(scott:bool,row:bool=false)->void:
	var w:=weights();var rendered:=D.vertices(m,true)
	var before:Array=[];for i in 44:before.append(m.rig.get_bone_global_pose(i))
	var target:PackedFloat32Array=m.last_target_errors.duplicate()
	for k in keys:skin.set_blend_shape_value(k,0.)
	var control:=D.vertices(m,true)
	for i in 2:skin.set_blend_shape_value(keys[i],w[i])
	var delta:=0.;var moved:=0;var outside:=0.;var pad_worse:=0.;var bar_worse:=0.
	var shafts:Array=[];var bells:Array=[]
	if row:
		ck(a.hand_equipment.active_ex==25 and a.hand_equipment.db.size()==2,"two actual lifted rowing implements")
		for root_bell:Node3D in a.hand_equipment.db:
			for n in root_bell.get_children():
				if n is MeshInstance3D and n.is_visible_in_tree():bells.append(n)
		ck(bells.size()>=6,"real bell heads and grips")
	if scott:
		ck(a.hand_equipment.active_ex==23 and a.hand_equipment.scott.is_visible_in_tree(),"actual carried bar")
		for n in a.hand_equipment.scott.get_children():
			if n is MeshInstance3D and n.mesh is CylinderMesh and n.visible:shafts.append(n)
		ck(shafts.size()>=9,"physical segments of the real held bar")
	for i in rendered.size():
		var old:Vector3=m.to_global(control[i]);var now:Vector3=m.to_global(rendered[i]);var d:=now.distance_to(old)
		delta=maxf(delta,d)
		if d>.0001:moved+=1
		if not (owners[i].begins_with("UpperArm") or owners[i].begins_with("Forearm")):outside=maxf(outside,d)
		if row and d>.00005:
			for bell:MeshInstance3D in bells:
				bell_clear=minf(bell_clear,box_clearance(bell.to_local(now),bell.mesh.get_aabb()))
		elif not scott and d>.00005:
			var before_gap:=shaft_clearance(old,overhead);var after_gap:=shaft_clearance(now,overhead)
			free_grip_clear=minf(free_grip_clear,after_gap);free_grip_regression=maxf(free_grip_regression,maxf(-after_gap,0.)-maxf(-before_gap,0.))
		if not scott or d<.00005:continue
		var oc:=box_clearance(pad.to_local(old),pad.mesh.get_aabb());var nc:=box_clearance(pad.to_local(now),pad.mesh.get_aabb())
		# Conservative covering box of the production chamfered/rounded pad.
		pad_worse=maxf(pad_worse,maxf(-nc,0.)-maxf(-oc,0.))
		var b0:=INF;var b1:=INF
		for shaft:MeshInstance3D in shafts:
			b0=minf(b0,shaft_clearance(old,shaft));b1=minf(b1,shaft_clearance(now,shaft))
		bar_worse=maxf(bar_worse,maxf(-b1,0.)-maxf(-b0,0.))
	max_raw=maxf(max_raw,delta);max_outside=maxf(max_outside,outside);max_worse_pad=maxf(max_worse_pad,pad_worse);max_worse_bar=maxf(max_worse_bar,bar_worse)
	ck(delta<=.007 and outside<.0001,"only local, bounded biceps silhouette")
	if maxf(w.x,w.y)>.07:ck(moved>100 and delta>.0008,"actual source geometry moves, not just a uniform")
	ck(pad_worse==0. and bar_worse==0. and free_grip_regression<=.00001,"no new point penetration on actual supported/bar contacts")
	if scott:ck(rendered==control,"protected Scott support: identical posed vertices, hence identical indexed-triangle contacts")
	for i in 44:ck(m.rig.get_bone_global_pose(i)==before[i],"unchanged mechanical joint")
	ck(m.last_target_errors==target,"unchanged grip targets")
func go()->void:
	bench=ScottYard.new();root.add_child(bench)
	for n in bench.get_children():
		if n is MeshInstance3D and n.rotation.x<-.3 and n.mesh is ArrayMesh:pad=n
		if n is MeshInstance3D and n.mesh is CylinderMesh and is_equal_approx(n.mesh.top_radius,.034):overhead=n
	ck(is_instance_valid(pad),"production Scott support present");if pad==null or overhead==null:push_error("missing pad/bar");quit(1);return
	a=Athlete.new();root.add_child(a);m=a.anatomical_model;cz=m.cz_d7_visual;skin=D.skin(m);owners=D.owners(m)
	keys=PackedInt32Array([skin.find_blend_shape_by_name("Flex_Biceps_L"),skin.find_blend_shape_by_name("Flex_Biceps_R")])
	ck(not keys.has(-1),"both D7 flex keys exist")
	var names:=D.names(skin);var neutral:PackedVector3Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX];var authored:Array=skin.mesh.surface_get_blend_shape_arrays(0)
	for i in 2:
		var source:PackedVector3Array=authored[keys[i]][Mesh.ARRAY_VERTEX];var side:=[".L",".R"][i] as String
		var affected:=0
		for v in source.size():
			if source[v].distance_to(neutral[v])>.0001:
				affected+=1;ck(owners[v] in ["UpperArm"+side,"Forearm"+side],"authored side isolation")
		ck(affected>200,"authored flex displacement exists")
	for body:Array in [[167,50.,9.],[178,75.,14.],[195,130.,26.]]:
		a.set_height_cm(body[0]);var g:=P.zero6();g.fill((float(body[1])-50.)/50.);var profile:=P.clean({"fat":body[2],"tone":3},g)
		m.set_physique(profile,g);sample(-1,0.,g,120);ck(weights()==Vector2.ZERO,"idle restores exact rest")
		var packet:Array=m.physique_packet().duplicate(true);var low:=Vector2.ZERO
		for p in [0.,.5,.75,1.]:
			sample(23,p,g,48)
			if p==0.:low=weights()
			geometry(true)
		ck(weights()==low and low==Vector2.ZERO and m.muscle_activation[11]>.2,"Scott peak remains genuinely loaded with visual contact guard")
		for i in 12:
			a.walk(1./60.,0.,g);m.finish_pose_frame();ck(weights()==Vector2.ZERO,"supported Scott exit must not reactivate flex")
		sample(0,1.,g,90);ck(weights().x>.04 and weights().y>.04,"bilateral free pull-up works after pad exit");geometry(false)
		var peak:=weights();var old_back:=skin.get_blend_shape_value(names.Back)
		var chest:float=profile.groups[0];var prev_chest:=skin.get_blend_shape_value(names.Chest)
		profile.tone=4;profile.groups[0]=chest+.15 if chest<1.4 else chest-.15;m.set_physique(profile,g)
		ck(weights()==peak and skin.get_blend_shape_value(names.Back)==old_back and absf(skin.get_blend_shape_value(names.Chest)-prev_chest)>.05,"real durable shape change preserves held two-sided contraction")
		profile.tone=3;profile.groups[0]=chest;m.set_physique(profile,g);ck(m.physique_packet()==packet,"no new persistent/wire or paid state")
		sample(0,1.,g,64);ck(weights().x>.04 and weights().y>.04,"bilateral pull-up contracts both sides");geometry(false)
		sample(19,.5,g,64);ck(weights().y>weights().x+.025,"one-arm movement preserves supporting and working side difference");geometry(false)
		sample(25,1.,g,80);ck(maxf(weights().x,weights().y)>.045,"active free dumbbell row");geometry(false,true)
		ck(bell_clear>.01,"moved upper arm remains clear of both rowing implements")
		sample(23,1.,g,64);ck(weights()==Vector2.ZERO,"entering preacher support clears optional flex")
		for i in 12:
			a.pose(0,1.,0.,1.,18.,g,0,false,1.,1./60.);m.finish_pose_frame();ck(weights()==Vector2.ZERO,"direct blended switch off prior elbow support stays guarded")
		sample(-1,0.,g,120);ck(weights()==Vector2.ZERO,"unmounted and rested returns fully to neutral")
		ck(skin.get_blend_shape_value(names.Pump_Biceps_L)==0. and skin.get_blend_shape_value(names.Pump_Biceps_R)==0.,"no fake pump")
	print("D7 flex: ",checks," checks, failures=",bad," peak world mm=",max_raw*1000.," outside arm mm=",max_outside*1000.," extra pad/bar penetration mm=",Vector2(max_worse_pad,max_worse_bar)*1000.," free pull bar / rowing bell min gap mm=",Vector2(free_grip_clear,bell_clear)*1000.)
	a.queue_free();bench.queue_free();await process_frame;quit(1 if bad else 0)
