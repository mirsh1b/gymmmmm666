extends RefCounted
## Optional read-only advice from the real career. Never equips a load,
## changes a plan, grants a record or spends/consumes anything. One row per
## caller-driven UI frame; the caller can abandon this disposable preview.
const Rows=preload("res://core/personal_training_program.gd")
const Pace=preload("res://core/auto_pacing.gd")
const B=preload("res://training_balance.gd")
const MAX_HISTORY:=300
const DYNAMIC_FRACTION:=0.60
const HOLD_FRACTION:=0.50
var source:Dictionary={}
var current_records:Dictionary={}
var latest:Dictionary={}
var template:Array=[]
var days:Array=[]
var notes:Array=[]
var forecasts:Dictionary={}
var pending:Dictionary={}
var cursor_day:=0
var cursor_row:=0
var done:=false
var valid:=false
var profile_clock:=0.0

static func finite(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v))
static func whole(v:Variant,lo:int,hi:int)->bool:
	return finite(v) and float(v)>=float(lo) and float(v)<=float(hi) and float(v)==floorf(float(v))
static func key(ex:int,kg:float,grip:int)->String:
	return str(ex)+":"+str(roundi(kg*2.0))+(":"+str(grip) if ex==0 else "")
static func observed_value(records:Dictionary,ex:int,kg:float,grip:int)->float:
	var v:Variant=records.get(key(ex,kg,grip),0.0)
	if not finite(v) or float(v)<=0.0 or float(v)>1e7:return 0.0
	if not Rows.timed(ex) and float(v)!=floorf(float(v)):return 0.0
	if ex in [7,8] and float(v)!=1.0:return 0.0
	return float(v)
static func history_index(records:Dictionary,events:Array,training_clock:float)->Dictionary:
	# The timestamp is accumulated productive gameplay, NOT calendar age,
	# wall-clock recovery or recency of unseen sub-PB approaches.
	var out:Dictionary={}
	if not is_finite(training_clock) or training_clock<0.0:return out
	for i in range(maxi(0,events.size()-MAX_HISTORY),events.size()):
		var h:Variant=events[i]
		if not h is Array or h.size()!=5:continue
		if not finite(h[0]) or float(h[0])<0. or float(h[0])>training_clock+.051:continue
		if not whole(h[1],0,B.EXERCISE_COUNT-1) or not whole(h[3],0,2):continue
		var ex:=int(h[1]);var grip:=int(h[3])
		if ex!=0 and grip!=0:continue
		if not Rows.legal_load(ex,h[2]) or not finite(h[4]):continue
		var kg:=float(h[2]);var pb:=observed_value(records,ex,kg,grip)
		if pb<=0.0 or float(h[4])<=0.0 or float(h[4])>pb+.0051:continue
		if not Rows.timed(ex) and float(h[4])!=floorf(float(h[4])):continue
		# Published history is rounded to .01. It may be older than a newer
		# career PB for the same key; do not label the newer PB as this event.
		var k:=key(ex,kg,grip)
		if not out.has(k) or float(h[0])>=float(out[k].stamp):
			out[k]={"stamp":float(h[0]),"value":float(h[4])}
	return out

static func selectable(profile:Dictionary,ex:int,kg:float)->bool:
	if not Rows.legal_load(ex,kg):return false
	if kg>0.0 and ex in [0,2,3,4]:
		var mastery:Variant=profile.get("mastered",[])
		return mastery is Array and ex<mastery.size() and mastery[ex] is bool and bool(mastery[ex])
	return true

static func submax_target(ex:int,pb:float,cap:int)->int:
	var limits:=Rows.target_limits(ex)
	if pb<=0.0:return int(limits.min)
	if Rows.timed(ex):
		# Raw record seconds are real but not identical to credited chunks.
		# This is a conservative prescription, never a retrospective mark.
		return clampi(2*floori(pb*HOLD_FRACTION/2.),int(limits.min),mini(cap,int(limits.max)))
	return clampi(floori(pb*DYNAMIC_FRACTION),int(limits.min),mini(cap,int(limits.max)))

