@abstract
extends Node3D
## Shared state of one workout session; no parallel copy of gameplay data.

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
var npc_crowd: NPCCrowd
const NPCDialogue = preload("res://npc_dialogue.gd")
const NPCInvitation = preload("res://npc_invitation.gd")
var npc_invitation := NPCInvitation.new()
var saved_population: int=NPCCrowd.COUNT
const SportNutrition=preload("res://sport_nutrition.gd")
var nutrition:=SportNutrition.new()
const MeetController=preload("res://sport_meet_controller.gd")
const MeetPanel=preload("res://competition_panel.gd")
var sport_meet:=MeetController.new()
var competition_panel:MeetPanel
var meet_career_key:String="career:%d:%d"%[int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
var earned_visual_grip:=0.0
var invitation_panel: Control
var invitation_text: Label
var invitation_timer: Label
var npc_dialogue: NPCDialogue
const NPCInfo = preload("res://npc_info.gd")
var npc_info: NPCInfo
var watch_id := -1
var partner_yield_target:=Vector3.INF
var partner_yield_distance:=0.0
var watch_button: Button
var duel_panel: Control
var duel_label: Label
var duel_cancel: Button
var duel_ui_clock := 0.0
var talk_button: Button
var talk_clock := 0.0
var talk_wait_left := 0.0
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
const HeadAccessories=preload("res://appearance_catalog.gd")
const Cosmetics = preload("res://cosmetic_catalog.gd")
const Economy = preload("res://economy.gd")
var economy := Economy.new()
var posing=preload("res://core/posing_controller.gd").new()
var pose_controls: HBoxContainer
var wallet_label: Label
var wallet_history_label: Label
var contract_label: Label
var bag_open:=false
var bag_items:Dictionary={}
var bag_button:Button
var bag_summary:Label
var recovery_actions: HFlowContainer
var recovery_water_button: Button
var recovery_food_button: Button
var recovery_shop_button: Button
var spark_button: Button
var counter_button: Button
const CampusShop=preload("res://campus_shop.gd")
var campus_shop: CampusShop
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
const FreeWeights=preload("res://free_weights.gd")
const Rings=preload("res://ring_training.gd")
const NAMES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе", "Приседания со штангой"] + FreeWeights.NAMES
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
	"Пробел — жми штангу. Отпусти для опускания. При нехватке сил повтор не засчитывается.",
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
] + FreeWeights.HINTS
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
# Endurance still progresses without food; only the fully paid dose may change fat.
var paid_fat_kg:=0.0
var nourished_endurance: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var earned_growth: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var recent_dose: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var recent_grip := 0.0
var recent_power := 0.0
var practice_circuit := preload("res://core/practice_circuit.gd").new()
var record_book: RecordBook
var tree_panel: Control:
	get: return record_book
