extends RefCounted
# Combat-only runtime state. No changes to workout saves or permanent stats.
# Both NPCs and players pass through this same deterministic simulation.
const IDLE = 0
const QUICK = 1
const HEAVY = 2
const DODGE = 3
const STAGGER = 4
const KO = 5
const DOWN = 6
const GETUP = 7
const FINISH = 8
const DOWN_TIME = 3.8
const GETUP_TIME = 1.05
var state := IDLE
var age := 0.0
var duration := 0.0
var contact := 0.0
var emitted := false
var health := 100.0
var max_health := 100.0
var stamina := 100.0
var max_stamina := 100.0
var damage_scale := 1.0
var speed_scale := 1.0
var guard_scale := 1.0
var recovery := 13.0
var regen_delay := 0.0
var guarding := false
var side := 1
var hits := 0
# Presentation only: capture the actual contact pose for each KO.
var ko_source: Dictionary = {}
var ko_side := 1.0
var ko_heavy := false
var ko_landed := false
var ground_used := false
var knockdowns := 0
var balance := 1.0
var balance_delay := 0.0

static func channel(values: Array, i: int, fallback: float) -> float:
	if i>=values.size() or not (values[i] is float or values[i] is int):
		return fallback
	var n := float(values[i])
	return n if is_finite(n) else fallback

func configure(p: Dictionary) -> void:
	var s: Array = p.get("strength",[])
	var e: Array = p.get("endurance",[])
	var f: Array = p.get("fatigue",[])
	var tired := 0.0
	var endurance := 0.0
	for i in range(6):
		tired += clampf(channel(f,i,0.0),0.0,100.0)/600.0
		endurance += clampf(channel(e,i,32.0),10.0,240.0)/6.0
	var power := clampf(float(p.get("power",32.0)),10.0,240.0)
	var mass := clampf(float(p.get("mass",50.0)),50.0,100.0)
	var core := clampf(channel(s,5,30.0),10.0,240.0)
	var arms := clampf(channel(s,1,30.0)*0.45+channel(s,4,28.0)*0.35+channel(s,2,28.0)*0.20,10.0,240.0)
	# Diminishing returns preserve a chance for the lighter, skilled player.
	damage_scale = clampf((0.72+0.28*sqrt(arms/29.0)+0.20*(sqrt(power/32.0)-1.0))*(1.0-0.42*tired),0.55,1.9)
	speed_scale = clampf((0.86+0.14*sqrt(power/32.0))*(1.0-0.24*tired)*(1.0-0.0015*(mass-50.0)),0.70,1.28)
	guard_scale = clampf(0.85+0.15*sqrt((core+channel(s,0,32.0))/62.0),0.75,1.30)
	max_health = clampf(100.0+0.42*(mass-50.0)+8.0*(sqrt(core/30.0)-1.0),90.0,140.0)
	max_stamina = clampf(100.0+16.0*(sqrt(endurance/34.0)-1.0),85.0,145.0)
	recovery = clampf(12.0+5.0*(sqrt(endurance/34.0)-1.0),8.0,20.0)
	health = max_health
	stamina = max_stamina*(1.0-0.50*tired)
	state = IDLE
	age = 0.0
	duration = 0.0
	contact = 0.0
	emitted = false
	guarding = false
	regen_delay = 0.0
	side = 1
	hits = 0
	ko_source.clear()
	ko_side = 1.0
	ko_heavy = false
	ko_landed = false
	ground_used = false
	knockdowns = 0
	balance=1.0
	balance_delay=0.0

func spend(cost: float) -> bool:
	if stamina+0.0001<cost:
		return false
	stamina = maxf(0.0,stamina-cost)
	regen_delay = 0.68
	return true

func begin(action: int) -> bool:
	if state!=IDLE or guarding:
		return false
	if action not in [QUICK,HEAVY,DODGE,FINISH]:
		return false
	var cost := 9.0 if action==QUICK else (20.0 if action==HEAVY else 16.0 if action==FINISH else 15.0)
	if not spend(cost):
		return false
	state = action
	age = 0.0
	emitted = false
	duration = (0.50 if action==QUICK else (0.88 if action==HEAVY else 0.82 if action==FINISH else 0.48))/speed_scale
	contact = (0.19 if action==QUICK else 0.42 if action==FINISH else 0.38)/speed_scale
	if action==QUICK:
		side = -side
	elif action in [HEAVY,FINISH]:
		side = 1
	return true

