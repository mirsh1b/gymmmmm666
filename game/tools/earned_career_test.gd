extends SceneTree
# godot --headless --path game -s res://tools/earned_career_test.gd -- mixed 9 30
const D=preload("res://tools/career_field_driver.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var mode:=args[0] if args.size()>0 else "mixed"
	var hours:=float(args[1]) if args.size()>1 else 9.
	var hz:=int(args[2]) if args.size()>2 else 30
	var g:=D.new_player()
	var clock:=0.;var marker:=1;var n:=0;var done:={};var finished_all:=0.
	var errors:=0
	while clock<hours*3600.:
		var ex:=6
		var intensity:=50.
		var target:=9
		match mode:
			"pull","pull_fast":ex=0;intensity=100. if mode=="pull_fast" else 10.;target=12
			"dip","dip_fast":ex=5;intensity=95. if mode=="dip_fast" else 15.;target=14
			"power":ex=[0,5,2,0,17,5][n%6];intensity=100.;target=8
			"mixed":
				var path:=[0,5,6,25,9,3,22,10,1,23,24,17,0,5,11,26,28,27,6,22,18,14,2,29,30,31,32,33,12,16,13,7,8,4,15,19,20,21]
				if clock>=5.*3600. and done.size()<34:path=[0,5,3,4,0,21,25,2,6,29,19,3,4,20,19,21,15,14,26]
				ex=path[n%path.size()];intensity=85. if ex in [0,2,17,18,19,29,30,31] else 50.;target=10
		if mode=="dip_fast" and clock<1800.:intensity=50.;ex=1 if n%3==0 else 5
		var kg:=D.load_for(g,ex)
		var result:=D.run_set(g,ex,kg,intensity,target,hz)
		if result.reps>0 or result.hold>=2.:done[ex]=true
		var rest:=maxf(10.,g.max_fatigue()/g.REST_RECOVERY+3.)
		D.rest(g,rest)
		clock+=float(result.time)+rest;n+=1
		if done.size()==34 and finished_all==0.:finished_all=clock/3600.
		if clock>=marker*3600. or clock>=hours*3600.:
			var pull:=D.probe(g,0,100. if mode=="pull_fast" else 15.,hz)
			var dip:=D.probe(g,5,100. if mode=="dip_fast" else 15.,hz)
			var strict:=D.probe(g,2,50.,hz)
			var bench:=D.bench_single(g,hz)
			if marker==4:
				if mode=="bench" and bench<300.:errors+=1
				if mode=="dip_fast" and (dip.reps<60 or dip.reps>70):errors+=1
				if mode=="dip" and dip.reps<100:errors+=1
				if mode=="pull_fast" and (pull.reps<45 or pull.reps>50):errors+=1
				if mode=="pull" and (pull.reps<60 or pull.reps>70):errors+=1
			if mode=="power" and marker==7 and (strict.first_ascent>.46 or strict.first_ascent<.36 or strict.reps<21):errors+=1
			if mode=="bench" and marker>=7 and D.Plates.MAX_TOTAL>=400. and bench<400.:errors+=1
			print("CAREER ",JSON.stringify({"mode":mode,"hours":clock/3600.,"sets":n,"active_h":g.total_training/3600.,"unique":done.keys(),"all34_h":finished_all,"bench_1rm":bench,"bench_est":g.bench_limit(true),"pull":pull.reps,"dip":dip.reps,"strict":strict.reps,"ascent_s":strict.first_ascent,"power":g.explosive_power,"fat":g.physique.fat,"kg":g.body_mass(),"endurance":g.endurance,"strength":g.strength,"grip":g.grip_strength}))
			marker+=1
	if mode=="mixed" and hours>=9. and done.size()<34:errors+=1
	g.free()
	print("CAREER ASSERTIONS: ",errors," failure(s)")
	quit(1 if errors else 0)
