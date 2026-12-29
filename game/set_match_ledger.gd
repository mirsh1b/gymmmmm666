extends RefCounted
## Pure offline v1 ledger. The adapter owns physical readiness, genuine unit
## events, controller settlement and durable writes. Tokens are local epochs,
## not anti-cheat credentials. No caller-supplied result/currency/controller.
const Rules = preload("res://set_sports_rules.gd")
const Layout = preload("res://station_layout.gd")
const OFFER_MS := 36000
const PHASES := ["offered","accepted","preparing","leased","ready","active","closing","exiting","aborting","rest","complete","dnf"]
const MATCH_PHASES := ["offered","live","done","no_contest","cancelled"]
const REASONS := ["target","manual","failure","horn","cancel"]
const MAX_SERIAL := 2147483647
var _s: Dictionary = {}
var _restore_commands: Array = []

func snapshot() -> Dictionary:
	return _s.duplicate(true)

func _id(scope: String, serial: int, kind: String, hash: String) -> String:
	return JSON.stringify(["set_sports_v1",scope,serial,kind,hash]).sha256_text()

func _token(id: String, pid: int, ordinal: int) -> String:
	return JSON.stringify([id,pid,ordinal]).sha256_text()

func _blank(pid: int) -> Dictionary:
	return {"pid":pid,"accepted":false,"phase":"offered","sid":-1,"lease":"","token":"","receipts":[],"dnf":false,"ready_deadline":-1,"start_deadline":-1,"start_us":-1,"deadline":-1,"cutoff_us":-1,"exit_deadline":-1,"rest_until":-1,"last_seq":0,"last_event_us":-1,"reps":0,"current_chunks":0,"best_chunks":0,"close_reason":"","recovery_sent":false,"abort_resume":false}

func _part(pid: int) -> Dictionary:
	return _s.get("people",{}).get(str(pid),{})

func _clock() -> int:
	return int(_s.get("now_us",0))

func _step(p: Dictionary) -> Dictionary:
	var steps := Rules.flatten(_s.card)
	var ordinal: int = p.receipts.size()
	return steps[ordinal] if ordinal < steps.size() else {}

func _same_spec(spec: Dictionary, actual: Dictionary) -> bool:
	return not spec.is_empty() and Rules.integer(actual.get("ex"),int(spec.ex),int(spec.ex)) and Rules.integer(actual.get("kg2"),int(spec.kg2),int(spec.kg2)) and Rules.integer(actual.get("grip"),int(spec.grip),int(spec.grip))

func _lease_valid(sid: int, lease: String, spec: Dictionary) -> bool:
	return not spec.is_empty() and sid >= 0 and sid < Layout.TYPES.size() and Layout.station_type(sid) == Layout.family(int(spec.ex)) and not lease.is_empty() and lease.length() <= 128

func _command(p: Dictionary, action: String) -> Dictionary:
	return {"action":action,"pid":p.pid,"sid":p.sid,"lease":p.lease,"token":p.token}

func _find(token: String, lease: String) -> Dictionary:
	if token.is_empty() or lease.is_empty(): return {}
	for pid in _s.get("roster",[]):
		var p := _part(int(pid))
		if p.token == token and p.lease == lease: return p
	return {}

func _valid_scope(scope: String) -> bool:
	return scope.begins_with("career:") and scope.length() > 7 and scope.length() <= 80

func _clean_roster(raw: Variant, kind: String) -> Array:
	if not raw is Array or raw.size() not in [2,3] or (kind == "duel" and raw.size() != 2): return []
	var out: Array = []
	for n in raw:
		if not Rules.integer(n,-1,29) or int(n) in out: return []
		out.append(int(n))
	if -1 not in out: return []
	out.sort()
	return out

func offer(scope: String, serial: int, kind: String, raw: Variant, roster: Array, now_us: int) -> bool:
	if not _s.is_empty() or not _valid_scope(scope) or serial < 1 or serial > MAX_SERIAL or kind not in ["duel","tournament"] or now_us < 0 or now_us > Rules.MAX_CLOCK: return false
	var card := Rules.clean_card(raw)
	var ids := _clean_roster(roster,kind)
	if card.is_empty() or ids.is_empty(): return false
	var hash := Rules.card_hash(card)
	var people: Dictionary = {}
	for pid in ids: people[str(pid)] = _blank(int(pid))
	_s = {"v":1,"scope":scope,"serial":serial,"kind":kind,"id":_id(scope,serial,kind,hash),"card":card,"hash":hash,"roster":ids,"people":people,"phase":"offered","now_us":now_us,"offer_deadline":now_us+OFFER_MS*1000,"cancel_requested":false}
	return true

