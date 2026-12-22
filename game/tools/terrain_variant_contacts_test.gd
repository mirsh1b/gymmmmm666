extends SceneTree
## Cross-feature regression: grounded and explosive hand contacts use the real mat.
const Park = preload("res://workout_park.gd")
const Athlete = preload("res://athlete.gd")
const Layout = preload("res://station_layout.gd")
const Physique = preload("res://anatomical_physique.gd")
const Dose = preload("res://training_dose.gd")
var checks:=0
var bad:=0
func require(ok:bool, why:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(why)
func _initialize()->void: call_deferred("run")
func run()->void:
	var park:=Park.new();root.add_child(park)
	var actor:=Athlete.new();root.add_child(actor)
	var growth:=[0.35,0.35,0.35,0.35,0.35,0.35]
	actor.position=Layout.FLOOR_POINTS[0]
	actor.position.y=park.footing.height_at(actor.position)
	for variant in [0,1,2,3]:
		actor.walk(0.0,0.0,growth)
		actor.training_variant=variant
		var peak:=0.0;var min_span:=INF;var final_clearance:=0.0;var error:=0.0
		for tick in 60:
			actor.pose(1,minf(float(tick)/35.0,1.0),0.0,1.0,0.0,growth,0,false,1.0,1.0/60,1)
			var hands:Array=actor.last_pose.hands
			for side in 2:
				var palm:=actor.to_global(Vector3(hands[side]))
				final_clearance=palm.y-float(park.footing.height_at(palm))
				peak=maxf(peak,final_clearance)
				error=maxf(error,float(actor.anatomical_model.last_target_errors[side])*actor.stature_scale)
			min_span=minf(min_span,Vector3(hands[0]).distance_to(Vector3(hands[1])))
		require(absf(final_clearance-0.004)<0.002,"Final skin contact must return to the mat")
		require(error<0.042,"Skinned palm must reach target, variant %d: %.3f"%[variant,error])
		if variant==3:require(peak>0.145 and min_span<0.055,"Clap palms must leave the mat and meet in flight: "+str([peak,min_span]))
		else:require(peak<0.007,"A planted variation should not drift or float")
	var diamond:=Physique.region_loads(1,0,1);var wide:=Physique.region_loads(1,0,2)
	require(diamond.size()==8 and diamond[5]>wide[5] and wide[0]>diamond[0],"Regional HUD and payout distinguish diamond triceps from wide chest emphasis")
	for variant in [1,2,3]:
		var earned:=Physique.region_doses([1.,1.,1.,1.,1.,1.],0.0,1,0,variant)
		require(earned[1]==0.0 and earned[6]==0.0 and earned[7]==0.0,"No unearned back/grip/leg muscle credits from push-ups")
	var bars:=Physique.region_loads(5,0,3)
	require(bars[3]>=0.95 and bars[7]==0.0 and Physique.REGION_CHANNELS[7].size()==4,"L-sit trains core; all leg shape slots remain one game goal")
	require(Dose.form_quality(5,0.95,0.25,0.15,true)<0.26,"Static dip variations score actual hold form")
	print("Terrain and technique integration: ",checks," checks, ",bad," failures")
	actor.free();park.free();quit(1 if bad else 0)
