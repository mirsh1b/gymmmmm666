extends RefCounted
# Tactical choices only. Fighter owns all costs, damage, recovery and hit windows.
# No access to input, no teleporting, no hidden bonuses. The AI sees delayed
# snapshots of the opponent's visible actions, then commits to a decision.
const Fighter = preload("res://combat_fighter.gd")
const Personalities = preload("res://combat_personalities.gd")
const NAMES = ["Новичок","Подвижный","Силовой","Давление","Контратакующий"]
const DESCRIPTIONS = [
	"Осторожный · простые атаки",
	"Дистанция · уклонения",
	"Тяжёлые удары · блок",
	"Темп · серии",
	"Выжидание · контратаки"
]
# distance, reaction seconds, aggression, heavy fraction, defence, dodge
# fraction, reserve stamina fraction, circle tendency, burst length
const STYLES = [
	[1.10,0.27,0.48,0.12,0.37,0.22,0.25,0.28,1],
	[1.23,0.15,0.66,0.19,0.67,0.71,0.34,0.88,2],
	[1.03,0.21,0.69,0.65,0.69,0.13,0.31,0.16,1],
	[0.94,0.19,0.86,0.32,0.43,0.24,0.23,0.34,3],
	[1.15,0.13,0.47,0.29,0.78,0.43,0.35,0.58,2]
]
const SAMPLE = 0.04
var style := 0
var config: Array = []
var personality_id := -1
var style_title := ""
var style_description := ""
var pause_factor := 1.0
var counter_bias := 0.15
var retreat_bias := 0.8
var guard_patience := 1.0
var rhythm := 1.0
var advantage_pressure := 0.0
var rng := RandomNumberGenerator.new()
var clock := 0.0
var sample_at := 0.0
var history: Array[Dictionary] = []
var seen: Dictionary = {}
var decision_at := 0.0
var guard_until := 0.0
var dodge_vector := Vector3.ZERO
var circle_side := 1.0
var circle_until := 0.0
var attack_serial := 0
var previous_state := Fighter.IDLE
var previous_age := 0.0
var handled_attack := -1
var quick_habit := 0.0
var heavy_habit := 0.0
var guard_habit := 0.0
var resting := false
var burst_left := 0
var previous_own := Fighter.IDLE
var counters := 0
var attacks := 0
var blocks := 0
var dodges := 0
var rests := 0
var intent := "Подход"

func configure(profile: Dictionary, seed_value: int, slot: int = -1) -> void:
	style = clampi(int(profile.get("style",0)),0,STYLES.size()-1)
	config = STYLES[style].duplicate()
	rng.seed = seed_value
	# Small persistent personality variation, never a physical-stat bonus.
	var identity := absi(str(profile.get("name","")).hash())
	config[0] = clampf(float(config[0])+float(identity%7-3)*0.012,0.90,1.27)
	config[1] = clampf(float(config[1])+float(identity%5-2)*0.008,0.12,0.31)
	config[2] = clampf(float(config[2])+float(identity%9-4)*0.012,0.35,0.92)
	personality_id = -1
	style_title = NAMES[style]
	style_description = DESCRIPTIONS[style]
	pause_factor = 1.19 if style==0 else 1.0
	counter_bias = 0.30 if style==4 else 0.15
	retreat_bias = 0.8
	guard_patience = 1.0
	rhythm = 1.0
	advantage_pressure = 0.0
	if slot>=0 or str(profile.get("id","")).begins_with("district_"):
		personality_id = Personalities.index_for(profile,slot)
		var row: Array = Personalities.ROSTER[personality_id]
		style_title = str(row[0])
		style_description = str(row[1])
		style = int(row[2])
		config = row.slice(3,12)
		pause_factor = float(row[12])
		counter_bias = float(row[13])
		retreat_bias = float(row[14])
		guard_patience = float(row[15])
		rhythm = float(row[16])
		advantage_pressure = float(row[17])
	clock = 0.0
	sample_at = 0.0
	history.clear()
	seen.clear()
	decision_at = 0.40
	guard_until = 0.0
	dodge_vector = Vector3.ZERO
	circle_side = -1.0 if rng.randf()<0.5 else 1.0
	circle_until = 0.0
	attack_serial = 0
	previous_state = Fighter.IDLE
	previous_age = 0.0
	handled_attack = -1
	quick_habit = 0.0
	heavy_habit = 0.0
	guard_habit = 0.0
	resting = false
	burst_left = 0
	previous_own = Fighter.IDLE
	counters = 0
	attacks = 0
	blocks = 0
	dodges = 0
	rests = 0
	intent = "Подход"

func name_of_style() -> String:
	return style_title