func accept(pid: int, hash: String) -> bool:
	if _s.get("phase") != "offered" or hash != _s.hash or _clock() >= int(_s.offer_deadline): return false
	var p := _part(pid)
	if p.is_empty() or p.accepted: return false
	p.accepted = true
	p.phase = "accepted"
	for id in _s.roster:
		if not _part(int(id)).accepted: return true
	_s.phase = "live"
	for id in _s.roster: _prepare(_part(int(id)))
	return true

func _prepare(p: Dictionary) -> void:
	p.phase = "preparing"
	p.ready_deadline = _clock()+Rules.READY_MS*1000
	p.start_deadline = -1
	p.abort_resume = false
	p.recovery_sent = false

func lease_lane(pid: int, ordinal: int, sid: int, lease: String, actual: Dictionary) -> bool:
	if _s.get("phase") != "live" or _s.cancel_requested: return false
	var p := _part(pid)
	if p.is_empty() or p.phase != "preparing" or ordinal != p.receipts.size() or _clock() >= int(p.ready_deadline): return false
	var spec := _step(p)
	if not _same_spec(spec,actual) or not _lease_valid(sid,lease,spec): return false
	for id in _s.roster:
		var other := _part(int(id))
		if int(other.sid) == sid or other.lease == lease: return false
	p.sid = sid
	p.lease = lease
	p.phase = "leased"
	return true

func ready(pid: int, lease: String) -> bool:
	var p := _part(pid)
	if p.is_empty() or p.phase != "leased" or p.lease != lease or _clock() >= int(p.ready_deadline): return false
	p.phase = "ready"
	p.start_deadline = mini(int(p.ready_deadline),_clock()+Rules.START_GRACE_MS*1000)
	return true

func begin(pid: int, ordinal: int, lease: String, actual: Dictionary) -> String:
	var p := _part(pid)
	if _s.get("phase") != "live" or _s.cancel_requested or p.is_empty() or p.phase != "ready" or p.lease != lease or ordinal != p.receipts.size() or _clock() >= int(p.start_deadline) or not _same_spec(_step(p),actual): return ""
	p.phase = "active"
	p.token = _token(str(_s.id),pid,ordinal)
	p.start_us = _clock()
	p.deadline = _clock()+Rules.ACTIVE_MS*1000
	p.cutoff_us = -1
	p.exit_deadline = -1
	p.last_seq = 0
	p.last_event_us = _clock()
	p.reps = 0
	p.current_chunks = 0
	p.best_chunks = 0
	p.close_reason = ""
	p.recovery_sent = false
	# Adapter MUST successfully persist this begun marker before controller work.
	return p.token

func _units(p: Dictionary, spec: Dictionary) -> int:
	return int(p.best_chunks) if spec.kind == "hold2" else int(p.reps)

func unit(token: String, lease: String, seq: int, kind: String, step_end_us: int) -> bool:
	var p := _find(token,lease)
	if p.is_empty() or p.phase != "active" or seq != int(p.last_seq)+1 or seq > 100000: return false
	if step_end_us <= int(p.last_event_us) or step_end_us >= int(p.deadline) or step_end_us > _clock(): return false
	var spec := _step(p)
	if spec.is_empty() or (kind != spec.kind and not (kind == "break" and spec.kind == "hold2")): return false
	if kind == "reps": p.reps = mini(int(spec.target),int(p.reps)+1)
	elif kind == "hold2":
		p.current_chunks = mini(int(spec.target),int(p.current_chunks)+1)
		p.best_chunks = maxi(int(p.best_chunks),int(p.current_chunks))
	else: p.current_chunks = 0
	p.last_seq = seq
	p.last_event_us = step_end_us
	return true

func _close(p: Dictionary, reason: String) -> void:
	p.phase = "closing"
	p.close_reason = reason
	p.cutoff_us = mini(_clock(),int(p.deadline))
	p.exit_deadline = _clock()+Rules.EXIT_MS*1000
	p.recovery_sent = false
	if reason == "cancel": p.dnf = true

