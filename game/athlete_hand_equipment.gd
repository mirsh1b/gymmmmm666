extends Node3D
# Live props owned by one visible athlete. Sizes are physical, not larger on
# tall players. The stationary station hides its idle implement while in use.
const Move=preload("res://special_apparatus_motion.gd")
const SIZES:=[1.25,2.5,5.0,10.0,15.0]
const PIGMENT:=["#a6afb1","#454951","#dddcd5","#438a69","#d4b142"]
const RADII:=[0.060,0.076,0.095,0.126,0.149]
var scott:Node3D
var db:Array[Node3D]=[]
var ring:Array[MeshInstance3D]=[]
var straps:Array[MeshInstance3D]=[]
var heads:Array[MeshInstance3D]=[]
var discs:Array[MeshInstance3D]=[]
var stack:Array=[]
var displayed:Array=[]
var displayed_mass:float=-1.0
var active_ex:=-1
var contact_points:Array=[]
var meters_per_actor_unit:=1.0
static var materials:Dictionary={}

func mat(color:String,metal:bool=false)->StandardMaterial3D:
	var key:=color+str(metal)
	if not materials.has(key):
		var m:=StandardMaterial3D.new();m.albedo_color=Color(color);m.metallic=0.62 if metal else 0.05;m.roughness=0.38 if metal else 0.74;materials[key]=m
	return materials[key]
func holder()->Node3D:
	var n:=Node3D.new();add_child(n);return n
func cylinder(parent:Node3D,r:float,h:float,color:String,segments:int,metal:bool=false)->MeshInstance3D:
	var m:=CylinderMesh.new();m.top_radius=r;m.bottom_radius=r;m.height=h;m.radial_segments=segments;m.rings=1
	var n:=MeshInstance3D.new();n.mesh=m;n.material_override=mat(color,metal);parent.add_child(n);return n
func beam(parent:Node3D,a:Vector3,b:Vector3,r:float,color:String)->void:
	var n:=cylinder(parent,r,a.distance_to(b),color,16,true)
	n.position=(a+b)*0.5;n.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
func make_scott()->void:
	scott=holder()
	var ps:Array[Vector3]=[Vector3(-0.61,0,0.010),Vector3(-0.33,0,0.010),Vector3(-0.23,0,0),Vector3(-0.115,0,0),Vector3(-0.072,0,0.018),Vector3(0.072,0,0.018),Vector3(0.115,0,0),Vector3(0.23,0,0),Vector3(0.33,0,0.010),Vector3(0.61,0,0.010)]
	for i in ps.size()-1:beam(scott,ps[i],ps[i+1],0.014 if i not in [0,8] else 0.020,"#b6bfc2")
	for side in [-1,1]:
		var stop:=cylinder(scott,0.039,0.020,"#6e787a",24,true);stop.rotation.z=PI/2;stop.position=Vector3(side*0.345,0,0.010)
		for i in 4:
			var disc:=cylinder(scott,1,1,"#49514e",28);disc.rotation.z=PI/2;disc.hide();discs.append(disc)
func make_dbs()->void:
	for hand in 2:
		var root:=holder();db.append(root)
		var grip:=cylinder(root,0.014,0.17,"#9ba6a8",20,true);grip.rotation.z=PI/2
		for side in [-1,1]:
			var head_piece:=cylinder(root,1,1,"#303a3e",6);head_piece.rotation.z=PI/2;heads.append(head_piece)
			var collar:=cylinder(root,0.027,0.015,"#839092",18,true);collar.rotation.z=PI/2;collar.position.x=side*0.073
func make_rings()->void:
	for i in 2:
		var tor:=TorusMesh.new();tor.inner_radius=Move.RING_R-Move.RING_GRIP;tor.outer_radius=Move.RING_R+Move.RING_GRIP;tor.rings=32;tor.ring_segments=12
		var n:=MeshInstance3D.new();n.mesh=tor;n.material_override=mat("#b88755");add_child(n);ring.append(n)
		var strap:=MeshInstance3D.new();var strip:=BoxMesh.new();strip.size=Vector3(0.034,1.0,0.009);strap.mesh=strip;strap.material_override=mat("#333b3d");add_child(strap);straps.append(strap)
