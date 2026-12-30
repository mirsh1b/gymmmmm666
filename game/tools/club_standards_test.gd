extends SceneTree
# Independent progression oracle. Its thresholds deliberately do not refer to
# ClubStandards constants. Exercises are performed in the paired scene witness.
const C=preload("res://core/club_standards.gd")
var checks:=0
var failures:=0
var cases:=0
var histogram:=[0,0,0,0,0]

func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15:printerr("FAIL "+msg)

func oracle(a:Array)->int:
	var expected:=0
	for lv in range(1,5):
		var n:=0
		for v in a:
			if int(v)>=lv:n+=1
		if n<int([2,3,3,4][lv-1]):return expected
		expected=lv
	return expected

func populate(levels:Array,mode:int)->Dictionary:
	var d:Dictionary={}
	for family in range(4):
		var i:=int(levels[family])-1
		if i<0:continue
		match family:
			0:
				if mode&1:d["33:0"]=[2.,5.,10.,15.][i]
				else:d["9:0"]=[2.,8.,20.,45.][i]
			1:
				if mode&2:d["6:"+str([40,60,100,160][i])]=[3,5,5,5][i]
				else:d["1:0"]=[3,8,15,30][i]
			2:
				if mode&4:d["25:"+str([12,24,36,56][i])]=[3,5,8,8][i]
				else:d["0:0:2"]=[1,3,8,15][i]
			3:d["22:"+str([40,40,80,160][i])]=[1,3,5,5][i]
	return d

func run()->void:
	for h in range(5):
		for p in range(5):
			for t in range(5):
				for l in range(5):
					var lv:=[h,p,t,l]
					for mode in range(8):
						var d:=populate(lv,mode);var old:=d.duplicate(true);var actual:=C.describe(d)
						var expected:=oracle(lv);cases+=1;histogram[expected]+=1
						ck(int(actual.rank)==expected,"matrix "+str(lv)+" mode "+str(mode))
						ck(d==old,"read-only matrix")
						if expected<4:
							ck(actual.have<actual.need and actual.hint!="" and actual.lines.size()==4,"actionable next level")
						else:ck(actual.next=="" and actual.lines.is_empty(),"maximum without phantom fifth rank")
						if not actual.practice.is_empty():
							var st:Dictionary=actual.practice
							var legal:bool=st.kg==0. if int(st.ex) in [9,33,1,0] else C.Plates.representable(st.kg) if int(st.ex) in [6,22] else C.Iron.DB_LOADS.has(st.kg)
							ck(legal and int(st.amount)>=1 and not str(st.label).is_empty(),"physically selectable optional step for "+str(lv))
						else:ck(expected==4,"only highest level has no further practice step")
	var bad:Dictionary={"6:41":100,"6:995":100,"22:1025":100,"25:6":99,"25:84":99,"0:5:0":100,"0:0:9":100,"1:10":100,"1:0:0":100,"1:0":5.5,"9:0":1.9999,"33:0":INF,"22:40":"999","6:40":true,"1:00":200,"-1:0":999,"6:40:4":999,"9:2":999,3:999}
	var broken:=C.describe(bad)
	ck(broken.rank==0 and broken.have==0,"invalid and physically impossible rows rejected")
	for v in [NAN,-INF,-1.,0.,10000001.]:ck(C.describe({"9:0":v}).have==0,"invalid scalar")
	ck(C.describe({"9:0":9999.,"33:0":9999.}).rank==0,"two holds in one discipline never add families")
	ck(C.describe({"1:0":9999,"6:1050":9999}).have==1,"bench plus pushup is one family")
	ck(C.describe({"0:0":1,"0:0:0":1,"0:0:2":1}).have==1,"no summing grips or old keys")
	ck(C.describe({"1:0":3,"9:0":2.}).rank==1,"beginner actually earns two different standards")
	ck(C.describe({"1:0":2,"9:0":2.}).rank==0,"one rep short")
	ck(C.describe({"1:0":3,"9:0":1.99}).rank==0,"one continuous hold short")
	ck(C.describe({"22:40":999,"9:0":90,"1:0":99,"0:0:1":50}).rank==3,"light-load grind never substitutes for 80kg")
	ck(C.describe({"22:165":5,"9:0":45.3,"1:0":30,"0:0":15}).rank==4,"legitimate heavier stack qualifies")
	ck(C.promotion({"1:0":3,"9:0":2.0},"1:0",2.0)=="Дебют","one-time promotion at genuine crossing")
	ck(C.promotion({"1:0":3,"9:0":2.0},"1:0",3.0)=="","equal results do not repeat promotion")
	ck(C.promotion({"1:0":2,"9:0":2.0},"1:0",1.0)=="","sub-threshold change does not promote")
	ck(C.promotion({"0:0":1,"0:0:1":1,"1:0":3},"0:0:1",0.0)=="","alternate grip cannot issue same title twice")
	ck(C.promotion({"1:0":999,"6:40":3,"9:0":2.0},"6:40",0.0)=="","second route in a family cannot reissue")
	var mid:={"9:0":6.25,"1:0":3,"22:40":2,"0:0":1}
	ck(C.describe(mid).hint.begins_with("Вис 8 с"),"nearest unfinished route uses measured best")
	var reverse:Dictionary={}
	var keys:=mid.keys();keys.reverse()
	for k in keys:reverse[k]=mid[k]
	ck(C.describe(mid)==C.describe(reverse),"insertion order cannot change goal, rank or hint")
	var coach=[
		[{},9,0.,2,"first continuous unit"],
		[{"1:0":3,"9:0":2.18},1,0.,4,"3 real pushups suggest 4, not the distant 8"],
		[{"9:0":6.2,"1:0":3},9,0.,8,"continuous seconds never rounded down/up into credit"],
		[{"9:0":45.,"1:0":30,"0:0:1":15,"22:80":5},22,42.5,1,"one real pair after 40×5 rather than immediately loading 80"],
		[{"9:0":45.,"1:0":30,"0:0:1":15,"22:80":4},22,40.,5,"unfinished rep target at the lighter load first"],
		[{"9:0":45.,"1:0":30,"0:0:1":15,"22:160":4},22,80.,5,"one rep short at actual target"],
		[{"9:0":45.,"1:0":30,"22:160":5,"25:48":8},25,26.,1,"next real per-bell denomination, not an imaginary plate"],
		[{"9:0":45.,"1:0":30,"22:160":5,"25:48":6},25,24.,7,"increase one rep before the next dumbbell"],
		[{"9:0":45.,"1:0":30,"22:160":5,"25:56":7},25,28.,8,"target bells themselves can supply final measurement"],
	]
	for sample in coach:
		var proposal:Dictionary=C.describe(sample[0]).practice
		ck(proposal.ex==sample[1] and proposal.kg==sample[2] and proposal.amount==sample[3],"specific suggestion: "+sample[4])
	var maxed:=C.describe({"9:0":45.,"1:0":30,"0:0:1":15,"22:160":5})
	ck(maxed.rank==4 and maxed.practice.is_empty(),"no invented post-completion treadmill")
	print("CLUB_MATRIX cases=%d checks=%d failures=%d histogram=%s"%[cases,checks,failures,str(histogram)])
	quit(1 if failures else 0)