func close_credit(token: String, lease: String, reason: String) -> bool:
	var p := _find(token,lease)
	if p.is_empty() or p.phase != "active" or reason not in REASONS: return false
	if reason == "horn" and _clock() < int(p.deadline): return false
	if reason == "target" and _units(p,_step(p)) < int(_step(p).target): return false
	_close(p,reason)
	return true

func settle(token: String, lease: String, reason: String, actual: Dictionary) -> Dictionary:
	# Adapter invokes only on the real ordinary controller finish boundary.
	var p := _find(token,lease)
	if p.is_empty() or p.phase not in ["active","closing"] or reason not in REASONS: return {}
	var spec := _step(p)
	if not _same_spec(spec,actual): return {}
	if reason == "target" and _units(p,spec) < int(spec.target): return {}
	if reason == "horn" and _clock() < int(p.deadline): return {}
	if p.phase == "active":
		if not close_credit(token,lease,reason): return {}
	if reason == "cancel": p.dnf = true
	var receipt := {"pid":p.pid,"ordinal":spec.ordinal,"row":spec.row,"set":spec.set,"token":token,"sid":p.sid,"ex":spec.ex,"kg2":spec.kg2,"grip":spec.grip,"kind":spec.kind,"target":spec.target,"units":_units(p,spec),"started_us":p.start_us,"cutoff_us":p.cutoff_us,"finished_us":_clock(),"reason":p.close_reason,"finish_reason":reason,"dnf":p.dnf}
	p.receipts.append(receipt)
	p.phase = "exiting"
	p.exit_deadline = _clock()+Rules.EXIT_MS*1000
	p.recovery_sent = false
	# Adapter persists this receipt and ordinary earned state together.
	return receipt.duplicate(true)

func _clear_lease(p: Dictionary) -> void:
	p.sid = -1
	p.lease = ""
	p.token = ""
	p.recovery_sent = false

func route_failed(pid: int, lease: String) -> bool:
	# Caller confirms route/mount is actually released. Unstarted ordinal persists.
	var p := _part(pid)
	if p.is_empty() or p.phase not in ["leased","ready"] or p.lease != lease: return false
	_clear_lease(p)
	if _clock() >= int(p.ready_deadline):
		p.dnf = true
		p.phase = "dnf"
	else:
		p.phase = "preparing"
		p.start_deadline = -1
	_maybe_finish()
	return true

func released(pid: int, lease: String, token: String) -> bool:
	# Only after physical exit/return and confirmed lease release, not at horn.
	var p := _part(pid)
	if p.is_empty() or p.phase not in ["exiting","aborting"] or p.lease != lease or p.token != token: return false
	var resume: bool = p.abort_resume
	_clear_lease(p)
	p.abort_resume = false
	if p.dnf: p.phase = "dnf"
	elif resume:
		if _clock() >= int(p.ready_deadline):
			p.dnf = true
			p.phase = "dnf"
		else:
			p.phase = "preparing"
			p.start_deadline = -1
	elif p.receipts.size() == int(_s.card.sets_required): p.phase = "complete"
	else:
		p.phase = "rest"
		p.rest_until = _clock()+Rules.REST_MS*1000
	_maybe_finish()
	return true

func _dnf(p: Dictionary) -> Array:
	p.dnf = true
	p.abort_resume = false
	match str(p.phase):
		"active":
			_close(p,"cancel")
			return [_command(p,"finish")]
		"closing","exiting": return []
		"leased","ready","aborting":
			p.phase = "aborting"
			p.exit_deadline = _clock()+Rules.EXIT_MS*1000
			return [_command(p,"abort_route")]
		_:
			p.phase = "dnf"
			return []

func cancel() -> Array:
	if _s.get("phase") == "offered":
		_s.phase = "cancelled"
		_s.cancel_requested = true
		return []
	if _s.get("phase") != "live" or _s.cancel_requested: return []
	_s.cancel_requested = true
	var commands: Array = []
	for id in _s.roster:
		var p := _part(int(id))
		if p.phase not in ["complete","dnf"]: commands.append_array(_dnf(p))
	_maybe_finish()
	return commands

func abandon_lost(pid: int, lease: String, token: String) -> bool:
	# Adapter has established that the controller is irrecoverably lost.
	# There is NO fabricated settle. Lease still needs separate verified release.
	var p := _part(pid)
	if p.is_empty() or p.phase not in ["active","closing","exiting","aborting"] or p.lease != lease or p.token != token: return false
	p.dnf = true
	p.abort_resume = false
	p.phase = "aborting"
	p.exit_deadline = _clock()+Rules.EXIT_MS*1000
	p.recovery_sent = false
	return true

