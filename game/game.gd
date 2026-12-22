extends Node3D
const ClubUI=preload("res://club_ui.gd")
const Origins = preload("res://npc_origins.gd")
signal return_to_menu
signal quit_requested

const Yard = preload("res://yard.gd")
const YardAudio = preload("res://yard_audio.gd")
const MovementGuard = preload("res://movement_guard.gd")
const CharacterCollision=preload("res://character_collision.gd")
const LocomotionSteering = preload("res://locomotion_steering.gd")
var walk_angular_velocity: float=0.0
var walk_motion_direction: Vector3=Vector3.FORWARD
var walk_gait_direction: Vector2=Vector2(0.0,-1.0)
const OnlineClient = preload("res://online_client.gd")
const RemoteAthlete = preload("res://remote_athlete.gd")
const NPCCrowd = preload("res://npc_crowd.gd")
const GangSystem = preload("res://gang_system.gd")
var npc_crowd: NPCCrowd
const NPCDialogue = preload("res://npc_dialogue.gd")
const NPCInvitation = preload("res://npc_invitation.gd")
var npc_invitation := NPCInvitation.new()
var invitation_panel: Control
var invitation_text: Label
var invitation_timer: Label
var npc_dialogue: NPCDialogue
const NPCInfo = preload("res://npc_info.gd")
var npc_info: NPCInfo
var watch_id := -1
var watch_button: Button
var duel_panel: Control
var duel_label: Label
var duel_cancel: Button
var duel_ui_clock := 0.0
var talk_button: Button
const CombatSession = preload("res://combat_session.gd")
var combat: CombatSession
var combat_button: Button
var talk_clock := 0.0
var talk_wait_left := 0.0
const LiveArena = preload("res://arena_director.gd")
var arena: LiveArena
const PartyController=preload("res://party_controller.gd")
var party: PartyController
const FightLeague = preload("res://combat_league.gd")
const LeagueMenu = preload("res://combat_league_menu.gd")
var fight_league := FightLeague.new()
var league_menu: LeagueMenu
const Athlete = preload("res://athlete.gd")
const Genetics = preload("res://genetics.gd")
var height_cm: int = Genetics.REFERENCE_HEIGHT
const WalkStyle = preload("res://walk_style.gd")
const RunStyle = preload("res://run_style.gd")
var run_style_id := 0
var run_style_select: OptionButton
var run_style_description: Label
const WalkPreview = preload("res://walk_style_preview.gd")
var walk_style_id := 0
var walk_style_select: OptionButton
var walk_style_description: Label
var walk_style_preview: WalkPreview
const HeadAccessories = preload("res://head_accessories.gd")
const Cosmetics = preload("res://cosmetic_catalog.gd")
const Economy = preload("res://economy.gd")
var economy := Economy.new()
var wallet_label: Label
var wallet_history_label: Label
var contract_label: Label
var recovery_actions: HFlowContainer
var recovery_water_button: Button
var recovery_food_button: Button
var recovery_shop_button: Button
var duel_reward_pending := false
var duel_reward_key := ""
var wardrobe_wallet: Label
var wardrobe_save: Button
const Progression = preload("res://progression.gd")
const WorkoutPerformance = preload("res://performance.gd")
const Balance = preload("res://training_balance.gd")
const RecordBook = preload("res://record_book.gd")
const PCSettings=preload("res://pc_desktop.gd")
const PCPanel=preload("res://desktop_settings_panel.gd")
const UI=preload("res://ui_motion.gd")
const SaveSlots = preload("res://save_slots.gd")
const PASSIVE_RECOVERY = 1.5
const REST_RECOVERY = 5.0
const CONTROL_INTERVAL = 0.65
const NAMES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе", "Приседания со штангой"]
const GRIPS = ["Обычный", "Широкий", "На бицепс"]
const Stations = preload("res://station_layout.gd")
const MUSCLES = ["Спина", "Грудь", "Плечи", "Сгибатели рук", "Трицепсы", "Кор"]
const HINTS = [
	"Пробел — тяни вверх. Shift — гаси раскачку. Отпусти пробел для плавного опускания в полный вис.",
	"Пробел — жми вверх. Shift — держи корпус ровным. Опускайся до нижней точки.",
	"Пробел — высокая тяга. Когда перекладина у нижней части груди, нажми Shift, продолжая усилие.",
	"Пробел — подними ноги. Удерживай усилие; Shift — поправь форму, когда ноги опускаются.",
	"Пробел — подними прямое тело. Shift — поправь горизонталь. Слабая спина не даст войти в положение.",
	"Пробел — дожим на брусьях. Shift — стабилизируй корпус.",
	"Пробел — жми штангу. Отпусти для опускания. Не хватит силы — штанга упадёт на грудь!",
	"Пробел — раскачка. Shift на достаточном разгоне — отпустить турник. Shift в конце вращения — поймать.",
	"Пробел — мощная раскачка. Shift — отпускание и повторно захват в конце оборота.",
	"Пробел — начать вис. Отпускать можно. Если хват ослабеет, сорвёшься.",
	"Пробел — подними таз и подтяни колени к груди. Shift — держи форму.",
	"Пробел — подними спину горизонтально, колени согнуты. Shift — держи форму.",
	"Пробел — выпрями одну ногу. Shift — удерживай горизонталь.",
	"Пробел — выпрями ноги врозь. Shift — удерживай горизонталь.",
	"Пробел — перенеси вес на прямые руки, подтяни колени. Shift — баланс.",
	"Пробел — оторви ноги и держи прямое тело. Shift — баланс.",
	"Пробел — выйди в стойку. Shift — корректируй баланс до потери формы.",
	"Пробел — тяни, Shift — сначала переведи один локоть, затем дожим двумя руками.",
	"Пробел — накопи раскачку и тяни. Shift в момент перехода, затем дожим.",
	"Пробел — тяга одной рукой. Shift точно в зоне перехода. Свободная рука не помогает.",
	"Пробел — подними тело боком на стойке турника. Shift — сохраняй горизонталь.",
	"Пробел — войди в передний вис, затем тяни к перекладине. Shift — держи корпус. Отпусти пробел для опускания.",
	"Пробел — встать. Отпусти для глубокого приседа. Shift — контроль техники. Повтор засчитывается только после полного подъёма."
]
var slot_index := -1
var nickname: String = "Игрок"
var save_store: SaveSlots = SaveSlots.new()
var returning_to_menu := false
var session_ready := false
var online_connection: OnlineClient
var remote_players: Dictionary = {}
var online_label: Label
var net_timer := 0.0
var net_walk_speed := 0.0
var character_collision_cooldown:=0.0
var collision_recoil_velocity:=Vector3.ZERO
var collision_fall_time: float=-1.0
var collision_fall_direction:=Vector3.ZERO
var collision_fall_heavy:=false
var world_weather_revision := -1

var strength: Array = [32.0, 30.0, 28.0, 30.0, 28.0, 30.0]
var endurance: Array = [32.0, 42.0, 32.0, 32.0, 42.0, 26.0]
var fatigue: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var work: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pending_work: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var earned_work: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pending_endurance: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pending_growth: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var earned_endurance: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var earned_growth: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var recent_dose: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var recent_grip := 0.0
var recent_power := 0.0
var record_book: RecordBook
# Legacy combat modules read this alias; there is only one real window.
var tree_panel: Control:
	get: return record_book
var last_j := false
var credited_hold := 0.0
var control_cooldown := 0.0
var resting := false
const AUTOSAVE_INTERVAL := 30.0
const AUTOSAVE_RETRY_INTERVAL := 5.0
var autosave_clock := 0.0
var recovery_save_timer := 0.0
var recovery_label: Label
var visual_settings: Control
var pause_panel: Control
var pause_actions: VBoxContainer
var pause_confirmation: VBoxContainer
var pause_resume: Button
var pause_cancel_exit: Button
var pause_confirm_exit: Button
var pause_save_button: Button
var pause_notice: Label
var pause_exit_text: Label
var pause_exit_kind := ""
var pause_settings_return := false
var pause_busy := false
const PhysiqueStudio=preload("res://physique_studio.gd")
var physique_studio: PhysiqueStudio
var weather_select: OptionButton
var quality_select: OptionButton
var time_select: OptionButton
var graphics_options: Dictionary = {}
var graphics_info: Label
var pc_panel: PCPanel
var pc_stats_clock: float=0.0
const FaceDamage=preload("res://face_damage.gd")
var face_damage: Array=[0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0]
var injury_save_clock:=0.0
var skin_pump: float = 0.0
const Physique=preload("res://anatomical_physique.gd")
var physique: Dictionary={}
var physique_preview: Dictionary={}
var local_pump: Array=Physique.zero6()
var skin_sweat:=0.0
var tone_select: OptionButton
var visual_notice: Label
var last_t := false
var records: Dictionary = {}
var record_details: Dictionary = {}
var progress_history: Array = []
var record_history: Array = []
var set_record_before := -1.0
var set_record_after := 0.0
var record_popup: Control
var record_popup_text: Label
var record_sound: AudioStreamPlayer
var record_popup_time := 0.0
var set_quality_sum := 0.0
var set_quality_units := 0.0
var mastery: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var mastery_work_seconds: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pending_mastery_seconds := 0.0
var mastered: Array = [false, false, false, false, false, false, true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true]
var station := -1
var station_id := -1
var slip_origin := Vector3.ZERO
var floor_position := Vector3.ZERO
var left_panel: Control
var right_panel: Control
var readiness_panel: Control
var readiness_title: Label
var readiness_summary: Label
var readiness_meter: ProgressBar
var readiness_lines: Array[Label] = []
var readiness_tip: Label
var readiness_timing: Label
var readiness_timing_bar: ProgressBar
var bottom_panel: Control
var hud_tools: Control
var tools_disclosure: Button
var tools_expanded:=false
var hud_visual_row: HFlowContainer
var active_set_actions: HBoxContainer
var hud_text_index: int = 0
var gait_preview_button: Button
var hud_root: Control
var hud_top: VBoxContainer
var readiness_details: VBoxContainer
var readiness_toggle: Button
var readiness_expanded := false
var floor_button: Button
var effort_button: Button
var finish_attempt: Button
var station_button: Button
var station_open_for_training := false
var preparation_finish: Button
var front_select: OptionButton
var muscle_up_select: OptionButton
var kip_charge := 0.0
var rest_button: Button
var exit_button: Button
var scale_active := false
var dip_lowered := false
var trick_phase := 0
var trick_time := 0.0
var trick_power := 0.0
var death_time := 0.0
var death_origin := Vector3.ZERO
var deaths := 0
var respawn_text: Label
var last_f := false
var toast := ""
var toast_time := 0.0
var slip_time := 0.0
var effort_controls: Control
var free_controls: Control
var weight_row: Control
var preview_button: Button
var preview_stage: int = -1
var last_f2 := false
const PREVIEW_STAGES = [0.0,0.5,1.0,1.3,1.6]
const PREVIEW_MASS = [50,75,100,115,130]
var growth: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var grip := 0
var grip_strength := WorkoutPerformance.BASE_GRIP
var grip_endurance := WorkoutPerformance.BASE_GRIP_ENDURANCE
var grip_fatigue := 0.0
var explosive_power := WorkoutPerformance.BASE_POWER
var power_fatigue := 0.0
var pending_grip := 0.0
var earned_grip := 0.0
var pending_power := 0.0
var earned_power := 0.0
var ascent_time := 0.0
var last_ascent_time := 0.0
var performance_label: Label
var motion_label: Label
var mounted := false
var mount_blend := 0.0
var mount_from := Vector3.ZERO
var dismounting := false
var dismount_elapsed := 0.0
var dismount_start_blend := 0.0
var dismount_from := Vector3.ZERO
var dismount_to := Vector3.ZERO
var dismount_yaw := 0.0
const EQUIPMENT_MOUNT_DURATION := 0.62
const EQUIPMENT_DISMOUNT_DURATION := 0.62
var equipment_entry_variant := 0
var bench_entry_variant := 0
var last_e := false
const PlateLoad = preload("res://plate_load.gd")
var bench_weight := 50.0
var squat_weight := 20.0
var character_panel: Control
var character_summary: Label
var character_stats: Array[Label]=[]
var character_strength: Array[Label]=[]
var character_endurance: Array[Label]=[]
var character_values: Array[Label]=[]
var character_bars: Array[ProgressBar]=[]
var exercise_focus: Label
var bench_stack: Array = [15.0]
var bench_plate_panel: VBoxContainer
var bench_plate_select: OptionButton
var bench_plate_summary: Label
var bench_add: Button
var bench_remove: Button
var bench_clear: Button
var grip_button: Button
var interact_button: Button
var body_label: Label
var bench_failed := false
var walk_pos := Vector3(0,0,3.8)
var exercise := 0
var mass := 0.0
var height := 0.0
var sway := 0.0
var form := 1.0
var velocity := 0.0
var reps := 0
var hold_time := 0.0
var best_hold := 0.0
var hold_broken := false
var reached_top := false
var transitioned := false
var active := false
var failed := false
var technique := 1.0
var first_tired := -1
var effort_touch := false
var hang_wait_release := false
var control_touch := false
var previous_control := false
var message := "Выбери упражнение и начинай."
var total_training := 0.0
var yard: Yard
var courtyard_audio: YardAudio
var audio_button: Button
var camera_button: Button
var athlete: Athlete
var status: Label
var contact_panel: Control
var contact_title: Label
var contact_name: String = ""
var training_header: HBoxContainer
var movement_name: Label
var record_name: Label
var output_state: Label
var fatigue_meter: ProgressBar
var fatigue_strip: HBoxContainer
var fatigue_title: Label
var reserve_title: Label
var reserve_meter: ProgressBar
var station_heading: Label
var counter: Label
var hint: Label
var goal: Label
var weight_text: Label
var stats: Array[Label] = []
var bars: Array[ProgressBar] = []
var load_bars: Array[ProgressBar] = []
var load_label: Label
var last_load: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var exercise_buttons: Array[Button] = []
var minus: Button
var plus: Button
var hud_timer := 0.0
var hairstyle: int = 2
var wardrobe_open: bool = false
var wardrobe_selection: int = 2
var outfit: Array = [0,0,0,0]
var outfit_preview: Array = [0,0,0,0]
var outfit_selects: Array[OptionButton] = []
var hair_select: OptionButton
var outfit_note: Label
var wardrobe_panel: Control
var wardrobe_buttons: Array[Button] = []
var wardrobe_title: Label
var wardrobe_open_button: Button
var wardrobe_yaw: float = 0.0
var wardrobe_zoom: float = 4.2
var wardrobe_rotation: float = 0.0

func _ready() -> void:
	load_game()
	capture_progress(true)
	yard = Yard.new()
	add_child(yard)
	yard.weather.load_preferences()
	apply_desktop_settings(PCSettings.load_values())
	if is_instance_valid(online_connection):
		sync_world_weather()
	athlete = Athlete.new()
	add_child(athlete)
	athlete.set_height_cm(height_cm)
	# The owner inspects this athlete up close; Ultra uses the dense mesh.
	athlete.anatomical_model.set_high_geometry(true)
	athlete.anatomical_model.set_physique(physique,growth)
	if is_instance_valid(online_connection) and online_connection.role == "guest":
		walk_pos.x = 1.6
	athlete.position = walk_pos
	athlete.anatomical_model.set_face_damage(face_damage)
	athlete.anatomical_model.set_hairstyle(hairstyle)
	athlete.anatomical_model.set_outfit(outfit)
	athlete.set_walk_style(walk_style_id)
	athlete.set_run_style(run_style_id)
	athlete.set_bench_stack(bench_stack,bench_weight)
	courtyard_audio = YardAudio.new()
	add_child(courtyard_audio)
	build_hud()
	npc_crowd = NPCCrowd.new()
	add_child(npc_crowd)
	npc_crowd.setup(self)
	combat = CombatSession.new()
	add_child(combat)
	combat.setup(self)
	arena=LiveArena.new()
	add_child(arena)
	arena.setup(self)
	party=PartyController.new()
	hud_root.add_child(party)
	party.setup(self)
	league_menu = LeagueMenu.new()
	hud_root.add_child(league_menu)
	league_menu.setup(self)
	league_menu.visibility_changed.connect(sync_hud_visibility)
	if not fight_league.pending.is_empty():
		fight_league.recover_interrupted(combat.roster())
		if not OS.get_cmdline_user_args().has("--benchmark"):
			save_game()
	apply_hud_text_scale()
	refresh_hud()
	session_ready = is_instance_valid(record_book) and is_instance_valid(status) and is_instance_valid(athlete) and is_instance_valid(yard.camera)
	combat_button.visible = combat.can_start()

func weights(phase: int = -1) -> Array:
	return Balance.exercise_weights(exercise,grip,transitioned if phase == -1 else phase == 1)

func capacity(w: Array) -> float:
	var result := 1000.0
	for i in range(6):
		if float(w[i]) >= 0.48:
			result = minf(result, float(strength[i]) * (1.0 - float(fatigue[i]) * 0.0065) / float(w[i]))
	return result

func body_mass() -> float:
	return Balance.body_mass(growth)

func bench_limit(rested: bool = false) -> float:
	var chest := float(strength[1]) / 30.0
	var triceps := float(strength[4]) / 28.0
	var shoulders := float(strength[2]) / 28.0
	var potential := 57.0 * minf(chest, minf(triceps * 1.08, shoulders * 1.40))
	var tired := 0.0 if rested else maxf(float(fatigue[1]), maxf(float(fatigue[4]) * 0.85, float(fatigue[2]) * 0.5))
	return potential * (1.0 - tired * 0.0065)

func visual_strength_ratio() -> float:
	if not mounted:
		return 1.65
	if exercise==9:
		return clampf(WorkoutPerformance.grip_ratio(grip_strength,grip_fatigue,grip_load()),0.0,4.0)
	return clampf((squat_capacity() if exercise==Balance.SQUAT else (bench_limit() if exercise==6 else capacity(weights())))/maxf(demand(),1.0),0.0,4.0)

func squat_capacity(rested: bool=false) -> float:
	return Balance.squat_capacity(physique.get("groups",[]),float(strength[5]),0.0 if rested else float(fatigue[5]))

func demand(phase: int = -1) -> float:
	return Balance.exercise_demand(exercise,mass,body_mass(),transitioned if phase == -1 else phase == 1)

# Grip is independent of the six muscle channels used by the body model.
func uses_grip() -> bool:
	return Balance.exercise_uses_grip(exercise)

func grip_load() -> float:
	return Balance.exercise_grip_load(exercise,mass,body_mass(),grip,velocity,transitioned,sway)

func grip_step(dt: float, productive: bool) -> bool:
	var load := grip_load()
	var relative := load / maxf(grip_strength, 1.0)
	var long_set := Balance.pull_set_fatigue(reps) if exercise == 0 else 1.0
	grip_fatigue = minf(100.0, grip_fatigue + WorkoutPerformance.grip_cost(grip_strength, grip_endurance, load) * dt * (1.0 - 0.12 * skill_ratio()) * long_set)
	if WorkoutPerformance.grip_ratio(grip_strength, grip_fatigue, load) < 1.0:
		return false
	if productive:
		pending_grip += dt * clampf((relative - 0.25) / 0.65, 0.0, 1.0)
	return true

func grip_slip() -> void:
	if is_instance_valid(npc_crowd):
		npc_crowd.player_event("fall",athlete.position)
	if is_instance_valid(courtyard_audio):
		courtyard_audio.play_at("landing", athlete.position + Vector3(0,0.2,0), -5.0)
	fail("Хват разжался — сорвался с перекладины.")
	finish_set()
	slip_origin = Stations.center(station_id) if station_id >= 0 else athlete.position
	mounted = false
	slip_time = 0.60
	toast = "Хват разжался — предплечьям нужен отдых."
	toast_time = 2.8
	message = toast
	station = -1
	station_id = -1
	update_racks()
	save_game()

func local_power_fatigue(w: Array) -> float:
	var local := 0.0
	for i in range(6):
		local = maxf(local, float(fatigue[i]) * float(w[i]))
	return maxf(power_fatigue, local * 0.70)

func power_work(dt: float, ratio: float, speed: float, productive: bool = true) -> void:
	if productive:
		pending_power += dt * WorkoutPerformance.power_training_stimulus(exercise, ratio, speed)
	power_fatigue = minf(100.0, power_fatigue + dt * WorkoutPerformance.power_fatigue_rate(exercise, ratio, speed))

func skill_ratio() -> float:
	return Balance.mastery_ratio(float(mastery[exercise]))

func credit_mastery() -> void:
	var work_seconds: float = maxf(0.0, pending_mastery_seconds)
	pending_mastery_seconds = 0.0
	if exercise < 0 or exercise >= Balance.EXERCISE_COUNT or work_seconds <= 0.0:
		return
	mastery_work_seconds[exercise] = minf(Balance.MASTERY_FULL_SECONDS, float(mastery_work_seconds[exercise]) + work_seconds)
	mastery[exercise] = Balance.mastery_gain(exercise, float(mastery_work_seconds[exercise]))

func consume(delta: float, w: Array, factor: float, productive: bool = false) -> void:
	var pull_fatigue := 2.35 * Balance.pull_set_fatigue(reps) if exercise == 0 else 1.0
	Physique.charge(local_pump,w,maxf(0.0,factor*delta))
	if productive:
		pending_mastery_seconds += maxf(delta, 0.0)
	for i in range(6):
		var load := float(w[i]) * factor * delta
		work[i] += load
		if productive:
			var intensity := demand() * float(w[i]) / maxf(float(strength[i]), 1.0)
			pending_work[i] += load * Balance.strength_stimulus(intensity)
			pending_endurance[i] += load * Balance.endurance_stimulus(intensity)
			pending_growth[i] += load * Balance.growth_stimulus(intensity)
		var relative_load := demand() * float(w[i]) / maxf(float(strength[i]), 1.0)
		var cost := load * 145.0 / maxf(float(endurance[i]), 1.0) * WorkoutPerformance.fatigue_factor(relative_load)
		if exercise == 0:
			cost *= pull_fatigue
		elif exercise == 1:
			cost *= 0.85
		elif exercise == 6:
			cost *= clampf(mass / maxf(bench_limit(), 1.0), 0.45, 1.8)
		fatigue[i] = minf(100.0, float(fatigue[i]) + cost * (1.0 - 0.12 * skill_ratio()))
		if fatigue[i] >= 75.0 and first_tired == -1:
			first_tired = i

# A completed clean unit grants capped training stimulus. Failed/partial
# movements, hanging at the top and control spam still fatigue the athlete.
func credit_work(cap_per_unit: float) -> void:
	# Intensity is captured per phase in consume(), so a muscle-up credits
	# both the pulling and pressing muscles instead of just the final phase.
	for i in range(6):
		var strength_dose := minf(float(pending_work[i]), cap_per_unit)
		var endurance_dose := minf(float(pending_endurance[i]), cap_per_unit)
		var growth_dose := minf(float(pending_growth[i]), cap_per_unit)
		var factor := Balance.reserve_factor(float(recent_dose[i]))
		earned_work[i] += strength_dose * factor
		earned_endurance[i] += endurance_dose * factor
		earned_growth[i] += growth_dose * factor
		recent_dose[i] = minf(48.0, float(recent_dose[i]) + maxf(strength_dose, maxf(endurance_dose, growth_dose)))
	var grip_dose := minf(pending_grip, cap_per_unit)
	var power_dose := minf(pending_power, cap_per_unit * 0.65)
	earned_grip += grip_dose * Balance.reserve_factor(recent_grip)
	earned_power += power_dose * Balance.reserve_factor(recent_power)
	recent_grip = minf(48.0, recent_grip + grip_dose)
	recent_power = minf(48.0, recent_power + power_dose)
	discard_pending()

func discard_pending() -> void:
	pending_work.fill(0.0)
	pending_endurance.fill(0.0)
	pending_growth.fill(0.0)
	pending_grip = 0.0
	pending_power = 0.0
	pending_mastery_seconds = 0.0

func decay_training_dose(dt: float) -> void:
	for i in range(6):
		recent_dose[i] = Balance.dose_decay(float(recent_dose[i]), dt)
	recent_grip = Balance.dose_decay(recent_grip, dt)
	recent_power = Balance.dose_decay(recent_power, dt)

func credit_hold() -> void:
	# Two continuous valid seconds are needed before any static stimulus.
	if hold_time - credited_hold >= 2.0:
		credit_mastery()
		credit_work(1.6)
		credited_hold = hold_time

func control_attempt(w: Array, useful: bool) -> bool:
	if control_cooldown > 0.0:
		return false
	control_cooldown = CONTROL_INTERVAL * (1.0 - 0.15 * skill_ratio()) if useful else CONTROL_INTERVAL + 0.25
	# Early corrections cost effort and occupy the timing window.
	consume(0.10 if useful else 0.24, w, 0.55)
	return useful

func max_fatigue() -> float:
	var result := 0.0
	for value in fatigue:
		result = maxf(result, float(value))
	return maxf(result, maxf(grip_fatigue, power_fatigue))

func recover_step(dt: float) -> void:
	if max_fatigue() <= 0.0:
		resting = false
		return
	var rate := REST_RECOVERY if resting else PASSIVE_RECOVERY
	for i in range(6):
		fatigue[i] = move_toward(float(fatigue[i]), 0.0, rate * dt)
	grip_fatigue = move_toward(grip_fatigue, 0.0, rate * dt)
	power_fatigue = move_toward(power_fatigue, 0.0, rate * dt)
	recovery_save_timer += dt
	if recovery_save_timer >= 5.0 or max_fatigue() <= 0.0:
		recovery_save_timer = 0.0
		save_game()
	if max_fatigue() <= 0.0:
		resting = false
		toast = "Мышцы восстановлены."
		toast_time = 2.0

# A periodic durable checkpoint limits crash loss even during long active sets.
# Unsettled repetitions are deliberately not serialized as earned progression.
func advance_autosave(delta: float) -> bool:
	if not session_ready or returning_to_menu:
		return false
	autosave_clock+=maxf(delta,0.0)
	if autosave_clock<AUTOSAVE_INTERVAL:
		return false
	# Failed writes retry after a short cooldown rather than stalling every frame.
	autosave_clock=AUTOSAVE_INTERVAL-AUTOSAVE_RETRY_INTERVAL
	return save_game()

func station_distance() -> float:
	if mounted and station_id >= 0:
		return athlete.position.distance_to(Stations.center(station_id))
	var id := Stations.nearest(athlete.position)
	return athlete.position.distance_to(Stations.center(id)) if id >= 0 else INF

func nearest_station() -> int:
	return Stations.station_type(Stations.nearest(athlete.position))

func remote_occupied_stations() -> Array:
	var occupied: Array = []
	if not is_instance_valid(online_connection) or not online_connection.ready_online:
		return occupied
	for id in online_connection.players:
		if id == online_connection.role:
			continue
		var snapshot: Variant = online_connection.players[id]
		if snapshot is Array:
			var remote_id: int=int(online_connection.player_stations[id]) if online_connection.player_stations.has(id) else Stations.remote_station(snapshot)
			if remote_id >= 0 and not occupied.has(remote_id):
				occupied.append(remote_id)
	return occupied

func all_occupied_stations() -> Array:
	var occupied := remote_occupied_stations()
	if is_instance_valid(npc_crowd):
		occupied.append_array(npc_crowd.occupied())
	return occupied