static func derive(profile:Dictionary,records:Dictionary,history:Dictionary,prescription:Dictionary)->Dictionary:
	if not Rows.valid_row(prescription):return {}
	var ex:int=prescription.ex;var grip:int=prescription.grip
	var legal:Array=[]
	var proven:Array=[]
	var limits:=Rows.target_limits(ex)
	for kg in Rows.load_options(ex):
		if not selectable(profile,ex,kg):continue
		legal.append(kg)
		var pb:=observed_value(records,ex,kg,grip)
		# A maximum of one rep (or a raw hold below four seconds)
		# is real history but not a proven reserve for a heavier load.
		if pb<(4.0 if Rows.timed(ex) else 3.0):continue
		var h:Dictionary=history.get(key(ex,kg,grip),{})
		var target:=submax_target(ex,pb,int(prescription.target))
		var sets:=mini(2,int(prescription.sets))
		proven.append({"row":Rows.row(ex,kg,target,sets,grip),"pb":pb,"event":h.duplicate(true)})
	if legal.is_empty():return {}
	# Most recent exact earned PB is preferred; legacy PB with no history
	# remains valid, but cannot be called recent. Lower load breaks ties.
	proven.sort_custom(func(a,b):
		var ta:float=float(a.event.get("stamp",-1.0));var tb:float=float(b.event.get("stamp",-1.0))
		if ta!=tb:return ta>tb
		return float(a.row.kg)<float(b.row.kg))
	var kg:float=legal[0]
	var pb:=observed_value(records,ex,kg,grip)
	var h:Dictionary=history.get(key(ex,kg,grip),{})
	var fallback:Dictionary={"row":Rows.row(ex,kg,int(limits.min),1,grip),"pb":pb,"event":h.duplicate(true),"evidence":"trial"}
	if not proven.is_empty():
		var choice:Dictionary=proven[0]
		choice.evidence="pb";choice.fallback=fallback.duplicate(true)
		return choice
	return fallback

func begin(profile:Dictionary,records:Dictionary,events:Array,training_clock:float,preset:String)->bool:
	source={};current_records={};latest={};template=[];days=[];notes=[];forecasts={};pending={};cursor_day=0;cursor_row=0;done=false;valid=false
	var raw:=Rows.template_days(preset)
	if not Pace._valid(profile) or not is_finite(training_clock) or training_clock<0.0 or Rows.clean_days(raw).is_empty():return false
	source=profile.duplicate(true);current_records=records.duplicate(true);profile_clock=training_clock
	latest=history_index(current_records,events,training_clock);template=raw.duplicate(true)
	for d in range(template.size()):days.append([]);notes.append([])
	valid=true
	return true

func assess(row:Dictionary)->Dictionary:
	var memo:=JSON.stringify([row.ex,row.kg,row.grip,row.target])
	if not forecasts.has(memo):forecasts[memo]=Pace.rest_decision(source,row)
	return forecasts[memo]

func append_result(candidate:Dictionary,evaluation:Dictionary,alternated:Dictionary={}) ->void:
	var row:Dictionary=candidate.row
	var evidence:String=candidate.evidence
	var h:Dictionary=candidate.event
	var activity_age:float=maxf(0.0,profile_clock-float(h.stamp)) if not h.is_empty() else -1.0
	var note:Dictionary={"ex":row.ex,"kg":row.kg,"grip":row.grip,"evidence":evidence,"pb":candidate.pb,"raw_timed_pb":Rows.timed(row.ex),"event_value":h.get("value",0.0),"productive_seconds_since_pb":activity_age,"action":evaluation.action,"rest_seconds_upper":float(evaluation.max_rest),"reason":str(evaluation.reason),"alternative_of":alternated.duplicate(true)}
	# Forecast scope is ONE proposed set; no inference of maximum output,
	# all-day readiness or recovered time away from the simulation.
	days[cursor_day].append(row.duplicate(true));notes[cursor_day].append(note)
	cursor_row+=1
	if cursor_row>=template[cursor_day].size():cursor_day+=1;cursor_row=0
	if cursor_day>=template.size():
		done=true
		valid=not Rows.clean_days(days).is_empty()

func step()->void:
	if not valid or done:return
	# Work follows an explicit preview only, never physics. A fallback is
	# checked on the NEXT caller frame: at most one expensive forecast per
	# invocation, at most two exact rows per prescription.
	if not pending.is_empty():
		var candidate:Dictionary=pending.candidate
		var first:Dictionary=pending.evaluation
		pending={}
		var fallback:Dictionary=candidate.fallback
		var assessment:=assess(fallback.row)
		if assessment.action in ["begin","recover"]:
			append_result(fallback,assessment,{"row":candidate.row.duplicate(true),"reason":str(first.reason)})
		else:append_result(candidate,first)
		return
	var candidate:=derive(source,current_records,latest,template[cursor_day][cursor_row])
	if candidate.is_empty():
		valid=false;done=true;return
	var row:Dictionary=candidate.row
	var evaluation:=assess(row)
	if evaluation.action=="blocked" and candidate.has("fallback") and candidate.fallback.row!=row and Pace.supported(int(row.ex)):
		pending={"candidate":candidate,"evaluation":evaluation}
		return
	append_result(candidate,evaluation)

func view()->Dictionary:
	var total:=0
	var completed:=0
	for d in template:total+=d.size()
	for d in days:completed+=d.size()
	return {"done":done,"valid":valid,"rows_ready":completed,"rows_total":total,"days":days.duplicate(true) if done and valid else [],"notes":notes.duplicate(true) if done and valid else []}
