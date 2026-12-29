extends SceneTree
## Pure optional advice tests. No game save, movement, record or reward.
const Advice=preload("res://core/personal_program_advice.gd")
const Rows=preload("res://core/personal_training_program.gd")
const B=preload("res://training_balance.gd")
var checks:=0
var bad:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",what)
func profile(trained:bool)->Dictionary:
	var master:Array=[];master.resize(B.EXERCISE_COUNT);master.fill(trained)
	var skill:Array=[];skill.resize(B.EXERCISE_COUNT);skill.fill(0.)
	var seconds:Array=skill.duplicate()
	return {"body":80.0,"groups":[],"strength":[200.,200.,200.,200.,200.,200.],"endurance":[180.,180.,180.,180.,180.,180.],"fatigue":[0.,0.,0.,0.,0.,0.],"mastery":skill,"mastered":master,"mastery_seconds":seconds,"grip_strength":320.,"grip_endurance":220.,"grip_fatigue":0.,"explosive_power":110.,"power_fatigue":0.,"tempo":0,"explosive_percent":50,"dt":1./60.,"cooldown":0.,"previous_control":false}
func exact_history()->void:
	var p:=profile(true);var rec:Dictionary={"0:0:2":4,"0:10:2":8,"0:10:0":99,"0:20:2":1,"9:0":9.4,"22:40":12}
	var events:Array=[[100.,0,0.,2,4.],[200.,0,5.,2,8.],[300.,0,5.,0,99.],[400.,0,10.,2,1.],[450.,9,0.,0,9.4],[2000.,0,5.,2,8.],[500.,22,20.0001,0,12.],[500.,9,0.,2,9.4],[550.,0,5.,2,200.],[600.,0,5.,2,NAN]]
	var latest:=Advice.history_index(rec,events,1000.)
	ck(latest.size()==5 and float(latest["0:10:2"].stamp)==200. and not latest.has("22:40"),"Exact real PB history ignores future, wrong-grip, off-grid and impossible values")
	var before:String=JSON.stringify([p,rec,latest],"",true,true)
	var choice:=Advice.derive(p,rec,latest,Rows.row(0,0.,5,2,2))
	ck(choice.row.kg==5. and choice.row.grip==2 and choice.row.target==4 and choice.row.sets==2 and choice.pb==8. and choice.event.stamp==200.,"Exact same-grip recent PB and submax target, not heavier one-rep or unrelated grip")
	ck(JSON.stringify([p,rec,latest],"",true,true)==before,"Pure prescription leaves input data unchanged")
	p.mastered[0]=false
	choice=Advice.derive(p,rec,latest,Rows.row(0,0.,5,2,2))
	ck(choice.row.kg==0. and choice.row.target==2 and choice.row.grip==2,"Historical heavy PB cannot unlock current physical mastery")
	var hold:=Advice.derive(p,rec,latest,Rows.row(9,0.,6,2))
	ck(hold.row.target==4 and hold.pb==9.4 and hold.evidence=="pb","Raw earned hold conservative even target, not reconstructed credited chunk")
	var legacy:=Advice.derive(p,rec,{},Rows.row(22,20.,5,2))
	ck(legacy.row.kg==20. and legacy.row.target==5 and legacy.event.is_empty(),"Legacy exact PB not mislabeled recent")
	var empty:=Advice.derive(p,{"0:0:0":1}, {},Rows.row(0,0.,5,2))
	ck(empty.row.target==1 and empty.row.sets==1 and empty.evidence=="trial","One-rep old maximum never described as proven reserve")
	ck(Advice.observed_value({"7:0":9},7,0.,0)==0.,"A forged multi-rep trick PB is never accepted as advice evidence")
	for ex in range(B.EXERCISE_COUNT):
		var loads:=Rows.load_options(ex)
		var lim:=Rows.target_limits(ex)
		var test_row:=Rows.row(ex,float(loads[0]),int(lim.min),2)
		var novice:=Advice.derive(p,{}, {},test_row)
		ck(Rows.valid_row(novice.row) and novice.row.kg==loads[0] and novice.row.sets==1 and novice.row.target==lim.min and novice.evidence=="trial","No-history exercise uses exact legal hardware/minimum voluntary target "+str(ex))
	var hole:float=-1.
	for i in range(1,81):
		var kg:float=8.+float(i)*.5
		if not Rows.legal_load(23,kg):hole=kg;break
	ck(hole>8. and not Advice.selectable(p,23,hole),"Scott hole never selectable")
	var db_hole:float=-1.
	for i in range(1,80):
		var kg:float=2.+float(i)*.5
		if not Rows.legal_load(24,kg):db_hole=kg;break
	var forged:Dictionary={}
	if db_hole>0.0:forged[Advice.key(24,db_hole,0)]=40
	var db:=Advice.derive(p,forged,{},Rows.row(24,2.,5,2))
	ck(db_hole>0. and db.row.kg==Rows.load_options(24)[0] and Rows.valid_row(db.row),"Discrete DB catalogue rejects nonexistent stock even if record key is supplied")
func preview()->void:
	var p:=profile(true);var rec:Dictionary={"9:0":20.,"1:0":10,"22:40":10}
	var events:Array=[[120.,9,0.,0,20.],[200.,1,0.,0,10.],[300.,22,20.,0,10.]]
	var original:=JSON.stringify([p,rec,events],"",true,true)
	var job:=Advice.new()
	ck(job.begin(p,rec,events,500.,"balanced"),"Explicit valid preview starts")
	var preview_before:=job.view()
	ck(preview_before.days.is_empty() and not preview_before.done and preview_before.rows_ready==0,"No partial prescription accepted")
	var prior_forecasts:=0
	for i in range(36):
		if job.view().done:break
		job.step()
		ck(job.forecasts.size()-prior_forecasts<=1,"At most one new exact forecast on each caller step")
		prior_forecasts=job.forecasts.size()
	var result:=job.view()
	ck(result.done and result.valid and result.rows_ready==result.rows_total and result.rows_total==10 and not Rows.clean_days(result.days).is_empty(),"Exact three-session bounded draft")
	ck(JSON.stringify([p,rec,events],"",true,true)==original,"No record/profile/history mutation")
	if result.done and result.valid:
		var note:Dictionary=result.notes[0][0]
		ck(note.raw_timed_pb and note.pb==20. and note.productive_seconds_since_pb==380. and result.days[0][0].target==6,"Raw PB separate from target, training-clock age only")
		result.days[0][0].kg=999.0
		result.notes[0][0].pb=999.0
		ck(job.view().days[0][0].kg==0. and job.view().notes[0][0].pb==20.,"Returned drafts and notes are deep copies")
	var weak:=profile(false);weak.grip_strength=1.0;weak.grip_fatigue=100.0
	var blocked:=Advice.new()
	ck(blocked.begin(weak,{},[],0.,"balanced"),"Weak private profile may still preview")
	blocked.step()
	ck(blocked.days[0][0].target==2 and blocked.notes[0][0].action=="blocked" and blocked.notes[0][0].rest_seconds_upper==0.,"Actual fully-rested grip lower bound cannot be magically repaired by advice")
	var invalid:=profile(false);invalid.dt=NAN
	ck(not job.begin(invalid,{},[],0.,"balanced") and job.view().days.is_empty(),"Malformed forecast profile fails closed")
	ck(not job.begin(p,{},[],0.,"unknown"),"Invalid template no draft")
func run()->void:
	exact_history();preview()
	print("PERSONAL_PROGRAM_ADVICE ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