func observe(other: Fighter, distance: float, dt: float) -> void:
	if clock+0.00001>=sample_at:
		sample_at = clock+SAMPLE
		var is_attack := other.state in [Fighter.QUICK,Fighter.HEAVY]
		if is_attack and (other.state!=previous_state or other.age+0.001<previous_age):
			attack_serial += 1
		previous_state = other.state
		previous_age = other.age
		history.append({"time":clock,"state":other.state,"age":other.age,"duration":other.duration,"contact":other.contact,"emitted":other.emitted,"guard":other.guarding,"serial":attack_serial,"distance":distance})
	var ready := clock-float(config[1])
	while not history.is_empty() and float(history[0].time)<=ready+0.00001:
		var old_serial: int = int(seen.get("serial",0))
		seen = history.pop_front()
		if int(seen.serial)>old_serial:
			quick_habit = quick_habit*0.76+(0.24 if int(seen.state)==Fighter.QUICK else 0.0)
			heavy_habit = heavy_habit*0.76+(0.24 if int(seen.state)==Fighter.HEAVY else 0.0)
	if not seen.is_empty():
		guard_habit = lerpf(guard_habit,1.0 if bool(seen.guard) else 0.0,1.0-exp(-dt*0.85))

func start_attack(own: Fighter, action: int, counter: bool) -> bool:
	own.set_guard(false)
	if not own.begin(action):
		return false
	attacks += 1
	if counter:
		counters += 1
	intent = "Контратака" if counter else ("Сильный удар" if action==Fighter.HEAVY else "Быстрый удар")
	if burst_left<=0:
		burst_left = int(config[8])
	burst_left -= 1
	# A series still has full mandatory Fighter recovery between blows.
	var pause := rng.randf_range(0.10,0.25) if burst_left>0 else rng.randf_range(0.38,0.72)
	if personality_id<0 and style==0:
		pause += 0.19
	elif personality_id>=0:
		pause *= pause_factor
	decision_at = clock+own.duration+pause
	return true

func safe_move(v: Vector3, pos: Vector3, center: Vector3, radius: float) -> Vector3:
	var radial := pos-center
	radial.y = 0.0
	if radial.length()>radius-0.42 and v.dot(radial)>0.0:
		var inward := -radial.normalized()
		v = v.slide(-inward)+inward*0.43
	return v.limit_length(1.0)