func advance_to(now_us: int) -> Array:
	var commands: Array = []
	if _s.is_empty() or now_us < _clock() or now_us > Rules.MAX_CLOCK: return commands
	_s.now_us = now_us
	if _s.phase == "offered" and now_us >= int(_s.offer_deadline):
		_s.phase = "cancelled"
	if _s.phase != "live": return commands
	for id in _s.roster:
		var p := _part(int(id))
		if p.phase in ["preparing","leased","ready"] and (now_us >= int(p.ready_deadline) or (p.phase == "ready" and now_us >= int(p.start_deadline))):
			commands.append_array(_dnf(p))
		elif p.phase == "active" and now_us >= int(p.deadline):
			_close(p,"horn")
			commands.append(_command(p,"finish"))
		elif p.phase in ["closing","exiting","aborting"] and now_us >= int(p.exit_deadline) and not p.recovery_sent:
			p.dnf = true
			p.abort_resume = false
			p.recovery_sent = true
			commands.append(_command(p,"recover_exit"))
		elif p.phase == "rest" and now_us >= int(p.rest_until):
			_prepare(p)
	_maybe_finish()
	return commands

func _completed() -> Array:
	var rows: Array = []
	for id in _s.get("roster",[]):
		var p := _part(int(id))
		if p.phase != "complete" or p.dnf: continue
		var units: Array = []
		for receipt in p.receipts: units.append(int(receipt.units))
		rows.append({"pid":p.pid,"units":units})
	return rows

func _maybe_finish() -> void:
	if _s.get("phase") != "live": return
	for id in _s.roster:
		if _part(int(id)).phase not in ["complete","dnf"]: return
	_s.phase = "cancelled" if _s.cancel_requested else ("done" if _completed().size() >= 2 else "no_contest")

func result() -> Dictionary:
	var phase: String = str(_s.get("phase","none"))
	return {"phase":phase,"rows":Rules.rank(_s.card,_completed()) if phase == "done" else []}

const RECEIPT_KEYS := ["pid","ordinal","row","set","token","sid","ex","kg2","grip","kind","target","units","started_us","cutoff_us","finished_us","reason","finish_reason","dnf"]
const SNAP_KEYS := ["v","scope","serial","kind","id","card","hash","roster","people","phase","now_us","offer_deadline","cancel_requested"]
const CLOCK_FIELDS := ["ready_deadline","start_deadline","start_us","deadline","cutoff_us","exit_deadline","rest_until","last_event_us"]
const COUNT_FIELDS := ["reps","current_chunks","best_chunks"]

func _clean_receipt(raw: Variant, pid: int, spec: Dictionary, id: String, now_us: int) -> Dictionary:
	if not raw is Dictionary or not Rules.exact_keys(raw,RECEIPT_KEYS): return {}
	if not Rules.integer(raw.pid,pid,pid): return {}
	for key in ["ordinal","row","set","ex","kg2","grip","target"]:
		if not Rules.integer(raw.get(key),int(spec[key]),int(spec[key])): return {}
	if raw.token != _token(id,pid,int(spec.ordinal)) or raw.kind != spec.kind: return {}
	if not Rules.integer(raw.sid,0,Layout.TYPES.size()-1) or Layout.station_type(int(raw.sid)) != Layout.family(int(spec.ex)): return {}
	if not Rules.integer(raw.units,0,int(spec.target)) or not raw.dnf is bool or raw.reason not in REASONS or raw.finish_reason not in REASONS: return {}
	if not Rules.integer(raw.started_us,0,now_us) or not Rules.integer(raw.cutoff_us,int(raw.started_us),now_us) or not Rules.integer(raw.finished_us,int(raw.cutoff_us),now_us): return {}
	var deadline: int = int(raw.started_us)+Rules.ACTIVE_MS*1000
	if int(raw.cutoff_us) > deadline: return {}
	if raw.reason == "horn" and int(raw.cutoff_us) != deadline: return {}
	if raw.finish_reason == "horn" and int(raw.finished_us) < deadline: return {}
	if (raw.reason == "target" or raw.finish_reason == "target") and int(raw.units) != int(spec.target): return {}
	if (raw.reason == "cancel" or raw.finish_reason == "cancel") and not raw.dnf: return {}
	var r: Dictionary = raw.duplicate(true)
	for key in ["pid","ordinal","row","set","sid","ex","kg2","grip","target","units","started_us","cutoff_us","finished_us"]:
		r[key] = int(r[key])
	return r

