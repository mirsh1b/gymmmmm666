extends SceneTree
# Time from FIRST rested clean-set capacity at N to first at M, sampled after
# every training set. Measurement challenges are thrown away without payout.
const D=preload("res://tools/career_field_driver.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var g:=D.new_player();var t:=0.;var marks:={}
	var args:=OS.get_cmdline_user_args()
	var loaded:=args.has("loaded")
	var effort:=float(args[-1]) if args.size()>1 else 50.
	while not marks.has(32) and t<14400.:
		var n:int=D.probe(g,0,effort,30,0.,32).reps
		for target in [3,10,30,32]:
			if n>=target and not marks.has(target):marks[target]=t/60.;print("MILE ",target," t=",t/60.," grip=",g.grip_strength," end=",g.endurance[0]," s=",g.strength[0])
		if marks.has(32):break
		var r:=D.run_set(g,0,D.load_for(g,0) if loaded else 0.,effort,10,30)
		var rest:=maxf(10.,g.max_fatigue()/g.REST_RECOVERY+3.)
		D.rest(g,rest);t+=float(r.time)+rest
	print("EARNED PULL milestones (minutes including rest) ",marks)
	var delta:=float(marks.get(32,999.))-float(marks.get(30,0.))
	print("EARNED PULL 30 to 32: %.2f minutes"%delta)
	g.free();quit(0 if marks.size()==4 and (delta>0. and delta<=8. if loaded else delta>=4.5 and delta<=9.) else 1)
