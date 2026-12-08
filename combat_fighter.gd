extends RefCounted
# Combat-only runtime state. No changes to workout saves or permanent stats.
# Both NPCs and players pass through this same deterministic simulation.
const Balance = preload("res://training_balance.gd")
const Personalities = preload("res://combat_personalities.gd")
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
const FINISH_CUES = [0.36,0.465,0.57,0.675,0.78]
const FINISH_DAMAGE = 10.0
const FINISH_LENGTH = 3.8
var state := IDLE
var age := 0.0
var duration := 0.0
var contact := 0.0
var emitted := false
var physical_hits := 0
var physical_resolved := false
var health := 100.0
var max_health := 100.0
var stamina := 100.0
var max_stamina := 100.0
var damage_scale := 1.0
var speed_scale := 1.0
var guard_scale := 1.0
var stability_scale := 1.0
var efficiency_scale := 1.0
var mobility_scale := 1.0
var recovery := 13.0
var regen_delay := 0.0
var guarding := false
var side := 1
var hits := 0
var clean_hits := 0
var blocks := 0
var attacks_started := 0
var energy_spent := 0.0
# Presentation only: capture the actual contact pose for each KO.
var ko_source: Dictionary = {}
var ko_side := 1.0
var ko_heavy := false
var ko_landed := false
var ground_used := false
var ground_hits := 0
var knockdowns := 0
var balance := 1.0
var balance_delay := 0.0
# Local pose signature; never persisted or used to change damage.
var visual_style: Vector4=Vector4.ZERO
var visual_family: int=-1
var visual_motion: Vector4=Vector4.ZERO

static func channel(values: Array, i: int, fallback: float) -> float:
	if i>=values.size() or not (values[i] is float or values[i] is int):
		return fallback
	var n := float(values[i])
	return n if is_finite(n) else fallback

func configure_visual(profile: Dictionary,slot: int) -> void:
	var id: int=Personalities.index_for(profile,slot)
	var row: Array=Personalities.ROSTER[id]
	visual_family=int(row[2])
	# Stance and movement profiles share the existing tactical data.
	visual_motion=Vector4(clampf((float(row[4])-0.18)*0.20,-0.025,0.035),clampf((float(row[8])-0.40)*0.08,-0.035,0.035),clampf((float(row[9])-0.35)*0.09,-0.035,0.05),clampf((float(row[10])-0.50)*0.12,-0.055,0.055))
	# Stable differences in stance width, guard height, body rotation and rhythm.
	visual_style=Vector4(clampf((float(row[3])-1.1)*0.20,-0.05,0.05),clampf((float(row[7])-0.55)*0.08,-0.035,0.035),clampf((float(row[6])-0.35)*0.24,-0.10,0.12),float(id+1)*0.73)

