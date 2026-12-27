extends SceneTree
const P=preload("res://plate_load.gd")
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(msg)
func dimensions(nodes:Array,stack:Array)->void:
	var per:=nodes.size()/2
	for side in range(2):
		var end:=.700
		for i in range(per):
			var node:MeshInstance3D=nodes[side*per+i]
			ck(node.visible==(i<stack.size()),"every plate independently visible")
			if not node.visible:continue
			var width:=node.mesh.get_aabb().size.y
			var inner:=absf(node.position.x)-width*.5
			var outer:=absf(node.position.x)+width*.5
			ck(inner>=end-.000001 and outer<=1.180001,"disk volume inside sleeve and outside previous disk")
			ck(float(node.get_meta("casting_kg"))==float(stack[i]),"mesh label matches actual mass")
			end=outer+.004
		ck(absf(end-.004-(.700+float(P.used_mm(stack))/1000.))<.00001,"physical extent matches integer ledger")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	# Independent unbounded knapsack by axial stock millimetres, not the
	# production mass-indexed decomposition. Extra gap assigned to first plate.
	var cap:=P.SLEEVE_MM+P.GAP_MM
	var reach:Array=[];reach.resize(cap+1)
	for i in range(cap+1):reach[i]={}
	reach[0][0]=true
	for length in range(1,cap+1):
		for k in range(P.VALUES.size()):
			var prior:=length-roundi(float(P.WIDTHS[k])*1000.)-P.GAP_MM
			if prior<0:continue
			for units in reach[prior]:reach[length][int(units)+roundi(float(P.VALUES[k])/1.25)]=true
	var totals:Dictionary={}
	for at in reach:totals.merge(at,true)
	var largest:=0
	for units in totals:largest=maxi(largest,int(units))
	ck(P.MAX_TOTAL==20.+2.5*largest,"maximum is derived from actual plate widths")
	var feasible:=0;var holes:Array=[]
	for n in range(largest+1):
		var kg:=20.+2.5*n
		ck(P.representable(kg)==totals.has(n),"exact representability %s"%kg)
		if totals.has(n):
			feasible+=1;ck(P.matches(P.for_weight(kg),kg),"generated stack matches exact reachable %s"%kg)
		else:holes.append(kg);ck(P.total(P.for_weight(kg))<kg,"damaged impossible saved scalar clamps downward")
	var thin:Array=[];thin.resize(26);thin.fill(1.25)
	var heavy:Array=[50.,50.,50.,50.,50.,2.5]
	ck(P.valid(thin) and P.used_mm(thin)==464 and not P.can_add(thin,1.25),"26 thin pairs, no 27th")
	ck(P.valid(heavy) and P.used_mm(heavy)==478 and P.total(heavy)==525.0 and not P.can_add(heavy,1.25),"physical maximum and collar clearance")
	ck(P.can_add([50.,50.,40.],1.25) and P.can_add([1.25,1.25,1.25,1.25,1.25],1.25),"neither arbitrary 300kg nor five pairs is a gate")
	ck(P.restore([10.,5.],50.)==[10.,5.],"legacy explicit stack unchanged")
	ck(P.next_weight(495.,1)==500. and P.next_weight(500.,-1)==495.,"numeric controls skip impossible 497.5")
	var actor:=Game.Athlete.new();root.add_child(actor)
	ck(actor.plates.size()==10,"ordinary athlete starts with original node count")
	actor.set_bench_stack(thin,P.total(thin));actor.show_weights(6,P.total(thin),Vector3.ZERO,Vector3.ZERO,false)
	ck(actor.plates.size()==52,"lazy exact growth to 26 pairs")
	dimensions(actor.plates,thin)
	actor.set_squat_stack(heavy,525.);actor.show_weights(22,525.,Vector3.ZERO,Vector3.ZERO,false)
	dimensions(actor.plates,heavy)
	actor.queue_free();await process_frame
	var folder:="user://sleeve_capacity_%d"%OS.get_process_id()
	var g:=Game.new();g.save_store=Slots.new(folder,folder.path_join("unused.json"));g.slot_index=0;g.nickname="Снаряд QA"
	g.bench_stack=thin;g.bench_weight=P.total(thin);g.squat_stack=heavy;g.squat_weight=525.
	ck(g.save_game(),"new physical stack saved")
	var reader:=Game.new();reader.save_store=g.save_store;reader.slot_index=0;reader.load_game()
	ck(reader.bench_stack==thin and reader.squat_stack==heavy and reader.bench_weight==85. and reader.squat_weight==525.,"both independent bars reload exactly")
	var old:Dictionary=g.save_store.read_slot(0);old.erase("squat_plates");old.bench_plates=[10.,5.];old.bench_weight=50.;old.squat_weight=300.
	ck(g.save_store.write_slot(1,old)==OK,"old save without squat array")
	reader.slot_index=1;reader.load_game()
	ck(reader.bench_stack==[10.,5.] and reader.bench_weight==50. and P.matches(reader.squat_stack,300.),"legacy explicit bench and numeric squat reload unchanged masses")
	reader.free();g.free()
	print("SLEEVE_QA %d checks, %d failures; physical %.1fkg, %d reachable totals, holes="%[checks,failures,P.MAX_TOTAL,feasible],holes)
	quit(0 if failures==0 else 1)
