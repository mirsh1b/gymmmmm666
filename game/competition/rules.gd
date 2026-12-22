extends RefCounted
## Contest keys are NOT global exercise IDs. Save/network body poses still use
## the actual movement in ex; the mode chooses a ruleset or a sequence of legs.
const Layout = preload("res://station_layout.gd")
const Balance = preload("res://training_balance.gd")
const PLANK = 100
const MEDLEY = 101
const WEIGHTED = 102
const WEEKLY = 103
const SEASON = 104
const MODES = [0,4,6,1,5,9,PLANK,WEIGHTED,10,3,MEDLEY,WEEKLY,SEASON]
const TITLES = ["Подтягивания","Передний вис","Жим лёжа","Отжимания","Брусья","Вис на время","Высокая планка","Подтягивания с весом","Передний вис в группировке","Уголок","Многоборье","Еженедельный кубок","Сезонный чемпионат"]
const MEDLEY_LEGS = [0,5,9]
const CUP_LEGS = [0,5,1]
const WEEK_SECONDS = 7.0 * 24.0 * 60.0 # one in-game hour = 60 active seconds
const SEASON_WEEKS = 4
const COUNTDOWN = 3.0
const PLANK_WEIGHTS = [0.18,0.38,0.40,0.0,0.22,1.0]
const LIMIT_SECONDS = 150.0

static func title(mode: int) -> String:
	var i := MODES.find(mode)
	return TITLES[i] if i >= 0 else "Спортивный старт"

static func exercise(mode: int, leg: int = 0) -> int:
	if mode in [PLANK, WEIGHTED]: return 1 if mode == PLANK else 0
	if mode == MEDLEY: return MEDLEY_LEGS[clampi(leg,0,2)]
	if mode in [WEEKLY, SEASON]: return CUP_LEGS[clampi(leg,0,2)]
	return mode

static func timed(mode: int, ex: int) -> bool:
	return mode == PLANK or ex == 9 or ex in Balance.STATICS

static func score(mode: int, ex: int, reps: int, hold: float) -> float:
	return floorf(clampf(hold,0.0,LIMIT_SECONDS)*10.0+0.00001)/10.0 if timed(mode,ex) else float(clampi(reps,0,400))

static func format_score(mode: int, ex: int, value: float) -> String:
	return "%.1f с" % value if timed(mode,ex) else "%d повт." % int(value)

static func legal(mode: int, kg: float) -> bool:
	if mode not in MODES or not is_finite(kg): return false
	if mode in [WEIGHTED,6]:
		return kg >= (2.5 if mode == WEIGHTED else 20.0) and kg <= (80.0 if mode == WEIGHTED else 300.0) and is_equal_approx(kg/2.5,roundf(kg/2.5))
	return is_zero_approx(kg)

static func rules(mode: int) -> String:
	match mode:
		PLANK: return "На мате зажми пробел: упор на прямых руках. Отпускание или потеря линии тела завершает время. Точность 0,1 с."
		MEDLEY: return "Три отдельных подхода: подтягивания, брусья, вис. За победу в виде 1 очко, за ничью ½; повторения не складываются с секундами."
		WEEKLY, SEASON: return "Сетка-лестница четырёх спортсменов. Три раунда: турник, брусья и отжимания. Для прохода обойди соперника; при равенстве проходит старший посев."
		WEIGHTED: return "Одинаковый дополнительный груз, прямой хват. Полный подъём и контролируемое возвращение. Незавершённое повторение не засчитывается."
		9,4,3,10: return "Один непрерывный зачётный вис или статический элемент, без повторного старта. Сравниваем время с точностью 0,1 с."
		_: return "Один подход, одинаковые условия. Считаются только полные чистые повторения. Ничья остаётся ничьей."

static func location(duel: Dictionary) -> Vector3:
	var floor_pos: Variant = duel.get("mat", [])
	if floor_pos is Array and floor_pos.size() == 3: return Vector3(floor_pos[0], floor_pos[1], floor_pos[2])
	return Layout.center(int(duel.get("station",-1)))

static func count_points(rounds: Array, player: bool) -> float:
	var result := 0.0
	for r: Dictionary in rounds:
		var margin := float(r.player)-float(r.npc)
		result += 0.5 if is_zero_approx(margin) else float(margin>0.0 if player else margin<0.0)
	return result

static func week(clock: float) -> int: return 1+floori(maxf(0.0,clock)/WEEK_SECONDS)
static func season(clock: float) -> int: return 1+floori(float(week(clock)-1)/SEASON_WEEKS)