func update_racks() -> void:
	var occupied := all_occupied_stations()
	var local_rack: int=-1
	if mounted and station_id >= 0:
		occupied.append(station_id)
		if exercise==6:
			local_rack=Stations.rack_index(station_id)
	if is_instance_valid(online_connection) and online_connection.ready_online:
		for row in range(mini(yard.rack_bars.size(),online_connection.rack_stacks.size())):
			if row!=local_rack and online_connection.rack_stacks[row] is Array:
				yard.set_rack_stack(row,online_connection.rack_stacks[row])
	if local_rack>=0:
		yard.set_rack_stack(local_rack,bench_stack)
	# Reservations and rendered bar attachment are different: reserve a
	# rack during entry/exit, but keep its rod visible until it is in hands.
	var carried: Array=occupied.duplicate()
	if mounted and exercise==Balance.SQUAT and station_id>=9:
		if not athlete.bar.visible or smoothstep(0.0,1.0,mount_blend)<Athlete.SQUAT_BAR_CONTACT:
			carried.erase(station_id)
	for id in remote_players:
		var remote=remote_players[id]
		if not is_instance_valid(remote) or remote.snapshot.size()!=19 or int(remote.snapshot[5])!=Balance.SQUAT:
			continue
		var sid: int=Stations.remote_station(remote.snapshot)
		if sid>=9 and not remote.actor.bar.visible:
			carried.erase(sid)
	yard.update_bench_racks(occupied,carried)

func nearby_station_hint(id: int, available: bool) -> String:
	var name_value: String = "Турник" if Stations.station_type(id) == 0 else str(NAMES[Stations.station_type(id)])
	var result: String="%s %d · %s" % [name_value, Stations.number(id), "E — занять" if available else "занят"]
	return result+"\n"+("Тяга, руки, кор — зависит от упражнения" if Stations.station_type(id)==0 else Physique.training_focus(Stations.station_type(id)))

func station_options() -> Array:
	match station:
		0: return [9,0,2,3,4,7,8,10,11,12,13,17,18,19,20,21]
		1: return [1,14,15,16]
		5: return [5]
		6: return [6]
		22: return [22]
		_: return []

# Floor poses face -Z and extend towards +Z (push-up ankles at 1.54 m).
# Test the whole conservative footprint once, at interaction time.
func floor_training_safe(origin: Vector3) -> bool:
	var material: String=yard.park.surface_at(origin)
	for x in [-0.48,0.0,0.48]:
		for z in [-0.40,0.0,0.40,0.80,1.20,1.60,1.92]:
			var point: Vector3=origin+Vector3(x,0,z)*athlete.stature_scale
			if not yard.park.constrain(point).is_equal_approx(point) or walk_blocked(point):
				return false
			if yard.park.surface_at(point)!=material:
				return false
			if Vector2(point.x-yard.scale_position.x,point.z-yard.scale_position.z).length()<0.45:
				return false
	# Detect crossings even when a narrow raised curb is between samples.
	var radius: float=0.56*athlete.stature_scale
	var near_z: float=origin.z-0.44*athlete.stature_scale
	var far_z: float=origin.z+1.98*athlete.stature_scale
	for curb in [4.1,-2.55]:
		if absf(origin.x)<5.6+radius and near_z<float(curb)+0.10 and far_z>float(curb)-0.10:
			return false
	if near_z<2.95 and far_z>-2.75 and absf(absf(origin.x)-5.0)<radius+0.08:
		return false
	return true

func start_floor() -> void:
	if watch_id>=0 or npc_crowd.duel_active():
		return
	if wardrobe_open or record_book.visible or death_time > 0.0 or slip_time > 0.0:
		return
	if mounted:
		toggle_mount()
		return
	if not floor_training_safe(athlete.position):
		message="Здесь неровно или тесно. Перейди на свободный участок резиновой площадки или тренировочный мат [F]."
		toast=message
		toast_time=3.0
		refresh_hud()
		return
	scale_active = false
	floor_position = athlete.position
	station_id = -1
	station = 1
	exercise = 1
	mass = 0.0
	mount_here()

func mount_here() -> void:
	resting = false
	preview_stage = -1
	mounted = true
	dismounting = false
	dismount_elapsed = 0.0
	mount_blend = 0.0
	athlete.equipment_entry_style=equipment_entry_variant
	equipment_entry_variant=(equipment_entry_variant+1)%4
	if exercise==6:
		athlete.bench_entry_style=bench_entry_variant
		bench_entry_variant=(bench_entry_variant+1)%4
	mount_from = athlete.position
	net_walk_speed = 0.0
	walk_motion_direction=Vector3.FORWARD
	walk_gait_direction=Vector2(0.0,-1.0)
	athlete.rotation = Vector3.ZERO
	reset_set()
	if exercise==6:
		bench_stack=PlateLoad.restore(bench_stack,bench_weight)
		mass=PlateLoad.total(bench_stack)
		athlete.set_bench_stack(bench_stack,mass)
	update_racks()
	message = "Пробел — начать подход; затем отпусти для приседания." if exercise==Balance.SQUAT else "Занимаешь исходное положение."

func toggle_mount() -> void:
	if watch_id>=0 or dismounting:
		return
	if not mounted and str(npc_crowd.duel.get("phase","")) in ["npc","exit"]:
		message="Сначала заверши попытку соперника."
		return
	if wardrobe_open:
		close_wardrobe(false)
		return
	if record_book.visible or death_time > 0.0 or slip_time > 0.0:
		return
	if mounted:
		var last_height: float=height
		finish_set()
		if exercise==Balance.SQUAT:
			height=last_height
		dismounting=true
		dismount_elapsed=0.0
		dismount_start_blend=clampf(mount_blend,0.0,1.0)
		dismount_from=athlete.position
		dismount_to=floor_position if station==1 else Stations.center(station_id)+Vector3(0,0,1.25)
		dismount_yaw=athlete.rotation.y
		walk_pos=dismount_to
		net_walk_speed=0.0
		walk_angular_velocity=0.0
		message="Слезаешь со снаряда..."
		return
	if locker_near():
		open_wardrobe()
		return
	if scale_active:
		return
	station_id = Stations.nearest(athlete.position)
	if station_id == -1:
		message = "Подойди к турнику, брусьям, скамье или стойке для приседаний."
		return
	if all_occupied_stations().has(station_id):
		station_id = -1
		message = "Снаряд занят. Выбери второй."
		return
	station = Stations.station_type(station_id)
	if str(npc_crowd.duel.get("phase",""))=="ready":
		var duel: Dictionary=npc_crowd.duel
		var required := 6 if int(duel.ex)==6 else 0
		if station!=required or station_id!=int(duel.station):
			station=-1
			station_id=-1
			message="Подойди к снаряду для соревнования."
			return
		exercise=int(duel.ex)
		mass=float(duel.kg)
		grip=0
		if exercise==6:
			bench_weight=mass
			bench_stack=PlateLoad.for_weight(bench_weight)
		if not npc_crowd.begin_duel_player(station_id):
			station=-1
			station_id=-1
			message="Не удалось начать попытку."
			return
		mount_here()
		message="Твоя попытка! Обычное управление, один чистый подход."
		return
	exercise = 9 if station == 0 else station
	mass = bench_weight if exercise == 6 else (squat_weight if exercise==Balance.SQUAT else 0.0)
	mount_here()
	if station == 0:
		message = "Выбери упражнение слева или нажми пробел для виса."

func dismount_step(dt: float) -> void:
	# Keep the station reserved and the exercise pose active until the body
	# has actually released the apparatus. Movement and pose share one short arc.
	dismount_elapsed=minf(EQUIPMENT_DISMOUNT_DURATION,dismount_elapsed+clampf(dt,0.0,0.10))
	var progress:=clampf(dismount_elapsed/EQUIPMENT_DISMOUNT_DURATION,0.0,1.0)
	var move:=smoothstep(0.24,1.0,progress) if exercise==Balance.SQUAT else smoothstep(0.0,1.0,progress)
	mount_blend=dismount_start_blend*(1.0-progress)
	athlete.position=dismount_from.lerp(dismount_to,move)
	athlete.rotation.y=lerp_angle(dismount_yaw,0.0,move)
	var pose_ex:=0 if exercise in [7,8,9] else exercise
	var pose_height:=height*0.40 if exercise in [7,8] else (0.0 if exercise==9 else height)
	athlete.set_muscle_power(explosive_power)
	athlete.pose(pose_ex,pose_height,sway,form,mass,growth,grip,bench_failed,smoothstep(0.0,1.0,mount_blend),dt,exercise,visual_strength_ratio())
	yard.target=athlete.position+Vector3(0,1.10 if exercise==Balance.SQUAT else (0.95 if exercise in [1,6,14,15,16] else 1.65),0)
	if progress>=1.0:
		athlete.position=dismount_to
		athlete.rotation=Vector3.ZERO
		mounted=false
		dismounting=false
		mount_blend=0.0
		dismount_elapsed=0.0
		station=-1
		station_id=-1
		net_walk_speed=0.0
		update_racks()
		courtyard_audio.play_at("landing",athlete.position+Vector3(0,0.1,0),-15.0)
		message="Отошёл от снаряда."

func begin_collision_fall(direction: Vector3,heavy: bool=false) -> void:
	if collision_fall_time>=0.0 or mounted or death_time>0.0 or slip_time>0.0:
		return
	direction.y=0.0
	if direction.length_squared()<0.0001:
		direction=Vector3.BACK.rotated(Vector3.UP,athlete.rotation.y)
	collision_fall_direction=direction.normalized()
	collision_fall_heavy=heavy
	collision_fall_time=0.0
	collision_recoil_velocity=Vector3.ZERO
	character_collision_cooldown=1.15
	net_walk_speed=0.0
	walk_angular_velocity=0.0

func collision_fall_step(dt: float) -> void:
	collision_fall_time+=dt
	net_walk_speed=0.0
	walk_angular_velocity=0.0
	if collision_fall_time<1.20:
		athlete.physical_fall_pose(minf(1.0,collision_fall_time/0.75),growth,dt,collision_fall_direction,collision_fall_heavy)
	else:
		athlete.physical_getup_pose((collision_fall_time-1.20)/0.70,growth)
	yard.target=athlete.position+Vector3(0,1.14,0)
	if collision_fall_time>=1.90:
		collision_fall_time=-1.0
		collision_fall_direction=Vector3.ZERO
		collision_fall_heavy=false

func try_npc_collision(displacement: Vector3,dt: float) -> bool:
	if athlete.motion_mode!=-1 or character_collision_cooldown>0.0 or not is_instance_valid(npc_crowd) or dt<=0.0:
		return false
	var player_velocity:=displacement/maxf(dt,0.0001)
	var best_fraction:=INF
	var best_id:=-1
	var best_position:=Vector3.ZERO
	var best_velocity:=Vector3.ZERO
	for i in range(npc_crowd.actors.size()):
		var resident=npc_crowd.actors[i]
		if not is_instance_valid(resident) or not resident.visible or i>=npc_crowd.profiles.size():
			continue
		if absf(athlete.position.y-resident.position.y)>=0.75:
			continue
		if resident.social_collision_fall>=0.0:
			continue
		var resident_social: Dictionary=resident.social_state
		if int(resident_social.get("arena_ring",-1))>=0 or float(resident_social.get("speech_left",0.0))>0.0 or str(resident_social.get("social_kind",""))=="player_chat":
			continue
		if resident.snapshot.size()==19 and (int(resident.snapshot[4])==1 or int(resident.snapshot[11])==1):
			continue
		var resident_speed:=clampf(float(resident.visual_speed),0.0,4.0)
		var resident_direction:=Vector3.FORWARD
		if is_instance_valid(resident.actor):
			resident_direction=Vector3.FORWARD.rotated(Vector3.UP,resident.actor.rotation.y)
		var resident_velocity:=resident_direction*resident_speed
		var fraction:=CharacterCollision.contact_fraction(athlete.position,displacement,resident.position,CharacterCollision.CONTACT_RADIUS,resident_velocity*dt)
		if fraction>=0.0 and fraction<best_fraction:
			best_fraction=fraction
			best_id=i
			best_position=resident.position
			best_velocity=resident_velocity
	if best_id<0:
		return false
	var to_target: Vector3=(best_position-athlete.position).normalized()
	var relative_motion:=player_velocity-best_velocity
	var approach_dot:=relative_motion.normalized().dot(to_target) if relative_motion.length_squared()>0.0001 else 0.0
	var profile: Dictionary=npc_crowd.profiles[best_id]
	var npc_growth: Variant=profile.get("growth",[])
	if not npc_growth is Array or npc_growth.size()!=6:
		character_collision_cooldown=0.25
		return true
	var result: Dictionary=CharacterCollision.resolve_motion(body_mass(),explosive_power,Balance.body_mass(npc_growth),float(profile.get("power",35.0)),player_velocity,best_velocity,to_target,approach_dot)
	var outcome:=str(result.get("result","block"))
	character_collision_cooldown=0.55 if outcome=="block" else 1.15
	match outcome:
		"attacker_falls":
			begin_collision_fall(athlete.position-best_position,bool(result.get("heavy",false)))
		"defender_falls":
			var server_speed:=maxf(0.0,player_velocity.dot(to_target))
			if approach_dot<CharacterCollision.MIN_HEAD_ON_DOT:
				server_speed=minf(server_speed,CharacterCollision.MIN_IMPACT_SPEED*0.90)
			npc_crowd.player_event("collision",athlete.position,best_id,0,body_mass(),0,server_speed)
		_:
			var recoil:=float(result.get("attacker_recoil",0.0))
			if recoil>0.0:
				collision_recoil_velocity=(collision_recoil_velocity-to_target*recoil).limit_length(1.05)
			var server_speed:=maxf(0.0,player_velocity.dot(to_target))
			if approach_dot<CharacterCollision.MIN_HEAD_ON_DOT:
				server_speed=minf(server_speed,CharacterCollision.MIN_IMPACT_SPEED*0.90)
			npc_crowd.player_event("collision",athlete.position,best_id,0,body_mass(),0,server_speed)
	return true

# Fixed scenery only. A navigation query has no player origin and cannot
# decide whether a moving character is closing an existing gap.
func walk_static_blocked(candidate: Vector3) -> bool:
	if yard.park.blocked(candidate) or Stations.blocked(candidate):
		return true
	for x in [-3.0, 3.0]:
		if absf(candidate.x-float(x))<1.10 and absf(candidate.z+2.95)<0.42:
			return true
	for x in [-6.7, 6.7]:
		for z in [-1.8, 1.3, 4.0]:
			if absf(candidate.x-float(x))<0.63 and absf(candidate.z-float(z))<0.63:
				return true
	if absf(candidate.x+5.4)<0.7 and absf(candidate.z+1.0)<0.25:
		return true
	if absf(candidate.x-yard.locker_position.x)<0.68 and absf(candidate.z-yard.locker_position.z)<0.42:
		return true
	return false

func walk_blocked(candidate: Vector3) -> bool:
	if walk_static_blocked(candidate):
		return true
	# Use the same rendered positions, vertical gates and contact radii.
	# Compute the current distance only for a candidate inside contact range.
	var origin: Vector3=athlete.position if is_instance_valid(athlete) else candidate
	if is_instance_valid(npc_crowd):
		for resident in npc_crowd.actors:
			if not is_instance_valid(resident) or not resident.visible:
				continue
			var point: Vector3=resident.position
			if absf(candidate.y-point.y)>=0.75:
				continue
			var candidate_distance:=Vector2(candidate.x-point.x,candidate.z-point.z).length_squared()
			if candidate_distance>=CharacterCollision.CONTACT_RADIUS*CharacterCollision.CONTACT_RADIUS:
				continue
			var current_distance:=Vector2(origin.x-point.x,origin.z-point.z).length_squared()
			if CharacterCollision.should_block_approach(current_distance,candidate_distance):
				return true
	for id in remote_players:
		var remote=remote_players[id]
		if not is_instance_valid(remote) or not remote.visible:
			continue
		var point: Vector3=remote.position
		if absf(candidate.y-point.y)>=0.75:
			continue
		var candidate_distance:=Vector2(candidate.x-point.x,candidate.z-point.z).length_squared()
		if candidate_distance>=0.78*0.78:
			continue
		var current_distance:=Vector2(origin.x-point.x,origin.z-point.z).length_squared()
		if CharacterCollision.should_block_approach(current_distance,candidate_distance,0.78):
			return true
	return false

# Recover only invalid locker overlaps (old saves/teleports); ordinary
# walking still uses the existing swept movement guard.
func recover_locker_overlap() -> void:
	var pos: Vector3=athlete.position
	var center: Vector3=yard.locker_position
	if absf(pos.x-center.x)>=0.68 or absf(pos.z-center.z)>=0.42:
		return
	var candidates: Array[Vector3]=[
		Vector3(pos.x,pos.y,center.z-0.50),
		Vector3(pos.x,pos.y,center.z+0.50),
		Vector3(center.x-0.76,pos.y,pos.z),
		Vector3(center.x+0.76,pos.y,pos.z),
		center+Vector3(0,0,-0.76)]
	var best: Vector3=pos
	var distance: float=INF
	for candidate in candidates:
		var safe: Vector3=yard.park.constrain(candidate)
		if not walk_blocked(safe) and pos.distance_squared_to(safe)<distance:
			best=safe
			distance=pos.distance_squared_to(safe)
	if best!=pos:
		athlete.position=best
		net_walk_speed=0.0
		walk_angular_velocity=0.0
		walk_motion_direction=Vector3.FORWARD.rotated(Vector3.UP,athlete.rotation.y)
		walk_gait_direction=Vector2(0.0,-1.0)

func walk_step(dt: float) -> void:
	recover_locker_overlap()
	var recoil_delta:=Vector3.ZERO
	if athlete.motion_mode==-1:
		recoil_delta=collision_recoil_velocity*dt
		collision_recoil_velocity=collision_recoil_velocity.move_toward(Vector3.ZERO,dt*3.2)
	else:
		collision_recoil_velocity=Vector3.ZERO
	# Input axes use forward = -Y and retreat = +Y.
	var local := Vector2.ZERO
	local.x=float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
	local.y=float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))
	local=local.limit_length(1.0)
	var speed: float=net_walk_speed
	if athlete.motion_mode!=-1:
		walk_angular_velocity=0.0
	var target_speed: float=0.0
	var intended_turn: float=0.0
	var target_direction: Vector3=walk_motion_direction
	if local.length_squared()>0.0001:
		resting=false
		var move_intent: Dictionary=LocomotionSteering.intent(local,yard.rendered_yaw,athlete.rotation.y)
		var rotate_to_direction: bool=bool(move_intent.rotate)
		var sprinting: bool=Input.is_physical_key_pressed(KEY_SHIFT)
		var desired: float=Athlete.RUN_SPEED if sprinting else Athlete.WALK_SPEED
		# Backpedalling and lateral movement are controlled, not full-speed
		# sprinting. Diagonals are normalized before the speed is applied.
		var backward_amount: float=clampf(local.y,0.0,1.0)
		var lateral_amount: float=absf(local.x)
		var directional_slowdown: float=maxf(backward_amount*(0.32 if sprinting else 0.34),lateral_amount*(0.24 if sprinting else 0.28))
		desired*=1.0-directional_slowdown
		if rotate_to_direction:
			var heading: float=float(move_intent.heading)
			intended_turn=wrapf(heading-athlete.rotation.y,-PI,PI)
			if speed<0.01:
				walk_angular_velocity=0.0
			var steering: Dictionary=LocomotionSteering.step(athlete.rotation.y,walk_angular_velocity,heading,speed,desired,dt)
			athlete.rotation.y=float(steering.yaw)
			walk_angular_velocity=float(steering.angular)
			target_speed=float(steering.speed)
			# Forward locomotion follows the body as it turns, never the
			# unachieved camera heading.
			target_direction=Vector3.FORWARD.rotated(Vector3.UP,athlete.rotation.y)
		else:
			walk_angular_velocity=LocomotionSteering.release(walk_angular_velocity,dt)
			athlete.rotation.y+=walk_angular_velocity*dt
			target_speed=desired
			target_direction=move_intent.world
	else:
		walk_angular_velocity=LocomotionSteering.release(walk_angular_velocity,dt)
		athlete.rotation.y+=walk_angular_velocity*dt
	# A full reversal brakes before changing travel direction. Side changes
	# blend velocity smoothly, so collision recovery never snaps through props.
	if LocomotionSteering.reversing(walk_motion_direction,target_direction,speed):
		speed=move_toward(speed,0.0,4.05*dt)
		if speed<=0.08:
			walk_motion_direction=target_direction.normalized()
	else:
		if target_speed>0.08:
			walk_motion_direction=LocomotionSteering.blend_direction(walk_motion_direction,target_direction,speed,dt)
		speed=Athlete.locomotion_speed(speed,target_speed,dt)
	var displacement:=walk_motion_direction*speed*dt
	var base_candidate:=athlete.position
	if try_npc_collision(displacement,dt):
		speed=0.0
	else:
		base_candidate=MovementGuard.move(athlete.position,displacement,walk_blocked,yard.park.constrain)
		var base_delta:=base_candidate-athlete.position
		speed=base_delta.length()/maxf(dt,0.00001)
	var recoil_candidate:=MovementGuard.move(base_candidate,recoil_delta,walk_blocked,yard.park.constrain)
	var actual_delta:=recoil_candidate-athlete.position
	var recoil_actual:=recoil_candidate-base_candidate
	athlete.position=recoil_candidate
	if actual_delta.length_squared()>0.000001:
		walk_motion_direction=actual_delta.normalized()
	var recoil_speed:=recoil_actual.length()/maxf(dt,0.00001)
	var visual_speed:=maxf(speed,recoil_speed*0.55)
	if visual_speed>0.04:
		# Project onto the athlete's local axes. Positive 3D yaw rotates
		# clockwise on X/Z, the opposite of a positive Vector2 angle.
		var local_motion:=walk_motion_direction.rotated(Vector3.UP,-athlete.rotation.y)
		walk_gait_direction=Vector2(local_motion.x,local_motion.z).normalized()
		if walk_gait_direction.length_squared()<0.0001:
			walk_gait_direction=Vector2(0.0,-1.0)
	else:
		walk_gait_direction=Vector2(0.0,-1.0)
	athlete.set_gait_direction(walk_gait_direction)
	net_walk_speed=speed
	if speed>0.0:
		preview_stage=-1
	var display_growth: Array = growth
	if preview_stage >= 0:
		var value: float = float(PREVIEW_STAGES[preview_stage])
		display_growth = [value,value,value,value,value,value]
	var display_physique: Dictionary=physique
	if preview_stage>=0:
		display_physique=Physique.clean({"tone":physique.tone,"fat":physique.fat},display_growth)
	athlete.anatomical_model.set_physique(display_physique,display_growth)
	athlete.set_gait_intent(intended_turn)
	athlete.walk(dt, visual_speed, display_growth)
	courtyard_audio.walk_pose(athlete,visual_speed,yard.park)
	courtyard_audio.exert(dt, athlete.position + Vector3(0,1.55,0), visual_speed>Athlete.WALK_SPEED+0.2, maxf(max_fatigue(),30.0 if visual_speed>Athlete.WALK_SPEED+0.2 else 0.0))
	courtyard_audio.loaded_bar(dt,athlete.position,0.0,false)
	yard.target = athlete.position + Vector3(0, 1.14, 0)
	scale_active = athlete.position.distance_to(yard.scale_position) < 0.28
	var near := Stations.nearest(athlete.position)
	# Reuse one availability decision for the prompt and the mouse shortcut.
	# toggle_mount still checks live reservations again at input time.
	station_open_for_training = near >= 0 and not all_occupied_stations().has(near)
	if resting:
		message = "Восстанавливаешься… Движение или E отменят отдых."
	elif toast_time > 0.0:
		toast_time = maxf(0.0, toast_time - dt)
		message = toast
	else:
		message = ("ОСМОТР · %d кг · F2 — следующий · ПКМ — камера" % (PREVIEW_MASS[preview_stage])) if preview_stage >= 0 else ("E — шкафчик / причёски" if locker_near() else ("Весы · твои показатели" if scale_active else (nearby_station_hint(near, station_open_for_training) if near >= 0 else "W/S — вперёд и назад  ·  A/D — вбок  ·  Shift — бег  ·  F2 — осмотр")))

func sync_world_weather() -> void:
	if not is_instance_valid(online_connection) or not is_instance_valid(yard) or not is_instance_valid(yard.weather) or not online_connection.ready_online:
		return
	if world_weather_revision==online_connection.weather_revision:
		return
	world_weather_revision=online_connection.weather_revision
	if online_connection.shared_time_supported:
		yard.weather.set_world_environment(online_connection.weather_mode,online_connection.weather_time_mode,online_connection.weather_hour_now())
	elif yard.weather.mode!=online_connection.weather_mode:
		yard.weather.set_weather(online_connection.weather_mode)
	if is_instance_valid(weather_select):
		weather_select.select(yard.weather.mode)
	if is_instance_valid(time_select):
		time_select.select(yard.weather.time_mode)