func _clean_part(raw: Variant, pid: int, steps: Array, id: String, now_us: int) -> Dictionary:
	if not raw is Dictionary or not Rules.exact_keys(raw,_blank(pid).keys()) or not Rules.integer(raw.pid,pid,pid) or raw.phase not in PHASES: return {}
	for key in ["accepted","dnf","recovery_sent","abort_resume"]:
		if not raw.get(key) is bool: return {}
	for key in ["lease","token","close_reason"]:
		if not raw.get(key) is String: return {}
	if not Rules.integer(raw.sid,-1,Layout.TYPES.size()-1) or raw.lease.length() > 128 or raw.token.length() > 64 or raw.close_reason not in ([""]+REASONS): return {}
	if not Rules.integer(raw.last_seq,0,100000): return {}
	for key in CLOCK_FIELDS:
		if not Rules.integer(raw.get(key),-1,Rules.MAX_CLOCK+Rules.ACTIVE_MS*1000): return {}
	for key in COUNT_FIELDS:
		if not Rules.integer(raw.get(key),0,60): return {}
	if int(raw.current_chunks) > int(raw.best_chunks): return {}
	if not raw.receipts is Array or raw.receipts.size() > steps.size(): return {}
	var receipts: Array = []
	for i in range(raw.receipts.size()):
		var r := _clean_receipt(raw.receipts[i],pid,steps[i],id,now_us)
		if r.is_empty() or (r.dnf and not raw.dnf): return {}
		if i > 0 and int(r.started_us) < int(receipts[i-1].finished_us)+Rules.REST_MS*1000: return {}
		receipts.append(r)
	var p: Dictionary = raw.duplicate(true)
	for key in CLOCK_FIELDS+COUNT_FIELDS+["sid","pid","last_seq"]: p[key] = int(p[key])
	p.receipts = receipts
	var n := receipts.size()
	var phase: String = p.phase
	if (phase == "offered" and p.accepted) or (phase != "offered" and not p.accepted): return {}
	if phase == "complete" and (n != steps.size() or p.dnf): return {}
	if phase == "dnf" and not p.dnf: return {}
	if phase in ["offered","accepted","preparing","leased","ready","active","closing","rest"] and n >= steps.size(): return {}
	if phase in ["offered","accepted"] and n != 0: return {}
	if phase in ["preparing","leased","ready"] and (int(p.ready_deadline) <= now_us or p.dnf): return {}
	if phase == "ready" and (int(p.start_deadline) <= now_us or int(p.start_deadline) > int(p.ready_deadline)): return {}
	if phase == "rest" and (n == 0 or int(p.rest_until) <= now_us or p.dnf): return {}
	if phase in ["offered","accepted","preparing","rest","complete","dnf"]:
		if p.sid != -1 or p.lease != "" or p.token != "": return {}
		return p
	var ordinal := n
	if phase == "exiting": ordinal = n-1
	elif phase == "aborting" and n > 0 and p.token == _token(id,pid,n-1): ordinal = n-1
	if ordinal < 0 or ordinal >= steps.size(): return {}
	var spec: Dictionary = steps[ordinal]
	if not _lease_valid(int(p.sid),str(p.lease),spec): return {}
	if phase in ["leased","ready"] and p.token != "": return {}
	if phase in ["active","closing","exiting"] and p.token != _token(id,pid,ordinal): return {}
	if phase == "aborting" and (not (p.dnf or p.abort_resume) or (p.token != "" and p.token != _token(id,pid,ordinal))): return {}
	if phase in ["active","closing","exiting"]:
		if int(p.start_us) < 0 or int(p.start_us) > now_us or int(p.deadline) != int(p.start_us)+Rules.ACTIVE_MS*1000: return {}
		if int(p.last_event_us) < int(p.start_us) or int(p.last_event_us) > now_us or int(p.last_event_us) >= int(p.deadline): return {}
		if int(p.reps) > int(spec.target) or int(p.best_chunks) > int(spec.target): return {}
		if (spec.kind == "reps" and (p.current_chunks != 0 or p.best_chunks != 0)) or (spec.kind == "hold2" and p.reps != 0): return {}
		if phase == "active" and (int(p.deadline) <= now_us or p.cutoff_us != -1 or p.close_reason != "" or p.dnf): return {}
		if phase != "active" and (int(p.cutoff_us) < int(p.last_event_us) or int(p.cutoff_us) > mini(now_us,int(p.deadline)) or p.close_reason not in REASONS): return {}
		if phase == "exiting":
			var last: Dictionary = receipts[-1]
			if last.sid != p.sid or last.token != p.token or last.started_us != p.start_us or last.cutoff_us != p.cutoff_us or last.reason != p.close_reason or last.units != _units(p,spec): return {}
	if phase in ["closing","exiting","aborting"] and int(p.exit_deadline) < 0: return {}
	return p

