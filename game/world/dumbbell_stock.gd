extends RefCounted
## A visible stockroom, not a second inventory: 18 canonical loads, a left and
## right bell at each. Only change visibility when a *rendered* hand prop changes.
const Art=preload("res://stock_iron_mesh.gd")
const Iron=preload("res://free_weights.gd")
const Layout=preload("res://station_layout.gd")
const X=-1.35
const SPACING=.28
const FIRST_Z=-.70
const LOW_RAIL_TOP=.165
const TIER_PITCH=.305
var pairs:Dictionary={}
var rails:Array[MeshInstance3D]=[]
var hidden_kg:=-1.
var hidden_count:=0
var handoff_changes:=0

func build(y:Node3D,p:Vector3,steel:Color)->void:
	var frame_top:=LOW_RAIL_TOP+5.*TIER_PITCH
	var grip:=CylinderMesh.new();grip.top_radius=.014;grip.bottom_radius=.014;grip.height=.17;grip.radial_segments=20;grip.rings=1
	var collar:=CylinderMesh.new();collar.top_radius=.027;collar.bottom_radius=.027;collar.height=.015;collar.radial_segments=18;collar.rings=1
	var grip_mat:=Art.finish(Color("#9ba6a8"),.62,.38);var collar_mat:=Art.finish(Color("#839092"),.62,.38)
	for z in [-.89,.89]:
		y.box_at(p+Vector3(X,frame_top*.5,z),Vector3(.080,frame_top,.060),steel)
		y.box_at(p+Vector3(X,.05,z),Vector3(.52,.10,.060),steel)
	for t in 6:
		var bed:=LOW_RAIL_TOP+TIER_PITCH*t
		for z in [-.89,.89]:y.box_at(p+Vector3(X,bed-.040,z),Vector3(.36,.060,.060),steel)
		for x in [X-.17,X+.17]:
			var rail:MeshInstance3D=y.box_at(p+Vector3(x,bed-.040,0),Vector3(.08,.08,1.84),steel)
			rail.name="DumbbellShelf";rails.append(rail)
		for col in 3:
			# Three real pairs per shelf, progressively lighter from bottom to top.
			var index:=Iron.DB_LOADS.size()-1-(t*3+col);var kg:=float(Iron.DB_LOADS[index]);var pair:Array[Node3D]=[]
			for side in 2:
				var bell:=Node3D.new();bell.name=("RackBell" if side==0 else "RackMate")+str(index);y.add_child(bell)
				bell.position=p+Vector3(X,bed+Art.bell_radius(kg),FIRST_Z+SPACING*(2*col+side));bell.set_meta("dumbbell_kg",kg)
				var handle:=MeshInstance3D.new();handle.mesh=grip;handle.material_override=grip_mat;handle.rotation.z=PI*.5;bell.add_child(handle)
				for direction in [-1,1]:
					var head:=MeshInstance3D.new();bell.add_child(head);head.rotation.z=PI*.5;Art.bell_head(head,direction,kg)
					var end:=MeshInstance3D.new();end.mesh=collar;end.material_override=collar_mat;end.rotation.z=PI*.5;end.position.x=direction*.073;bell.add_child(end)
				pair.append(bell)
			pairs[kg]=pair
	preload("res://world/dumbbell_shelf_tickets.gd").build(y,pairs,rails)

func reconcile(gear)->void:
	var kg:=-1.;var count:=0
	if is_instance_valid(gear) and gear.is_visible_in_tree() and Iron.is_dumbbell(gear.active_ex) and gear.db.size()==2 and gear.heads.size()==4:
		var value:=float(gear.heads[0].get_meta("casting_kg",-1.))
		if pairs.has(value) and gear.db[0].is_visible_in_tree():
			kg=value;count=2 if gear.db[1].is_visible_in_tree() else 1
	if hidden_count==count and hidden_kg==kg:return
	if pairs.has(hidden_kg):
		for i in hidden_count:pairs[hidden_kg][i].show()
	hidden_kg=kg;hidden_count=count
	if pairs.has(kg):
		for i in count:pairs[kg][i].hide()
	handoff_changes+=1

# Game updates its rack before its remote visual children finish interpolating.
# Resample at the end of that frame so a peer's newly drawn/cleared hand cannot
# leave a one-frame duplicate/gap. Never run this for an unchanged, empty bay.
var remote_sample_queued:=false
func after_remote_pose(g:Object,occupied:Array)->void:
	var sid:=Layout.TYPES.find(Iron.DB_PRESS)
	if remote_sample_queued or (g.mounted and g.station_id==sid) or (not occupied.has(sid) and hidden_count==0):return
	remote_sample_queued=true;_finish_remote_frame.call_deferred(weakref(g))

func _finish_remote_frame(ref:WeakRef)->void:
	remote_sample_queued=false
	var g=ref.get_ref()
	if not is_instance_valid(g) or not g.is_inside_tree() or g.is_queued_for_deletion():return
	var occupied:Array=g.all_occupied_stations()
	if g.mounted and g.station_id>=0:occupied.append(g.station_id)
	reconcile(observed_gear(g,occupied))

static func observed_gear(g,occupied:Array):
	var id:=Layout.TYPES.find(Iron.DB_PRESS)
	if occupied.count(id)!=1:return null
	if g.mounted and g.station_id==id:return g.athlete.hand_equipment
	# Only the actor actually rendering this bay may take implements off it.
	# A reservation, a passer-by, an offsite or stale packet is not a pickup.
	for list in [g.remote_players.values(),g.npc_crowd.actors if is_instance_valid(g.npc_crowd) else []]:
		for visitor in list:
			if not is_instance_valid(visitor) or not visitor.is_visible_in_tree() or Layout.remote_station(visitor.snapshot)!=id:continue
			if not is_instance_valid(visitor.actor) or visitor.global_position.distance_to(Layout.center(id))>Layout.REACH:continue
			var gear=visitor.actor.hand_equipment
			if is_instance_valid(gear) and gear.active_ex==int(visitor.snapshot[5]):return gear
	return null