# Network updates stay independent of physics/menu early returns.
func _process(delta: float) -> void:
	sync_world_weather()
	if is_instance_valid(yard) and is_instance_valid(yard.weather) and is_instance_valid(courtyard_audio):
		courtyard_audio.set_environment(yard.weather.daylight,yard.weather.mode,athlete.position if is_instance_valid(athlete) else Vector3.ZERO,yard.park.zone_at(athlete.position) if is_instance_valid(athlete) else "workout")
	if is_instance_valid(visual_settings) and visual_settings.visible:
		pc_stats_clock+=delta
		if pc_stats_clock>=0.5:
			pc_stats_clock=0.0
			sync_graphics_ui()
	if record_popup_time>0.0:
		record_popup_time=maxf(0.0,record_popup_time-delta)
		if is_instance_valid(record_popup):
			record_popup.visible=record_popup_time>0.0 and not modal_ui_open()
			record_popup.modulate.a=clampf(minf((3.5-record_popup_time)/0.15,record_popup_time/0.35),0.0,1.0)
	if not session_ready or returning_to_menu:
		return
	advance_autosave(delta)
	var current_fatigue: float=max_fatigue()
	athlete.set_gait_fatigue(current_fatigue/100.0)
	# Local muscle pump persists after sets; visual only, not a strength bonus.
	Physique.decay(local_pump,delta)
	var sweating: float=clampf(current_fatigue/85.0,0.0,1.0) if (mounted and active) or combat.active else 0.0
	skin_sweat=move_toward(skin_sweat,sweating,delta*(0.14 if sweating>skin_sweat else 0.008))
	athlete.anatomical_model.set_physiology(local_pump,skin_sweat)
	var exertion: float = clampf(current_fatigue/85.0,0.0,1.0) if mounted and active and not failed else 0.0
	skin_pump = move_toward(skin_pump,exertion,delta*(0.6 if exertion>skin_pump else 0.025))
	athlete.anatomical_model.set_visual_pump(maxf(skin_pump,float(local_pump.max())))
	if is_instance_valid(online_connection):
		if online_connection.denied_station>=0:
			var denied := online_connection.denied_station
			online_connection.denied_station=-1
			if mounted and station_id==denied:
				toggle_mount()
				toast="Снаряд уже занят другим игроком."
				toast_time=3.0
	if is_instance_valid(npc_crowd):
		var humans := remote_occupied_stations()
		if mounted and station_id >= 0:
			humans.append(station_id)
		npc_crowd.step(delta,humans)
		if not OS.has_feature("web") and is_instance_valid(courtyard_audio):
			courtyard_audio.update_residents(npc_crowd.actors,yard.park)
		arena.tick(delta)
		if is_instance_valid(party):
			party.tick(delta)
		update_economy_events()
		update_player_invitation(delta,humans)
		update_racks()
		if not combat.active:
			update_npc_features(delta)
		update_player_conversation(delta)
	if not is_instance_valid(online_connection):
		return
	if is_instance_valid(online_label):
		online_label.text = ("ОНЛАЙН • %d/2 • Единый двор" % online_connection.count) if online_connection.ready_online else online_connection.status
		if not online_connection.world_warning.is_empty():
			online_label.text = online_connection.world_warning
	net_timer += delta
	if net_timer < 0.085:
		return
	net_timer=fposmod(net_timer,0.085)
	for id in remote_players.keys():
		if not online_connection.ready_online and online_connection.reconnecting:
			remote_players[id].freeze_network_motion()
		elif not online_connection.players.has(id) or not online_connection.ready_online:
			remote_players[id].queue_free()
			remote_players.erase(id)
	update_racks()
	if not online_connection.ready_online:
		return
	for id in online_connection.players:
		if id == online_connection.role:
			continue
		if not remote_players.has(id):
			var remote := RemoteAthlete.new()
			add_child(remote)
			remote_players[id] = remote
		remote_players[id].visible = arena.player_slot(str(id))<0
		var frames: Array=online_connection.take_player_poses(str(id))
		if frames.is_empty():
			remote_players[id].set_snapshot(online_connection.players[id],str(id),int(online_connection.player_sample_ms.get(id,-1)))
		else:
			for frame in frames:
				remote_players[id].set_snapshot(frame.state,str(id),int(frame.sample_ms),-1,int(frame.received_ms))
		remote_players[id].set_outfit(online_connection.outfits.get(id,[]))
		remote_players[id].set_motion(online_connection.player_motion.get(id,{}))
		remote_players[id].actor.anatomical_model.set_face_damage(online_connection.player_motion.get(id,{}).get("face_damage",[]))
		remote_players[id].actor.set_bench_stack(online_connection.player_plates.get(id,null),float(online_connection.players[id][9]))
	# Arena leases publish the actual position and a separate pose stream.
	var p := combat.network_position()
	var airborne := -1.0
	if exercise in [7,8] and trick_phase == 1 and mounted:
		airborne = clampf(trick_time / (trick_duration()*0.79), 0.0, 1.0)
	var walking := net_walk_speed if not combat.active and not mounted and not wardrobe_open and not record_book.visible and not visual_settings.visible and not npc_dialogue.visible and not (is_instance_valid(league_menu) and league_menu.visible) and watch_id<0 and death_time <= 0.0 and slip_time <= 0.0 and collision_fall_time<0.0 else 0.0
	online_connection.send({"type": "state", "sample_ms":Time.get_ticks_msec(), "outfit": outfit, "station":station_id if mounted else -1, "motion": {"fall":clampf((2.2-death_time)/0.72,0.0,1.0) if death_time>0.0 else -1.0,"slip":smoothstep(0.0,1.0,1.0-slip_time/0.60) if slip_time>0.0 else -1.0,"collision_fall":collision_fall_time,"collision_direction":[collision_fall_direction.x,collision_fall_direction.z],"collision_heavy":collision_fall_heavy,"strength_ratio":visual_strength_ratio(),"walk_phase":athlete.walk_phase,"idle_clock":athlete.idle_clock,"gait_fatigue":clampf(max_fatigue()/100.0,0.0,1.0),"walk_style":walk_style_id,"run_style":run_style_id,"equipment_entry_style":athlete.equipment_entry_style,"bench_entry_style":athlete.bench_entry_style,"height_cm":height_cm,"physique":Physique.packet(physique,local_pump,skin_sweat),"face_damage":face_damage.duplicate(),"gait_direction":[walk_gait_direction.x,walk_gait_direction.y],"profile":public_player_profile()}, "state": [
		p.x, p.y, p.z, wrapf(combat.network_yaw(), -PI, PI), int(mounted), exercise,
		clampf(height, 0.0, 1.0), clampf(sway, 0.0, 1.0), clampf(form, 0.0, 1.0),
		mass, grip, int(bench_failed), smoothstep(0.0,1.0,mount_blend), growth,
		hairstyle, airborne, walking, reps, hold_time
	], "plates": bench_stack if mounted and exercise==6 else []})

func _physics_process(delta: float) -> void:
	if not session_ready or returning_to_menu:
		return
	if is_instance_valid(party) and (party.in_bout() or party.menu_visible()):
		net_walk_speed=0.0
		return
	if is_instance_valid(character_panel) and character_panel.visible:
		sync_menu_keys()
		net_walk_speed=0.0
		recover_step(delta)
		return
	if pause_interface_active():
		sync_menu_keys()
		net_walk_speed=0.0
		# Network and NPC simulation continue in _process. Online combat
		# cannot be paused unilaterally; suppress the player's combat input.
		if is_instance_valid(combat) and combat.active and is_instance_valid(online_connection):
			combat.step(delta)
		return
	if is_instance_valid(combat) and combat.active:
		combat.step(delta)
		return
	if FaceDamage.severity(face_damage)>0.0:
		face_damage=FaceDamage.recover(face_damage,delta)
		athlete.anatomical_model.set_face_damage(face_damage)
		injury_save_clock+=delta
		if injury_save_clock>=10.0 or FaceDamage.severity(face_damage)<=0.0:
			injury_save_clock=0.0
			save_game()
	if watch_id<0:
		yard.set_camera_context(mounted, exercise)
	control_cooldown = maxf(0.0, control_cooldown - delta)
	decay_training_dose(delta)
	if death_time > 0.0:
		death_step(delta)
		return
	if slip_time > 0.0:
		slip_step(delta)
		return
	character_collision_cooldown=maxf(0.0,character_collision_cooldown-delta)
	if collision_fall_time>=0.0:
		collision_fall_step(delta)
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		last_e=Input.is_physical_key_pressed(KEY_E)
		last_f=Input.is_physical_key_pressed(KEY_F)
		last_f2=Input.is_physical_key_pressed(KEY_F2)
		last_j=Input.is_physical_key_pressed(KEY_J)
		last_t=Input.is_physical_key_pressed(KEY_T)
		recover_step(delta)
		return
	if is_instance_valid(physique_studio) and physique_studio.visible:
		net_walk_speed=0.0
		athlete.walk(delta,0.0,growth)
		last_e=Input.is_physical_key_pressed(KEY_E)
		last_f=Input.is_physical_key_pressed(KEY_F)
		last_f2=Input.is_physical_key_pressed(KEY_F2)
		last_j=Input.is_physical_key_pressed(KEY_J)
		last_t=Input.is_physical_key_pressed(KEY_T)
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		recover_step(delta)
		return
	if wardrobe_open:
		net_walk_speed=0.0
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		var e_wardrobe: bool = Input.is_physical_key_pressed(KEY_E)
		if e_wardrobe and not last_e:
			close_wardrobe(false)
		last_e = e_wardrobe
		last_f = Input.is_physical_key_pressed(KEY_F)
		last_f2 = Input.is_physical_key_pressed(KEY_F2)
		last_j = Input.is_physical_key_pressed(KEY_J)
		last_t = Input.is_physical_key_pressed(KEY_T)
		if wardrobe_open:
			athlete.walk(delta,0.0,growth)
			recover_step(delta)
		return
	if watch_id>=0 or npc_dialogue.visible or (is_instance_valid(league_menu) and league_menu.visible):
		last_e=Input.is_physical_key_pressed(KEY_E)
		last_f=Input.is_physical_key_pressed(KEY_F)
		last_f2=Input.is_physical_key_pressed(KEY_F2)
		last_j=Input.is_physical_key_pressed(KEY_J)
		last_t=Input.is_physical_key_pressed(KEY_T)
		net_walk_speed=0.0
		if npc_dialogue.visible and npc_dialogue.target_id>=0 and npc_dialogue.target_id<npc_crowd.actors.size():
			var other: Vector3=npc_crowd.actors[npc_dialogue.target_id].position
			var diff:=other-athlete.position
			if Vector2(diff.x,diff.z).length_squared()>0.01:
				athlete.rotation.y=lerp_angle(athlete.rotation.y,atan2(-diff.x,-diff.z),1.0-exp(-delta*7.0))
			yard.target=(athlete.position+other)*0.5+Vector3(0,1.3,0)
		athlete.walk(delta,0.0,growth)
		recover_step(delta)
		return
	if visual_settings.visible:
		net_walk_speed=0.0
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		athlete.walk(delta,0.0,growth)
		last_e = Input.is_physical_key_pressed(KEY_E)
		last_f = Input.is_physical_key_pressed(KEY_F)
		last_f2 = Input.is_physical_key_pressed(KEY_F2)
		last_j = Input.is_physical_key_pressed(KEY_J)
		last_t = Input.is_physical_key_pressed(KEY_T)
		recover_step(delta)
		return
	var j := Input.is_physical_key_pressed(KEY_J)
	if j and not last_j and not mounted and not journal_typing():
		toggle_record_book()
	last_j = j
	var t := Input.is_physical_key_pressed(KEY_T)
	if t and not last_t and not mounted and not journal_typing():
		toggle_tree()
	last_t = t
	if record_book.visible:
		net_walk_speed=0.0
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		athlete.walk(delta,0.0,growth)
		last_e = Input.is_physical_key_pressed(KEY_E)
		last_f = Input.is_physical_key_pressed(KEY_F)
		last_f2 = Input.is_physical_key_pressed(KEY_F2)
		recover_step(delta)
		hud_timer += delta
		if hud_timer >= 0.1:
			hud_timer = 0.0
			refresh_hud()
		return
	var f2 := Input.is_physical_key_pressed(KEY_F2)
	if f2 and not last_f2 and not mounted:
		toggle_model_preview()
	last_f2 = f2
	var f := Input.is_physical_key_pressed(KEY_F)
	if f and not last_f and not mounted:
		start_floor()
	last_f = f
	var e := Input.is_physical_key_pressed(KEY_E)
	if e and not last_e:
		toggle_mount()
	last_e = e
	if wardrobe_open:
		return
	var effort := Input.is_physical_key_pressed(KEY_SPACE) or effort_touch
	# A held key/button from mounting or ending the last hang is not a new start.
	if hang_wait_release:
		hang_wait_release = effort
		effort = false
	var control := Input.is_physical_key_pressed(KEY_SHIFT) or control_touch
	var tap := control and not previous_control
	previous_control = control
	if dismounting:
		dismount_step(delta)
	elif not mounted:
		walk_step(delta)
		recover_step(delta)
	else:
		var prior_blend := mount_blend
		mount_blend = minf(1.0, mount_blend + delta / EQUIPMENT_MOUNT_DURATION)
		if prior_blend < 1.0 and mount_blend >= 1.0:
			courtyard_audio.play_at("grip" if uses_grip() else "cloth", athlete.position + Vector3(0,1.1,0), -11.0)
			if mass > 0.0:
				courtyard_audio.play_at("plate_clink", athlete.position + Vector3(0,0.8,0), -14.0)
		var blend := smoothstep(0.0, 1.0, mount_blend)
		var destination: Vector3 = floor_position if station == 1 else Stations.center(station_id)
		var approach: float=smoothstep(0.0,0.76,mount_blend) if exercise==Balance.SQUAT else blend
		athlete.position = mount_from.lerp(destination,approach)
		yard.target = athlete.position + Vector3(0,1.10 if exercise==Balance.SQUAT else (0.95 if exercise in [1,6,14,15,16] else 1.65),0)
		if mount_blend >= 1.0:
			courtyard_audio.exert(delta, athlete.position + Vector3(0,1.55,0), effort and not failed, max_fatigue())
			var gripping: bool=uses_grip() and not (exercise in [7,8] and trick_phase==1)
			courtyard_audio.loaded_bar(delta,athlete.position+Vector3(0,1.20 if exercise==5 else 2.65,0),clampf(0.28+height*0.42+float(effort)*0.25+mass/150.0,0.0,1.0),gripping)
			if effort and not active and not failed:
				active = true
				message = "Отпусти пробел, чтобы присесть." if exercise==Balance.SQUAT else "Подход начат"
			if exercise == 5 and not active and not failed:
				message = "Ты в упоре. Пробел — начать, отпусти для опускания."
			# Grip is loaded even between reps, before a set, and after failure.
			# During an airborne trick the hands are off the bar.
			if uses_grip() and not (exercise in [7,8] and trick_phase == 1):
				var productive_grip := active and not failed and (exercise == 9 or effort or height > 0.0) and not reached_top and not hold_broken and not (exercise in [7,8] and trick_phase == 2)
				if not grip_step(delta, productive_grip):
					grip_slip()
					refresh_hud()
					return
			if active and not failed:
				var prior_reps := reps
				var prior_top := reached_top
				var prior_transition := transitioned
				var prior_phase := trick_phase
				if (effort or height > 0.0 or exercise == 9 or (exercise in [7,8] and trick_phase == 1)) and (exercise!=Balance.SQUAT or height<0.999):
					total_training += delta
				if exercise in Balance.STATICS:
					static_step(delta, effort, tap)
					if hold_broken and str(npc_crowd.duel.get("phase",""))=="player":
						npc_crowd.submit_duel_player(exercise,mass,grip,reps,best_hold)
				elif exercise in [7,8]:
					trick_step(delta, effort, tap)
				elif exercise == 9:
					hang_step(delta, effort)
				elif exercise==Balance.SQUAT:
					squat_step(delta,effort,tap)
				else:
					dynamic_step(delta, effort, tap)
				if mounted and (reps > prior_reps or (reached_top and not prior_top)):
					courtyard_audio.play_at("plate_clink" if mass > 0.0 or exercise == 6 else "cloth", athlete.position + Vector3(0,1.2,0), -16.0)
				if mounted and ((transitioned and not prior_transition) or (prior_phase == 1 and trick_phase == 2)):
					courtyard_audio.play_at("grip", athlete.position + Vector3(0,2.4,0), -9.0)
			elif failed:
				height = move_toward(height, 0.0, delta * (3.4 if exercise == 6 else 1.4))
		if death_time > 0.0 or slip_time > 0.0:
			return
		if exercise in [7,8] and trick_phase == 1:
			# Complete visual flight at the start of the existing catch window.
			var p := clampf(trick_time / (trick_duration()*0.79), 0.0, 1.0)
			athlete.position = destination + Vector3(0, sin(p * PI) * (0.62 if exercise == 8 else 0.46), sin(p * PI) * 0.32)
			athlete.rotation.y = smoothstep(0.0,1.0,p) * (TAU if exercise == 8 else PI)
			athlete.airborne_pose(p, growth,exercise==8)
		else:
			if not (exercise == 7 and trick_phase == 2):
				athlete.rotation = Vector3.ZERO
			var pose_ex := 0 if exercise in [7,8,9] else exercise
			var pose_height := height * 0.40 if exercise in [7,8] else (0.0 if exercise == 9 else height)
			athlete.set_muscle_power(explosive_power)
			athlete.pose(pose_ex, pose_height, sway, form, mass, growth, grip, bench_failed, blend, delta,exercise,visual_strength_ratio())
	hud_timer += delta
	var transfer_active := mounted and active and exercise in Balance.MUSCLE_UPS and is_instance_valid(readiness_timing)
	if hud_timer >= 0.1 or (transfer_active and failed and readiness_title.visible):
		hud_timer = 0.0
		refresh_hud()
	elif transfer_active and not failed:
		# The narrowest transfer window can pass between two 10 Hz HUD ticks.
		refresh_transfer_timing(effort)
		status.text = message

# A broader crossover window is forgiving; the strict one-arm transfer is exacting.
func muscle_up_window() -> Vector2:
	return Balance.muscle_up_window(exercise)

func muscle_up_min_speed() -> float:
	return Balance.muscle_up_min_speed(exercise)

# One source of truth for the Shift prompt and the actual transfer.
# This is the original order of rejection, including the unadjusted power gate.
func transfer_blocker(effort: bool) -> String:
	var window := muscle_up_window()
	if height < window.x:
		return "Слишком рано: грудь упёрлась в перекладину."
	if height > window.y or velocity < muscle_up_min_speed():
		return "Опоздал с переходом."
	if not effort:
		return "Переход без тяги: потеря высоты."
	if explosive_power < Balance.muscle_up_min_power(exercise):
		return "Не хватает взрывной силы. Тренируй быстрые подтягивания и выходы."
	return ""

# Descend from standing, then drive through the full range. Partial attempts
# spend energy but never credit a repetition; no bench failure path.
func squat_step(dt: float,effort: bool,tap: bool) -> void:
	var w: Array=weights()
	var ratio: float=squat_capacity()/maxf(demand(),1.0)
	if tap and control_attempt(w,sway>0.15):
		sway*=0.35
	if not effort:
		if height>0.0:
			velocity=move_toward(velocity,-0.65,dt*2.7)
			height=maxf(0.0,height+velocity*dt)
			consume(dt,w,0.40,true)
		if height<=0.0:
			dip_lowered=true
			velocity=0.0
			message="Нижняя точка · пробел — подъём."
		return
	if height>=1.0:
		message="Отпусти пробел для приседания."
		return
	if ratio<0.78:
		discard_pending()
		fail("Ноги не держат вес. Опусти штангу на страховку.")
		return
	var speed: float=clampf(WorkoutPerformance.concentric_speed(ratio,explosive_power,float(fatigue[5]),height,mass/200.0),0.18,1.05)
	velocity=move_toward(velocity,speed,dt*2.8)
	height=minf(1.0,height+velocity*dt)
	ascent_time+=dt
	sway=clampf(sway+dt*maxf(0.04,1.05-ratio)*0.45,0.0,1.0)
	consume(dt,w,1.0+mass/150.0,true)
	power_work(dt,ratio,maxf(0.0,velocity))
	if height>=1.0:
		last_ascent_time=ascent_time
		ascent_time=0.0
		if dip_lowered and sway<=0.84:
			reps+=1
			record_clean_rep()
			credit_mastery()
			credit_work(3.2)
			update_record(float(reps))
			message="Чистый присед!"
		else:
			discard_pending()
			message="Неполная глубина · повтор не засчитан."
		dip_lowered=false
		velocity=0.0
		sway=0.0

func dynamic_step(dt: float, effort: bool, tap: bool) -> void:
	var w := weights()
	var corrected := false
	# Enter the horizontal front lever before the first pull.
	if exercise == 21 and form < 0.999 and height <= 0.0 and not reached_top:
		if effort:
			var entry_ratio: float = capacity(w)/demand()
			if entry_ratio < 1.0 and form >= clampf(entry_ratio*0.68,0.06,0.68):
				fail("Не хватает силы для переднего виса.")
				return
			form = minf(1.0,form+dt*clampf(entry_ratio*0.75,0.16,1.1))
			consume(dt,w,0.8)
			message = "Вход в передний вис: %d%%" % floori(form*100.0)
		else:
			form = move_toward(form,0.0,dt*1.1)
		return
	# A kip needs a deliberate wind-up before each ascent. No skill is
	# awarded for swinging without completing the full repetition.
	if exercise == 18 and height <= 0.0 and not reached_top and not transitioned and kip_charge < 1.0:
		if effort:
			kip_charge = minf(1.0,kip_charge+dt*1.6*WorkoutPerformance.power_factor(explosive_power,local_power_fatigue(w)))
			sway = 0.5*absf(sin(kip_charge*PI))
			consume(dt,w,0.30)
			if kip_charge >= 1.0:
				sway = 0.12
			message = "Разгон для выхода: %d%%" % floori(kip_charge*100.0)
		else:
			kip_charge = move_toward(kip_charge,0.0,dt*1.5)
			sway = 0.0
		return
	if exercise == 5 and not dip_lowered:
		if effort:
			message = "Отпусти пробел, опустись, затем жми вверх."
			consume(dt, w, 0.20)
		else:
			height = move_toward(height, 0.0, dt * 0.72)
			consume(dt, w, 0.28)
			if height <= 0.0:
				dip_lowered = true
				message = "Нижняя точка. Пробел — дожим."
		return
	var ratio := (bench_limit() if exercise == 6 else capacity(w)) / maxf(demand(), 1.0)
	if exercise == 21 and ratio < 0.95 and (effort or height > 0.0):
		form = maxf(0.0,form-dt*0.35)
		if form < 0.90:
			fail("Потерял горизонталь переднего виса.")
			return
	var window: Vector2 = muscle_up_window()
	if exercise in Balance.MUSCLE_UPS and not transitioned and tap:
		var blocker := transfer_blocker(effort)
		if not blocker.is_empty():
			fail(blocker)
			return
		transitioned = true
		w = weights()
		ratio = capacity(w)/maxf(demand(),1.0)
		message = "Переход! Продолжай дожим."
	elif tap:
		corrected = control_attempt(w, sway >= 0.27)
		if corrected:
			sway *= 0.30 if sway <= 0.70 else 0.65
			technique = minf(1.0, technique + 0.08)
	if effort:
		if reached_top:
			message = "Верхняя точка. Отпусти усилие."
			consume(dt, w, 0.28)
			return
		if exercise in Balance.MUSCLE_UPS and not transitioned and height > window.y + 0.01:
			fail("Опоздал с переходом: потерял высоту.")
			return
		if ratio < (0.97 if exercise == 6 else 0.87):
			var limit := clampf(ratio * 0.61, 0.07, 0.52)
			if exercise == 6:
				limit = clampf(ratio * 0.52, 0.06, 0.48)
			if exercise in Balance.MUSCLE_UPS and transitioned:
				limit = 0.66
			if height >= limit or ratio < 0.28:
				if exercise == 6:
					bench_failed = true
					fail("Не выжал! Штанга рухнула на грудь.")
				else:
					fail("Не хватило силы трицепсов для дожима." if exercise in Balance.MUSCLE_UPS and transitioned else "Не хватило высоты / силы.")
				return
		var tired := local_power_fatigue(w)
		var speed := WorkoutPerformance.concentric_speed(ratio, explosive_power, tired, height, maxf(mass - 20.0, 0.0) / 200.0 if exercise == 6 else mass / 70.0)
		# Muscle-ups have a deliberate high pull and a slower controlled press.
		if exercise in Balance.MUSCLE_UPS:
			var speed_cap: float = Balance.muscle_up_pull_speed_cap(exercise) if not transitioned else Balance.muscle_up_press_speed_cap(exercise)
			speed = minf(speed, speed_cap)
		if ratio < 0.87:
			speed *= maxf(0.35, 1.0 - height * 1.4)
		velocity = move_toward(velocity, speed, dt * WorkoutPerformance.acceleration(explosive_power, tired))
		height += velocity * dt
		ascent_time += dt
		power_work(dt, ratio, maxf(velocity, 0.0))
		# A strong athlete moves quickly without automatically losing form.
		var strain := clampf(1.35 - ratio, 0.0, 0.65)
		sway = clampf(sway + dt * (0.12 + strain * 0.60 + maxf(velocity - 1.6, 0.0) * 0.10) * (1.0 - 0.20 * skill_ratio()), 0.0, 1.0)
		consume(dt, w, (1.0 + (mass / 150.0 if exercise == 6 else mass / 65.0)) * (1.0 + sway * 0.40), true)
		if exercise in Balance.MUSCLE_UPS and not transitioned and height >= window.x:
			message = "Перекладина у груди."
		if height >= 1.0:
			height = 1.0
			last_ascent_time = ascent_time
			ascent_time = 0.0
			reached_top = true
			if exercise == 5:
				if sway <= 0.84:
					reps += 1
					record_clean_rep()
					credit_mastery()
					credit_work(3.2)
					update_record(float(reps))
				else:
					discard_pending()
				dip_lowered = false
				reached_top = false
				velocity = 0.0
				sway = 0.0
				message = "Чистый повтор! Отпусти пробел для следующего."
				return
			velocity = 0.0
			if sway > 0.78:
				technique = 0.65
			message = "Верхняя точка. Плавно опускайся."
	else:
		velocity = move_toward(velocity, -0.75, dt * 2.8)
		if corrected:
			velocity = maxf(velocity, -0.52)
		height = maxf(0.0, height + velocity * dt)
		if height > 0.0:
			consume(dt, w, 0.16 + sway * 0.16, reached_top)
		if height <= 0.0:
			if reached_top:
				if technique >= 0.80 and sway <= 0.84:
					reps += 1
					record_clean_rep()
					credit_mastery()
					credit_work(3.2)
					update_record(float(reps))
					message = "Чистый повтор!"
				else:
					message = "Повтор не засчитан: раскачка."
			elif exercise in Balance.MUSCLE_UPS and transitioned:
				message = "Незавершённый дожим."
			discard_pending()
			ascent_time = 0.0
			reached_top = false
			transitioned = false
			kip_charge = 0.0
			sway = 0.0
			technique = 1.0
			velocity = 0.0

func static_step(dt: float, effort: bool, tap: bool) -> void:
	var w := weights()
	var ratio := capacity(w) / demand()
	if not effort:
		if height > 0.95:
			hold_broken = true
		height = move_toward(height, 0.0, dt * 1.1)
		if height <= 0.0:
			hold_time = 0.0
			credited_hold = 0.0
			discard_pending()
			hold_broken = false
			form = 1.0
		return
	if height < 0.99:
		if ratio < 1.0 and height >= clampf(ratio * 0.68, 0.06, 0.68):
			fail("Не хватило силы для входа в статику.")
			return
		height = minf(1.0, height + dt * clampf(ratio * 0.75, 0.16, 1.1))
		consume(dt, w, 0.8)
		return
	var tired := 0.0
	for i in range(6):
		tired = maxf(tired, float(fatigue[i]) * float(w[i]))
	form -= dt * (0.035 + tired * 0.0025 + maxf(0.0, 1.0 - ratio) * 0.12) * (1.0 - 0.20 * skill_ratio())
	if tap and control_attempt(w, form > 0.65 and form <= 0.95):
		form = minf(1.0, form + 0.12)
		consume(0.18, w, 1.0)
	consume(dt, w, 0.73 * (1.0 + mass / 65.0), not hold_broken and form >= 0.90)
	if form < 0.90:
		if not hold_broken:
			message = "Форма нарушена — рекорд остановлен."
		hold_broken = true
	if not hold_broken:
		hold_time += dt
		record_clean_hold(dt)
		credit_hold()
		best_hold = maxf(best_hold, hold_time)
		update_record(best_hold)
		message = "Держи вертикаль. Shift — баланс." if exercise == 16 else "Держи горизонталь. Корректируй до нарушения формы."
	if form < 0.58 or ratio < 0.43:
		fail("Удержание сорвано: мышцы устали.")

func fail(reason: String) -> void:
	if is_instance_valid(npc_crowd):
		npc_crowd.submit_duel_player(exercise,mass,grip,reps,best_hold)
	message = reason + " Заверши подход или отдохни."
	failed = true

func record_key() -> String:
	return str(exercise) + ":" + str(roundi(mass * 2.0)) + (":" + str(grip) if exercise == 0 else "")

# Advanced statistics are measured only on credited units; legacy records
# stay valid, but unobserved timing/volume cannot be reconstructed.
func detail_entry() -> Dictionary:
	var key: String = str(exercise)
	if not record_details.has(key):
		record_details[key] = {}
	return record_details[key]

func record_clean_rep() -> void:
	var d: Dictionary = detail_entry()
	d["reps"] = float(d.get("reps",0.0))+1.0
	d["volume"] = float(d.get("volume",0.0))+mass
	if mass > 0.0:
		d["relative"] = maxf(float(d.get("relative",0.0)),mass/body_mass())
	if exercise not in [7,8] and last_ascent_time > 0.0:
		if not d.has("fastest") or last_ascent_time < float(d["fastest"]):
			d["fastest"] = last_ascent_time
			d["fastest_kg"] = mass
	var quality: float = 1.0 if exercise in [7,8] else clampf(minf(technique,1.0-sway*0.5),0.0,1.0)
	set_quality_sum += quality
	set_quality_units += 1.0