func configure(p: Dictionary) -> void:
	visual_style=Vector4.ZERO
	visual_family=-1
	visual_motion=Vector4.ZERO
	var s: Array = p.get("strength",[])
	var e: Array = p.get("endurance",[])
	var f: Array = p.get("fatigue",[])
	# All six muscle groups contribute, but the pressing chain matters most
	# for punches; the back and core matter more for guard and stability.
	var strike_weights: Array = [0.12,0.30,0.18,0.06,0.22,0.12]
	var guard_weights: Array = [0.30,0.12,0.25,0.05,0.08,0.20]
	var endurance_weights: Array = [0.14,0.18,0.20,0.08,0.18,0.22]
	var strike_ratio := 0.0
	var guard_ratio := 0.0
	var endurance_ratio := 0.0
	var strike_tired := 0.0
	var guard_tired := 0.0
	var tired := 0.0
	for k in range(6):
		var base_s: float = float(Balance.BASE_STRENGTH[k])
		var base_e: float = float(Balance.BASE_ENDURANCE[k])
		var muscle: float = clampf(channel(s,k,base_s),10.0,240.0)/base_s
		var engine: float = clampf(channel(e,k,base_e),10.0,240.0)/base_e
		var local_tired: float = clampf(channel(f,k,0.0),0.0,100.0)/100.0
		strike_ratio += muscle*float(strike_weights[k])
		guard_ratio += muscle*float(guard_weights[k])
		endurance_ratio += engine*float(endurance_weights[k])
		strike_tired += local_tired*float(strike_weights[k])
		guard_tired += local_tired*float(guard_weights[k])
		tired += local_tired*float(endurance_weights[k])
	var power: float = clampf(float(p.get("power",32.0)),10.0,240.0)
	var mass: float = clampf(float(p.get("mass",50.0)),50.0,100.0)
	var core: float = clampf(channel(s,5,30.0),10.0,240.0)
	var back: float = clampf(channel(s,0,32.0),10.0,240.0)
	var power_tired: float = maxf(tired,clampf(float(p.get("power_fatigue",0.0)),0.0,100.0)/100.0)
	var power_root: float = sqrt(power/32.0)
	var endurance_root: float = sqrt(endurance_ratio)
	var mass_root: float = sqrt(mass/50.0)
	var posture_root: float = sqrt(0.65*core/30.0+0.35*back/32.0)
	# Square-root curves and caps keep training valuable without unlimited
	# damage, instant attacks, invulnerable guards or free action spam.
	damage_scale = clampf((0.15+0.62*sqrt(strike_ratio)+0.23*power_root+0.15*(mass_root-1.0))*(1.0-0.40*strike_tired-0.12*power_tired),0.48,2.35)
	speed_scale = clampf((0.70+0.30*power_root)*(1.0-0.26*power_tired)*(1.0-0.0018*(mass-50.0)),0.65,1.42)
	guard_scale = clampf((0.45+0.55*sqrt(guard_ratio))*(1.0-0.22*guard_tired),0.65,1.70)
	stability_scale = clampf((0.50+0.32*posture_root+0.18*mass_root)*(1.0-0.20*guard_tired),0.70,1.55)
	max_health = clampf(100.0+0.65*(mass-50.0)+14.0*(sqrt(core/30.0)-1.0),85.0,165.0)
	max_stamina = clampf(100.0+36.0*(endurance_root-1.0),80.0,165.0)
	recovery = clampf((12.0+8.0*(endurance_root-1.0))*(1.0-0.20*tired),6.0,24.0)
	efficiency_scale = clampf(1.0/(0.65+0.35*endurance_root)*(1.0+0.15*tired),0.65,1.30)
	mobility_scale = clampf((0.84+0.16*power_root)*(1.0-0.003*(mass-50.0))*(1.0-0.18*tired),0.70,1.15)
	# Skill is learned by both sides in actual completed fights, independently
	# of strength. It improves execution, not raw punching power or HP.
	var skill: Array = p.get("combat_skill",[]) if p.get("combat_skill",[]) is Array else []
	var offense: float=clampf(channel(skill,0,0.0)/100.0,0.0,1.0)
	var defense: float=clampf(channel(skill,1,0.0)/100.0,0.0,1.0)
	var pacing: float=clampf(channel(skill,2,0.0)/100.0,0.0,1.0)
	speed_scale=clampf(speed_scale*(1.0+0.10*offense),0.65,1.42)
	guard_scale=clampf(guard_scale*(1.0+0.15*defense),0.65,1.70)
	efficiency_scale=clampf(efficiency_scale*(1.0-0.10*pacing),0.65,1.30)
	recovery=clampf(recovery*(1.0+0.10*pacing),6.0,24.0)
	health = max_health
	stamina = max_stamina*(1.0-0.55*tired)
	state = IDLE
	age = 0.0
	duration = 0.0
	contact = 0.0
	emitted = false
	physical_hits=0
	physical_resolved=false
	guarding = false
	regen_delay = 0.0
	side = 1
	hits = 0
	clean_hits=0
	blocks=0
	attacks_started=0
	energy_spent=0.0
	ko_source.clear()
	ko_side = 1.0
	ko_heavy = false
	ko_landed = false
	ground_used = false
	ground_hits = 0
	knockdowns = 0
	balance=1.0
	balance_delay=0.0

func spend(cost: float) -> bool:
	if stamina+0.0001<cost:
		return false
	stamina = maxf(0.0,stamina-cost)
	energy_spent+=cost
	regen_delay = 0.68
	return true

func action_cost(action: int) -> float:
	var base: float = 9.0 if action==QUICK else (20.0 if action==HEAVY else 30.0 if action==FINISH else 15.0)
	return base*efficiency_scale

func block_cost(amount: float) -> float:
	return amount*0.82/guard_scale