var last_j := false
var credited_hold := 0.0
# In-flight only; never saved and never used to pay ordinary progression.
var weekly_continuous_hold:=0.0
var weekly_hold_streak:=0.0
var weekly_scored_at_start:=false
var weekly_started_with_plan:=false
# Frame-local automated movement intent, never persisted or put on the wire.
var weekly_auto_move:=Vector2.ZERO
const Burst=preload("res://explosive_pull.gd")
var burst_active:=false
var burst_used:=false
var burst_height:=1.0
var burst_peak_speed:=0.0
var control_cooldown := 0.0
var resting := false
const AUTOSAVE_INTERVAL := 30.0
const AUTOSAVE_RETRY_INTERVAL := 5.0
var retired_league_save_pending := false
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
var pause_journal_button:Button
var pause_profile_button:Button
var pause_bag_button:Button
var pause_child:Control
const PhysiqueStudio=preload("res://physique_studio.gd")
var physique_studio: PhysiqueStudio
var weather_select: OptionButton
var quality_select: OptionButton
var time_select: OptionButton
var graphics_options: Dictionary = {}
var graphics_info: Label
var pc_panel: PCPanel
var pc_stats_clock: float=0.0
var skin_pump: float = 0.0
const Physique=preload("res://anatomical_physique.gd")
var physique: Dictionary={}
var composition_v1:Dictionary={} # Legacy projection, not yet independent physical mass.
var physique_preview: Dictionary={}
var local_pump: Array=Physique.zero6()
var skin_sweat:=0.0
var tone_select: OptionButton
var face_select:OptionButton
var beard_select:OptionButton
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
var mastery: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0] + [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var mastery_work_seconds: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0] + [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pending_mastery_seconds := 0.0
var mastered: Array = [false, false, false, false, false, false, true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true] + [false, false, false, false, false, false, false, false, false, false, false]
var station := -1
var station_id := -1
var slip_origin := Vector3.ZERO
var floor_position := Vector3.ZERO
var left_panel: Control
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
const SetPlan = preload("res://core/set_plan.gd")
const SetPlanPanel = preload("res://core/set_plan_panel.gd")
var set_plan := SetPlan.new()
var set_plan_panel: SetPlanPanel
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
var preview_stage: int = -1
var last_f2 := false
const Composition = preload("res://body_composition.gd")
const CareerComposition=preload("res://career_composition.gd")
const PREVIEW_MASS = Composition.PREVIEW_KG
# Legacy scene API: normalized six-channel presets, corresponding to PREVIEW_MASS.
const PREVIEW_STAGES = [0.0,0.2,0.4,0.5,0.5,0.7,1.0,1.3,1.6]
# Transient inspection only; never saved or replicated.
var inspect_target_profile:Dictionary={}
var inspect_duration:=0.6
var inspect_stage := -1
var inspect_age := 0.0
var inspect_last_sample := -1
var inspect_start_growth: Array = []
var inspect_draw_growth: Array = []
var inspect_start_profile: Dictionary = {}
var inspect_draw_profile: Dictionary = {}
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
var motion_label: Label
var mounted := false
var mount_blend := 0.0
var mount_from := Vector3.ZERO
var dismounting := false
var dismount_elapsed := 0.0
var rest_after_dismount := false # A request, not active recovery while still on the apparatus.
var dismount_revoked := false # The host, not this client, owns a rejected reservation.
var dismount_retry_in := 0.0 # Positive only while waiting for a clear landing; never saved or sent.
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
var scott_stack:Array=[]
var bell_loads:Array=FreeWeights.DB_DEFAULT.duplicate()
var ring_weight:=2.5
var bench_weight := 50.0
var squat_weight := 20.0
var squat_stack: Array = []
var character_panel: Control
var card_shell:PanelContainer
var card_buttons:HBoxContainer
var card_scroll:ScrollContainer
var card_columns:HFlowContainer
var profile_sheets:Array[PanelContainer]=[]
var profile_tab:=0
var character_summary: Label
var character_stats: Array[Label]=[]
var character_strength: Array[Label]=[]
var character_endurance: Array[Label]=[]
var character_values: Array[Label]=[]
var character_bars: Array[ProgressBar]=[]
var exercise_focus: Label
var bench_stack: Array = [15.0]
var load_unit:Label
var plate_menu_kind:=-1
var field_pad_controls:Array[BaseButton]=[]
var bench_plate_panel: VBoxContainer
var bench_plate_select: OptionButton
var bench_plate_summary: Label
var bench_add: Button
var bench_remove: Button
var bench_clear: Button
var grip_button: Button
var interact_button: Button
var bench_failed := false
var walk_pos := preload("res://district_map.gd").GATE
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
var saved_yard_front:Variant
var yard: Yard
var courtyard_audio: YardAudio
var audio_button: Button
var camera_button: Button
var athlete: Athlete
var status: Label
var contact_panel: Control
var contact_title: Label
var contact_name: String = ""
var workout_wallet_row: HBoxContainer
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
var load_label: Label
var last_load: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var exercise_buttons: Array[Button] = []
var minus: Button
var plus: Button
var hud_timer := 0.0
var hairstyle: int = 2
var player_face:int=0
var player_beard:int=0
var preview_face:int=0
var preview_beard:int=0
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

# Truncate rather than round up across a progression threshold.
static func power_text(points: float) -> String:
	return ("%.2f" % (floorf(points * 100.0) / 100.0)).replace(".", ",")

# Typed hooks used by the independent modules. game.gd supplies each implementation.

# Resident interactions, competitions, invitations and NPC observation.
@abstract func nutrition_status() -> Dictionary
@abstract func nearby_npc() -> int
@abstract func nearest_remote_player() -> String
@abstract func toggle_npc_dialogue() -> void
@abstract func end_player_conversation(id: int) -> void
@abstract func start_npc_watch(id: int) -> void
@abstract func stop_npc_watch() -> void
@abstract func toggle_npc_watch() -> void
@abstract func begin_sport_match_reward() -> void
@abstract func process_sport_match_reward() -> void
@abstract func player_can_receive_invitation() -> bool
@abstract func answer_player_invitation(accepted: bool) -> void
@abstract func request_npc_duel(id: int,ex: int,kg: float,shared: bool=false) -> void
@abstract func cancel_npc_duel() -> void

# Workout capacity, fatigue, progression, recovery, records and equipment load.
@abstract func weights(phase: int = -1) -> Array
@abstract func capacity(w: Array) -> float
@abstract func body_mass() -> float
@abstract func bench_limit(rested: bool = false) -> float
@abstract func visual_strength_ratio() -> float
@abstract func squat_capacity(rested: bool=false) -> float
@abstract func demand(phase: int = -1) -> float
@abstract func uses_grip() -> bool
@abstract func grip_load() -> float
@abstract func local_power_fatigue(w: Array) -> float
@abstract func power_work(dt: float, ratio: float, speed: float, productive: bool = true, neutral_speed:float=-1.0) -> void
@abstract func skill_ratio() -> float
@abstract func credit_mastery() -> void
@abstract func consume(delta: float, w: Array, factor: float, productive: bool = false) -> void
@abstract func credit_work(cap_per_unit: float) -> void
@abstract func discard_pending() -> void
@abstract func credit_hold() -> void
@abstract func control_attempt(w: Array, useful: bool) -> bool
@abstract func max_fatigue() -> float
@abstract func record_key() -> String
@abstract func detail_entry() -> Dictionary
@abstract func record_clean_rep() -> void
@abstract func record_clean_hold(dt: float) -> void
@abstract func finish_record_details() -> void
@abstract func update_record(value: float) -> void
@abstract func capture_progress(force: bool = false) -> void
@abstract func commit_record_notice() -> void
@abstract func make_record_chime() -> AudioStreamWAV
@abstract func finish_set() -> void
@abstract func reset_set() -> void
@abstract func rest() -> void
@abstract func can_buy_recovery(kind: String = "massage") -> bool
@abstract func buy_recovery(kind: String = "massage") -> void
@abstract func choose(index: int) -> void
@abstract func change_grip() -> void
@abstract func weight_available() -> bool
@abstract func change_weight(direction: int) -> void
@abstract func edit_bench_plates(action: int) -> void

# Local/online persistence, autosave, exit and shared weather.
@abstract func save_game() -> bool
@abstract func leave_to_menu() -> void

# Walking, collisions, mounting, dismounting and station occupancy.
@abstract func station_distance() -> float
@abstract func remote_occupied_stations() -> Array
@abstract func all_occupied_stations() -> Array
@abstract func update_racks() -> void
@abstract func nearby_station_hint(id: int, available: bool) -> String
@abstract func prepared_mass(ex:int) -> float
@abstract func station_options() -> Array
@abstract func floor_training_safe(origin: Vector3) -> bool
@abstract func start_floor() -> void
@abstract func mount_here() -> void
@abstract func toggle_mount() -> void
@abstract func begin_collision_fall(direction: Vector3,heavy: bool=false) -> void
@abstract func try_npc_collision(displacement: Vector3,dt: float) -> bool
@abstract func walk_static_blocked(candidate: Vector3) -> bool
@abstract func walk_blocked(candidate: Vector3) -> bool
@abstract func recover_locker_overlap() -> void

# Dynamic and static exercise motion, tricks, holds, slips and respawn.
@abstract func muscle_up_window() -> Vector2
@abstract func muscle_up_min_speed() -> float
@abstract func transfer_blocker(effort: bool) -> String
@abstract func fail(reason: String) -> void
@abstract func trick_duration() -> float
@abstract func die(reason: String) -> void

# Construction, styling and signal wiring of the field HUD.
@abstract func label(parent: Node, value: String, size: int = 16) -> Label
@abstract func button(parent: Node, value: String, callback: Callable) -> Button
@abstract func panel(root: Control, anchor: Vector4, offsets: Vector4) -> VBoxContainer
@abstract func make_hud_theme() -> Theme
@abstract func hud_dock(root: Control, anchor: Vector4, offsets: Vector4, at_bottom: bool) -> VBoxContainer
@abstract func toggle_readiness_details() -> void
@abstract func hud_scroll(parent: VBoxContainer) -> VBoxContainer
@abstract func fit_exercise_list(content: VBoxContainer) -> void
@abstract func fit_readiness_panel() -> void
@abstract func hud_action_row(parent: Control) -> HFlowContainer
@abstract func hud_action(parent: Control, title: String, callback: Callable, primary: bool = false) -> Button
@abstract func toggle_field_tools() -> void
@abstract func score_column(row: HBoxContainer,ratio: float) -> VBoxContainer
@abstract func score_title(group: VBoxContainer,caption: String) -> Label
@abstract func status_meter(parent: VBoxContainer, fatigue: bool) -> ProgressBar

# Readiness estimates, journal controls and live HUD updates.
@abstract func readiness_rows() -> Array
@abstract func refresh_transfer_timing(effort: bool) -> void
@abstract func refresh_readiness() -> void
@abstract func modal_ui_open() -> bool
@abstract func sync_hud_visibility() -> void
@abstract func yard_competitors() -> Array
@abstract func refresh_yard_board() -> void
@abstract func journal_available() -> bool
@abstract func open_journal(page: int) -> void
@abstract func toggle_record_book() -> void
@abstract func toggle_bag() -> void
@abstract func open_bag_from_pause() -> void
@abstract func refresh_bag() -> void
@abstract func refresh_hud() -> void

# Profile sheet, pause/settings menus and controller navigation.
@abstract func leave_field_controls() -> void
@abstract func cycle_camera() -> void
@abstract func toggle_audio() -> void
@abstract func character_section(parent: VBoxContainer,title: String) -> void
@abstract func character_number(row: HBoxContainer,width: int) -> Label
@abstract func build_character_menu(root: Control) -> void
@abstract func choose_profile_sheet(idx:int) -> void
@abstract func fit_character_menu() -> void
@abstract func open_character_menu() -> void
@abstract func close_character_menu() -> void
@abstract func add_graphics_option(parent: VBoxContainer, title: String, key: String, items: Array) -> void
@abstract func apply_desktop_settings(values: Dictionary) -> void
@abstract func apply_hud_text_scale() -> void
@abstract func sync_graphics_ui() -> void
@abstract func pause_interface_active() -> bool
@abstract func sync_menu_keys() -> void
@abstract func build_pause_menu(root: Control) -> void
@abstract func open_pause_child(journal:bool) -> void
@abstract func restore_pause_parent(child:Control) -> void
@abstract func open_pause_menu() -> void
@abstract func close_pause_menu() -> void
@abstract func open_pause_settings() -> void
@abstract func request_pause_exit(kind: String) -> void
@abstract func cancel_pause_exit() -> void
@abstract func pause_exit_failed(reason: String) -> void
@abstract func confirm_pause_exit() -> void
@abstract func save_from_pause() -> void
@abstract func settings_section(pages: TabContainer, tab_title: String, title: String) -> VBoxContainer
@abstract func build_visual_settings(root: Control) -> void
@abstract func change_walk_style(value: int) -> void
@abstract func change_run_style(value: int) -> void
@abstract func toggle_gait_preview() -> void
@abstract func toggle_visual_settings() -> void
@abstract func request_world_weather(data: Dictionary) -> void
@abstract func change_time_mode(value: int) -> void
@abstract func change_weather(value: int) -> void
@abstract func change_visual_quality(value: int) -> void
@abstract func change_graphics_option(value: int, key: String) -> void
@abstract func save_visual_preferences() -> void

# Wardrobe UI, physique preview and appearance customization.
@abstract func toggle_physique_studio() -> void
@abstract func toggle_model_preview() -> void
@abstract func locker_near() -> bool
@abstract func build_wardrobe(root: Control) -> void
@abstract func refresh_outfit_options() -> void
@abstract func select_outfit_item(item: int, category: int) -> void
@abstract func refresh_wardrobe_wallet() -> void
@abstract func toggle_wardrobe_camera() -> void
@abstract func open_wardrobe() -> void
@abstract func preview_skin_tone(value: int) -> void
@abstract func select_hairstyle(value: int) -> void
@abstract func close_wardrobe(apply: bool) -> void