func restore(raw: Variant, scope: String) -> bool:
	# Adapter reconciles the owner slot and NPC roster receipts FIRST.
	# Old absent data stays NONE; unknown or malformed data is rejected, not
	# silently replaced. The caller preserves an unsupported raw version.
	if raw == null or (raw is Dictionary and raw.is_empty()): return _s.is_empty()
	if not raw is Dictionary or not _s.is_empty() or not Rules.exact_keys(raw,SNAP_KEYS): return false
	if not Rules.integer(raw.v,1,1) or raw.scope != scope or not _valid_scope(scope) or not Rules.integer(raw.serial,1,MAX_SERIAL) or raw.kind not in ["duel","tournament"] or raw.phase not in MATCH_PHASES or not raw.cancel_requested is bool: return false
	if not Rules.integer(raw.now_us,0,Rules.MAX_CLOCK) or not Rules.integer(raw.offer_deadline,OFFER_MS*1000,Rules.MAX_CLOCK+OFFER_MS*1000): return false
	var now: int = int(raw.now_us)
	var card := Rules.clean_card(raw.card)
	var ids := _clean_roster(raw.roster,str(raw.kind))
	var hash := Rules.card_hash(card)
	var id := _id(scope,int(raw.serial),str(raw.kind),hash)
	if card.is_empty() or ids.is_empty() or raw.hash != hash or raw.id != id or not raw.people is Dictionary or raw.people.size() != ids.size(): return false
	var steps := Rules.flatten(card)
	var people: Dictionary = {}
	var stations: Array = []
	var leases: Array = []
	var completed := 0
	var all_terminal := true
	for pid in ids:
		var p := _clean_part(raw.people.get(str(pid)),int(pid),steps,id,now)
		if p.is_empty(): return false
		if p.phase == "complete": completed += 1
		if p.phase not in ["complete","dnf"]: all_terminal = false
		if raw.phase == "offered" and p.phase not in ["offered","accepted"]: return false
		if raw.phase == "live" and p.phase in ["offered","accepted"]: return false
		if p.sid >= 0:
			if p.sid in stations or p.lease in leases or raw.phase != "live": return false
			stations.append(p.sid)
			leases.append(p.lease)
		people[str(pid)] = p
	if raw.phase == "offered" and (now >= int(raw.offer_deadline) or raw.cancel_requested): return false
	if raw.phase == "live" and all_terminal: return false
	if raw.phase == "done" and (not all_terminal or completed < 2 or raw.cancel_requested): return false
	if raw.phase == "no_contest" and (not all_terminal or completed >= 2 or raw.cancel_requested): return false
	if raw.phase == "cancelled" and not all_terminal:
		for pid in ids:
			if people[str(pid)].phase not in ["offered","accepted"]: return false
	_s = {"v":1,"scope":scope,"serial":int(raw.serial),"kind":str(raw.kind),"id":id,"card":card,"hash":hash,"roster":ids,"people":people,"phase":str(raw.phase),"now_us":now,"offer_deadline":int(raw.offer_deadline),"cancel_requested":raw.cancel_requested}
	if _s.phase == "live":
		# Never score a lost active attempt from counters. Recover only a
		# separately authenticated settle receipt via the owner adapter.
		for pid in _s.roster:
			var p := _part(int(pid))
			if p.phase in ["active","closing"]:
				p.dnf = true
				p.abort_resume = false
				p.phase = "aborting"
			elif p.phase in ["leased","ready"]:
				p.abort_resume = true
				p.phase = "aborting"
			if p.phase in ["aborting","exiting"]:
				p.exit_deadline = now+Rules.EXIT_MS*1000
				p.recovery_sent = false
				_restore_commands.append(_command(p,"recover_exit"))
	return true

func take_restore_commands() -> Array:
	var commands := _restore_commands.duplicate(true)
	_restore_commands.clear()
	return commands