func set_scott_stack(raw:Array)->void:
	var clean:Array=[]
	if raw.size()<=4:
		for v in raw:
			if not v is float and not v is int:return
			if not SIZES.has(float(v)):return
			clean.append(float(v))
	if clean!=stack:stack=clean;displayed_mass=-1.0
func chosen_stack(mass:float)->Array:
	var weight:=8.0
	for v in stack:weight+=2*float(v)
	if is_equal_approx(mass,weight):return stack
	var left:float=clampf((mass-8.0)*0.5,0.0,30.0);var result:Array=[]
	for i in range(SIZES.size()-1,-1,-1):
		while left+0.001>=float(SIZES[i]) and result.size()<4:result.append(SIZES[i]);left-=float(SIZES[i])
	return result
func set_visible_kind(ex:int)->void:
	if is_instance_valid(scott):scott.visible=ex==23
	for i in db.size():db[i].visible=ex in [24,25,26] or (ex==27 and i==0)
	for i in ring.size():ring[i].visible=ex>=28 and ex<=33;straps[i].visible=ring[i].visible
	active_ex=ex
func clear()->void:
	hide();active_ex=-1;contact_points=[]
func draw(ex:int,pose:Dictionary,phase:float,sway:float,form:float,mass:float,s:float)->void:
	if ex==23 and not is_instance_valid(scott):make_scott()
	if ex in [24,25,26,27] and db.is_empty():make_dbs()
	if ex>=28 and ring.is_empty():make_rings()
	if active_ex!=ex:set_visible_kind(ex)
	show();scale=Vector3.ONE/s;meters_per_actor_unit=s
	var h0:Vector3=Vector3(pose.hands[0])*s;var h1:Vector3=Vector3(pose.hands[1])*s;contact_points=[h0,h1]
	if ex==23:
		scott.position=(h0+h1)*0.5
		if not is_equal_approx(mass,displayed_mass):
			displayed=chosen_stack(mass).duplicate()
			for i in 2:
				var x:=0.364
				for j in 4:
					var plate:=discs[i*4+j];plate.visible=j<displayed.size()
					if plate.visible:
						var k:=SIZES.find(float(displayed[j]));var width:float=0.020+0.0016*float(displayed[j]);var r:float=RADII[k]
						plate.scale=Vector3(r,width,r);plate.position=Vector3((-1 if i==0 else 1)*(x+width*0.5),0,0.010)
						plate.material_override=mat(PIGMENT[k]);x+=width+0.003
			displayed_mass=mass
	elif ex<=27:
		var r:=0.041+0.0095*sqrt(clampf(mass,1,60));var w:=0.046+0.014*sqrt(clampf(mass,1,60))
		for i in db.size():
			db[i].position=h0 if i==0 else h1
			for j in 2:
				var piece:=heads[i*2+j];piece.scale=Vector3(r,w,r);piece.position.x=(-1 if j==0 else 1)*(0.081+w*0.5)
			db[i].rotation=Vector3(0.0,(0.32 if ex==24 else 1.18)*(-1 if i==0 else 1),0)
		if ex==27:
			db[0].position=(h0+h1)*0.5-Vector3.UP*(0.079+w*0.50);db[0].rotation=Vector3(0,0,PI*0.5)
	else:
		for i in 2:
			var side:=float(-1 if i==0 else 1);var info:=Move.ring_frame(ex,phase,sway,form,side)
			var h:Vector3=h0 if i==0 else h1
			ring[i].position=h+Vector3.UP*Move.RING_R
			ring[i].basis=Basis(Vector3.UP,float(info.yaw))*Basis(Vector3.RIGHT,PI/2)
			var top:Vector3=info.top;var attach:Vector3=ring[i].position+Vector3.UP*Move.RING_R
			var axis:Vector3=top-attach
			straps[i].position=(top+attach)*0.5
			straps[i].basis=Basis(Quaternion(Vector3.UP,axis.normalized())).scaled_local(Vector3(1,axis.length(),1))
