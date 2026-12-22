extends SceneTree
# Judge and career tests use real motion/resource equations, not record forecasts.
const R=preload("res://competition/rules.gd")
const S=preload("res://competition/series.gd")
const Plank=preload("res://competition/plank.gd")
const Meet=preload("res://sport_meet.gd")
const NPC=preload("res://npc_training.gd")
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
var checks:=0
var bad:=0
func ck(value:bool,what:String)->void:
	checks+=1
	if not value:bad+=1;push_error(what)
func _initialize()->void:call_deferred("run")
func run()->void:
	for mode:int in R.MODES:
		ck(R.legal(mode,20.0 if mode in [6,R.WEIGHTED] else 0.0) and R.exercise(mode) in range(34),"Legal stable exercise: "+R.title(mode))
	ck(not R.legal(R.WEIGHTED,0) and not R.legal(6,17.5) and not R.legal(5,2.5),"Common weight conditions")
	ck(R.score(9,9,4,12.875)==12.8 and R.score(0,0,4,12.87)==4.0,"Tenths and repetitions stay distinct")
	var g:=Game.new();g.exercise=1;g.reset_set();g.npc_crowd=Crowd.new()
	var p:Dictionary=NPC.create_roster()[0]
	p.strength=g.strength.duplicate();p.endurance=g.endurance.duplicate();p.growth=g.growth.duplicate();p.fatigue=g.fatigue.duplicate()
	var a:Dictionary={"ex":1,"kg":0.0,"grip":0,"hold":0.0,"reps":0}
	NPC.reset_set(a)
	var outcome:="continue";var player_end:=0;var resident_end:=0
	for frame in range(60*151):
		if not g.failed:Plank.player(g,1.0/60,true)
		if outcome=="continue":outcome=Plank.resident(p,a,1.0/60)
		if g.failed and player_end==0:player_end=frame
		if outcome!="continue" and resident_end==0:resident_end=frame
		if player_end>0 and resident_end>0:break
	ck(player_end>60 and abs(player_end-resident_end)<=1,"Actual identical player/NPC plank failure within one frame")
	ck(g.best_hold<150.0 and float(p.fatigue[5])>50.0 and is_equal_approx(g.best_hold,float(a.hold)),"No endless plank or free energy for AI")
	ck(g.reps==0 and a.reps==0 and p.records.is_empty(),"A plank never creates push-up records")
	g.npc_crowd.free();g.free()
	var meet:=Meet.new()
	var rows:Array=[]
	var d:Dictionary={"phase":"player","mode":R.MEDLEY,"ex":0,"id":6,"name":"Ира","player_score":7.,"npc_score":6.,"rounds":rows}
	S.settle(d);ck(d.more,"First actual leg advances instead of paying a full result")
	d.ex=5;d.player_score=4.;d.npc_score=4.;S.settle(d)
	d.ex=9;d.player_score=3.1;d.npc_score=35.1;S.settle(d)
	ck(not d.more and R.count_points(d.rounds,true)==1.5 and R.count_points(d.rounds,false)==1.5,"Three real legs, seconds cannot outweigh two rep events")
	ck(meet.contest_career.record("1",d,"Ты") and not meet.contest_career.record("1",d,"Ты"),"A confirmed match is one history entry")
	ck(meet.contest_career.standings().size()==2 and meet.contest_career.history[0].summary.begins_with("Ничья"),"Measured standings and draw")
	var week:=R.WEEK_SECONDS
	meet.contest_career.mark_start(R.WEEKLY,week-.01);meet.contest_career.mark_start(R.SEASON,week-.01)
	ck(not meet.contest_career.eligible(R.WEEKLY,week-.01) and meet.contest_career.eligible(R.WEEKLY,week+.01),"Weekly boundary")
	ck(not meet.contest_career.eligible(R.SEASON,3.9*week) and meet.contest_career.eligible(R.SEASON,4*week),"Four-week season boundary")
	var saved:=meet.snapshot();var loaded:=Meet.new();loaded.restore(JSON.parse_string(JSON.stringify(saved)))
	ck(loaded.contest_career.history==meet.contest_career.history and loaded.contest_career.standings()==meet.contest_career.standings() and not loaded.contest_career.eligible(R.WEEKLY,0.),"JSON career and period entitlements survive restart")
	var cup:Dictionary={"mode":R.WEEKLY,"id":8,"name":"Саша","phase":"player","ex":0,"player_score":8.,"npc_score":5.}
	S.settle(cup);ck(cup.more,"Only a win advances up the actual bracket")
	cup.ex=5;cup.player_score=7.;cup.npc_score=7.;S.settle(cup);ck(not cup.more and cup.rounds.size()==2,"Tie goes to incumbent seed; no invented final")
	print("Competition circuit: %d checks, %d failures"%[checks,bad]);quit(int(bad>0))