func record_clean_hold(dt: float) -> void:
	var d: Dictionary = detail_entry()
	d["hold"] = float(d.get("hold",0.0))+dt
	set_quality_sum += clampf(form,0.0,1.0)*dt
	set_quality_units += dt
	if mass > 0.0:
		d["relative"] = maxf(float(d.get("relative",0.0)),mass/body_mass())

func finish_record_details() -> void:
	if set_quality_units > 0.0:
		var d: Dictionary = detail_entry()
		d["sets"] = float(d.get("sets",0.0))+1.0
		d["quality"] = maxf(float(d.get("quality",0.0)),set_quality_sum/set_quality_units)
	if exercise in [7,8] and active:
		var d: Dictionary = detail_entry()
		var streak: float = float(d.get("streak",0.0))+1.0 if reps > 0 else 0.0
		d["streak"] = streak
		d["best_streak"] = maxf(float(d.get("best_streak",0.0)),streak)
		d["attempts"] = float(d.get("attempts",0.0))+1.0

func update_record(value: float) -> void:
	var key := record_key()
	var previous: float = float(records.get(key,0.0))
	if value > previous:
		if set_record_before < 0.0:
			set_record_before = previous
		set_record_after = value
	records[key] = maxf(previous, value)
	if mass == 0.0:
		var thresholds := [5.0, 10.0, 1.0, 5.0, 3.0, 5.0, 1.0, 1.0, 1.0, 8.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 1.0, 1.0, 1.0, 5.0, 1.0]
		if exercise<thresholds.size() and value >= thresholds[exercise]:
			mastered[exercise] = true

# History uses measured training time, not the wall clock or invented past data.
func capture_progress(force: bool = false) -> void:
	var stamp: float = snappedf(total_training,0.1)
	if not progress_history.is_empty() and not force and stamp-float(progress_history[-1][0])<60.0:
		return
	var point: Array = [stamp,snappedf(body_mass(),0.01),snappedf(grip_strength,0.01),snappedf(explosive_power,0.01)]
	for values in [strength,endurance,mastery]:
		for value in values:
			point.append(snappedf(float(value),0.01))
	if not progress_history.is_empty() and is_equal_approx(stamp,float(progress_history[-1][0])):
		progress_history[-1]=point
	else:
		progress_history.append(point)
	while progress_history.size()>180:
		progress_history.remove_at(1)

func commit_record_notice() -> void:
	if set_record_before<0.0 or set_record_after<=set_record_before:
		return
	var hold: bool = exercise==9 or exercise in Balance.STATICS
	# Avoid notifications for tiny fractional improvements and unfinished holds.
	if hold and (set_record_after<1.0 or floori(set_record_after*10.0)<=floori(set_record_before*10.0)):
		return
	if is_instance_valid(npc_crowd):
		npc_crowd.player_event("record",athlete.position,-1,exercise,mass,grip,set_record_after)
	record_history.append([snappedf(total_training,0.1),exercise,mass,grip if exercise==0 else 0,snappedf(set_record_after,0.01)])
	while record_history.size()>300:
		record_history.pop_front()
	if not is_instance_valid(record_popup):
		return
	var units: String = "%.1f с" % set_record_after if hold else "%d повт." % roundi(set_record_after)
	var improvement: String = "Первый результат" if set_record_before<=0.0 else ("+%.1f с" % (set_record_after-set_record_before) if hold else "+%d повт." % roundi(set_record_after-set_record_before))
	var weight_label: String = " · %.1f кг" % mass if mass>0.0 else ""
	record_popup_text.text = "%s%s · %s  /  %s" % [NAMES[exercise],weight_label,units,improvement]
	record_popup_time=3.5
	record_popup.modulate.a=0.0
	record_popup.visible = not modal_ui_open()
	if is_instance_valid(record_sound) and is_instance_valid(courtyard_audio) and not courtyard_audio.muted:
		record_sound.play()

func make_record_chime() -> AudioStreamWAV:
	var rate: int = 22050
	var frames: int = int(rate*0.52)
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in range(frames):
		var time: float = float(i)/float(rate)
		var value: float = 0.0
		for note in range(3):
			var age: float = time-float(note)*0.085
			if age>=0.0:
				var hz: float = float([523.25,659.25,783.99][note])
				value+=sin(TAU*hz*age)*minf(1.0,age/0.009)*exp(-age*12.0)*0.18
		pcm.encode_s16(i*2,roundi(clampf(value,-1.0,1.0)*32767.0))
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=rate
	stream.data=pcm
	return stream

func finish_set() -> void:
	if is_instance_valid(npc_crowd):
		npc_crowd.submit_duel_player(exercise,mass,grip,reps,best_hold)
	if active:
		finish_record_details()
		commit_record_notice()
		last_load = work.duplicate()
		var total := 0.0
		for i in range(6):
			total += float(work[i])
			strength[i] += Balance.strength_gain(float(strength[i]), float(Balance.BASE_STRENGTH[i]), float(earned_work[i]))
			endurance[i] += Balance.endurance_gain(float(endurance[i]), float(Balance.BASE_ENDURANCE[i]), float(earned_endurance[i]))
			growth[i] = minf(Balance.MAX_GROWTH, float(growth[i]) + Balance.muscle_gain(float(growth[i]), float(earned_growth[i])))
		physique=Physique.clean(physique,growth)
		Physique.growth_step(physique,earned_growth,exercise,grip,transitioned)
		if is_instance_valid(athlete) and is_instance_valid(athlete.anatomical_model):
			athlete.anatomical_model.set_physique(physique,growth)
		if first_tired < 0 and total > 0.0:
			var highest := 0.0
			for i in range(6):
				if float(fatigue[i]) > highest:
					highest = float(fatigue[i])
					first_tired = i
		# Only credited repetitions / valid holds can improve these attributes.
		grip_strength = minf(1000.0,grip_strength + Balance.attribute_gain(grip_strength, WorkoutPerformance.BASE_GRIP, earned_grip, 0.14, 50.0))
		grip_endurance = minf(1000.0,grip_endurance + Balance.attribute_gain(grip_endurance, WorkoutPerformance.BASE_GRIP_ENDURANCE, earned_grip, 0.12, 45.0))
		explosive_power = minf(1000.0,explosive_power + Balance.attribute_gain(explosive_power, WorkoutPerformance.BASE_POWER, earned_power, 0.13, 35.0))
		var limiting: String = "Хват" if uses_grip() and WorkoutPerformance.grip_ratio(grip_strength, grip_fatigue, grip_load()) < 1.05 else (str(MUSCLES[first_tired]) if first_tired >= 0 else "нет")
		if is_instance_valid(load_label):
			load_label.text = "Последний подход · лимит: " + limiting
		message = "Подход завершён. Прогресс сохранён." if reps > 0 or best_hold >= 2.0 else "Нет чистых повторов / удержания 2 с — только усталость."
		var is_hold_reward: bool=exercise==9 or exercise in Balance.STATICS
		var reward := economy.award_training(total_training,set_quality_units,is_hold_reward)
		if set_quality_units >= (8.0 if is_hold_reward else 3.0):
			reward += economy.advance_contract("training",total_training)
		var new_record: bool=set_record_before>=0.0 and set_record_after>set_record_before
		if is_hold_reward:
			new_record=new_record and set_record_after>=1.0 and floori(set_record_after*10.0)>floori(set_record_before*10.0)
		if set_record_before>=0.0:
			reward += economy.award_achievements(records)
			if new_record:
				reward += economy.advance_contract("record",total_training)
		if reward>0:
			message += " · +%d ₽" % reward
		capture_progress(set_record_before>=0.0)
	reset_set()
	save_game()

func reset_set() -> void:
	set_record_before=-1.0
	set_record_after=0.0
	set_quality_sum = 0.0
	set_quality_units = 0.0
	bench_failed = false
	trick_phase = 0
	trick_time = 0.0
	trick_power = 0.0
	kip_charge = 0.0
	dip_lowered = false
	active = false
	hang_wait_release = exercise == 9 and (effort_touch or Input.is_physical_key_pressed(KEY_SPACE))
	failed = false
	height = 1.0 if exercise in [5,Balance.SQUAT] else 0.0
	velocity = 0.0
	sway = 0.0
	form = 0.0 if exercise == 21 else 1.0
	reps = 0
	hold_time = 0.0
	best_hold = 0.0
	reached_top = false
	transitioned = false
	hold_broken = false
	technique = 1.0
	first_tired = -1
	work.fill(0.0)
	discard_pending()
	earned_work.fill(0.0)
	earned_endurance.fill(0.0)
	earned_growth.fill(0.0)
	earned_grip = 0.0
	earned_power = 0.0
	ascent_time = 0.0
	last_ascent_time = 0.0
	credited_hold = 0.0

func rest() -> void:
	if wardrobe_open or record_book.visible or death_time > 0.0 or slip_time > 0.0:
		return
	if mounted:
		toggle_mount()
		resting = max_fatigue() > 0.0
	else:
		resting = not resting and max_fatigue() > 0.0
	message = "Отдых начат." if resting else "Отдых остановлен." if max_fatigue() > 0.0 else "Мышцы уже восстановлены."
	save_game()
	refresh_hud()

func can_buy_recovery(kind: String = "massage") -> bool:
	var price: int=Economy.recovery_price(kind)
	if price<0 or not is_instance_valid(combat) or not is_instance_valid(npc_crowd) or mounted or modal_ui_open() or combat.active or watch_id>=0 or death_time>0.0 or slip_time>0.0 or npc_crowd.duel_active() or economy.balance<price:
		return false
	match kind:
		"drink":
			return maxf(grip_fatigue,power_fatigue)>=20.0
		"meal":
			return max_fatigue()>=20.0
		"massage":
			return max_fatigue()>=30.0
	return false

func buy_recovery(kind: String = "massage") -> void:
	if not can_buy_recovery(kind):
		return
	var price: int=Economy.recovery_price(kind)
	var points: float=Economy.recovery_points(kind)
	var before := economy.snapshot()
	var old_fatigue := fatigue.duplicate()
	var old_grip := grip_fatigue
	var old_power := power_fatigue
	if not economy.spend(price,Economy.recovery_name(kind)):
		return
	match kind:
		"drink":
			grip_fatigue=maxf(0.0,grip_fatigue-points)
			power_fatigue=maxf(0.0,power_fatigue-points)
		"meal":
			for i in range(6):
				fatigue[i]=maxf(0.0,float(fatigue[i])-points)
			grip_fatigue=maxf(0.0,grip_fatigue-points*0.60)
			power_fatigue=maxf(0.0,power_fatigue-points*0.60)
		"massage":
			for i in range(6):
				fatigue[i]=maxf(0.0,float(fatigue[i])-points)
			grip_fatigue=maxf(0.0,grip_fatigue-points)
			power_fatigue=maxf(0.0,power_fatigue-points)
	if not save_game():
		economy.restore(before,records,outfit,total_training)
		fatigue=old_fatigue
		grip_fatigue=old_grip
		power_fatigue=old_power
	else:
		message="%s · −%d ₽" % [Economy.recovery_name(kind),price]
	refresh_hud()

func choose(index: int) -> void:
	if str(npc_crowd.duel.get("phase",""))=="player":
		return
	if not mounted or index not in station_options() or death_time > 0.0 or dismounting:
		return
	if station==1 and not floor_training_safe(floor_position):
		message="Площадка занята или неровная. Заверши упражнение и найди свободное место."
		refresh_hud()
		return
	finish_set()
	exercise = index
	mass = bench_weight if exercise == 6 else (squat_weight if exercise==Balance.SQUAT else 0.0)
	athlete.rotation = Vector3.ZERO
	reset_set()
	message = "Готов к подходу."
	refresh_hud()

func change_grip() -> void:
	if str(npc_crowd.duel.get("phase",""))=="player":
		return
	if exercise != 0:
		return
	finish_set()
	grip = (grip + 1) % 3
	message = "Хват: " + GRIPS[grip]

func weight_available() -> bool:
	return exercise in [1,5,6,Balance.SQUAT] or (exercise < 7 and bool(mastered[exercise]))

func change_weight(direction: int) -> void:
	if str(npc_crowd.duel.get("phase",""))=="player":
		return
	if not mounted or (exercise >= 7 and exercise!=Balance.SQUAT) or exercise==6 or (exercise==Balance.SQUAT and active):
		return
	if not weight_available():
		message = "Сначала освой упражнение без веса."
		return
	finish_set()
	mass = clampf(mass + direction * 2.5, 20.0 if exercise==Balance.SQUAT else 0.0, Balance.max_weight(exercise))
	if exercise==Balance.SQUAT:
		squat_weight=mass
		save_game()
	courtyard_audio.play_at("plate_clink", athlete.position + Vector3(0,0.8,0), -9.0)
	refresh_hud()

func edit_bench_plates(action: int) -> void:
	if not mounted or exercise!=6 or active or failed or str(npc_crowd.duel.get("phase",""))=="player":
		return
	var value := float(PlateLoad.VALUES[bench_plate_select.selected])
	if action==1:
		if not PlateLoad.can_add(bench_stack,value):
			return
		bench_stack.append(value)
	elif action==-1:
		if bench_stack.is_empty():
			return
		bench_stack.pop_back()
	else:
		bench_stack.clear()
	bench_weight=PlateLoad.total(bench_stack)
	mass=bench_weight
	athlete.set_bench_stack(bench_stack,mass)
	update_racks()
	courtyard_audio.play_at("plate_clink",athlete.position+Vector3(0,0.8,0),-9.0)
	message="Штанга: %.1f кг · %d/10 блинов" % [mass,bench_stack.size()*2]
	save_game()
	refresh_hud()

func public_player_profile() -> Dictionary:
	return {
		"nickname":SaveSlots.clean_nickname(nickname),
		"height_cm":height_cm,
		"role":"Игрок",
		"style":0,
		"strength":strength.duplicate(),
		"endurance":endurance.duplicate(),
		"growth":growth.duplicate(),
		"fatigue":fatigue.duplicate(),
		"grip":grip_strength,
		"grip_endurance":grip_endurance,
		"grip_fatigue":grip_fatigue,
		"power":explosive_power,
		"power_fatigue":power_fatigue,
		"deaths":deaths,
		"mastery":mastery.duplicate()
	}

func save_game() -> bool:
	# Benchmark runs are read-only with respect to the player's save slot.
	if OS.get_cmdline_user_args().has("--benchmark"):
		return true
	if not save_store.valid_slot(slot_index):
		return false
	var clean_name := SaveSlots.clean_nickname(nickname)
	if not SaveSlots.valid_nickname(clean_name):
		clean_name="Игрок %02d" % (slot_index+1)
	nickname=clean_name
	physique=Physique.clean(physique,growth)
	var snapshot := {"nickname":nickname,"physique":physique,"height_cm":height_cm,"strength": strength, "endurance": endurance, "fatigue": fatigue, "records": records, "record_details": record_details, "progress_history": progress_history, "record_history": record_history, "mastered": mastered, "mastery": mastery, "mastery_work_seconds": mastery_work_seconds, "training": total_training, "growth": growth, "bench_weight": bench_weight, "squat_weight": squat_weight, "bench_plates": bench_stack, "version": 11, "hairstyle": hairstyle, "outfit": outfit, "walk_style":walk_style_id,"run_style":run_style_id, "recent_dose": recent_dose, "recent_grip": recent_grip, "recent_power": recent_power, "deaths": deaths, "grip_strength": grip_strength, "grip_endurance": grip_endurance, "grip_fatigue": grip_fatigue, "explosive_power": explosive_power, "power_fatigue": power_fatigue, "fight_league": fight_league.snapshot(),"economy":economy.snapshot(),"face_damage":face_damage.duplicate()}
	var err := save_store.write_slot(slot_index, snapshot)
	if err != OK:
		message = "Ошибка сохранения: " + error_string(err)
		return false
	autosave_clock=0.0
	return true

func load_game() -> void:
	var data := save_store.read_slot(slot_index)
	var saved_nickname := SaveSlots.clean_nickname(data.get("nickname",""))
	nickname=saved_nickname if SaveSlots.valid_nickname(saved_nickname) else "Игрок %02d" % (slot_index+1)
	height_cm=Genetics.clean(data.get("height_cm",Genetics.REFERENCE_HEIGHT))
	fight_league.restore(data.get("fight_league",{}))
	face_damage=FaceDamage.clean(data.get("face_damage",[]))
	if not data.is_empty():
		for key in ["strength", "endurance", "fatigue", "growth"]:
			if data.has(key) and data[key] is Array and data[key].size() == 6:
				var values: Array=data[key].duplicate()
				if key in ["fatigue","growth"]:
					for i in range(6):
						values[i]=clampf(float(values[i]),0.0,Balance.MAX_GROWTH if key=="growth" else 100.0)
				set(key,values)
		if data.get("records", {}) is Dictionary:
			records = data.get("records", {})
		record_details = RecordBook.clean_details(data.get("record_details",{}))
		outfit = Cosmetics.unlocked_outfit(data.get("outfit",[]),records)
		progress_history = RecordBook.clean_history(data.get("progress_history",[]),false)
		record_history = RecordBook.clean_history(data.get("record_history",[]),true)
		total_training = float(data.get("training", 0.0))
		deaths = int(data.get("deaths", 0))
		walk_style_id=WalkStyle.clean(data.get("walk_style",0))
		run_style_id=RunStyle.clean(data.get("run_style",0))
		var saved_style: Variant = data.get("hairstyle",2)
		if saved_style is int or (saved_style is float and is_finite(float(saved_style))):
			hairstyle = clampi(int(saved_style),0,HeadAccessories.STYLE_NAMES.size()-1)
		# Migrate existing athletes from their actual strength/endurance.
		var old_pull_gain := maxf(0.0, minf(float(strength[0]) - 32.0, float(strength[3]) - 30.0))
		var old_push_gain := maxf(0.0, minf(float(strength[1]) - 30.0, float(strength[4]) - 28.0))
		grip_strength = clampf(float(data.get("grip_strength", WorkoutPerformance.BASE_GRIP + old_pull_gain * 1.45)), 1.0, 1000.0)
		grip_endurance = clampf(float(data.get("grip_endurance", WorkoutPerformance.BASE_GRIP_ENDURANCE + maxf(0.0, float(endurance[3]) - 32.0) * 0.8)), 1.0, 1000.0)
		explosive_power = clampf(float(data.get("explosive_power", WorkoutPerformance.BASE_POWER + maxf(old_pull_gain, old_push_gain) * 0.55)), 1.0, 1000.0)
		grip_fatigue = clampf(float(data.get("grip_fatigue", 0.0)), 0.0, 100.0)
		power_fatigue = clampf(float(data.get("power_fatigue", 0.0)), 0.0, 100.0)
		var saved_dose = data.get("recent_dose", [])
		if saved_dose is Array and saved_dose.size() == 6:
			for i in range(6):
				recent_dose[i] = clampf(float(saved_dose[i]), 0.0, 48.0)
		recent_grip = clampf(float(data.get("recent_grip", 0.0)), 0.0, 48.0)
		recent_power = clampf(float(data.get("recent_power", 0.0)), 0.0, 48.0)
		bench_weight = clampf(float(data.get("bench_weight", 50.0)), 20.0, Balance.max_weight(6))
		squat_weight=clampf(float(data.get("squat_weight",20.0)),20.0,Balance.max_weight(Balance.SQUAT))
		bench_stack=PlateLoad.restore(data.get("bench_plates",null),bench_weight)
		bench_weight=PlateLoad.total(bench_stack)
		if data.get("mastered", []) is Array:
			for i in range(mini(Balance.EXERCISE_COUNT, data.get("mastered", []).size())):
				mastered[i] = bool(data["mastered"][i])
		mastered[6] = true
		var saved_mastery: Variant = data.get("mastery", [])
		if saved_mastery is Array:
			for i in range(mini(Balance.EXERCISE_COUNT, saved_mastery.size())):
				var value: Variant = saved_mastery[i]
				if (value is int or value is float) and is_finite(float(value)):
					mastery[i] = clampf(float(value), 0.0, 100.0)
		var saved_mastery_time: Variant = data.get("mastery_work_seconds", [])
		if saved_mastery_time is Array and saved_mastery_time.size() in [Balance.EXERCISE_COUNT-1,Balance.EXERCISE_COUNT]:
			for i in range(saved_mastery_time.size()):
				var value: Variant = saved_mastery_time[i]
				if (value is int or value is float) and is_finite(float(value)):
					mastery_work_seconds[i] = clampf(float(value), 0.0, Balance.MASTERY_FULL_SECONDS)
				mastery[i] = Balance.mastery_gain(i, float(mastery_work_seconds[i]))
		else:
			# Version 10 and older stored mastery as rep/hold counters, not time.
			for i in range(Balance.EXERCISE_COUNT):
				mastery_work_seconds[i] = Balance.legacy_mastery_seconds(i, float(mastery[i]))
				mastery[i] = Balance.mastery_gain(i, float(mastery_work_seconds[i]))
			# Keep the journal graph on the same rebased scale as current mastery.
			for history_row in progress_history:
				if not history_row is Array or history_row.size() != 16 + Balance.EXERCISE_COUNT:
					continue
				for i in range(Balance.EXERCISE_COUNT):
					var history_value: Variant = history_row[16 + i]
					if (history_value is int or history_value is float) and is_finite(float(history_value)):
						history_row[16 + i] = Balance.mastery_gain(i, Balance.legacy_mastery_seconds(i, float(history_value)))
		if not data.has("growth"):
			for i in range(6):
				growth[i] = clampf((float(strength[i]) - 30.0) / 110.0, 0.0, 1.0)
		for key in records.keys():
			if str(key).begins_with("0:") and str(key).split(":").size() == 2 and not records.has(str(key) + ":0"):
				records[str(key) + ":0"] = records[key]
	economy.restore(data.get("economy",null),records,outfit,total_training)
	physique=Physique.clean(data.get("physique",{}),growth)

func leave_to_menu() -> void:
	if returning_to_menu:
		return
	if is_instance_valid(combat) and combat.active:
		combat.stop()
	if is_instance_valid(party):
		party.shutdown()
	if is_instance_valid(arena):
		arena.shutdown()
	if is_instance_valid(npc_dialogue):
		npc_dialogue.close_dialogue()
	if is_instance_valid(npc_crowd):
		npc_crowd.cancel_duel()
	if wardrobe_open:
		close_wardrobe(false)
	if returning_to_menu:
		return
	var error_revision := online_connection.save_error_revision if is_instance_valid(online_connection) else 0
	finish_set()
	if not save_game():
		refresh_hud()
		pause_exit_failed(message)
		return
	returning_to_menu = true
	set_physics_process(false)
	if is_instance_valid(online_connection):
		message = "Ожидаем подтверждения сохранения…"
		if is_instance_valid(pause_notice) and pause_panel.visible:
			pause_notice.text=message
		refresh_hud()
		if not await save_store.wait_for_saves(error_revision):
			returning_to_menu = false
			set_physics_process(true)
			message = "Не удалось сохранить ни на сервере, ни в локальную копию."
			refresh_hud()
			pause_exit_failed(message)
			return
		message = "Локальная копия сохранена. Синхронизация ожидает подключения." if save_store.has_pending_local_backups() else "Прогресс сохранён локально и подтверждён сервером."
	if is_instance_valid(npc_crowd):
		npc_crowd.persist()
	set_physics_process(false)
	return_to_menu.emit()

func nearby_npc() -> int:
	if not is_instance_valid(npc_crowd) or watch_id>=0 or mounted or wardrobe_open or death_time>0.0 or slip_time>0.0 or record_book.visible or visual_settings.visible or npc_dialogue.visible or (is_instance_valid(league_menu) and league_menu.visible):
		return -1
	return npc_crowd.nearest_conversation(athlete.position)

func nearest_remote_player() -> String:
	if not is_instance_valid(online_connection) or not online_connection.ready_online:
		return ""
	var nearest := ""
	var best := 2.4
	for key in remote_players:
		var remote=remote_players[key]
		if not is_instance_valid(remote) or not remote.visible or remote.snapshot.size()!=19:
			continue
		var distance: float=remote.position.distance_to(athlete.position)
		if distance<=best:
			best=distance
			nearest=str(key)
	return nearest

func toggle_npc_dialogue() -> void:
	if npc_dialogue.visible:
		npc_dialogue.close_dialogue()
		return
	var id := nearby_npc()
	if id<0:
		if not mounted and not wardrobe_open and not record_book.visible and not visual_settings.visible:
			toast="Подойди ближе к спортсмену, чтобы поговорить [G]."
			toast_time=2.5
		return
	preview_stage=-1
	net_walk_speed=0.0
	var error: String=npc_crowd.talk_action(id,"begin")
	if not error.is_empty():
		toast=error
		toast_time=3.0
		return
	talk_clock=0.0
	talk_wait_left=8.0
	npc_dialogue.open_for(id,npc_crowd.conversation_data.bind(id),records,true)

func end_player_conversation(id: int) -> void:
	if is_instance_valid(npc_crowd):
		npc_crowd.talk_action(id,"end")
	talk_wait_left=0.0
	talk_clock=0.0

func update_player_conversation(dt: float) -> void:
	if is_instance_valid(online_connection):
		for reply in online_connection.npc_talk_replies:
			if npc_dialogue.visible and int(reply.get("id",-1))==npc_dialogue.target_id:
				npc_dialogue.close_dialogue()
				toast=str(reply.get("error","Разговор недоступен."))
				toast_time=3.0
		online_connection.npc_talk_replies.clear()
	if not npc_dialogue.visible:
		return
	var id: int=npc_dialogue.target_id
	if not npc_crowd.can_converse(id,athlete.position,4.8):
		npc_dialogue.close_dialogue()
		toast="Спортсмен отошёл. Подойди снова, чтобы поговорить."
		toast_time=3.0
		return
	if npc_dialogue.waiting:
		talk_wait_left-=dt
		if npc_crowd.talk_ready(id):
			npc_dialogue.confirm_ready()
		elif talk_wait_left<=0.0:
			npc_dialogue.close_dialogue()
			toast="Не удалось начать разговор. Попробуй ещё раз."
			toast_time=3.0
			return
	talk_clock+=dt
	if talk_clock>=2.0:
		talk_clock=0.0
		npc_crowd.talk_action(id,"keep")

func journal_typing() -> bool:
	return is_instance_valid(record_book) and record_book.visible and is_instance_valid(record_book.search) and record_book.search.has_focus()

