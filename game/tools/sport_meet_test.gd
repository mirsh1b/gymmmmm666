extends SceneTree
const Meet=preload("res://sport_meet.gd")
const E=preload("res://economy.gd")
var failures:=0
var checks:=0
func ck(value:bool,detail:String)->void:
	checks+=1
	if not value:failures+=1;push_error(detail)
func _initialize()->void:
	var t:=Meet.new();var w:=E.new()
	ck(t.id()==1 and t.ex()==0 and not t.enroll(2,{},6) and t.enroll(0,{},6),"beginner real gate")
	ck(not t.enroll(0,{},6) and not t.start_attempt(6),"single registration, no early start")
	t.advance(36,w,"Ира");ck(t.can_attempt() and not t.start_attempt(0) and t.start_attempt(6),"eligible right venue")
	ck(not t.record_set(6,5,0,0,20) and not t.record_set(6,0,0,2,20) and not t.record_set(6,0,5,0,20),"matched discipline grip/weight")
	ck(t.record_set(6,0,0,0,6) and not t.record_set(6,0,0,0,19) and not t.settle(w,"Ира"),"one submitted score, no fictional entrants")
	t.observe([{"id":2,"name":"Рита","score":7,"done":true},{"id":3,"name":"Лев","score":6,"done":true}])
	ck(t.settle(w,"Ира") and t.last.place==2 and t.last.paid==32 and w.balance==232,"honest tie for second place")
	ck(not t.settle(w,"Ира"),"no repeat finish")
	var r:=Meet.new();r.restore(t.snapshot());ck(r.finalized and not r.settle(w,"Ира"),"reload no repeat")
	t.advance(84,w,"Ира");ck(t.id()==2 and t.ex()==6 and not t.enroll(1,{},5) and t.enroll(1,{"6:140":5},5) and t.kg()==70,"alternate discipline and real bench qualification")
	t.advance(240,w,"Ира");ck(t.id()==4 and w.balance==232 and t.last.id==2 and not t.last.completed,"missed series never earns")
	t.advance(INF,w,"Ира");ck(t.id()==4,"invalid clock ignored")
	ck(t.enroll(0,{},5),"new period open");t.advance(36,w,"Ира");t.start_attempt(5)
	var again:=Meet.new();again.restore(t.snapshot());ck(again.submitted and not again.start_attempt(5),"reload mid-set does not award or retry")
	print("Sport meet calendar: ",checks," checks, ",failures," failures");quit(failures)