func begin(action: int) -> bool:
	if state!=IDLE or guarding:
		return false
	if action not in [QUICK,HEAVY,DODGE,FINISH]:
		return false
	if not spend(action_cost(action)):
		return false
	state = action
	if action in [QUICK,HEAVY]:
		attacks_started+=1
	age = 0.0
	emitted = false
	physical_hits=0
	physical_resolved=false
	duration = (0.50 if action==QUICK else (0.88 if action==HEAVY else FINISH_LENGTH if action==FINISH else 0.48))/speed_scale
	contact = duration*float(FINISH_CUES[-1]) if action==FINISH else (0.19 if action==QUICK else 0.38)/speed_scale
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
		IDLE: return (0.52 if guarding else 1.0)*mobility_scale
		QUICK: return 0.20
		HEAVY: return 0.12
		DODGE: return (1.55 if age<duration*0.70 else 0.35)*mobility_scale
		_: return 0.0

# Returns the attack exactly once at its contact frame. Recovery is mandatory.
func tick(dt: float) -> int:
	if dt<=0.0 or state==KO:
		return IDLE
	regen_delay = maxf(0.0,regen_delay-dt)
	balance_delay=maxf(0.0,balance_delay-dt)
	if balance_delay<=0.0 and state==IDLE:
		balance=minf(1.0,balance+dt*0.28*stability_scale)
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
	return (11.0 if action==QUICK else FINISH_DAMAGE if action==FINISH else 22.0)*damage_scale

# Geometry is evaluated separately at the actual contact frame.
static func in_range(origin: Vector3, yaw: float, target: Vector3, action: int) -> bool:
	var offset := target-origin
	offset.y = 0.0
	var reach := 1.30 if action==QUICK else 1.42
	return offset.length()<=reach and offset.length()>0.01 and Vector3.FORWARD.rotated(Vector3.UP,yaw).dot(offset.normalized())>=0.58

# The return value is for audiovisual feedback: miss/dodge/block/hit/ko.
func receive(amount: float, heavy: bool, facing: bool = true, physical: bool = false) -> String:
	if state in [KO,DOWN,GETUP] or amount<=0.0:
		return "miss"
	if evading() and not physical:
		return "dodge"
	var blocked := guarding and facing
	var was_guarded:=blocked
	if blocked:
		var cost := block_cost(amount)
		if spend(cost):
			blocks+=1
			health = maxf(0.0,health-amount*0.13)
		else:
			energy_spent+=stamina
			stamina = 0.0
			guarding = false
			blocked = false
	if not blocked:
		health = maxf(0.0,health-amount)
		guarding = false
		state = STAGGER
		age = 0.0
		duration = (0.34 if heavy else 0.20)/clampf(stability_scale,0.80,1.25)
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
		balance=maxf(0.0,balance-amount/(max_health*stability_scale)*(1.9 if heavy else 1.35)*(1.0+tired*0.6))
		balance_delay=1.1
		if not was_guarded and (balance<=0.14 or (heavy and amount>=max_health*0.16*stability_scale and (health<=max_health*0.72 or amount>=max_health*0.26*stability_scale or stamina<=max_stamina*0.24))):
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
	ground_hits=0
	ko_landed=false
	knockdowns+=1
	guarding=false
	ko_heavy=heavy
	balance=0.0

func can_finish() -> bool:
	return state==DOWN and ko_landed and age>=0.65 and age<duration-0.30 and not ground_used

func receive_finish(amount: float,series: bool=false) -> String:
	# Only the authored sequence can continue an already used follow-up.
	# A new action cannot consume another series in the same knockdown.
	if amount<=0.0 or state!=DOWN or not ko_landed or ground_hits>=FINISH_CUES.size():
		return "miss"
	if not can_finish() and not (series and ground_used and ground_hits>0):
		return "miss"
	ground_used=true
	ground_hits+=1
	health=maxf(0.0,health-amount)
	if health<=0.0:
		state=KO
		age=0.0
		ko_heavy=true
		return "ko"
	return "ground_hit"

# Temporary workload is transferred back to the athlete exactly once.
func workout_fatigue() -> Array:
	var lost_hp: float=maxf(0.0,max_health-health)
	var load: float=clampf(energy_spent*0.055+lost_hp*0.13+float(knockdowns)*1.5,0.0,32.0)
	var result: Array=[]
	for weight in [0.65,0.85,1.0,0.50,0.85,0.90]:
		result.append(load*float(weight))
	result.append(clampf(energy_spent*0.035+lost_hp*0.035,0.0,24.0))
	return result