func set_guard(value: bool) -> void:
	guarding = value and state==IDLE and stamina>=5.0

func evading() -> bool:
	return state==DODGE and age>=duration*0.12 and age<=duration*0.72

func movement_factor() -> float:
	match state:
		IDLE: return 0.52 if guarding else 1.0
		QUICK: return 0.20
		HEAVY: return 0.12
		DODGE: return 1.55 if age<duration*0.70 else 0.35
		_: return 0.0

# Returns the attack exactly once at its contact frame. Recovery is mandatory.
func tick(dt: float) -> int:
	if dt<=0.0 or state==KO:
		return IDLE
	regen_delay = maxf(0.0,regen_delay-dt)
	balance_delay=maxf(0.0,balance_delay-dt)
	if balance_delay<=0.0 and state==IDLE:
		balance=minf(1.0,balance+dt*0.28)
	if state==IDLE:
		if regen_delay<=0.0:
			stamina = minf(max_stamina,stamina+recovery*dt*(0.30 if guarding else 1.0))
		return IDLE
	age += dt
	var event := IDLE
	if state in [QUICK,HEAVY,FINISH] and not emitted and age>=contact:
		emitted = true
		event = state
	if age>=duration:
		if state==DOWN:
			state=GETUP
			duration=GETUP_TIME
			balance=0.72
			balance_delay=0.4
			stamina=minf(max_stamina,stamina+8.0)
		else:
			state=IDLE
		age = 0.0
	return event

func attack_damage(action: int) -> float:
	return (11.0 if action==QUICK else 18.0 if action==FINISH else 22.0)*damage_scale

# Geometry is evaluated separately at the actual contact frame.
static func in_range(origin: Vector3, yaw: float, target: Vector3, action: int) -> bool:
	var offset := target-origin
	offset.y = 0.0
	var reach := 1.30 if action==QUICK else 1.42
	return offset.length()<=reach and offset.length()>0.01 and Vector3.FORWARD.rotated(Vector3.UP,yaw).dot(offset.normalized())>=0.58

# The return value is for audiovisual feedback: miss/dodge/block/hit/ko.
func receive(amount: float, heavy: bool, facing: bool = true) -> String:
	if state in [KO,DOWN,GETUP] or amount<=0.0:
		return "miss"
	if evading():
		return "dodge"
	var blocked := guarding and facing
	var was_guarded:=blocked
	if blocked:
		var cost := amount*0.82/guard_scale
		if spend(cost):
			health = maxf(0.0,health-amount*0.13)
		else:
			stamina = 0.0
			guarding = false
			blocked = false
	if not blocked:
		health = maxf(0.0,health-amount)
		guarding = false
		state = STAGGER
		age = 0.0
		duration = 0.34 if heavy else 0.20
		emitted = true
		regen_delay = maxf(regen_delay,0.48)
	if health<=0.0:
		ko_heavy = heavy
		state = KO
		age = 0.0
		guarding = false
		return "ko"
	if not blocked:
		var tired:=1.0-clampf(stamina/maxf(max_stamina,1.0),0.0,1.0)
		balance=maxf(0.0,balance-amount/max_health*(1.9 if heavy else 1.35)*(1.0+tired*0.6))
		balance_delay=1.1
		if not was_guarded and (balance<=0.14 or (heavy and amount>=max_health*0.16 and (health<=max_health*0.72 or amount>=max_health*0.26 or stamina<=max_stamina*0.24))):
			knockdown(heavy)
			return "down"
	return "block" if blocked else "hit"

func knockdown(heavy: bool) -> void:
	if state in [DOWN,KO,GETUP]:
		return
	state=DOWN
	age=0.0
	duration=DOWN_TIME
	ground_used=false
	ko_landed=false
	knockdowns+=1
	guarding=false
	ko_heavy=heavy
	balance=0.0

func can_finish() -> bool:
	return state==DOWN and ko_landed and age>=0.65 and age<duration-0.30 and not ground_used

func receive_finish(amount: float) -> String:
	if not can_finish() or amount<=0.0:
		return "miss"
	ground_used=true
	health=maxf(0.0,health-amount)
	if health<=0.0:
		state=KO
		age=0.0
		ko_heavy=true
		return "ko"
	return "ground_hit"
