extends SceneTree
# Pure contract only. This does NOT prove Game/NPC physical paths or payouts.
const Rules = preload("res://set_sports_rules.gd")
const Ledger = preload("res://set_match_ledger.gd")
const SCOPE := "career:set-model-test"
var checks := 0
var bad := 0
var serial := 0

func ck(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		bad += 1
		push_error(msg)

func row(ex: int, kg2: int, target: int, sets: int) -> Dictionary:
	return {"ex":ex,"kg2":kg2,"grip":0,"kind":"hold2" if Rules.hold(ex) else "reps","target":target,"sets":sets}

func card(mode: String, rows: Array) -> Dictionary:
	var n := 0
	for r in rows: n += int(r.sets)
	return {"v":1,"mode":mode,"rows":rows,"sets_required":n,"rest_ms":Rules.REST_MS,"ready_ms":Rules.READY_MS,"start_grace_ms":Rules.START_GRACE_MS,"active_ms":Rules.ACTIVE_MS,"exit_ms":Rules.EXIT_MS}

func part(l: Ledger, pid: int) -> Dictionary:
	return l.snapshot().people[str(pid)]

func now(l: Ledger) -> int:
	return int(l.snapshot().now_us)

func new_match(c: Dictionary, kind: String = "duel", ids: Array = [-1,2], accept_all: bool = true) -> Ledger:
	var l := Ledger.new()
	serial += 1
	ck(l.offer(SCOPE,serial,kind,c,ids,0),"offer valid immutable card")
	if accept_all:
		for pid in ids: ck(l.accept(int(pid),Rules.card_hash(c)),"same card explicitly accepted")
	return l

func spec(l: Ledger, pid: int) -> Dictionary:
	return Rules.flatten(l.snapshot().card)[part(l,pid).receipts.size()]

func begin_set(l: Ledger, pid: int, sid: int, lease: String) -> String:
	var s := spec(l,pid)
	ck(l.lease_lane(pid,int(s.ordinal),sid,lease,s),"actual-spec lane granted")
	ck(l.ready(pid,lease),"ready after genuine adapter witness")
	var token := l.begin(pid,int(s.ordinal),lease,s)
	ck(not token.is_empty(),"one begun epoch")
	return token

func give(l: Ledger, token: String, lease: String, seq: int, kind: String) -> void:
	l.advance_to(now(l)+(2000000 if kind == "hold2" else 1000000))
	ck(l.unit(token,lease,seq,kind,now(l)),"one ordered canonical model unit")

func play(l: Ledger, pid: int, sid: int, units: int) -> Dictionary:
	var s := spec(l,pid)
	var lease := "%d:%d" % [pid,s.ordinal]
	var token := begin_set(l,pid,sid,lease)
	for seq in range(1,units+1): give(l,token,lease,seq,str(s.kind))
	var receipt := l.settle(token,lease,"failure" if units == 0 else "manual",s)
	ck(not receipt.is_empty() and int(receipt.units) == mini(units,int(s.target)),"settled actual capped units only")
	ck(l.settle(token,lease,"manual",s).is_empty(),"duplicate settle rejected")
	ck(l.released(pid,lease,token),"actual exit releases ledger lease")
	if part(l,pid).phase == "rest": l.advance_to(now(l)+Rules.REST_MS*1000)
	return receipt

func rules_tests() -> void:
	var c := card("volume",[row(0,0,2,3)])
	ck(Rules.clean_card(c) == c and Rules.card_hash(c).length() == 64,"canonical volume card")
	ck(Rules.clean_card(JSON.parse_string(JSON.stringify(c))) == c and Rules.card_hash(JSON.parse_string(JSON.stringify(c))) == Rules.card_hash(c),"JSON integral numbers preserve canonical hash")
	var bad_row_values: Array = [["ex",true],["ex",34],["ex",23],["kg2",1],["kg2",NAN],["grip",1],["target",0],["target",61],["target",1.5],["target","2"],["kind","hold2"],["sets",2]]
	for pair in bad_row_values:
		var b: Dictionary = c.duplicate(true)
		b.rows[0][pair[0]] = pair[1]
		ck(Rules.clean_card(b).is_empty(),"reject malformed field "+str(pair))
	var b: Dictionary = c.duplicate(true)
	b.sets_required = 2
	ck(Rules.clean_card(b).is_empty(),"reject false sets_required")
	b = c.duplicate(true); b.rest_ms += 1
	ck(Rules.clean_card(b).is_empty(),"reject unannounced timing")
	b = c.duplicate(true); b.rows[0].bonus = 999
	ck(Rules.clean_card(b).is_empty(),"reject hidden rule")
	ck(Rules.clean_card(card("mixed",[row(0,0,2,1),row(0,0,2,1)])).is_empty(),"duplicate mixed exercise refused")
	ck(Rules.clean_card(card("mixed",[row(0,0,2,3),row(5,0,2,3),row(6,70,2,3)])).is_empty(),"more than eight attempts refused")
	for kg2 in [70,140,240]: ck(Rules.legal_load(6,kg2),"real bench tier")
	for kg2 in [40,80,120]: ck(Rules.legal_load(22,kg2),"real squat tier")
	ck(not Rules.legal_load(6,71) and not Rules.legal_load(22,0) and not Rules.legal_load(0,5),"no snapping/impossible prescribed load")
	var mixed := card("mixed",[row(0,0,3,2),row(5,0,5,2),row(9,0,7,2)])
	ck(Rules.denominator(mixed) == 105,"exact LCM")
	ck(Rules.score_key(mixed,[3,2,5,0,6,6]) == [2,460] and Rules.score_key(mixed,[2,3,4,5,7,0]) == [3,469],"integer normalized partials")
	ck(Rules.better(Rules.score_key(mixed,[3,3,0,0,0,0]),Rules.score_key(mixed,[3,2,4,4,6,6])),"complete sets outrank higher partial sum")
	ck(Rules.score_key(c,[2,1,1]) == [4,0] and Rules.score_key(c,[1,2,1]) == [4,0],"volume pure equal units")
	ck(Rules.score_key(c,[2,3,1]).is_empty() and Rules.score_key(c,[2,1]).is_empty(),"no uncapped or incomplete score")
	var max_card := card("mixed",[row(0,0,59,3),row(6,70,53,3),row(9,0,47,2)])
	ck(Rules.denominator(max_card) == 146969 and Rules.score_key(max_card,[59,59,59,53,53,53,47,47]) == [8,1175752],"eight-attempt exact bound")
	ck(Rules.rank(c,[{"pid":-1,"units":[2,1,1]}]).is_empty(),"no single-athlete winner")
	var tie := Rules.rank(c,[{"pid":2,"units":[2,1,1]},{"pid":-1,"units":[1,2,1]}])
	ck(tie.size() == 2 and tie[0].place == 1 and tie[1].place == 1,"exact draw")

func gate_tests() -> void:
	var c := card("volume",[row(0,0,2,3)])
	var l := new_match(c,"duel",[-1,2],false)
	var hash := Rules.card_hash(c)
	c.rows[0].target = 55
	ck(l.snapshot().card.rows[0].target == 2,"offer deep-copy freeze")
	var s := spec(l,-1)
	ck(not l.accept(-1,"wrong") and l.accept(-1,hash) and not l.accept(-1,hash),"explicit exact acceptance once")
	ck(not l.lease_lane(-1,0,0,"p",s),"no lane before everyone accepted")
	ck(l.accept(2,hash) and not l.lease_lane(-1,1,0,"p",s),"exact cursor")
	ck(not l.lease_lane(-1,0,1,"p",s),"wrong apparatus family")
	var wrong: Dictionary = s.duplicate(true); wrong.kg2 = 2
	ck(not l.lease_lane(-1,0,0,"p",wrong),"wrong load")
	ck(l.lease_lane(-1,0,0,"p",s),"correct lane")
	ck(not l.lease_lane(2,0,0,"n",s) and not l.lease_lane(2,0,3,"p",s),"no shared lane or lease")
	ck(l.route_failed(-1,"p") and part(l,-1).receipts.is_empty(),"blocked unstarted route can release without attempt")
	ck(l.lease_lane(-1,0,0,"p2",s) and l.ready(-1,"p2"),"same ordinal after route retry")
	var token := l.begin(-1,0,"p2",s)
	ck(not token.is_empty() and l.begin(-1,0,"p2",s).is_empty(),"begin once")
	ck(not l.unit(token,"p2",1,"reps",0) and not l.unit(token,"p2",1,"reps",1),"no same/future time units")
	l.advance_to(1000000)
	ck(not l.unit(token,"p2",2,"reps",now(l)) and not l.unit(token,"p2",1,"hold2",now(l)) and not l.unit(token,"old",1,"reps",now(l)),"no gap, format or stale lease")
	ck(l.unit(token,"p2",1,"reps",now(l)) and not l.unit(token,"p2",1,"reps",now(l)),"clean event exactly once")
	ck(l.settle(token,"p2","manual",wrong).is_empty() and part(l,-1).receipts.is_empty(),"wrong spec no settlement")
	var r := l.settle(token,"p2","manual",s)
	ck(r.units == 1 and l.settle(token,"p2","manual",s).is_empty(),"one immutable receipt")
	r.units = 60
	ck(part(l,-1).receipts[0].units == 1,"receipt returned detached")
	ck(not l.released(-1,"p2","wrong") and l.released(-1,"p2",token),"correct physical release ack")
	ck(not l.lease_lane(-1,1,0,"next",spec(l,-1)),"no start during rest")
	l.advance_to(now(l)+Rules.REST_MS*1000-1)
	ck(part(l,-1).phase == "rest","rest exact minus one microsecond")
	l.advance_to(now(l)+1)
	ck(part(l,-1).phase == "preparing","rest actual end")
	var next := begin_set(l,-1,0,"next")
	ck(next != token and not l.unit(token,"p2",2,"reps",now(l)),"old epoch burned")
	ck(l.settle(next,"next","failure",spec(l,-1)).units == 0,"genuine started zero failure")
	ck(l.released(-1,"next",next),"zero failure exits")
	l.advance_to(now(l)+Rules.REST_MS*1000)
	play(l,-1,0,8)
	play(l,2,3,1); play(l,2,3,1); play(l,2,3,1)
	var result := l.result()
	ck(result.phase == "done" and result.rows.size() == 2 and result.rows[0].place == 1 and result.rows[1].place == 1,"three actual attempts each, equal capped 3 units")
	var saved := Ledger.new()
	ck(saved.restore(JSON.parse_string(JSON.stringify(l.snapshot())),SCOPE) and saved.result() == result,"terminal snapshot exact round-trip")

func timing_tests() -> void:
	var c := card("volume",[row(9,0,6,3)])
	var l := new_match(c)
	var token := begin_set(l,-1,0,"hold")
	give(l,token,"hold",1,"hold2"); give(l,token,"hold",2,"hold2")
	l.advance_to(now(l)+1000000)
	ck(l.unit(token,"hold",3,"break",now(l)),"real continuity break")
	for seq in range(4,7): give(l,token,"hold",seq,"hold2")
	ck(l.settle(token,"hold","manual",spec(l,-1)).units == 3,"2+3 contiguous chunks score 3, not 5")
	ck(l.released(-1,"hold",token),"hold returns")
	l.advance_to(now(l)+Rules.REST_MS*1000)
	var horn := begin_set(l,-1,0,"horn")
	var deadline: int = part(l,-1).deadline
	l.advance_to(deadline-1)
	ck(l.unit(horn,"horn",1,"hold2",deadline-1),"last valid pre-horn unit")
	var commands := l.advance_to(deadline)
	# Other athlete may also expire during this artificial clock jump; only
	# the horn participant receives one finish command.
	var finish_count := 0
	for command in commands:
		if command.action == "finish" and command.token == horn: finish_count += 1
	ck(finish_count == 1 and not l.unit(horn,"horn",2,"hold2",deadline),"strict half-open deadline")
	ck(l.advance_to(deadline+1).is_empty() and l.settle(horn,"horn","horn",spec(l,-1)).units == 1,"horn no duplicate/extra score")
	ck(l.released(-1,"horn",horn),"horn real release ack required")

func cancellation_restore_tests() -> void:
	var c := card("volume",[row(0,0,2,3)])
	var l := new_match(c,"duel",[-1,2],false)
	ck(l.cancel().is_empty() and l.result().phase == "cancelled","invite cancel no lease")
	var expired := new_match(c,"duel",[-1,2],false)
	expired.advance_to(Ledger.OFFER_MS*1000)
	ck(expired.result().phase == "cancelled" and not expired.accept(-1,Rules.card_hash(c)),"offer expires")
	l = new_match(c)
	var token := begin_set(l,-1,0,"active")
	give(l,token,"active",1,"reps")
	var cmds := l.cancel()
	ck(cmds.size() == 1 and cmds[0].action == "finish" and not l.unit(token,"active",2,"reps",now(l)),"cancel closes credit once")
	var r := l.settle(token,"active","cancel",spec(l,-1))
	ck(r.units == 1 and r.dnf and l.released(-1,"active",token) and l.result().phase == "cancelled","real earned prefix remains DNF, no winner")
	l = new_match(c)
	for i in range(3): play(l,-1,0,2)
	l.advance_to(Rules.READY_MS*1000)
	ck(l.result().phase == "no_contest" and l.result().rows.is_empty(),"one finished field never fabricates opponent")
	var old := Ledger.new()
	ck(old.restore(null,SCOPE) and old.result().phase == "none" and old.restore({},SCOPE),"old absent optional snapshot")
	ck(not old.restore({"v":2},SCOPE) and old.result().phase == "none","unknown version rejected, not replaced")
	l = new_match(c)
	token = begin_set(l,-1,0,"lost")
	give(l,token,"lost",1,"reps")
	var reopened := Ledger.new()
	var snapshot: Variant = JSON.parse_string(JSON.stringify(l.snapshot()))
	ck(reopened.restore(snapshot,SCOPE),"valid active snapshot read")
	var recovery := reopened.take_restore_commands()
	ck(recovery.size() == 1 and recovery[0].token == token and part(reopened,-1).dnf and part(reopened,-1).receipts.is_empty(),"lost active epoch burned, no fabricated receipt")
	ck(reopened.settle(token,"lost","manual",spec(reopened,-1)).is_empty() and reopened.released(-1,"lost",token),"lost controller cannot replay")
	var wrong_scope := Ledger.new()
	ck(not wrong_scope.restore(snapshot,"career:other"),"scope mismatch")
	l = new_match(c)
	token = begin_set(l,-1,0,"settled")
	give(l,token,"settled",1,"reps")
	l.settle(token,"settled","manual",spec(l,-1))
	reopened = Ledger.new()
	ck(reopened.restore(JSON.parse_string(JSON.stringify(l.snapshot())),SCOPE) and part(reopened,-1).receipts.size() == 1 and not part(reopened,-1).dnf,"authored settled receipt survives restart")
	ck(reopened.released(-1,"settled",token) and part(reopened,-1).phase == "rest","actual release after reopened settlement")
	var malformed: Dictionary = l.snapshot()
	malformed.people["-1"].receipts[0].units = 999
	ck(not Ledger.new().restore(malformed,SCOPE),"malformed receipt cannot become score")

func _initialize() -> void:
	rules_tests()
	gate_tests()
	timing_tests()
	cancellation_restore_tests()
	print("SET SPORTS MODEL: ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