func _input(event: InputEvent) -> void:
	# Leave desktop shortcuts to the global handler even during combat.
	if PCSettings.native_display() and PCSettings.shortcut(event)!=0:
		return
	if not session_ready or returning_to_menu:
		return
	if is_instance_valid(party):
		if party.handle_input(event):
			get_viewport().set_input_as_handled()
			return
		if party.menu_visible() or party.in_bout():
			return
	var escape: bool=event is InputEventKey and (event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE)
	if is_instance_valid(character_panel) and character_panel.visible:
		if escape and event.pressed and not event.echo:
			close_character_menu()
			get_viewport().set_input_as_handled()
		return
	if escape and event.pressed and not event.echo:
		for menu in [visual_settings,pause_panel,record_book,npc_dialogue,wardrobe_panel,league_menu,physique_studio]:
			if UI.dismiss_dropdown(menu):
				get_viewport().set_input_as_handled()
				return
	# Escape is never a direct exit. Each modal owns its own back action.
	if pause_interface_active():
		if escape and event.pressed:
			if not event.echo and not pause_busy:
				if visual_settings.visible:
					toggle_visual_settings()
				elif pause_confirmation.visible:
					cancel_pause_exit()
				else:
					close_pause_menu()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F3 and visual_settings.visible and not pause_busy:
			toggle_visual_settings()
			get_viewport().set_input_as_handled()
		return
	# The wardrobe owns input until explicitly closed; escape cannot be
	# intercepted by another modal or combat shortcut.
	if wardrobe_open:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_E or event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE):
			last_e=event.physical_keycode==KEY_E or Input.is_physical_key_pressed(KEY_E)
			close_wardrobe(false)
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(physique_studio) and physique_studio.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_F4 or event.keycode==KEY_ESCAPE):
			physique_studio.close_studio()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F4 and not combat.active and not modal_ui_open():
		toggle_physique_studio()
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(league_menu) and league_menu.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_U or event.keycode==KEY_ESCAPE):
			league_menu.close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_U and not combat.active and not modal_ui_open():
		open_league()
		get_viewport().set_input_as_handled()
		return
	# Active modals own keyboard/mouse input; B/G/V/R must not mutate
	# the world while a settings, journal or achievement screen is open.
	if visual_settings.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_F3 or event.keycode==KEY_ESCAPE):
			toggle_visual_settings()
			get_viewport().set_input_as_handled()
		return
	if record_book.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.ctrl_pressed and event.physical_keycode==KEY_F:
				record_book.focus_search()
				get_viewport().set_input_as_handled()
				return
			# A focused text field owns letters, including physical J/T.
			if journal_typing() and event.physical_keycode in [KEY_J,KEY_T]:
				last_j=Input.is_physical_key_pressed(KEY_J) or event.physical_keycode==KEY_J
				last_t=Input.is_physical_key_pressed(KEY_T) or event.physical_keycode==KEY_T
				return
			match event.physical_keycode:
				KEY_J: toggle_record_book()
				KEY_T: toggle_tree()
				KEY_F3: toggle_visual_settings()
				_:
					if event.keycode==KEY_ESCAPE:
						record_book.hide()
			last_j=event.physical_keycode==KEY_J or Input.is_physical_key_pressed(KEY_J)
			last_t=event.physical_keycode==KEY_T or Input.is_physical_key_pressed(KEY_T)
			# Consume handled keyboard shortcuts but allow focused UI keys.
			if event.physical_keycode in [KEY_J,KEY_T,KEY_F3] or event.keycode==KEY_ESCAPE:
				get_viewport().set_input_as_handled()
		return
	if escape and event.pressed and not event.echo and is_instance_valid(combat) and combat.active:
		open_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(combat) and combat.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if watch_id>=0 and event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_V or event.keycode==KEY_ESCAPE):
		stop_npc_watch()
		get_viewport().set_input_as_handled()
		return
	if not npc_dialogue.visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_V:
		toggle_npc_watch()
		get_viewport().set_input_as_handled()
		return
	if watch_id>=0:
		return
	if npc_dialogue.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_G or event.keycode==KEY_ESCAPE):
			npc_dialogue.close_dialogue()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_G:
		toggle_npc_dialogue()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F3 or (visual_settings.visible and event.keycode == KEY_ESCAPE):
			toggle_visual_settings()
			get_viewport().set_input_as_handled()
			return
	if visual_settings.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C and not wardrobe_open and not record_book.visible:
			cycle_camera()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_M:
			toggle_audio()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_R and not wardrobe_open:
			yard.reset_camera()
			get_viewport().set_input_as_handled()
			return
	if escape and event.pressed:
		if not event.echo:
			open_pause_menu()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		effort_touch=false
		control_touch=false
		net_walk_speed=0.0
	# Startup owns window close; do not settle the same set twice or
	# mutate the world while a save/quit request is already in progress.

func cycle_camera() -> void:
	var mode := yard.cycle_camera()
	camera_button.text = "Камера [C]: " + mode

func toggle_audio() -> void:
	courtyard_audio.set_muted(not courtyard_audio.muted)
	set_meta(UI.MUTED_META,courtyard_audio.muted)
	audio_button.text = "Звук [M]: выкл." if courtyard_audio.muted else "Звук [M]: вкл."