func step(dt: float, own: Fighter, other: Fighter, pos: Vector3, target: Vector3, center: Vector3, radius: float, ground_gap: float, attacks_allowed: bool = true) -> Vector3:
	if dt<=0.0 or config.is_empty():
		return Vector3.ZERO
	clock += dt
	var delta := target-pos
	delta.y = 0.0
	var distance := delta.length()
	var forward := delta.normalized() if distance>0.001 else Vector3.FORWARD
	var lateral := Vector3.UP.cross(forward)*circle_side
	observe(other,distance,dt)
	if own.state!=previous_own:
		if own.state in [Fighter.STAGGER,Fighter.DOWN,Fighter.GETUP]:
			guard_until = 0.0
			burst_left = 0
			decision_at = maxf(decision_at,clock+0.18)
		previous_own = own.state
	if own.state==Fighter.DODGE:
		return safe_move(dodge_vector,pos,center,radius)
	if own.state!=Fighter.IDLE:
		return Vector3.ZERO
	var reserve := float(config[6])
	var energy := own.stamina/maxf(own.max_stamina,1.0)
	if not resting and energy<reserve:
		resting = true
		rests += 1
		burst_left = 0
	if resting and energy>reserve+0.22:
		resting = false
	if other.state in [Fighter.DOWN,Fighter.GETUP,Fighter.KO]:
		# A grounded opponent is a short, explicit tactical opportunity. Every
		# personality may take it; aggression changes the decision, not access
		# to the move. Do not reserve the cost of an unrelated quick punch.
		own.set_guard(false)
		guard_until = 0.0
		burst_left = 0
		intent = "Пауза"
		if attacks_allowed and not resting and other.can_finish():
			var finish_cost := own.action_cost(Fighter.FINISH)
			if own.stamina>=finish_cost+2.0:
				if ground_gap>0.94:
					intent = "Добивание · сближение"
					return safe_move(forward*0.78,pos,center,radius)
				if clock>=decision_at:
					# Try promptly while the knockdown window is still open.
					# Cautious fighters are less eager, but never excluded.
					var chance := clampf(0.52+float(config[2])*0.34,0.58,0.84)
					decision_at = clock+0.38
					if rng.randf()<chance and start_attack(own,Fighter.FINISH,false):
						intent = "Добивание"
						return Vector3.ZERO
		return safe_move(-forward*0.40,pos,center,radius) if distance<1.10 else Vector3.ZERO
	# An observed windup may be defended once, and only if enough reaction
	# time remains. Quick blows can beat a slow fighter's reaction.
	if not seen.is_empty() and int(seen.state) in [Fighter.QUICK,Fighter.HEAVY] and not bool(seen.emitted) and int(seen.serial)!=handled_attack:
		handled_attack = int(seen.serial)
		var remaining := float(seen.contact)-float(seen.age)-(clock-float(seen.time))
		var threat := distance<=1.50 and remaining>0.018
		var chance := clampf(float(config[4])+heavy_habit*0.12+quick_habit*0.07,0.0,0.88)
		if threat and rng.randf()<chance:
			var heavy: bool = int(seen.state)==Fighter.HEAVY
			var block_cost := own.block_cost(other.attack_damage(Fighter.HEAVY if heavy else Fighter.QUICK))
			var dodge_chance := float(config[5])
			if heavy_habit>0.45:
				dodge_chance = minf(0.87,dodge_chance+0.12)
			if attacks_allowed and own.stamina>=own.action_cost(Fighter.DODGE) and remaining>=0.075 and rng.randf()<dodge_chance:
				own.set_guard(false)
				if own.begin(Fighter.DODGE):
					dodge_vector = safe_move((lateral*0.76-forward*0.64).normalized(),pos,center,radius)
					dodges += 1
					intent = "Уклонение"
					decision_at = clock+own.duration+0.12
					return dodge_vector
			if own.stamina>=maxf(5.0,block_cost+1.0):
				guard_until = clock+remaining+rng.randf_range(0.10,0.22)*guard_patience
				blocks += 1
				burst_left = 0
				intent = "Блок"
	if clock<guard_until and own.stamina>=5.0:
		own.set_guard(true)
		return safe_move(-forward*0.26+lateral*0.15,pos,center,radius)
	own.set_guard(false)
	if resting:
		intent = "Восстановление"
		var escape := -forward*retreat_bias+lateral*0.45 if distance<1.82 else lateral*0.42
		return safe_move(escape,pos,center,radius)
	if clock>=circle_until:
		circle_until = clock+rng.randf_range(0.75,1.55)*rhythm
		if rng.randf()<0.33:
			circle_side *= -1.0
		lateral = Vector3.UP.cross(forward)*circle_side
	var preferred := float(config[0])
	var approach := clampf((distance-preferred)*3.2,-0.75,1.0)
	var strafe := float(config[7])*(0.30 if absf(distance-preferred)>0.38 else 0.72)
	var move := safe_move(forward*approach+lateral*strafe,pos,center,radius)
	intent = "Сближение" if approach>0.25 else ("Дистанция" if approach< -0.25 else "Манёвр")
	if not attacks_allowed or clock<decision_at or distance>1.40:
		return move
	# Delayed read of the previous strike's recovery; no input prediction.
	var counter := false
	var opponent_guard := false
	if not seen.is_empty():
		opponent_guard = bool(seen.guard)
		var observed_age := float(seen.age)+clock-float(seen.time)
		counter = int(seen.state) in [Fighter.QUICK,Fighter.HEAVY] and bool(seen.emitted) and observed_age<float(seen.duration)-0.07
	var chance := float(config[2])+(counter_bias if counter else 0.0)
	if personality_id>=0:
		var lead := own.health/maxf(own.max_health,1.0)-other.health/maxf(other.max_health,1.0)
		chance += advantage_pressure*clampf(lead,0.0,0.5)
	if burst_left>0:
		chance += 0.19
	if opponent_guard:
		chance *= 0.52
	if guard_habit>0.48 and opponent_guard:
		chance *= 0.66
	if style==4 and not counter:
		chance *= 0.78
	decision_at = clock+rng.randf_range(0.14,0.26)
	if rng.randf()>=clampf(chance,0.05,0.94):
		return move
	var heavy_chance := float(config[3])+(0.13 if counter else 0.0)
	if opponent_guard:
		heavy_chance *= 0.42
	if energy<reserve+0.19:
		heavy_chance *= 0.28
	var action := Fighter.HEAVY if own.stamina>=own.action_cost(Fighter.HEAVY)+own.max_stamina*reserve*0.50 and rng.randf()<heavy_chance else Fighter.QUICK
	var reach := 1.38 if action==Fighter.HEAVY else 1.26
	if distance<=reach and own.stamina>=own.action_cost(action)+own.max_stamina*reserve*0.30:
		if start_attack(own,action,counter):
			return forward*0.30
	return move
