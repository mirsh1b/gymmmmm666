extends RefCounted
# Per-player scheduler, not one timer per resident.
const FIRST_MIN := 120.0
const FIRST_MAX := 180.0
const GAP_MIN := 240.0
const GAP_MAX := 420.0
const ANSWER_TIME := 12.0
const RETRY := 5.0
var cooldown := FIRST_MIN
var remaining := 0.0
var offer: Dictionary = {}
var last_id := -1

func _init() -> void:
	cooldown=randf_range(FIRST_MIN,FIRST_MAX)

func tick(dt: float) -> void:
	if not is_finite(dt) or dt<=0.0:
		return
	cooldown=maxf(0.0,cooldown-dt)
	if not offer.is_empty():
		remaining=maxf(0.0,remaining-dt)

func ready() -> bool:
	return offer.is_empty() and cooldown<=0.0

func defer_scan() -> void:
	cooldown=maxf(cooldown,RETRY)

func open(candidate: Dictionary) -> bool:
	if not ready() or int(candidate.get("id",-1))<0:
		return false
	offer=candidate.duplicate(true)
	last_id=int(offer.id)
	remaining=ANSWER_TIME
	# All outcomes, including ignoring and refusing, incur the same global gap.
	cooldown=randf_range(GAP_MIN,GAP_MAX)
	return true

func can_accept() -> bool:
	return not offer.is_empty() and remaining>0.0

# Invitations are a local UI action, never an enduring world reservation.
static func clear_stale_hold(a: Dictionary) -> void:
	if str(a.get("social_kind",""))!="invite":
		return
	a.phase="rest"
	a.social_kind=""
	a.social_time=0.0
	a.social_duration=0.0
	a.timer=2.0
	a.speed=0.0
	a.speech_left=0.0
	if a.get("life",null) is Dictionary:
		a.life.look_left=0.0
		a.life.look_role=""

func close() -> Dictionary:
	var previous:=offer
	offer={}
	remaining=0.0
	return previous

static func available_state(a: Dictionary, own_pending: bool=false) -> bool:
	if a.is_empty() or bool(a.get("away",false)) or int(a.get("station",-1))>=0 or int(a.get("arena_ring",-1))>=0 or bool(a.get("arena_fighting",false)) or bool(a.get("gang_fighting",false)) or bool(a.get("challenge",false)):
		return false
	if float(a.get("collision_fall",-1.0))>=0.0 or not str(a.get("talk_role","")).is_empty() or int(a.get("seat",-1))>=0:
		return false
	var phase:=str(a.get("phase",""))
	var kind:=str(a.get("social_kind",""))
	if own_pending and phase=="social" and kind=="invite":
		return true
	if float(a.get("life",{}).get("look_left",0.0))>0.0:
		return false
	if phase=="rest":
		return true
	return phase=="social" and kind in ["water","breathe","stretch","lookaround"] and float(a.get("social_duration",0.0))-float(a.get("social_time",0.0))>=4.0