func label(parent: Node, value: String, size: int = 16) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("#eeeeee"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func button(parent: Node, value: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size = Vector2(0, 29)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func panel(root: Control, anchor: Vector4, offsets: Vector4) -> VBoxContainer:
	var p := PanelContainer.new()
	root.add_child(p)
	p.anchor_left = anchor.x
	p.anchor_top = anchor.y
	p.anchor_right = anchor.z
	p.anchor_bottom = anchor.w
	p.offset_left = offsets.x
	p.offset_top = offsets.y
	p.offset_right = offsets.z
	p.offset_bottom = offsets.w
	p.add_theme_stylebox_override("panel",ClubUI.plate(Color("#18272cf7"),ClubUI.LINE,11,true))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	return v

# Advisory targets include a small reserve for fatigue during the movement.
# They are not new unlocks, exact repetition predictions or a guarantee.
func readiness_rows() -> Array:
	var result: Array = []
	var required: float = demand(0)
	var ratio: float = 1.10
	if exercise in Balance.STATICS:
		ratio = 1.15
	elif exercise in [7,8]:
		ratio = 1.15
	var w: Array = weights(0)
	var targets: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
	if exercise==Balance.SQUAT:
		return [{"name":"Ноги + кор","now":squat_capacity(),"fresh":squat_capacity(true),"target":required*ratio,"tip":"Приседания с посильным весом"}]
	if exercise == 6:
		# Invert the actual bench_limit() formula for each limiting muscle.
		targets[1] = mass * 1.10 * 30.0 / 57.0
		targets[2] = mass * 1.10 * 28.0 / (57.0 * 1.40)
		targets[4] = mass * 1.10 * 28.0 / (57.0 * 1.08)
	else:
		for i in range(6):
			if float(w[i]) >= 0.48 and exercise != 9:
				targets[i] = required * float(w[i]) * ratio
		if exercise in Balance.MUSCLE_UPS:
			var press: Array = weights(1)
			for i in range(6):
				if float(press[i]) >= 0.48:
					targets[i] = maxf(float(targets[i]), demand(1) * float(press[i]) * ratio)
	var names: Array = ["Спина", "Грудь", "Плечи", "Сгибатели рук", "Трицепсы", "Кор"]
	var practice: Array = ["Подтягивания или вис в группировке", "Отжимания или жим", "Стойка, отжимания или брусья", "Подтягивания обратным хватом", "Брусья или отжимания", "Уголок или вис в группировке"]
	var bench_tired: float = maxf(float(fatigue[1]),maxf(float(fatigue[4])*0.85,float(fatigue[2])*0.5))
	for i in range(6):
		if float(targets[i]) > 0.0:
			var tired: float = bench_tired if exercise == 6 else float(fatigue[i])
			var fresh: float = float(strength[i])
			result.append({"name":names[i],"now":fresh*(1.0-tired*0.0065),"fresh":fresh,"target":float(targets[i]),"tip":practice[i]})
	if uses_grip():
		var load: float = maxf(grip_load(),Balance.planned_grip_load(exercise,mass,body_mass(),grip))
		var tired: float = grip_fatigue
		if exercise in [7,8]:
			# Catch adds five fatigue points; both NPC and player planning use its load.
			tired = minf(100.0,tired+5.0)
		var fresh_grip: float = grip_strength * (0.9625 if exercise in [7,8] else 1.0)
		result.append({"name":"Хват","now":grip_strength*(1.0-tired*0.0075),"fresh":fresh_grip,"target":load*1.10,"tip":"Обычный вис и подтягивания"})
	if exercise in Balance.MUSCLE_UPS:
		# Fatigue affects pulling speed, but resting cannot unlock this raw threshold.
		result.append({"name":"Взрывная сила","now":explosive_power,"fresh":explosive_power,
			"target":Balance.muscle_up_min_power(exercise),"tip":"Для выхода: взрывные подтягивания и дожим","threshold":true})
	elif exercise in [7,8]:
		var tip: String = "Взрывные подтягивания и быстрые отжимания"
		# Convert the same power_factor() used by trick_step into effective points.
		var minimum: float = 0.82 if exercise == 7 else 1.02
		var goal_power := WorkoutPerformance.BASE_POWER * pow(minimum * 1.10, 1.0 / WorkoutPerformance.POWER_EXPONENT)
		var effective: float = WorkoutPerformance.BASE_POWER * pow(WorkoutPerformance.power_factor(explosive_power, local_power_fatigue(w)), 1.0 / WorkoutPerformance.POWER_EXPONENT)
		var fresh_power: float = WorkoutPerformance.BASE_POWER * pow(WorkoutPerformance.power_factor(explosive_power, 0.0), 1.0 / WorkoutPerformance.POWER_EXPONENT)
		result.append({"name":"Взрывная сила","now":effective,"fresh":fresh_power,"target":goal_power,"tip":tip})
	return result

# Truncate rather than round up across a progression threshold.
static func power_text(points: float) -> String:
	return ("%.2f" % (floorf(points * 100.0) / 100.0)).replace(".", ",")

func refresh_transfer_timing(effort: bool) -> void:
	var window := muscle_up_window()
	var required := Balance.muscle_up_min_power(exercise)
	var low_power := explosive_power < required
	var color := Color.WHITE
	var cue: String
	var progress := clampf(height / window.x * 100.0, 0.0, 100.0)
	if failed:
		cue = "Отказ · заверши подход"
		color = Color("#ffaaa1")
	elif transitioned or reached_top:
		cue = "Плавно опускайся" if reached_top or not effort else "Дожим · держи пробел"
		progress = height * 100.0
	elif low_power:
		cue = "Взрывная сила: %s из %s" % [power_text(explosive_power), power_text(required)]
		color = Color("#ffbd87")
	elif exercise == 18 and kip_charge < 1.0 and height <= 0.0:
		cue = "Раскачка: %d%% · держи пробел" % floori(kip_charge * 100.0)
		progress = kip_charge * 100.0
	elif active and not dismounting and mount_blend >= 1.0 and transfer_blocker(effort).is_empty():
		cue = "Отпусти Shift и нажми снова" if previous_control else "SHIFT — ПЕРЕХОД!"
		color = ClubUI.TICKET
	elif active and not effort and height > 0.0:
		cue = "Нет тяги · держи пробел"
	elif active and height > window.y:
		cue = "Окно перехода закрыто"
	elif active and height >= window.x and velocity < muscle_up_min_speed():
		cue = "Не хватает скорости тяги"
	else:
		cue = "Тяга: %d%% · переход %d–%d%%" % [floori(height * 100.0), roundi(window.x * 100.0), roundi(window.y * 100.0)]
	readiness_timing.text = cue
	readiness_timing.modulate = color
	readiness_timing_bar.visible = not failed and not low_power
	readiness_timing_bar.value = progress

func refresh_readiness() -> void:
	readiness_panel.visible = mounted and death_time <= 0.0 and not wardrobe_open
	if not mounted and readiness_expanded:
		toggle_readiness_details()
	if not readiness_panel.visible:
		return
	var compact: bool=mounted and active
	var show_score := not (failed and exercise in Balance.MUSCLE_UPS)
	readiness_title.visible = show_score
	readiness_summary.visible = show_score
	readiness_meter.visible = show_score
	var power_shortfall := exercise in Balance.MUSCLE_UPS and explosive_power < Balance.muscle_up_min_power(exercise)
	readiness_meter.theme_type_variation = &"DvorFatigue" if power_shortfall else &""
	readiness_tip.visible=not compact
	readiness_toggle.visible=not compact
	readiness_details.visible=readiness_expanded and not compact
	var rows: Array = readiness_rows()
	var score: float = 1.0
	var fresh_score: float = 1.0
	var weakest: Dictionary = {}
	var worst: float = 1.0
	for i in range(readiness_lines.size()):
		var line: Label = readiness_lines[i]
		line.visible = i < rows.size()
		if i >= rows.size():
			continue
		var row: Dictionary = rows[i]
		var current: float = float(row["now"])
		var fresh: float = float(row["fresh"])
		var target: float = maxf(float(row["target"]),0.01)
		score = minf(score,current/target)
		fresh_score = minf(fresh_score,fresh/target)
		if fresh/target < worst:
			worst = fresh/target
			weakest = row
		var extra: String = ""
		if fresh < target:
			extra = " · +%d" % ceili(target-fresh)
		elif current < target:
			extra = " · отдых"
		if compact:
			continue
		if row.get("threshold", false):
			line.text = "%s: %s / %s · порог" % [row.name, power_text(current), power_text(target)]
		else:
			line.text = "%s: %.1f / %.1f%s" % [str(row["name"]),current,target,extra]
		line.modulate = Color("#82d6a0") if current >= target else (Color("#f0cf88") if fresh >= target else Color("#ffaaa1"))
	readiness_meter.value = clampf(score*100.0,0.0,100.0)
	readiness_title.text = "ГОТОВНОСТЬ"
	readiness_summary.text = "%d%% сейчас"%floori(clampf(score,0.0,1.0)*100.0) if compact else "%d%% сейчас · %d%% после отдыха" % [floori(clampf(score,0.0,1.0)*100.0),floori(clampf(fresh_score,0.0,1.0)*100.0)]
	if not weakest.is_empty():
		readiness_tip.text = "Прокачать: %s. %s." % [str(weakest["name"]),str(weakest["tip"])]
	elif score < 1.0:
		readiness_tip.text = "Силы в запасе достаточно. Отдохни перед попыткой."
	else:
		readiness_tip.text = "Есть рекомендуемый запас. Следи за техникой и таймингом."
	if exercise == 9:
		readiness_tip.text += " Длительность виса зависит от выносливости хвата."
	readiness_timing.visible = exercise in [7,8,21] or exercise in Balance.STATICS or exercise in Balance.MUSCLE_UPS
	readiness_timing_bar.visible = readiness_timing.visible
	readiness_timing.modulate = Color.WHITE
	if exercise in [7,8]:
		if trick_phase == 0:
			readiness_timing.text = "Разгон: %d / 72%% · %s" % [floori(trick_power*100.0),"Shift — отпускание" if trick_power >= 0.72 else "держи пробел"]
			readiness_timing_bar.value = minf(100.0,trick_power/0.72*100.0)
		elif trick_phase == 1:
			var flight: float = trick_time/trick_duration()
			readiness_timing.text = "SHIFT — ЗАХВАТ!" if flight >= 0.79 and flight <= 1.04 else "Летим… готовь Shift"
			readiness_timing_bar.value = minf(100.0,flight/0.79*100.0)
		else:
			readiness_timing.text = "Трюк выполнен!"
			readiness_timing_bar.value = 100.0
	elif exercise in Balance.MUSCLE_UPS:
		refresh_transfer_timing(Input.is_physical_key_pressed(KEY_SPACE) or effort_touch)
	elif exercise == 21:
		readiness_timing.text = "Горизонталь: %d%% · тяга %d%%" % [floori(form*100.0),floori(height*100.0)]
		readiness_timing_bar.value = form*100.0
	elif exercise in Balance.STATICS:
		readiness_timing.text = "Форма: %d%% · держи выше 90%%" % floori(clampf(form,0.0,1.0)*100.0)
		readiness_timing_bar.value = clampf(form*100.0,0.0,100.0)

# Shared dark surfaces; the high-contrast accent identifies the main action.
func hud_style(bg: Color, edge: Color, radius: int = 5, padding: float = 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = padding
	s.content_margin_right = padding
	s.content_margin_top = padding
	s.content_margin_bottom = padding
	return s

func make_hud_theme() -> Theme:
	return preload("res://ui_theme.tres")

# A dock sizes its panel to visible content rather than leaving an empty rectangle.
func hud_dock(root: Control, anchor: Vector4, offsets: Vector4, at_bottom: bool) -> VBoxContainer:
	var dock := VBoxContainer.new()
	root.add_child(dock)
	dock.anchor_left = anchor.x
	dock.anchor_top = anchor.y
	dock.anchor_right = anchor.z
	dock.anchor_bottom = anchor.w
	dock.offset_left = offsets.x
	dock.offset_top = offsets.y
	dock.offset_right = offsets.z
	dock.offset_bottom = offsets.w
	if at_bottom:
		dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.alignment = BoxContainer.ALIGNMENT_END if at_bottom else BoxContainer.ALIGNMENT_BEGIN
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return dock

func toggle_readiness_details() -> void:
	readiness_expanded = not readiness_expanded
	readiness_details.visible = readiness_expanded and not (mounted and active)
	readiness_toggle.text = "Свернуть показатели" if readiness_expanded else "Подробнее · что прокачать"

# A bounded content region: dynamic controls can grow without moving the shell.
func hud_scroll(parent: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus=true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",6)
	scroll.add_child(content)
	return content

# The exercise list changes between stations and text sizes. Keep it as short
# as its contents allow, but scroll rather than pushing actions below the screen.
func fit_exercise_list(content: VBoxContainer) -> void:
	if not is_instance_valid(left_panel) or not is_instance_valid(content) or not left_panel.visible:
		return
	var padding := left_panel.get_theme_stylebox("panel").get_minimum_size().y
	left_panel.offset_bottom = minf(hud_root.size.y - 16.0, left_panel.offset_top + padding + content.get_combined_minimum_size().y + 2.0)

func modal_ui_open() -> bool:
	return (is_instance_valid(character_panel) and character_panel.visible) or (is_instance_valid(party) and (party.menu_visible() or party.in_bout())) or pause_interface_active() or (is_instance_valid(physique_studio) and physique_studio.visible) or wardrobe_open or record_book.visible or visual_settings.visible or npc_dialogue.visible or (is_instance_valid(league_menu) and league_menu.visible)

# One visibility owner for the world HUD. Modal screens must never leak world
# controls or steal clicks from a dialogue, journal, or settings screen.
func sync_hud_visibility() -> void:
	if not is_instance_valid(npc_dialogue) or not is_instance_valid(npc_crowd):
		return
	var modal := modal_ui_open()
	var alive := death_time <= 0.0
	hud_tools.visible = not modal and alive and watch_id < 0
	left_panel.visible = not modal and mounted and alive and not active
	right_panel.visible = not modal and scale_active and not mounted and alive and watch_id < 0
	bottom_panel.visible = not modal
	contact_panel.visible=not modal and not mounted and alive and (talk_button.visible or watch_button.visible)
	if contact_panel.visible:
		contact_title.text="НАБЛЮДЕНИЕ" if watch_id>=0 else contact_name
	readiness_panel.visible = not modal and mounted and alive
	duel_panel.visible = not modal and not npc_crowd.duel.is_empty()
	if is_instance_valid(invitation_panel) and not npc_invitation.offer.is_empty() and (modal or mounted or not alive or watch_id>=0):
		answer_player_invitation(false)
	record_popup.visible = not modal and record_popup_time > 0.0
	if modal or mounted or not alive:
		npc_info.hide()
	if is_instance_valid(yard):
		yard.camera_input_blocked=modal and not wardrobe_open and not (is_instance_valid(party) and party.in_bout())
	if modal:
		net_walk_speed=0.0
		effort_touch = false
		control_touch = false

# Group related actions while allowing the largest desktop text preset to wrap.
func hud_action_row(parent: Control) -> HFlowContainer:
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	parent.add_child(actions)
	return actions

func hud_action(parent: Control, title: String, callback: Callable, primary: bool = false) -> Button:
	var item := button(parent, title, callback)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.custom_minimum_size.y = 42 if primary else 37
	item.add_theme_font_size_override("font_size", 19 if primary else 17)
	if primary:
		item.theme_type_variation = &"DvorPrimary"
	return item

func toggle_field_tools() -> void:
	tools_expanded=not tools_expanded
	tools_disclosure.text="Инструменты  −" if tools_expanded else "Инструменты  +"
	hud_visual_row.visible=tools_expanded

func score_column(row: HBoxContainer,ratio: float) -> VBoxContainer:
	var group:=VBoxContainer.new()
	group.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	group.size_flags_stretch_ratio=ratio
	group.add_theme_constant_override("separation",1)
	row.add_child(group)
	return group

func score_title(group: VBoxContainer,caption: String) -> Label:
	var title:=label(group,caption,15)
	title.add_theme_color_override("font_color",Color("#b2cbdb"))
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return title

func status_meter(parent: VBoxContainer, fatigue: bool) -> ProgressBar:
	var meter:=ProgressBar.new()
	meter.max_value=100.0
	meter.show_percentage=false
	meter.custom_minimum_size.y=9
	if fatigue:
		meter.theme_type_variation=&"DvorFatigue"
	parent.add_child(meter)
	return meter

func build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = make_hud_theme()
	hud_root = root
	set_meta(UI.MUTED_META,courtyard_audio.muted)
	var left_shell := panel(root, Vector4.ZERO, Vector4(16, 16, 445, 860))
	left_panel = left_shell.get_parent() as Control
	var left := hud_scroll(left_shell)
	var fit_list := fit_exercise_list.bind(left)
	left.minimum_size_changed.connect(fit_list, CONNECT_DEFERRED)
	left_panel.visibility_changed.connect(fit_list, CONNECT_DEFERRED)
	root.resized.connect(fit_list, CONNECT_DEFERRED)
	left.add_theme_constant_override("separation", 8)
	ClubUI.folio(left,"01","РАБОЧАЯ СТАНЦИЯ")
	station_heading=label(left,"УПРАЖНЕНИЯ",20)
	station_heading.add_theme_color_override("font_color",ClubUI.TICKET)
	left.add_child(HSeparator.new())
	for i in range(Balance.EXERCISE_COUNT):
		var exercise_button := hud_action(left, NAMES[i], choose.bind(i))
		exercise_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		exercise_button.tooltip_text = NAMES[i]+"\n"+Physique.training_focus(i)
		exercise_buttons.append(exercise_button)
	front_select = OptionButton.new()
	front_select.fit_to_longest_item = false
	front_select.add_item("Передний вис: варианты", -1)
	for id in Balance.FRONT_VARIANTS:
		front_select.add_item(NAMES[id], id)
	front_select.item_selected.connect(func(index: int):
		if index > 0:
			choose(front_select.get_item_id(index)))
	left.add_child(front_select)
	muscle_up_select = OptionButton.new()
	muscle_up_select.fit_to_longest_item = false
	muscle_up_select.add_item("Выходы: варианты",-1)
	for id in Balance.MUSCLE_UPS:
		muscle_up_select.add_item(NAMES[id],id)
	muscle_up_select.item_selected.connect(func(index: int):
		if index > 0:
			choose(muscle_up_select.get_item_id(index)))
	left.add_child(muscle_up_select)
	for selector in [front_select, muscle_up_select]:
		selector.custom_minimum_size.y = 42
		selector.add_theme_font_size_override("font_size", 17)
	left.add_child(HSeparator.new())
	exercise_focus=label(left,"",16)
	exercise_focus.add_theme_color_override("font_color", Color("#bed0de"))
	grip_button = hud_action(left, "Хват: обычный", change_grip)
	goal = label(left, "", 16)
	var row := HBoxContainer.new()
	left.add_child(row)
	weight_row = row
	row.add_theme_constant_override("separation", 10)
	minus = button(row, "−", change_weight.bind(-1))
	weight_text = label(row, "0 кг", 17)
	weight_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weight_text.autowrap_mode=TextServer.AUTOWRAP_OFF
	weight_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	plus = button(row, "+", change_weight.bind(1))
	for adjust in [minus, plus]:
		adjust.custom_minimum_size = Vector2(62, 42)
		adjust.add_theme_font_size_override("font_size", 19)
	bench_plate_panel=VBoxContainer.new()
	left.add_child(bench_plate_panel)
	bench_plate_summary=label(bench_plate_panel,"",17)
	bench_plate_select=OptionButton.new()
	bench_plate_select.add_theme_font_size_override("font_size",18)
	bench_plate_select.custom_minimum_size.y=42
	for value in PlateLoad.VALUES:
		bench_plate_select.add_item("2 × "+str(value)+" кг")
	bench_plate_select.select(2)
	bench_plate_panel.add_child(bench_plate_select)
	bench_plate_select.item_selected.connect(func(_index: int): refresh_hud())
	bench_add=hud_action(bench_plate_panel,"Надеть пару (+2 блина)",edit_bench_plates.bind(1))
	bench_remove=hud_action(bench_plate_panel,"Снять крайнюю пару",edit_bench_plates.bind(-1))
	bench_clear=hud_action(bench_plate_panel,"Снять все · гриф 20 кг",edit_bench_plates.bind(0))
	bench_plate_panel.hide()
	left.add_child(HSeparator.new())
	interact_button = hud_action(left, "Взаимодействие [E]", toggle_mount)
	preparation_finish = hud_action(left, "Завершить подход", finish_set)
	preparation_finish.tooltip_text = "Сначала начни подход. В соревновании можно завершить попытку без результата."
	hud_action(left, "Слезть и отдохнуть", rest)
	hud_action(left, "Меню [Esc]", open_pause_menu)
	var right_shell := panel(root, Vector4(1, 0, 1, 1), Vector4(-428, 134, -16, -16))
	right_panel = right_shell.get_parent() as Control
	var right := hud_scroll(right_shell)
	ClubUI.folio(right,"02","СТАТИСТИКА / ВЕСЫ")
	body_label = label(right, "", 21)
	performance_label = label(right, "", 16)
	preview_button = hud_action(right, "Осмотр 50–130 кг [F2]", toggle_model_preview)
	label(right, "Сила / выносливость · рост %\nПолосы — усталость", 16)
	for i in range(6):
		stats.append(label(right, "", 17))
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.theme_type_variation = &"DvorFatigue"
		bar.show_percentage = false
		bar.custom_minimum_size.y = 7
		right.add_child(bar)
		bars.append(bar)
	load_label = label(right, "Нагрузка последнего подхода", 14)
	for i in range(6):
		var line := HBoxContainer.new()
		right.add_child(line)
		var l := label(line, MUSCLES[i], 15)
		l.custom_minimum_size.x = 130
		var bar := ProgressBar.new()
		bar.max_value = 30
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(bar)
		load_bars.append(bar)
	var readiness_dock := hud_dock(root, Vector4(1,0,1,0), Vector4(-408,16,-16,540), false)
	var readiness := panel(readiness_dock, Vector4.ZERO, Vector4.ZERO)
	readiness_panel = readiness.get_parent() as Control
	readiness_title = label(readiness,"ГОТОВНОСТЬ",20)
	readiness_title.add_theme_color_override("font_color", ClubUI.TICKET)
	readiness_summary = label(readiness,"",17)
	readiness_meter = ProgressBar.new()
	readiness_meter.max_value = 100.0
	readiness_meter.show_percentage = false
	readiness_meter.custom_minimum_size.y = 8.0
	readiness.add_child(readiness_meter)
	readiness_tip = label(readiness,"",16)
	readiness_toggle = hud_action(readiness, "Подробнее · что прокачать", toggle_readiness_details)
	readiness_details = VBoxContainer.new()
	readiness.add_child(readiness_details)
	label(readiness_details,"Сейчас / ориентир · + сколько качать",15)
	for i in range(8):
		readiness_lines.append(label(readiness_details,"",15))
	label(readiness_details,"Ориентиры даны с запасом. Строки с пометкой «порог» обязательны.",14)
	readiness_details.hide()
	readiness_timing = label(readiness,"",17)
	readiness_timing_bar = ProgressBar.new()
	readiness_timing_bar.max_value = 100.0
	readiness_timing_bar.show_percentage = false
	readiness_timing_bar.custom_minimum_size.y = 8.0
	readiness.add_child(readiness_timing_bar)
	readiness_panel.hide()
	var bottom_dock := hud_dock(root, Vector4(0.5,1,0.5,1), Vector4(-468,-415,468,-20), true)
	var bottom := panel(bottom_dock, Vector4.ZERO, Vector4.ZERO)
	bottom_panel = bottom.get_parent() as Control
	respawn_text = label(bottom, "", 23)
	status = label(bottom, "", 18)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	recovery_label = label(bottom, "", 16)
	recovery_label.add_theme_color_override("font_color", ClubUI.WATER)
	recovery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fatigue_strip=HBoxContainer.new()
	fatigue_strip.add_theme_constant_override("separation",19)
	bottom.add_child(fatigue_strip)
	var spent:=VBoxContainer.new()
	spent.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	fatigue_strip.add_child(spent)
	fatigue_title=label(spent,"",16)
	fatigue_title.add_theme_color_override("font_color",Color("#ffb371"))
	fatigue_meter=status_meter(spent,true)
	var power:=VBoxContainer.new()
	power.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	fatigue_strip.add_child(power)
	reserve_title=label(power,"",16)
	reserve_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	reserve_title.add_theme_color_override("font_color",ClubUI.WATER)
	reserve_meter=status_meter(power,false)
	motion_label = label(bottom, "", 16)
	motion_label.add_theme_color_override("font_color", Color("#bed0de"))
	motion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint = label(bottom, "", 16)
	hint.add_theme_color_override("font_color", Color("#bed0de"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var controls := HBoxContainer.new()
	bottom.add_child(controls)
	effort_controls = controls
	effort_button = hud_action(controls, "Усилие [Пробел]", func(): pass, true)
	var c := hud_action(controls, "Контроль [Shift]", func(): pass)
	effort_button.button_down.connect(func(): effort_touch = true)
	effort_button.button_up.connect(func(): effort_touch = false)
	c.button_down.connect(func(): control_touch = true)
	c.button_up.connect(func(): control_touch = false)
	active_set_actions=HBoxContainer.new()
	bottom.add_child(active_set_actions)
	finish_attempt = hud_action(active_set_actions, "Завершить подход", func(): finish_set(); refresh_hud())
	hud_action(active_set_actions, "Слезть [E]", func(): toggle_mount(); refresh_hud())
	active_set_actions.hide()
	# Social controls sit beneath the nearby athlete, away from training
	# and paid recovery. Watching still needs a way back when free_controls hides.
	var contacts:=hud_dock(root,Vector4(0,1,0,1),Vector4(16,-285,408,-20),true)
	var nearby_actions:=panel(contacts,Vector4.ZERO,Vector4.ZERO)
	contact_panel=nearby_actions.get_parent() as Control
	contact_title=label(nearby_actions,"",17)
	contact_title.add_theme_color_override("font_color",ClubUI.TICKET)
	talk_button = hud_action(nearby_actions, "Поговорить [G]", toggle_npc_dialogue)
	talk_button.hide()
	watch_button = hud_action(nearby_actions, "Смотреть тренировку [V]", toggle_npc_watch)
	watch_button.hide()
	var free_stack := VBoxContainer.new()
	free_stack.add_theme_constant_override("separation", 8)
	bottom.add_child(free_stack)
	free_controls = free_stack
	var training := hud_action_row(free_stack)
	station_button = hud_action(training, "К снаряду [E]", toggle_mount, true)
	station_button.hide()
	floor_button = hud_action(training, "Упражнения на полу [F]", start_floor, true)
	floor_button.tooltip_text = "Нужна ровная свободная площадка перед и позади спортсмена."
	rest_button = hud_action(training, "Отдых · бесплатно", rest)
	rest_button.tooltip_text = "Бесплатное восстановление. Повторное нажатие прерывает отдых."
	wardrobe_open_button = hud_action(training, "Шкафчик [E]", open_wardrobe, true)
	recovery_actions = hud_action_row(free_stack)
	var recovery_title := label(recovery_actions, "Восстановление за ₽", 16)
	recovery_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	recovery_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	recovery_title.add_theme_color_override("font_color", Color("#b7cbdc"))
	recovery_water_button = hud_action(recovery_actions, "Вода · %d ₽" % Economy.DRINK_PRICE, buy_recovery.bind("drink"))
	recovery_water_button.tooltip_text = "−25 усталости хвата и взрывной силы. Не повышает характеристики."
	recovery_food_button = hud_action(recovery_actions, "Питание · %d ₽" % Economy.MEAL_PRICE, buy_recovery.bind("meal"))
	recovery_food_button.tooltip_text = "−35 усталости мышц и −21 хвата / взрывной силы."
	recovery_shop_button = hud_action(recovery_actions, "Массаж · %d ₽" % Economy.RECOVERY_PRICE, buy_recovery.bind("massage"))
	recovery_shop_button.tooltip_text = "−60 усталости мышц, хвата и взрывной силы. Обычный отдых бесплатный."
	recovery_actions.hide()
	free_stack.add_child(HSeparator.new())
	var navigation := hud_action_row(free_stack)
	hud_action(navigation, "Дневник [J]", toggle_record_book)
	hud_action(navigation, "Арена [U]", open_league)
	combat_button = hud_action(navigation, "Спарринг [B]", func(): combat.start())
	combat_button.hide()
	hud_action(navigation, "Персонаж", open_character_menu)
	hud_action(navigation, "Меню [Esc]", open_pause_menu)
	build_wardrobe(root)
	if is_instance_valid(online_connection):
		online_label = label(bottom, "ОНЛАЙН • Подключение", 13)
	hud_top = hud_dock(root, Vector4(0.5,0,0.5,0), Vector4(-448,20,448,350), false)
	hud_top.add_theme_constant_override("separation",6)
	var tool_content := panel(hud_top, Vector4.ZERO, Vector4.ZERO)
	hud_tools = tool_content.get_parent() as Control
	var wallet_row := HBoxContainer.new()
	tool_content.add_child(wallet_row)
	wallet_label=label(wallet_row,"",18)
	wallet_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	wallet_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wallet_label.add_theme_color_override("font_color", ClubUI.TICKET)
	wallet_label.tooltip_text="Доход: тренировки, достижения, бои, поручения и командные события."
	contract_label=label(wallet_row,"",16)
	contract_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contract_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	contract_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	contract_label.add_theme_color_override("font_color", Color("#d0dfea"))
	wallet_history_label=label(tool_content,"",15)
	wallet_history_label.add_theme_color_override("font_color", Color("#adc1ce"))
	tools_disclosure=hud_action(wallet_row,"Инструменты  +",toggle_field_tools)
	tools_disclosure.tooltip_text="Камера, звук, настройки и зеркало. Горячие клавиши работают и при свёрнутой панели."
	hud_visual_row = hud_action_row(tool_content)
	camera_button = hud_action(hud_visual_row, "Камера [C]: Авто", cycle_camera)
	audio_button = hud_action(hud_visual_row, "Звук [M]: вкл.", toggle_audio)
	hud_action(hud_visual_row, "Сброс [R]", func(): yard.reset_camera())
	hud_action(hud_visual_row, "Настройки [F3]", toggle_visual_settings)
	hud_action(hud_visual_row, "Зеркало [F4]", toggle_physique_studio)
	training_header=HBoxContainer.new()
	training_header.add_theme_constant_override("separation",14)
	tool_content.add_child(training_header)
	var movement:=score_column(training_header,1.9)
	output_state=score_title(movement,"ПОДГОТОВКА")
	movement_name=label(movement,"",22)
	movement_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	training_header.add_child(VSeparator.new())
	var result:=score_column(training_header,1.0)
	score_title(result,"СЕЙЧАС")
	counter=label(result,"",27)
	counter.add_theme_color_override("font_color",ClubUI.TICKET)
	counter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	training_header.add_child(VSeparator.new())
	var best:=score_column(training_header,1.1)
	score_title(best,"ЛИЧНЫЙ РЕКОРД")
	record_name=label(best,"",23)
	record_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var notice := panel(hud_top,Vector4.ZERO,Vector4.ZERO)
	record_popup=notice.get_parent() as Control
	record_popup.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var title := label(notice,"ЛИЧНЫЙ РЕКОРД",18)
	title.add_theme_color_override("font_color",ClubUI.TICKET)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	record_popup_text=label(notice,"",18)
	record_popup_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	record_popup.hide()
	record_sound=AudioStreamPlayer.new()
	record_sound.stream=make_record_chime()
	record_sound.volume_db=-15.0
	add_child(record_sound)
	record_book = RecordBook.new()
	root.add_child(record_book)
	if is_instance_valid(online_connection):
		online_connection.record_board_changed.connect(refresh_yard_board)
	# A separate higher canvas also works while combat hides the world HUD.
	var menu_layer:=CanvasLayer.new()
	menu_layer.layer=20
	add_child(menu_layer)
	var menu_root:=Control.new()
	menu_layer.add_child(menu_root)
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	menu_root.theme=root.theme
	build_pause_menu(menu_root)
	build_visual_settings(menu_root)
	build_character_menu(menu_root)
	npc_info=NPCInfo.new()
	root.add_child(npc_info)
	var duel_box := panel(hud_top,Vector4.ZERO,Vector4.ZERO)
	duel_panel=duel_box.get_parent() as Control
	hud_top.move_child(duel_panel,1)
	duel_label=label(duel_box,"",18)
	duel_cancel=hud_action(duel_box,"Отменить соревнование",cancel_npc_duel)
	duel_panel.hide()
	var invitation_dock:=hud_dock(root,Vector4(1,0,1,0),Vector4(-410,134,-16,490),false)
	var invitation_box := panel(invitation_dock,Vector4.ZERO,Vector4.ZERO)
	invitation_panel=invitation_box.get_parent() as Control
	label(invitation_box,"ПРИГЛАШЕНИЕ",17).add_theme_color_override("font_color",ClubUI.TICKET)
	invitation_text=label(invitation_box,"",18)
	invitation_timer=label(invitation_box,"",16)
	var answers := HBoxContainer.new()
	invitation_box.add_child(answers)
	var yes := hud_action(answers,"Принять",answer_player_invitation.bind(true))
	var no := hud_action(answers,"Не сейчас",answer_player_invitation.bind(false))
	yes.tooltip_text="Принять приглашение спортсмена"
	no.tooltip_text="Отказаться от приглашения"
	invitation_panel.hide()
	npc_dialogue=NPCDialogue.new()
	root.add_child(npc_dialogue)
	npc_dialogue.duel_requested.connect(request_npc_duel)
	npc_dialogue.shared_requested.connect(func(id: int,ex: int,kg: float): request_npc_duel(id,ex,kg,true))
	npc_dialogue.watch_requested.connect(start_npc_watch)
	npc_dialogue.dialogue_closed.connect(end_player_conversation)
	npc_dialogue.spoken.connect(func(id: int,line: String): npc_crowd.talk_action(id,"line",line))
	npc_dialogue.gang_requested.connect(request_gang_action)
	npc_dialogue.gang_treasury_requested.connect(request_gang_treasury)
	npc_dialogue.contract_requested.connect(request_npc_contract)
	npc_dialogue.contract_cancel_requested.connect(cancel_npc_contract)
	for modal in [npc_dialogue,record_book,visual_settings,wardrobe_panel,pause_panel]:
		modal.visibility_changed.connect(sync_hud_visibility)
	apply_hud_text_scale()

func character_section(parent: VBoxContainer,title: String) -> void:
	var heading:=label(parent,title,19)
	heading.add_theme_color_override("font_color",ClubUI.TICKET)

func character_number(row: HBoxContainer,width: int) -> Label:
	var value:=label(row,"",18)
	value.custom_minimum_size.x=width
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return value

func build_character_menu(root: Control) -> void:
	var shade:=ColorRect.new()
	shade.color=Color(0.025,0.035,0.045,0.80)
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	character_panel=shade
	var shell:=panel(shade,Vector4(0.13,0.125,0.87,0.875),Vector4.ZERO)
	shell.add_theme_constant_override("separation",14)
	var top:=HBoxContainer.new()
	shell.add_child(top)
	ClubUI.folio(shell,"ID","КАРТА СПОРТСМЕНА")
	shell.move_child(shell.get_child(-1),0)
	character_summary=label(top,"",27)
	character_summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var close:=button(top,"Закрыть [Esc]",close_character_menu)
	close.add_theme_font_size_override("font_size",18)
	close.custom_minimum_size=Vector2(185,44)
	close.focus_mode=Control.FOCUS_ALL
	shell.add_child(HSeparator.new())
	var list:=hud_scroll(shell)
	# On a narrow viewport the two cards wrap, while the close action stays put.
	var columns:=hud_action_row(list)
	columns.add_theme_constant_override("h_separation",16)
	var stats:=panel(columns,Vector4.ZERO,Vector4.ZERO)
	var stats_card:=stats.get_parent() as PanelContainer
	stats_card.custom_minimum_size.x=554
	stats_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation",12)
	character_section(stats,"ТЕЛОСЛОЖЕНИЕ")
	for name_value in ["Рост","Масса тела","Сила хвата","Выносливость хвата","Взрывная сила"]:
		if character_stats.size()==2:
			stats.add_child(HSeparator.new())
			character_section(stats,"ХАРАКТЕРИСТИКИ")
		var line:=HBoxContainer.new()
		stats.add_child(line)
		var title:=label(line,name_value,18)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		character_stats.append(character_number(line,154))
	stats.add_child(HSeparator.new())
	character_section(stats,"РАБОТА МЫШЦ")
	var head:=HBoxContainer.new()
	stats.add_child(head)
	var muscle:=label(head,"Группа",16)
	muscle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for heading in ["Сила","Выносливость"]:
		var title:=character_number(head,100 if heading=="Сила" else 190)
		title.add_theme_font_size_override("font_size",16)
		title.text=heading
	for name_value in MUSCLES:
		var line:=HBoxContainer.new()
		stats.add_child(line)
		var title:=label(line,name_value,18)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		character_strength.append(character_number(line,100))
		character_endurance.append(character_number(line,190))
	var growth_list:=panel(columns,Vector4.ZERO,Vector4.ZERO)
	var growth_card:=growth_list.get_parent() as PanelContainer
	growth_card.custom_minimum_size.x=638
	growth_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	growth_card.size_flags_stretch_ratio=1.3
	growth_list.add_theme_constant_override("separation",10)
	character_section(growth_list,"МЫШЕЧНОЕ РАЗВИТИЕ")
	for muscle_name in Physique.NAMES:
		var line:=HBoxContainer.new()
		growth_list.add_child(line)
		var name_label:=label(line,muscle_name,18)
		name_label.custom_minimum_size.x=324
		var bar:=ProgressBar.new()
		bar.max_value=100.0
		bar.show_percentage=false
		bar.custom_minimum_size.y=14
		bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		line.add_child(bar)
		character_bars.append(bar)
		character_values.append(character_number(line,104))
	growth_list.add_child(HSeparator.new())
	var note:=label(growth_list,"100% означает предел развития группы мышц. Сила и выносливость учитываются отдельно.",16)
	note.add_theme_color_override("font_color",Color("#b0c5d2"))
	shade.hide()

func open_character_menu() -> void:
	if mounted or death_time>0.0 or modal_ui_open() or (is_instance_valid(combat) and combat.active):
		return
	var groups: Array=Physique.clean(physique,growth).groups
	character_summary.text="Профиль спортсмена   /   "+nickname
	character_stats[0].text="%d см" % height_cm
	character_stats[1].text="%.1f кг" % body_mass()
	character_stats[2].text="%.1f" % grip_strength
	character_stats[3].text="%.1f" % grip_endurance
	character_stats[4].text=power_text(explosive_power)
	for i in range(MUSCLES.size()):
		character_strength[i].text="%.1f" % float(strength[i])
		character_endurance[i].text="%.1f" % float(endurance[i])
	for i in range(groups.size()):
		var pct: float=clampf(float(groups[i])/Balance.MAX_GROWTH*100.0,0.0,100.0)
		character_bars[i].value=pct
		character_values[i].text="%.1f%%" % pct
	character_panel.show()
	sync_hud_visibility()

func close_character_menu() -> void:
	character_panel.hide()
	sync_menu_keys()
	refresh_hud()

func add_graphics_option(parent: VBoxContainer, title: String, key: String, items: Array) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var caption := label(row,title,20)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var choice := OptionButton.new()
	choice.fit_to_longest_item=false
	choice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	choice.custom_minimum_size = Vector2(335, 44)
	choice.add_theme_font_size_override("font_size", 19)
	for item in items:
		choice.add_item(str(item))
	row.add_child(choice)
	graphics_options[key] = choice
	choice.item_selected.connect(change_graphics_option.bind(key))

func apply_desktop_settings(values: Dictionary) -> void:
	hud_text_index=clampi(int(values.get("hud_text",0)),0,PCSettings.HUD_TEXT.size()-1)
	apply_hud_text_scale()
	if not is_instance_valid(yard):
		return
	yard.mouse_sensitivity=float(PCSettings.SENSITIVITY[int(values.sensitivity)])
	yard.camera_fov=float(PCSettings.FOV[int(values.fov)])
	yard.invert_vertical=int(values.invert)!=0
	yard.weather.window_mode=int(values.window)
	yard.weather.vsync_mode=int(values.vsync)
	yard.weather.fps_index=int(values.fps)

func apply_hud_text_scale() -> void:
	if not is_instance_valid(hud_root):
		return
	# Scale from original metadata instead of accumulating rounding errors.
	var factor: float=float(PCSettings.HUD_TEXT[hud_text_index])
	for item in [left_panel,right_panel,readiness_panel,bottom_panel,hud_tools,contact_panel,duel_panel,record_popup,invitation_panel,npc_info,character_panel]:
		if is_instance_valid(item):
			UI.scale_text(item,factor)
	if is_instance_valid(combat) and is_instance_valid(combat.hud):
		combat.hud.apply_text_scale(factor)

func sync_graphics_ui() -> void:
	var w = yard.weather
	quality_select.select(4 if w.custom_quality else w.quality)
	for key in graphics_options:
		var selected: int = 0
		match key:
			"skin": selected = w.skin_detail
			"shadows": selected = w.shadow_quality
			"aa": selected = w.aa_quality
			"effects": selected = w.effects_quality
			"scale": selected = w.scale_index
			"veins": selected = int(w.show_veins)
			"npc_pose": selected=w.npc_pose_quality
			"physics": selected=w.physics_index
		(graphics_options[key] as OptionButton).select(selected)
	graphics_info.text = "Рендер: "+("Forward+ · ПК" if w.native_advanced else "Compatibility · резерв / веб") + " · %d%% 3D · %d FPS" % [roundi(float(w.SCALE_VALUES[w.scale_index])*100.0),Engine.get_frames_per_second()]
	graphics_info.text+=" · физика %d Гц" % Engine.physics_ticks_per_second
	if PCSettings.native_display():
		var limit: String="нет" if Engine.max_fps==0 else str(Engine.max_fps)
		var refresh: float=DisplayServer.screen_get_refresh_rate()
		graphics_info.text+="\nVSync: %s · лимит FPS: %s · экран: %.0f Гц" % ["выкл." if DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED else "вкл.",limit,refresh]
		var threaded: int=0
		if is_instance_valid(npc_crowd):
			for resident in npc_crowd.actors:
				if is_instance_valid(resident) and resident.actor.anatomical_model.parallel_tissue:
					threaded+=1
		graphics_info.text+="\nCPU: %d логических потоков · NPC muscle workers: %d" % [OS.get_processor_count(),threaded]
		graphics_info.text+=" · геометрия: "+("пул потоков" if preload("res://body_mesh_workers.gd").enabled() else "1 поток")
		graphics_info.text+="\nIK: %s · ИИ (движение/вес): %s" % ["пул потоков" if preload("res://body_pose_solver.gd").enabled() else "1 поток","пул потоков" if preload("res://npc_ai_workers.gd").enabled() else "1 поток"]
	# Sample the engine monitors only while opening/refreshing graphics settings.
	# These are process/physics times, not GPU frame times.
	graphics_info.text+="\nCPU process %.2f мс · физика %.2f мс" % [1000.0*Performance.get_monitor(Performance.TIME_PROCESS),1000.0*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)]
	graphics_info.text+="\nDraw calls: %d · примитивы: %d · видеопамять: %.0f МиБ" % [int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0]

func pause_interface_active() -> bool:
	return (is_instance_valid(pause_panel) and pause_panel.visible) or pause_settings_return

func sync_menu_keys() -> void:
	last_e=Input.is_physical_key_pressed(KEY_E)
	last_f=Input.is_physical_key_pressed(KEY_F)
	last_f2=Input.is_physical_key_pressed(KEY_F2)
	last_j=Input.is_physical_key_pressed(KEY_J)
	last_t=Input.is_physical_key_pressed(KEY_T)
	previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
	effort_touch=false
	control_touch=false

func build_pause_menu(root: Control) -> void:
	pause_panel=ColorRect.new()
	pause_panel.name="PauseMenu"
	root.add_child(pause_panel)
	pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(pause_panel as ColorRect).color=Color(0.0,0.0,0.0,0.72)
	pause_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var center:=CenterContainer.new()
	pause_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var content:=panel(center,Vector4.ZERO,Vector4.ZERO)
	(content.get_parent() as Control).custom_minimum_size.x=580
	content.add_theme_constant_override("separation",14)
	ClubUI.folio(content,"ESC","УПРАВЛЕНИЕ СЕАНСОМ")
	label(content,"Меню двора",34)
	content.add_child(HSeparator.new())
	pause_actions=VBoxContainer.new()
	pause_actions.add_theme_constant_override("separation",10)
	content.add_child(pause_actions)
	pause_resume=hud_action(pause_actions,"Продолжить игру   [Esc]",close_pause_menu,true)
	hud_action(pause_actions,"Настройки",open_pause_settings)
	pause_actions.add_child(HSeparator.new())
	pause_save_button=hud_action(pause_actions,"Сохранить прогресс",save_from_pause)
	hud_action(pause_actions,"Выбрать персонажа",request_pause_exit.bind("characters"))
	if not OS.has_feature("web"):
		hud_action(pause_actions,"Выйти из игры",request_pause_exit.bind("quit"))
	for item in pause_actions.get_children():
		if not item is Button:
			continue
		(item as Button).custom_minimum_size.y=58 if item==pause_resume else 50
		(item as Button).add_theme_font_size_override("font_size",22 if item==pause_resume else 20)
	pause_confirmation=VBoxContainer.new()
	pause_confirmation.add_theme_constant_override("separation",14)
	content.add_child(pause_confirmation)
	pause_exit_text=label(pause_confirmation,"",21)
	pause_exit_text.custom_minimum_size.x=510
	pause_cancel_exit=hud_action(pause_confirmation,"Остаться в игре   [Esc]",cancel_pause_exit,true)
	pause_confirm_exit=hud_action(pause_confirmation,"Сохранить и выйти",confirm_pause_exit)
	pause_cancel_exit.custom_minimum_size.y=54
	pause_confirm_exit.custom_minimum_size.y=50
	pause_confirmation.hide()
	pause_notice=label(content,"",17)
	pause_notice.custom_minimum_size.x=510
	pause_notice.modulate=Color("#c5dbe8")
	UI.enable_menu_focus(pause_panel)
	pause_panel.hide()
	UI.attach(pause_panel,pause_resume)

func open_pause_menu() -> void:
	if returning_to_menu or pause_busy or pause_interface_active():
		return
	net_walk_speed=0.0
	sync_menu_keys()
	if not mounted and not combat.active and death_time<=0.0 and slip_time<=0.0:
		athlete.walk(0.0,0.0,growth)
	if combat.active:
		combat.clear_menu_input()
	pause_exit_kind=""
	pause_confirmation.hide()
	pause_actions.show()
	pause_save_button.disabled=false
	pause_notice.text="Esc — продолжить. NPC и мир остаются активными."
	if combat.active and is_instance_valid(online_connection):
		pause_notice.text="Онлайн-бой продолжается. Вернись в бой, чтобы управлять персонажем."
	pause_panel.show()
	sync_hud_visibility()

func close_pause_menu() -> void:
	if pause_busy or returning_to_menu:
		return
	pause_panel.hide()
	pause_exit_kind=""
	sync_menu_keys()
	sync_hud_visibility()

func open_pause_settings() -> void:
	if pause_busy:
		return
	pause_settings_return=true
	pause_panel.hide()
	toggle_visual_settings()

func request_pause_exit(kind: String) -> void:
	if pause_busy or returning_to_menu or kind not in ["characters","quit"]:
		return
	pause_exit_kind=kind
	pause_exit_text.text="Сохранить прогресс и выйти к выбору персонажа?" if kind=="characters" else "Сохранить прогресс и закрыть игру?"
	if combat.active:
		pause_exit_text.text+=" Незавершённый рейтинговый бой будет засчитан по обычным правилам выхода."
	pause_actions.hide()
	pause_confirmation.show()
	pause_cancel_exit.grab_focus()

func cancel_pause_exit() -> void:
	if pause_busy:
		return
	pause_exit_kind=""
	pause_confirmation.hide()
	pause_actions.show()
	pause_resume.grab_focus()

func pause_exit_failed(reason: String) -> void:
	if not is_instance_valid(pause_panel) or not pause_panel.visible:
		return
	pause_busy=false
	pause_confirm_exit.disabled=false
	pause_cancel_exit.disabled=false
	pause_notice.text=reason
	pause_cancel_exit.grab_focus()

func confirm_pause_exit() -> void:
	if pause_busy or returning_to_menu or not pause_confirmation.visible or pause_exit_kind.is_empty():
		return
	pause_busy=true
	pause_confirm_exit.disabled=true
	pause_cancel_exit.disabled=true
	if pause_exit_kind=="quit":
		quit_requested.emit()
	else:
		await leave_to_menu()

func save_from_pause() -> void:
	if pause_busy or returning_to_menu:
		return
	pause_busy=true
	pause_save_button.disabled=true
	var revision: int=online_connection.save_error_revision if is_instance_valid(online_connection) else 0
	if not save_game():
		pause_notice.text=message
	elif is_instance_valid(online_connection):
		pause_notice.text="Ожидаем подтверждения сохранения…"
		if await save_store.wait_for_saves(revision):
			pause_notice.text="Локальная копия сохранена. Синхронизация ожидает подключения." if save_store.has_pending_local_backups() else "Прогресс сохранён локально и подтверждён сервером."
		else:
			pause_notice.text="Не удалось сохранить локальную копию."
	else:
		pause_notice.text="Прогресс сохранён. Незавершённый подход остаётся в игре."
	pause_busy=false
	pause_save_button.disabled=false

# Every section owns its scroll and keyboard focus path. The section strip,
# local/online scope notice and exit stay visible for every resolution.
func settings_section(pages: TabContainer, tab_title: String, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus=true
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(scroll)
	pages.set_tab_title(pages.get_tab_count()-1,tab_title)
	var content := VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12)
	scroll.add_child(content)
	var heading := label(content,title,21)
	heading.add_theme_color_override("font_color",ClubUI.TICKET)
	return content

func build_visual_settings(root: Control) -> void:
	visual_settings = ColorRect.new()
	root.add_child(visual_settings)
	visual_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(visual_settings as ColorRect).color = Color(0.01,0.03,0.04,0.69)
	visual_settings.mouse_filter = Control.MOUSE_FILTER_STOP
	var content := panel(visual_settings,Vector4(0.19,0.07,0.81,0.93),Vector4.ZERO)
	content.add_theme_constant_override("separation",17)
	ClubUI.folio(content,"F3","ПАРАМЕТРЫ СЕАНСА")
	label(content,"Настройки",31)
	var pages := TabContainer.new()
	pages.name="SettingsPages"
	pages.size_flags_vertical=Control.SIZE_EXPAND_FILL
	pages.add_theme_font_size_override("font_size",21)
	pages.get_tab_bar().focus_mode=Control.FOCUS_ALL
	content.add_child(pages)
	var options: VBoxContainer
	if not OS.has_feature("web"):
		options=settings_section(pages,"Экран и звук","ЭКРАН, УПРАВЛЕНИЕ И ЗВУК")
		pc_panel=PCPanel.new()
		options.add_child(pc_panel)
		pc_panel.changed.connect(apply_desktop_settings)
	options=settings_section(pages,"Движение","ПОХОДКА ПЕРСОНАЖА")
	walk_style_select=OptionButton.new()
	for name_value in WalkStyle.NAMES:
		walk_style_select.add_item(name_value)
	options.add_child(walk_style_select)
	walk_style_select.select(walk_style_id)
	walk_style_description=label(options,WalkStyle.DESCRIPTION[walk_style_id],18)
	walk_style_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	walk_style_select.item_selected.connect(change_walk_style)
	label(options,"100STYLE · Ian Mason · CC BY 4.0",17)
	label(options,"СТИЛЬ БЕГА",20)
	run_style_select=OptionButton.new()
	for name_value in RunStyle.NAMES:
		run_style_select.add_item(name_value)
	options.add_child(run_style_select)
	run_style_select.select(run_style_id)
	run_style_description=label(options,RunStyle.DESCRIPTIONS[run_style_id],18)
	run_style_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	run_style_select.item_selected.connect(change_run_style)
	gait_preview_button=hud_action(options,"Показать предпросмотр походки",toggle_gait_preview)
	var preview_slot:=VBoxContainer.new()
	preview_slot.name="WalkPreviewSlot"
	options.add_child(preview_slot)
	options=settings_section(pages,"Графика","КАЧЕСТВО ГРАФИКИ")
	if not OS.has_feature("web"):
		label(options,"ПК: F11 — полноэкранный режим · F10 — VSync вкл./выкл.",18)
	quality_select = OptionButton.new()
	for name_value in ["Низкая · FPS","Средняя · баланс","Высокая · качество","Ультра · максимум","Пользовательская"]:
		quality_select.add_item(name_value)
	quality_select.set_item_disabled(4,true)
	options.add_child(quality_select)
	quality_select.item_selected.connect(change_visual_quality)
	add_graphics_option(options,"Рельеф тела","skin",["Без деталей","Базовый","Рельеф + нормали","Максимум + микрокожа"])
	add_graphics_option(options,"Сосудистость","veins",["Выключена","Включена"])
	if not OS.has_feature("web"):
		add_graphics_option(options,"Анимации всех NPC","npc_pose",["Дистанционное качество","Полная частота · 30 NPC"])
	add_graphics_option(options,"Тени","shadows",["Выкл.","Средние","Высокие","Ультра"])
	add_graphics_option(options,"Сглаживание","aa",["Выкл.","MSAA 2×","MSAA 4×","TAA · ПК","MSAA 8× · ПК"])
	add_graphics_option(options,"Освещение и отражения","effects",["Базовое","Контактные тени","HDR + AO","Ультра · SSIL / SSR"])
	if not yard.weather.native_advanced:
		(graphics_options["aa"] as OptionButton).set_item_disabled(3,true)
		(graphics_options["aa"] as OptionButton).set_item_disabled(4,true)
		for index in range(1,4):
			(graphics_options["effects"] as OptionButton).set_item_disabled(index,true)
		label(options,"Расширенное освещение доступно в Forward+ на ПК.",17)
	add_graphics_option(options,"Масштаб рендера 3D","scale",["75%","85%","100%","115%"] if OS.has_feature("web") else yard.weather.SCALE_LABELS)
	if not OS.has_feature("web"):
		label(options,"Для слабого ПК: низкий пресет, 50–67% 3D, физика 60 Гц. Интерфейс остаётся чётким.",17)
	if not OS.has_feature("web"):
		label(options,"ЧАСТОТА СИМУЛЯЦИИ",20)
		add_graphics_option(options,"Частота управления и физики","physics",["60 Гц","120 Гц · ПК"])
	options=settings_section(pages,"Погода и время","ВРЕМЯ СУТОК · общее" if is_instance_valid(online_connection) and online_connection.shared_time_supported else "ВРЕМЯ СУТОК")
	time_select=OptionButton.new()
	for name_value in yard.weather.TIME_NAMES:
		time_select.add_item(name_value)
	options.add_child(time_select)
	time_select.select(yard.weather.time_mode)
	time_select.item_selected.connect(change_time_mode)
	label(options,"ПОГОДА · общая" if is_instance_valid(online_connection) else "ПОГОДА",20)
	weather_select = OptionButton.new()
	for name_value in ["Ясно","Дождь","Снег"]:
		weather_select.add_item(name_value)
	options.add_child(weather_select)
	weather_select.select(yard.weather.mode)
	weather_select.item_selected.connect(change_weather)
	if is_instance_valid(online_connection):
		label(options,"Погодой во дворе управляет сервер. После выбора дождись его подтверждения.",18)
	else:
		label(options,"Погода и время суток меняются сразу. Для смены дня и ночи выбери автоматический режим.",18)
	for choice in [walk_style_select,run_style_select,quality_select,time_select,weather_select]:
		choice.custom_minimum_size.y=44
		choice.add_theme_font_size_override("font_size",19)
	options=settings_section(pages,"Система","СИСТЕМА   /   ДАННЫЕ РЕНДЕРА")
	graphics_info = label(options,"",19)
	options.add_child(HSeparator.new())
	label(options,"Это снимок показателей, не график в реальном времени. Время обработки и физики относится к CPU, а не к видеокарте.",18)
	hud_action(options,"Обновить показатели",sync_graphics_ui)
	content.add_child(HSeparator.new())
	visual_notice = label(content,"Погода и время общие, качество графики локальное." if is_instance_valid(online_connection) and online_connection.shared_time_supported else "Графика локальная. Настройки применяются сразу.",18)
	var close_settings:=hud_action(content,"Назад [F3 / Esc]",toggle_visual_settings,true)
	close_settings.custom_minimum_size.y=48
	UI.enable_menu_focus(visual_settings)
	sync_graphics_ui()
	visual_settings.hide()
	UI.attach(visual_settings,close_settings)

func change_walk_style(value: int) -> void:
	walk_style_id=WalkStyle.clean(value)
	athlete.set_walk_style(walk_style_id)
	walk_style_description.text=WalkStyle.DESCRIPTION[walk_style_id]
	if is_instance_valid(walk_style_preview):
		walk_style_preview.configure(walk_style_id,growth,hairstyle,outfit)
		walk_style_preview.athlete.set_run_style(run_style_id)
		walk_style_preview.running=false
	save_game()

func change_run_style(value: int) -> void:
	run_style_id=RunStyle.clean(value)
	athlete.set_run_style(run_style_id)
	run_style_description.text=RunStyle.DESCRIPTIONS[run_style_id]
	if is_instance_valid(walk_style_preview):
		walk_style_preview.athlete.set_run_style(run_style_id)
		walk_style_preview.running=true
	save_game()

func toggle_gait_preview() -> void:
	if not is_instance_valid(walk_style_preview):
		var slot: Node=visual_settings.find_child("WalkPreviewSlot",true,false)
		if slot==null:
			return
		walk_style_preview=WalkPreview.new()
		slot.add_child(walk_style_preview)
		walk_style_preview.configure(walk_style_id,growth,hairstyle,outfit)
		walk_style_preview.athlete.set_run_style(run_style_id)
		gait_preview_button.text="Переключить: бег / ходьба"
		return
	walk_style_preview.running=not walk_style_preview.running

func toggle_visual_settings() -> void:
	if visual_settings.visible:
		visual_settings.hide()
		if is_instance_valid(walk_style_preview):
			walk_style_preview.queue_free()
			walk_style_preview=null
		gait_preview_button.text="Показать предпросмотр походки"
		if pause_settings_return:
			pause_settings_return=false
			pause_panel.show()
		sync_hud_visibility()
		return
	if not pause_settings_return and (wardrobe_open or mounted or death_time > 0.0 or slip_time > 0.0 or npc_dialogue.visible or watch_id >= 0):
		message = "Настройки доступны вне подхода."
		refresh_hud()
		return
	record_book.hide()
	net_walk_speed=0.0
	if not mounted and not combat.active and death_time<=0.0 and slip_time<=0.0:
		athlete.walk(0.0,0.0,growth)
	visual_settings.show()
	if is_instance_valid(pc_panel):
		pc_panel.refresh()


func request_world_weather(data: Dictionary) -> void:
	# Show only confirmed server values, including while reconnecting.
	if is_instance_valid(weather_select):
		weather_select.select(yard.weather.mode)
	if is_instance_valid(time_select):
		time_select.select(yard.weather.time_mode)
	var ok: bool=online_connection.ready_online and online_connection.send(data)==OK
	if is_instance_valid(visual_notice):
		visual_notice.text="Запрос отправлен. Погода и время общие." if ok else "Сервер недоступен."

func change_time_mode(value: int) -> void:
	if is_instance_valid(online_connection) and online_connection.shared_time_supported:
		request_world_weather({"type":"weather","time_mode":value})
		return
	yard.weather.set_time_mode(value)
	save_visual_preferences()

func change_weather(value: int) -> void:
	if is_instance_valid(online_connection):
		request_world_weather({"type":"weather","mode":value})
		return
	yard.weather.set_weather(value)
	save_visual_preferences()

func change_visual_quality(value: int) -> void:
	if value>=4:
		return
	yard.weather.set_quality(value)
	sync_graphics_ui()
	save_visual_preferences()

func change_graphics_option(value: int, key: String) -> void:
	yard.weather.set_graphics_option(key,value)
	sync_graphics_ui()
	save_visual_preferences()

func save_visual_preferences() -> void:
	var err := yard.weather.save_preferences(not is_instance_valid(online_connection))
	visual_notice.text = "Настройки сохранены." if err == OK else "Применено, но сохранить настройки не удалось."

func yard_competitors() -> Array:
	var result: Array = [{"name":"Ты","records":records,"mass":body_mass(),"human":true}]
	var profiles: Array = []
	if is_instance_valid(npc_crowd):
		profiles = npc_crowd.profiles if npc_crowd.authority else []
	if is_instance_valid(online_connection) and online_connection.ready_online:
		if profiles.is_empty():
			profiles = online_connection.npc_profiles
		result.append_array(online_connection.record_board)
	for profile in profiles:
		if profile is Dictionary:
			var npc_records: Variant=profile.get("records",{})
			if not npc_records is Dictionary:
				npc_records={}
			var npc_growth: Variant=profile.get("growth",[])
			var npc_mass: float=Balance.body_mass(npc_growth) if npc_growth is Array else 50.0
			result.append({"name":Origins.display_name(profile)+" · NPC","records":npc_records,"mass":npc_mass,"human":false})
	return result

func refresh_yard_board() -> void:
	if is_instance_valid(record_book) and record_book.visible:
		record_book.set_competitors(yard_competitors())

func open_league() -> void:
	if is_instance_valid(league_menu) and is_instance_valid(combat) and combat.can_start():
		league_menu.open()

func journal_available() -> bool:
	return not wardrobe_open and not mounted and death_time<=0.0 and slip_time<=0.0 and not npc_dialogue.visible and not visual_settings.visible and watch_id<0 and not combat.active and not (is_instance_valid(league_menu) and league_menu.visible)

func open_journal(page: int) -> void:
	var profile: Dictionary={
		"mass":body_mass(),
		"training":total_training,
		"height":height_cm,
		"strength":strength.duplicate(),
		"endurance":endurance.duplicate(),
		"fatigue":fatigue.duplicate(),
		"grip":grip_strength,
		"grip_endurance":grip_endurance,
		"grip_fatigue":grip_fatigue,
		"power":explosive_power,
		"power_fatigue":power_fatigue,
		"mastery":mastery.duplicate(),
		"fight":fight_league.snapshot()
	}
	record_book.open_book(records,record_details,yard_competitors(),progress_history,record_history,profile,page)
	if is_instance_valid(online_connection) and online_connection.ready_online:
		online_connection.send({"type":"record_board"})

func toggle_record_book() -> void:
	if not journal_available():
		return
	if record_book.visible:
		record_book.hide()
	else:
		open_journal(RecordBook.OVERVIEW)

func toggle_tree() -> void:
	if not journal_available():
		return
	if record_book.visible:
		if record_book.page==RecordBook.ACHIEVEMENTS:
			record_book.hide()
		else:
			record_book.select_page(RecordBook.ACHIEVEMENTS)
	else:
		open_journal(RecordBook.ACHIEVEMENTS)


func refresh_hud() -> void:
	wardrobe_panel.visible=wardrobe_open
	if modal_ui_open():
		sync_hud_visibility()
		return
	var compact: bool=mounted and active
	if economy.expire_contract(total_training):
		save_game()
	if is_instance_valid(wallet_label):
		wallet_label.text="КОШЕЛЁК · %d ₽" % economy.balance
		var history_text: String=economy.history_text()
		wallet_label.tooltip_text=history_text
		if is_instance_valid(wallet_history_label):
			wallet_history_label.text=history_text
			wallet_history_label.visible=not economy.transactions.is_empty()
	if is_instance_valid(contract_label):
		contract_label.text=economy.contract_text()
	if is_instance_valid(recovery_water_button):
		recovery_water_button.visible=maxf(grip_fatigue,power_fatigue)>=20.0
		recovery_water_button.disabled=not can_buy_recovery("drink")
	if is_instance_valid(recovery_food_button):
		recovery_food_button.visible=max_fatigue()>=20.0
		recovery_food_button.disabled=not can_buy_recovery("meal")
	if is_instance_valid(recovery_shop_button) and is_instance_valid(combat) and is_instance_valid(npc_crowd):
		recovery_shop_button.disabled=not can_buy_recovery("massage")
		recovery_shop_button.visible=max_fatigue()>=30.0
	if is_instance_valid(recovery_actions):
		recovery_actions.visible = recovery_water_button.visible or recovery_food_button.visible or recovery_shop_button.visible
	var record := float(records.get(record_key(), 0.0))
	training_header.visible=mounted
	if mounted:
		output_state.text="ОТКАЗ" if failed else ("ПОДХОД" if active else "ПОДГОТОВКА")
		movement_name.text=NAMES[exercise]
		var timed:=exercise in Balance.STATICS or exercise==9
		counter.text="%.1f с" % hold_time if timed else "%d повт." % reps
		record_name.text="%.1f с" % record if timed else "%d повт." % roundi(record)
	status.text = message
	combat_button.visible = is_instance_valid(combat) and combat.can_start()
	var talk_id := nearby_npc()
	talk_button.visible=talk_id>=0
	watch_button.visible=talk_id>=0 or watch_id>=0
	watch_button.text="Вернуться к себе [V]" if watch_id>=0 else "Смотреть тренировку [V]"
	if talk_id>=0:
		var roster: Array=npc_crowd.profiles
		if npc_crowd.online and not npc_crowd.authority and is_instance_valid(online_connection):
			roster=online_connection.npc_profiles
		if talk_id<roster.size() and roster[talk_id] is Dictionary:
			contact_name=Origins.display_name(roster[talk_id],talk_id)
		else:
			talk_button.visible=false
	recovery_label.text = ("Контроль: %.1f с до готовности" % control_cooldown if control_cooldown > 0.0 else "Контроль готов · гаси раскачку в нужный момент") if mounted else ("Усталость: %.0f%% · отдых ещё %.0f с" % [max_fatigue(), ceilf(max_fatigue() / REST_RECOVERY)] if resting else "Усталость: %.0f%% · пассивное восстановление" % max_fatigue())
	performance_label.text = "Хват: %.1f / выносливость %.1f\nВзрывная сила: %s" % [grip_strength, grip_endurance, power_text(explosive_power)]
	fatigue_strip.visible=mounted
	if mounted:
		var using_grip:=uses_grip()
		var fatigue_value:=grip_fatigue if using_grip else max_fatigue()
		fatigue_meter.value=fatigue_value
		fatigue_title.text=("Усталость хвата   %.0f%%" if using_grip else "Усталость   %.0f%%") % fatigue_value
		reserve_meter.value=100.0-power_fatigue
		reserve_title.text="Взрывной запас   %.0f%%" % (100.0-power_fatigue)
		var cues:=PackedStringArray()
		if using_grip:
			var ratio: float=WorkoutPerformance.grip_ratio(grip_strength,grip_fatigue,grip_load())
			var margin: String="Запас хвата: %.0f%%" % maxf(0.0,(ratio-1.0)*100.0)
			cues.append(margin+" · НА ПРЕДЕЛЕ!" if ratio<1.12 else margin)
		if last_ascent_time>0.0:
			cues.append("Подъём: %.2f с" % last_ascent_time)
		if not compact:
			cues.append("Мастерство: %d%%" % roundi(float(mastery[exercise])))
		motion_label.text="   /   ".join(cues)
		motion_label.visible=not cues.is_empty()
	else:
		motion_label.hide()
	rest_button.text = "Прервать отдых" if resting else "Отдых · бесплатно"
	hint.text = HINTS[exercise] if mounted else ""
	hint.visible = mounted
	recovery_label.visible = mounted or resting or max_fatigue() >= 1.0
	if mounted and exercise in Balance.MUSCLE_UPS:
		recovery_label.visible = false
		if failed:
			# fail() already explains why the attempt ended and how to recover.
			hint.hide()
		elif explosive_power < Balance.muscle_up_min_power(exercise):
			hint.text = "Для перехода тренируй взрывную силу быстрыми подтягиваниями."
		elif active:
			hint.text = "Дожми вверх и плавно опустись." if transitioned else "Держи пробел и следи за подсказкой справа."
	var hanging := mounted and exercise == 9
	var finish_primary := mounted and active and failed
	effort_button.theme_type_variation = &"" if finish_primary else &"DvorPrimary"
	finish_attempt.theme_type_variation = &"DvorPrimary" if finish_primary else &""
	effort_button.text = "Начать вис [Пробел]" if hanging and not active else "Усилие [Пробел]"
	if hanging:
		# A dead hang has no swing correction. Explain what actually starts the timer.
		recovery_label.visible = false
		if active:
			hint.text = "Пробел можно отпустить. Пока держишь его, мышцы устают быстрее."
		elif hang_wait_release:
			hint.text = "Отпусти пробел, затем нажми ещё раз для старта."
		else:
			hint.text = "До старта время не идёт, но хват устаёт. Чтобы слезть, нажми E."
	hud_tools.visible = not modal_ui_open() and death_time <= 0.0 and watch_id < 0
	tools_disclosure.visible=not compact
	hud_visual_row.visible=not compact and tools_expanded
	goal.visible=mounted and not compact
	if goal.visible:
		goal.text = "Следующая цель: " + Progression.recommended(records) + "\nТренировка: %.1f мин" % (total_training / 60.0)
	body_label.text = ("ПРЕВЬЮ · %d кг\nТвой вес: %.1f кг" % [PREVIEW_MASS[preview_stage],body_mass()]) if preview_stage >= 0 else ("%d см  /  %.1f кг\nПадения: %d" % [height_cm,body_mass(), deaths])
	preview_button.text = "Следующая стадия [F2]" if preview_stage >= 0 else "Осмотр 50–130 кг [F2]"
	wardrobe_open_button.visible = not mounted and locker_near() and not wardrobe_open
	refresh_readiness()
	counter.visible = mounted
	effort_controls.visible = mounted and death_time <= 0.0
	active_set_actions.visible=compact and death_time<=0.0
	free_controls.visible = watch_id<0 and not mounted and death_time <= 0.0 and slip_time <= 0.0
	weight_row.visible = (exercise < 7 and exercise!=6) or exercise==Balance.SQUAT
	exercise_focus.text=Physique.training_focus(exercise,grip)
	bench_plate_panel.visible=mounted and exercise==6
	if bench_plate_panel.visible:
		bench_plate_summary.text="ШТАНГА %.1f кг · %d/10 блинов\nГриф 20 кг · %s" % [mass,bench_stack.size()*2,PlateLoad.format_stack(bench_stack)]
		var locked := active or failed or str(npc_crowd.duel.get("phase",""))=="player"
		bench_plate_select.disabled=locked
		bench_add.disabled=locked or not PlateLoad.can_add(bench_stack,float(PlateLoad.VALUES[bench_plate_select.selected]))
		bench_remove.disabled=locked or bench_stack.is_empty()
		bench_clear.disabled=bench_remove.disabled
	floor_button.visible = not mounted and death_time <= 0.0
	rest_button.visible = not mounted and death_time <= 0.0
	respawn_text.visible = death_time > 0.0
	respawn_text.text = "ТЫ УПАЛ · РЕСПАВН"
	grip_button.text = "Хват: " + GRIPS[grip]
	grip_button.visible = exercise == 0
	grip_button.disabled = exercise != 0 or str(npc_crowd.duel.get("phase",""))=="player"
	interact_button.text = "Слезть / встать [E]" if mounted else "Занять положение [E]"
	interact_button.disabled = not mounted and station_distance() > Stations.REACH
	station_button.visible = station_open_for_training and not mounted and not interact_button.disabled and not scale_active and not wardrobe_open_button.visible
	floor_button.theme_type_variation = &"" if station_button.visible or wardrobe_open_button.visible else &"DvorPrimary"
	weight_text.text = ("Жилет +%.1f кг" % mass if exercise == 1 else ("Пояс +%.1f кг" % mass if exercise == 5 else "%.1f кг" % mass)) if weight_available() else "Вес закрыт"
	var in_duel := str(npc_crowd.duel.get("phase",""))=="player"
	preparation_finish.disabled = not active and not in_duel
	minus.disabled = in_duel or (exercise==Balance.SQUAT and active) or (exercise >= 7 and exercise!=Balance.SQUAT) or not weight_available() or mass <= (20.0 if exercise in [6,Balance.SQUAT] else 0.0)
	plus.disabled = in_duel or (exercise==Balance.SQUAT and active) or (exercise >= 7 and exercise!=Balance.SQUAT) or not weight_available() or mass >= Balance.max_weight(exercise)
	if exercise==Balance.SQUAT and goal.visible:
		goal.text="Присед · предел нагрузки ≈ %.0f кг" % maxf(0.0,squat_capacity(true)-body_mass()*0.25)
	if exercise == 6 and goal.visible:
		goal.text = "Максимум ≈ %.0f кг\nЦель: 200 кг · %.1f мин" % [bench_limit(), total_training / 60.0]
	front_select.disabled=in_duel
	muscle_up_select.disabled=in_duel
	front_select.visible = station == 0
	front_select.select(Balance.FRONT_VARIANTS.find(exercise) + 1)
	muscle_up_select.visible = station == 0
	muscle_up_select.select(Balance.MUSCLE_UPS.find(exercise) + 1)
	if mounted and not compact:
		station_heading.text="ТУРНИК   /   УПРАЖНЕНИЯ" if station==0 else ("ПОЛ   /   УПРАЖНЕНИЯ" if station==1 else "ПОДГОТОВКА")
	var choices: Array=station_options() if mounted and not compact else []
	for i in range(Balance.EXERCISE_COUNT):
		exercise_buttons[i].visible = i in choices and i not in Balance.FRONT_VARIANTS and i not in Balance.MUSCLE_UPS
		exercise_buttons[i].disabled = i == exercise or in_duel
		if exercise_buttons[i].visible:
			exercise_buttons[i].theme_type_variation = &"DvorSelection" if i == exercise else &""
	if not modal_ui_open() and scale_active and not mounted and watch_id<0:
		refresh_scale_stats()
	sync_hud_visibility()

func refresh_scale_stats() -> void:
	for i in range(6):
		stats[i].text = "%s  %d/%d · %d%%" % [MUSCLES[i], roundi(float(strength[i])), roundi(float(endurance[i])), roundi(float(growth[i]) / Balance.MAX_GROWTH * 100.0)]
		bars[i].value = float(fatigue[i])
		load_bars[i].value = float(last_load[i])

func hang_step(dt: float, effort: bool) -> void:
	var w := weights()
	# Dead hang is primarily a grip-endurance exercise, not a biceps hold.
	# Shoulder/back support still has a small cost.
	consume(dt, w, 0.16 if effort else 0.10, true)
	hold_time += dt
	record_clean_hold(dt)
	credit_hold()
	best_hold = maxf(best_hold, hold_time)
	update_record(best_hold)
	message = "Держишь вис. E — слезть."

func trick_duration() -> float:
	return 0.94 if exercise == 7 else 1.18

func trick_step(dt: float, effort: bool, tap: bool) -> void:
	var w := weights()
	if trick_phase == 2:
		message = "Трюк выполнен! Заверши подход или слезь."
		return
	if trick_phase == 0:
		if effort:
			var power_drive := WorkoutPerformance.power_factor(explosive_power, local_power_fatigue(w))
			var was_charging := trick_power < 1.0
			trick_power = minf(1.0, trick_power + dt * 0.55 * power_drive)
			# Holding a fully charged swing still tires the athlete, but adds no explosive work.
			power_work(dt, capacity(w) / maxf(demand(), 1.0), power_drive, was_charging)
			height = absf(sin(trick_power * PI * 2.0)) * 0.7
			sway = sin(trick_power * PI * 2.0)
			consume(dt, w, 0.85, was_charging)
			message = "Shift — отпусти перекладину!" if trick_power >= 0.72 else "Набери раскачку…"
		if tap:
			var ratio := capacity(w) / demand()
			trick_phase = 1
			trick_time = 0.0
			if trick_power < 0.72:
				die("Рано отпустил перекладину: нужен разгон 72%.")
			elif ratio < 0.92:
				die("Не хватило силы мышц для трюка. Проверь готовность.")
			elif WorkoutPerformance.power_factor(explosive_power, local_power_fatigue(w)) < (0.82 if exercise == 7 else 1.02):
				die("Не хватило взрывной силы. Отдохни или тренируй быстрые повторы.")
			else:
				message = "Поймай перекладину вторым Shift!"
		return
	trick_time += dt
	pending_mastery_seconds += maxf(dt, 0.0)
	var p := trick_time / trick_duration()
	if tap:
		if p >= 0.79 and p <= 1.04 and capacity(w) / demand() >= 0.80 and WorkoutPerformance.grip_ratio(grip_strength, minf(100.0, grip_fatigue + 5.0), (body_mass() + mass) * 1.38) >= 1.0:
			trick_phase = 2
			grip_fatigue = minf(100.0, grip_fatigue + 5.0)
			height = 0.0
			sway = 0.0
			reps += 1
			record_clean_rep()
			credit_mastery()
			credit_work(3.2)
			update_record(float(reps))
			athlete.rotation.y = PI if exercise == 7 else 0.0
			message = "Чистый захват!"
		else:
			if p < 0.79:
				die("Слишком рано нажал Shift для захвата.")
			elif p > 1.04:
				die("Опоздал с захватом перекладины.")
			elif capacity(w)/demand() < 0.80:
				die("Не хватило силы при захвате.")
			else:
				die("Хват слишком слабый для приземления на перекладину.")
	elif p > 1.04:
		die("Не поймал перекладину.")
	elif p > 0.79:
		message = "СЕЙЧАС! Shift — захват."

func die(reason: String) -> void:
	if is_instance_valid(npc_crowd):
		npc_crowd.player_event("fall",athlete.position)
	if is_instance_valid(courtyard_audio):
		courtyard_audio.play_at("landing", athlete.position + Vector3(0,0.1,0), -3.0)
	death_origin = athlete.position
	death_time = 2.2
	deaths += 1
	failed = true
	message = reason
	finish_set()
	message = reason
	mounted = false
	station = -1
	station_id = -1
	update_racks()
	save_game()
	refresh_hud()

func death_step(dt: float) -> void:
	death_time = maxf(0.0, death_time - dt)
	var elapsed := 2.2 - death_time
	var fall := clampf(elapsed / 0.72, 0.0, 1.0)
	athlete.physical_fall_pose(fall,growth,dt)
	athlete.position = death_origin+Vector3(0,0,0.90*smoothstep(0.0,1.0,fall)).rotated(Vector3.UP,athlete.rotation.y)
	athlete.position.y = lerpf(maxf(0.0,death_origin.y),0.0,smoothstep(0.0,0.65,fall))
	yard.target = athlete.position + Vector3(0,0.8,0)
	if death_time <= 0.0:
		athlete.rotation = Vector3.ZERO
		athlete.position = Vector3(0,0,3.8)
		athlete.walk(0.0,0.0,growth)
		resting = false
		toast = "Респавн. Прогресс и усталость сохранены."
		toast_time = 3.0
		message = toast
		save_game()
	refresh_hud()

func slip_step(dt: float) -> void:
	slip_time = maxf(0.0, slip_time - dt)
	var p := smoothstep(0.0, 1.0, 1.0 - slip_time / 0.60)
	athlete.rotation = Vector3.ZERO
	athlete.position = slip_origin + Vector3(0, 0, p * 0.72)
	athlete.slip_pose(p,growth)
	yard.target = athlete.position + Vector3(0, 1.2, 0)
	message = toast
	refresh_hud()

func toggle_physique_studio() -> void:
	if is_instance_valid(physique_studio) and physique_studio.visible:
		physique_studio.close_studio()
		return
	if not session_ready or mounted or combat.active or death_time>0.0 or slip_time>0.0 or watch_id>=0 or modal_ui_open():
		return
	if not is_instance_valid(physique_studio):
		physique_studio=PhysiqueStudio.new()
		hud_root.add_child(physique_studio)
		physique_studio.visibility_changed.connect(sync_hud_visibility)
	physique_studio.open_studio(self)
	sync_hud_visibility()

func toggle_model_preview() -> void:
	if not wardrobe_open and not mounted and death_time <= 0.0 and slip_time <= 0.0:
		preview_stage = (preview_stage + 2) % (PREVIEW_STAGES.size()+1) - 1
		if preview_stage >= 0:
			athlete.rotation.y = yard.yaw + PI
		else:
			athlete.anatomical_model.set_physique(physique,growth)
		refresh_hud()

func locker_near() -> bool:
	return is_instance_valid(yard) and is_instance_valid(athlete) and athlete.position.distance_to(yard.locker_position+Vector3(0,0,-0.65)) < 1.05

func build_wardrobe(root: Control) -> void:
	var wardrobe_shell := panel(root,Vector4(0,0,0,1),Vector4(16,16,522,-16))
	wardrobe_panel = wardrobe_shell.get_parent() as Control
	wardrobe_shell.add_theme_constant_override("separation",10)
	ClubUI.folio(wardrobe_shell,"03","ЭКИПИРОВКА")
	label(wardrobe_shell,"Шкафчик",30)
	wardrobe_wallet=label(wardrobe_shell,"",20)
	wardrobe_wallet.add_theme_color_override("font_color",ClubUI.TICKET)
	wardrobe_shell.add_child(HSeparator.new())
	var menu := hud_scroll(wardrobe_shell)
	label(menu,"ВНЕШНОСТЬ",17).add_theme_color_override("font_color",ClubUI.TICKET)
	wardrobe_title = label(menu,"Причёска",19)
	hair_select = OptionButton.new()
	for title in HeadAccessories.STYLE_NAMES:
		hair_select.add_item(str(title))
	hair_select.item_selected.connect(select_hairstyle)
	menu.add_child(hair_select)
	label(menu,"Тон кожи",19)
	tone_select=OptionButton.new()
	for name in Physique.TONE_NAMES:
		tone_select.add_item(name)
	tone_select.item_selected.connect(preview_skin_tone)
	menu.add_child(tone_select)
	menu.add_child(HSeparator.new())
	label(menu,"ОДЕЖДА И АКСЕССУАРЫ",17).add_theme_color_override("font_color",ClubUI.TICKET)
	for i in range(4):
		label(menu,str(Cosmetics.CATEGORIES[i]),19)
		var choice := OptionButton.new()
		choice.custom_minimum_size.y = 43
		choice.add_theme_font_size_override("font_size",19)
		choice.fit_to_longest_item = false
		choice.item_selected.connect(select_outfit_item.bind(i))
		menu.add_child(choice)
		outfit_selects.append(choice)
	for choice in [hair_select,tone_select]:
		choice.custom_minimum_size.y=43
		choice.add_theme_font_size_override("font_size",19)
	hud_action(menu,"Камера: лицо / полный рост",toggle_wardrobe_camera)
	label(menu,"ПКМ — поворот · Колесо — зум",17)
	label(menu,"Примерка и награды за рекорды бесплатны. Платные вещи покупаются навсегда при сохранении.",17)
	wardrobe_shell.add_child(HSeparator.new())
	outfit_note=label(wardrobe_shell,"",18)
	wardrobe_save=hud_action(wardrobe_shell,"Сохранить образ",close_wardrobe.bind(true),true)
	hud_action(wardrobe_shell,"Отмена [Esc]",close_wardrobe.bind(false))
	UI.enable_menu_focus(wardrobe_panel)
	wardrobe_panel.hide()
	UI.attach(wardrobe_panel,hair_select)

func refresh_outfit_options() -> void:
	var done := Progression.completed(records)
	for category in range(4):
		var choice := outfit_selects[category]
		choice.clear()
		for item in range(Cosmetics.item_count(category)):
			var allowed := Cosmetics.available(category,item,done)
			var title := str(Cosmetics.ITEMS[category][item])
			var price := economy.item_price(category,item)
			if not allowed:
				title = "🔒 " + title + " · " + Cosmetics.condition(category,item)
			elif price>0:
				title += " · %d ₽" % price
			choice.add_item(title,item)
			choice.set_item_disabled(item,not allowed)
		choice.select(int(outfit_preview[category]))

func select_outfit_item(item: int, category: int) -> void:
	if not wardrobe_open or not Cosmetics.available(category,item,Progression.completed(records)):
		return
	outfit_preview[category] = item
	athlete.anatomical_model.set_outfit(outfit_preview)
	outfit_note.text = str(Cosmetics.ITEMS[category][item]) + " · " + ("Покупка при сохранении" if economy.item_price(category,item)>0 else Cosmetics.condition(category,item))
	refresh_wardrobe_wallet()

func refresh_wardrobe_wallet() -> void:
	var cost:=economy.outfit_cost(outfit_preview)
	wardrobe_wallet.text="Баланс: %d ₽ · к оплате: %d ₽" % [economy.balance,cost]
	wardrobe_save.text=("Купить за %d ₽ и сохранить" % cost) if cost>0 else "Сохранить образ"

func toggle_wardrobe_camera() -> void:
	if not wardrobe_open:
		return
	var face := yard.target.y < athlete.position.y + 1.4
	yard.target = athlete.position + (Vector3(0,1.68,-0.05) if face else Vector3(0,0.92,0))
	yard.zoom = 0.80 if face else 2.85

func open_wardrobe() -> void:
	if modal_ui_open() or mounted or combat.active or watch_id>=0 or death_time>0.0 or slip_time>0.0 or not locker_near():
		return
	if not athlete.anatomical_model.loaded:
		message = "Модель персонажа не загружена."
		return
	recover_locker_overlap()
	wardrobe_open = true
	net_walk_speed=0.0
	walk_angular_velocity=0.0
	resting = false
	wardrobe_selection = hairstyle
	outfit_preview = outfit.duplicate()
	physique_preview=physique.duplicate(true)
	tone_select.select(int(physique.tone))
	refresh_outfit_options()
	outfit_note.text = "Закрытые предметы показывают нужный рекорд."
	refresh_wardrobe_wallet()
	preview_stage = -1
	wardrobe_yaw = yard.yaw
	wardrobe_zoom = yard.zoom
	wardrobe_rotation = athlete.rotation.y
	athlete.rotation = Vector3.ZERO
	yard.locker_view = true
	yard.yaw = PI
	yard.zoom = 2.85
	yard.target = athlete.position+Vector3(0,0.92,0)
	yard.focus = yard.target
	athlete.walk(0.0,0.0,growth)
	select_hairstyle(hairstyle)
	refresh_hud()

func preview_skin_tone(value: int) -> void:
	if not wardrobe_open:
		return
	physique_preview.tone=clampi(value,0,7)
	athlete.anatomical_model.set_physique(physique_preview,growth)

func select_hairstyle(value: int) -> void:
	if not wardrobe_open:
		return
	wardrobe_selection = clampi(value,0,HeadAccessories.STYLE_NAMES.size()-1)
	athlete.anatomical_model.set_hairstyle(wardrobe_selection)
	wardrobe_title.text = "Причёска"
	hair_select.select(wardrobe_selection)

func close_wardrobe(apply: bool) -> void:
	if not wardrobe_open:
		return
	if apply:
		var selected := Cosmetics.unlocked_outfit(outfit_preview,records)
		var cost := economy.outfit_cost(selected)
		var old_wallet := economy.snapshot()
		if not economy.purchase_outfit(selected,records):
			outfit_note.text="Недостаточно денег. Нужно %d ₽, есть %d ₽." % [cost,economy.balance]
			return
		var previous_style: int = hairstyle
		var previous_outfit := outfit.duplicate()
		var previous_physique:=physique.duplicate(true)
		physique=Physique.clean(physique_preview,growth)
		hairstyle = wardrobe_selection
		outfit = selected
		if not save_game():
			economy.restore(old_wallet,records,previous_outfit,total_training)
			refresh_wardrobe_wallet()
			hairstyle = previous_style
			outfit = previous_outfit
			physique=previous_physique
			wardrobe_title.text = "Ошибка сохранения. Повтори попытку."
			return
		toast = "Образ сохранён · −%d ₽" % cost if cost>0 else "Образ сохранён."
	else:
		toast = "Примерка отменена."
	athlete.anatomical_model.set_hairstyle(hairstyle)
	athlete.anatomical_model.set_outfit(outfit)
	athlete.anatomical_model.set_physique(physique,growth)
	wardrobe_open = false
	wardrobe_panel.hide()
	recover_locker_overlap()
	net_walk_speed=0.0
	walk_angular_velocity=0.0
	yard.locker_view = false
	yard.yaw = wardrobe_yaw
	yard.zoom = wardrobe_zoom
	athlete.rotation.y = wardrobe_rotation
	yard.target = athlete.position+Vector3(0,1.14,0)
	toast_time = 2.4
	message = toast
	refresh_hud()

func start_npc_watch(id: int) -> void:
	if mounted or wardrobe_open or death_time>0.0 or slip_time>0.0 or npc_crowd.conversation_data(id).is_empty():
		return
	npc_dialogue.close_dialogue()
	watch_id=id
	net_walk_speed=0.0
	preview_stage=-1
	watch_button.show()
	watch_button.text="Вернуться к себе [V]"
	talk_button.hide()
	free_controls.hide()
	sync_hud_visibility()

func stop_npc_watch() -> void:
	watch_id=-1
	yard.set_camera_context(false,-1)
	yard.target=athlete.position+Vector3(0,1.14,0)
	refresh_hud()

func toggle_npc_watch() -> void:
	if watch_id>=0:
		stop_npc_watch()
		return
	var id := nearby_npc()
	if id>=0:
		start_npc_watch(id)

func request_npc_contract(id: int) -> void:
	if mounted or not npc_crowd.can_converse(id,athlete.position,3.8):
		return
	var data: Dictionary=npc_crowd.conversation_data(id)
	if data.is_empty():
		return
	var role: String=npc_crowd.role_key()
	var gang_state: Dictionary=GangSystem.view(npc_crowd)
	var has_gang: bool=int(GangSystem.member(gang_state,role).get("team",-1))>=0
	var has_coop: bool=is_instance_valid(online_connection) and online_connection.ready_online and online_connection.party_supported
	var reply: String=economy.offer_contract(id,Origins.display_name(data.profile,id),total_training,has_gang,has_coop)
	npc_dialogue.response.text=reply
	npc_dialogue.spoken.emit(id,reply.left(160))
	save_game()

func cancel_npc_contract(id: int) -> void:
	if mounted or not npc_crowd.can_converse(id,athlete.position,3.8):
		return
	var reply: String="Поручение отменено без штрафа." if economy.cancel_contract() else "Сейчас у тебя нет активного поручения."
	npc_dialogue.response.text=reply
	npc_dialogue.spoken.emit(id,reply)
	save_game()

func request_gang_action(id: int,kind: String) -> void:
	if mounted or not npc_crowd.can_converse(id,athlete.position,3.8):
		return
	if kind in ["gang_train","gang_contest"] and economy.pending_gang.is_empty():
		var gang_state: Dictionary=GangSystem.view(npc_crowd)
		var role: String=npc_crowd.role_key()
		var member: Dictionary=GangSystem.member(gang_state,role)
		var team: int=int(member.get("team",-1))
		var npc_data: Dictionary=npc_crowd.conversation_data(id)
		var npc_team: int=GangSystem.team(npc_data.get("profile",{})) if not npc_data.is_empty() else -1
		var allowed: bool=team in [0,1] and team==npc_team and str(gang_state.get("kind","")).is_empty() and str(gang_state.get("request","")).is_empty()
		if kind=="gang_contest":
			allowed=allowed and GangSystem.rank(gang_state,role)>=2
		if allowed and economy.begin_gang_request("training" if kind=="gang_train" else "contest",team,role,Time.get_unix_time_from_system()):
			save_game()
	npc_crowd.player_event(kind,athlete.position,id)
	npc_dialogue.close_dialogue()
	toast="Запрос отправлен. Ответ NPC и статус — в разговоре [G]."
	toast_time=4.0

func begin_street_duel_reward() -> void:
	duel_reward_pending=true
	duel_reward_key=economy.new_event_id("street-duel")

func process_street_duel_reward() -> void:
	if not duel_reward_pending or not is_instance_valid(npc_crowd):
		return
	var duel: Dictionary=npc_crowd.duel
	var phase: String=str(duel.get("phase",""))
	if phase=="done":
		var outcome: String="draw" if is_equal_approx(float(duel.get("player_score",0.0)),float(duel.get("npc_score",0.0))) else ("win" if float(duel.get("player_score",0.0))>float(duel.get("npc_score",0.0)) else "loss")
		if not bool(duel.get("shared",false)):
			var cash: int=economy.award_street_duel(duel_reward_key,outcome,total_training)
			var contract_cash: int=economy.advance_contract("duel",total_training) if outcome=="win" else 0
			if cash+contract_cash>0:
				toast="Победа в уличном вызове · +%d ₽" % (cash+contract_cash)
				toast_time=3.0
		duel_reward_pending=false
		duel_reward_key=""
		save_game()
	elif phase=="cancelled" or duel.is_empty():
		duel_reward_pending=false
		duel_reward_key=""

func process_gang_request_reward() -> void:
	if economy.pending_gang.is_empty() or not is_instance_valid(npc_crowd):
		return
	var pending: Dictionary=economy.pending_gang.duplicate(true)
	var state: Dictionary=GangSystem.view(npc_crowd)
	if state.is_empty():
		return
	var team: int=int(pending.get("team",-1))
	var kind: String=str(pending.get("kind",""))
	if not bool(pending.get("seen",false)):
		var request_match: bool=str(state.get("request",""))==kind and int(state.get("request_team",-1))==team
		var event_match: bool=(kind=="training" and str(state.get("kind",""))=="training") or (kind=="contest" and str(state.get("kind","")) in ["gather","battle"] and int(state.get("request_team",-1))==team)
		if request_match or event_match:
			economy.mark_gang_seen()
			save_game()
		elif Time.get_unix_time_from_system()-float(pending.get("started_at",0.0))>30.0:
			economy.clear_gang_request()
			save_game()
		return
	if not str(state.get("kind","")).is_empty() or not str(state.get("request","")).is_empty() or float(state.get("left",0.0))<=0.0:
		return
	var line: String=str(state.get("line",""))
	var amount := 0
	var description := "Командное событие"
	if line.contains("отмен") or line.contains("сорвал") or line.contains("прерван") or line.contains("без полного результата"):
		amount=0
	elif kind=="training" and line.begins_with("Командная тренировка · Запад "):
		amount=20
		description="Командная тренировка"
	elif kind=="contest":
		description="Территориальный бой"
		if team>=0 and team<GangSystem.TEAMS.size() and line.begins_with(GangSystem.TEAMS[team]+" выиграл командный бой"):
			amount=65
		elif line.begins_with("Ничья"):
			amount=25
		elif line.contains("выиграл командный бой"):
			amount=15
	var online_treasury: bool=npc_crowd.online
	var treasury_cash:=0
	var contract_cash:=0
	if amount>0:
		toast=""
		if not online_treasury:
			treasury_cash=GangSystem.credit_treasury(state,team,amount,str(pending.get("id","")),description,npc_crowd.role_key())
			npc_crowd.persist()
		contract_cash=economy.advance_contract("gang",total_training)
		if online_treasury:
			toast="Командное событие завершено · награда поступает в общую казну."
		elif treasury_cash>0:
			toast="Казна «%s» · +%d ₽" % [GangSystem.TEAMS[team],treasury_cash]
		if contract_cash>0:
			toast+=" · +%d ₽ за поручение" % contract_cash
		if not toast.is_empty():
			toast_time=3.5
	economy.clear_gang_request()
	save_game()

func request_gang_treasury(id: int,action: String) -> void:
	if mounted or not npc_crowd.can_converse(id,athlete.position,3.8):
		return
	var npc_data: Dictionary=npc_crowd.conversation_data(id)
	if npc_data.is_empty():
		return
	var gang_state: Dictionary=GangSystem.view(npc_crowd)
	var role: String=npc_crowd.role_key()
	var member: Dictionary=GangSystem.member(gang_state,role)
	var team: int=int(member.get("team",-1))
	var npc_team: int=GangSystem.team(npc_data.get("profile",{}))
	var reply: String=""
	if team not in [0,1] or npc_team!=team:
		reply="Казна доступна только участникам своей банды. Поговори со старшим, чтобы вступить."
	elif action=="view":
		reply=GangSystem.treasury_description(gang_state,team,role)
	elif action=="support":
		if GangSystem.rank(gang_state,role)!=3:
			reply="Распоряжаться казной может только лидер банды."
		elif npc_crowd.online:
			if is_instance_valid(online_connection) and online_connection.ready_online:
				var request_id: String=online_connection.request_gang_treasury("support")
				reply="Запрос отправлен серверу. Списание произойдёт только после подтверждения." if not request_id.is_empty() else "Не удалось отправить операцию. Проверь соединение."
			else:
				reply="Нет связи с сервером казны. Переподключись и повтори запрос."
		else:
			reply=GangSystem.purchase_support(gang_state,role,team)
			npc_crowd.persist()
	else:
		reply="Неизвестная операция с казной."
	npc_dialogue.response.text=reply
	npc_dialogue.spoken.emit(id,reply)

func drain_gang_treasury_replies() -> void:
	if not is_instance_valid(online_connection) or online_connection.gang_treasury_replies.is_empty():
		return
	for reply in online_connection.gang_treasury_replies:
		var line: String=str(reply.get("message","Операция с казной завершена."))
		if is_instance_valid(npc_dialogue) and npc_dialogue.visible:
			npc_dialogue.response.text=line
		toast=line
		toast_time=4.0
	online_connection.gang_treasury_replies.clear()

func update_economy_events() -> void:
	process_street_duel_reward()
	process_gang_request_reward()
	drain_gang_treasury_replies()

func player_can_receive_invitation() -> bool:
	return session_ready and not returning_to_menu and not mounted and not combat.active and watch_id<0 and death_time<=0.0 and slip_time<=0.0 and not modal_ui_open() and not npc_crowd.duel_active() and not resting and preview_stage<0 and not scale_active and not locker_near() and absf(net_walk_speed)<0.25

func update_player_invitation(dt: float, humans: Array) -> void:
	npc_invitation.tick(dt)
	if not npc_invitation.offer.is_empty():
		if npc_invitation.remaining<=0.0 or not player_can_receive_invitation() or not npc_crowd.invitation_valid(int(npc_invitation.offer.id),true):
			answer_player_invitation(false)
		else:
			invitation_timer.text="Можно просто проигнорировать · %d с" % ceili(npc_invitation.remaining)
		return
	if not npc_invitation.ready():
		return
	npc_invitation.defer_scan()
	if not player_can_receive_invitation() or max_fatigue()>45.0:
		return
	# One opportunity per scan for the whole yard, not per NPC.
	if randf()>0.45:
		return
	var candidate: Dictionary=npc_crowd.make_player_invitation(npc_invitation.last_id,humans,bench_limit(),Progression.best(records,4,0.0)>=3.0)
	if candidate.is_empty():
		return
	npc_invitation.cooldown=0.0
	if not npc_invitation.open(candidate):
		return
	npc_crowd.hold_player_invitation(int(candidate.id))
	var exercise_name: String=NAMES[int(candidate.ex)]
	if int(candidate.ex)==6:
		exercise_name+=" · %.1f кг" % float(candidate.kg)
	invitation_text.text="%s: %s\n%s" % [str(candidate.name),"Давай сделаем подход вместе?" if bool(candidate.shared) else "Проверим, кто сильнее?",exercise_name]
	invitation_timer.text="Можно просто проигнорировать · %d с" % ceili(npc_invitation.remaining)
	invitation_panel.show()

func answer_player_invitation(accepted: bool) -> void:
	if npc_invitation.offer.is_empty():
		return
	var unexpired: bool=npc_invitation.can_accept()
	var current:=npc_invitation.close()
	invitation_panel.hide()
	var id:=int(current.id)
	var valid: bool=accepted and unexpired and player_can_receive_invitation() and npc_crowd.invitation_valid(id,true)
	npc_crowd.release_player_invitation(id)
	if not accepted:
		return
	if not valid:
		toast="Спортсмен уже занят. Приглашение закрыто."
		toast_time=2.5
		return
	var humans: Array=remote_occupied_stations()
	if not npc_crowd.invitation_station_available(int(current.ex),id,humans):
		toast="Снаряд уже занят. Приглашение закрыто."
		toast_time=3.0
		return
	var error: String=npc_crowd.start_duel(id,int(current.ex),float(current.kg),humans,bool(current.shared))
	if not error.is_empty():
		toast=error
		toast_time=3.0
		return
	if not bool(current.shared):
		begin_street_duel_reward()
	start_npc_watch(id)

func request_npc_duel(id: int,ex: int,kg: float,shared: bool=false) -> void:
	if mounted or watch_id>=0 or not npc_crowd.can_converse(id,athlete.position,3.8):
		return
	var error := npc_crowd.start_duel(id,ex,kg,remote_occupied_stations(),shared)
	if not error.is_empty():
		npc_dialogue.response.text=error
		return
	if not shared:
		begin_street_duel_reward()
	npc_dialogue.close_dialogue()
	start_npc_watch(id)

func cancel_npc_duel() -> void:
	if npc_crowd.duel_active():
		npc_crowd.cancel_duel()
	else:
		npc_crowd.dismiss_duel()
	if watch_id>=0:
		stop_npc_watch()

func update_npc_features(dt: float) -> void:
	var duel: Dictionary=npc_crowd.duel
	var phase := str(duel.get("phase",""))
	if watch_id>=0:
		var data: Dictionary=npc_crowd.conversation_data(watch_id)
		if data.is_empty() or (phase in ["ready","cancelled","done"] and watch_id==int(duel.get("id",-1))):
			stop_npc_watch()
		else:
			var s: Array=data.state
			var actor_position: Vector3=npc_crowd.actors[watch_id].position
			var ex := int(s[5])
			yard.set_camera_context(int(s[4])==1,ex)
			yard.target=actor_position+Vector3(0,1.10 if ex==Balance.SQUAT and int(s[4])==1 else (0.95 if ex in [1,6,14,15,16] and int(s[4])==1 else 1.45),0)
	duel_ui_clock+=dt
	if duel_ui_clock<0.12:
		return
	duel_ui_clock=0.0
	if not modal_ui_open() and not mounted and death_time <= 0.0 and slip_time<=0.0:
		if watch_id>=0:
			npc_info.render(npc_crowd.conversation_data(watch_id),true)
		else:
			var npc_id := nearby_npc()
			var player_id := nearest_remote_player()
			var show_player := false
			if not player_id.is_empty():
				var remote=remote_players[player_id]
				var npc_distance := INF
				if npc_id>=0 and npc_id<npc_crowd.actors.size():
					npc_distance=npc_crowd.actors[npc_id].position.distance_to(athlete.position)
				var player_distance: float=remote.position.distance_to(athlete.position)
				var profile: Variant=remote.motion.get("profile",{})
				if player_distance<=npc_distance and profile is Dictionary and not profile.is_empty():
					npc_info.render_player(profile,remote.snapshot,player_id)
					show_player=true
			if not show_player:
				npc_info.render(npc_crowd.conversation_data(npc_id),false)
	else:
		npc_info.hide()
	sync_hud_visibility()
	if not duel_panel.visible:
		return
	var ex := int(duel.ex)
	var title := ("%s · %s · %s" % ["СОВМЕСТНЫЙ ПОДХОД" if bool(duel.get("shared",false)) else "ДУЭЛЬ",str(duel.name),NAMES[ex]])
	if ex==6:
		title+=" · %.1f кг" % float(duel.kg)
	var npc_score := float(duel.npc_score)
	if phase=="npc" and int(duel.id)<npc_crowd.agents.size():
		var a: Dictionary=npc_crowd.agents[int(duel.id)]
		npc_score=npc_crowd.score(ex,int(a.reps),float(a.hold))
	elif phase=="npc" and int(duel.id)<npc_crowd.actors.size():
		var state: Array=npc_crowd.actors[int(duel.id)].snapshot
		if state.size()==19:
			npc_score=npc_crowd.score(ex,int(state[17]),float(state[18]))
	var yours := npc_crowd.score(ex,reps,best_hold) if phase=="player" else float(duel.player_score)
	var summary := "%s: %s  /  Ты: %s" % [str(duel.name),NPCDialogue.result_text(ex,npc_score),NPCDialogue.result_text(ex,yours)]
	match phase:
		"npc","exit": summary+="\nПопытка соперника. V — вернуться к себе."
		"ready": summary+="\nТвой ход: подойди к свободному %s и нажми E." % ("жиму" if ex==6 else "турнику")
		"player": summary+="\nОдин подход. Заверши его кнопкой или E."
		"done":
			var verdict := "Ничья!" if is_equal_approx(yours,npc_score) else "Ты победил!" if yours>npc_score else "%s победил." % str(duel.name)
			summary+="\n"+("Совместная тренировка завершена!" if bool(duel.get("shared",false)) else verdict)
		"cancelled": summary+="\n"+str(duel.get("reason","Соревнование отменено."))
	duel_label.text=title+"\n"+summary
	duel_cancel.text="Отменить соревнование" if npc_crowd.duel_active() else "Закрыть результат"
