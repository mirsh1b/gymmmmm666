extends RefCounted
## Dimensioned gameplay quantities. These are authored athlete archetypes, not medical estimates.
## Save/wire sources of truth stay growth[6], physique.{fat,groups,tone}, height and transient pump.
const Balance = preload("res://training_balance.gd")
const Physique = preload("res://anatomical_physique.gd")
const Genetics = preload("res://genetics.gd")
const REFERENCE_FAT := 14.0
const LANDMARK_KG := [50.0, 60.0, 70.0, 75.0, 85.0, 100.0, 130.0]
const LANDMARK_BUILD := [0.06, 0.21, 0.38, 0.50, 0.67, 0.84, 1.0]
# Both 75 kg entries deliberately use the same weight AND height.
const PREVIEW_KG := [50, 60, 70, 75, 75, 85, 100, 115, 130]
const PREVIEW_FAT := [14.0, 14.0, 14.0, 11.5, 23.0, 14.0, 14.0, 14.0, 14.0]

static func finite_in(raw: Variant, fallback: float, lo: float, hi: float) -> float:
	if not (raw is int or raw is float) or not is_finite(float(raw)):
		return fallback
	return clampf(float(raw), lo, hi)

static func build_curve(equivalent_kg: float) -> float:
	# Continuous value and first derivative at every artistic reference.
	for i in range(1, LANDMARK_KG.size()):
		if equivalent_kg <= LANDMARK_KG[i]:
			return lerpf(LANDMARK_BUILD[i-1], LANDMARK_BUILD[i], smoothstep(LANDMARK_KG[i-1], LANDMARK_KG[i], equivalent_kg))
	return LANDMARK_BUILD.back()

static func frame_mass(total:float,lean:float,height_cm:int)->float:
	return minf(lean*.80,23.8*pow(Genetics.body_scale(height_cm),1.8)+.20*(total-50.0))

static func describe(height_cm: int, growth: Array, physique: Dictionary, pump: float = 0.0, conditioning: float = 0.5, career: bool = false) -> Dictionary:
	var safe_growth := []
	for i in range(6):
		safe_growth.append(finite_in(growth[i], 0.0, 0.0, Balance.MAX_GROWTH) if i < growth.size() else 0.0)
	var total := Balance.body_mass(safe_growth)
	var fat_pct := finite_in(physique.get("fat"), REFERENCE_FAT, 9.0, 28.0)
	var reference_kg:=total
	if career:total=preload("res://training_effort.gd").career_mass(reference_kg,fat_pct)
	var adipose := total * fat_pct * 0.01
	var lean := total - adipose
	var stature := Genetics.body_scale(height_cm)
	# Non-muscular lean tissue includes the frame and organs. It is not counted twice.
	var frame := frame_mass(reference_kg,lean,height_cm)
	var muscle := lean - frame
	var normalized := lean / ((1.0 - REFERENCE_FAT * 0.01) * stature * stature)
	var build := build_curve(normalized)
	var soft := smoothstep(9.0, 28.0, fat_pct)
	# Return the eight regional scores in the same order used by progression, not
	# sixteen equally weighted mesh slots (that would count leg muscles four times).
	var regions := Physique.region_values(Physique.clean(physique,safe_growth))
	var regional := 0.0
	for v in regions:
		regional += float(v)/(float(regions.size())*Balance.MAX_GROWTH)
	var relative_pump := finite_in(pump, 0.0, 0.0, 1.0)
	var detail := clampf((0.08 + 0.69 * build + 0.23 * regional) * (1.0 - 0.79 * soft), 0.0, 1.0)
	var veins := clampf((0.03 + 0.60 * build + 0.19 * regional + 0.18 * relative_pump) * (1.0 - 0.85 * soft), 0.0, 1.0)
	return {"total_kg":total, "muscle_kg":muscle, "fat_kg":adipose, "other_kg":frame, "fat_percent":fat_pct,
		"regions":regions, "normalized_mass":normalized, "muscularity":build, "softness":soft, "definition":detail,
		"vascularity":veins, "pump":relative_pump, "fitness":clampf(0.55*finite_in(conditioning,0.5,0.0,1.0)+0.30*build+0.15*regional,0.0,1.0)}

static func conditioning(strength: Array, endurance: Array) -> float:
	if strength.size()!=6 or endurance.size()!=6:
		return 0.0
	var progress := 0.0
	for i in range(6):
		var s := maxf(0.0, finite_in(strength[i], 0.0, 0.0, 1000000.0)-float(Balance.BASE_STRENGTH[i]))
		var e := maxf(0.0, finite_in(endurance[i], 0.0, 0.0, 1000000.0)-float(Balance.BASE_ENDURANCE[i]))
		progress += 0.5*s+0.5*e
	return 1.0-exp(-progress/(6.0*50.0))

static func adapted_fat(current: float, paid_dose: float, reserve: float) -> float:
	# Only paid clean movement changes the durable split. At a fixed energy level,
	# one dose or many smaller ones have identical results. No passive dieting timer.
	var before := finite_in(current, REFERENCE_FAT, 9.0, 28.0)
	var dose := finite_in(paid_dose, 0.0, 0.0, 1000000.0)
	var target := lerpf(11.0, 21.0, smoothstep(0.12, 0.92, finite_in(reserve, 0.40, 0.0, 1.0)))
	return lerpf(before, target, 1.0-exp(-dose/1400.0))

static func preview_growth(stage: int) -> float:
	return (float(PREVIEW_KG[clampi(stage,0,PREVIEW_KG.size()-1)])-50.0)/50.0

## Deliberately separate an authored balanced athlete from migrating a legacy save.
## Legacy growth[5] conflates core/legs, so Physique.channels() gives unrecorded legs
## only 62% of that channel. There is NO missing leg history for these known reference
## bodies. Give all sixteen compartments the same starting development. Actual squat,
## calf and pull training still change real groups independently; this never edits them.
static func preview_profile(stage:int,tone:int,height_cm:int)->Dictionary:
	var index:=clampi(stage,0,PREVIEW_KG.size()-1)
	var kg:=float(PREVIEW_KG[index])
	var fat:=float(PREVIEW_FAT[index])
	var lean:=kg*(1.0-fat*.01)
	var ref_lean:=kg*(1.0-REFERENCE_FAT*.01)
	# Compare muscle to muscle, not all lean tissue: fixed skeleton/organs do not
	# grow when replacing fat at equal total mass. Stature already scales the rig,
	# so it enters this budget but is not applied a second time to the geometry.
	var ratio:float=(lean-frame_mass(kg,lean,height_cm))/(ref_lean-frame_mass(kg,ref_lean,height_cm))
	var amount:=clampf(preview_growth(index)*ratio,0.0,Balance.MAX_GROWTH)
	var explicit:Array=[]
	explicit.resize(16)
	explicit.fill(amount)
	return {"tone":clampi(tone,0,7),"fat":fat,"groups":explicit}

static func preview_name(stage: int) -> String:
	if stage==0:return "50 кг · худощавое телосложение"
	if stage==1:return "60 кг · начинающий атлет"
	if stage==2:return "70 кг · спортивное телосложение"
	if stage==3:return "75 кг · выраженный рельеф"
	if stage==4:return "75 кг · мягкий силуэт"
	if stage==5:return "85 кг · развитая мускулатура"
	if stage==6:return "100 кг · массивный атлет"
	return "%d кг" % PREVIEW_KG[clampi(stage,0,PREVIEW_KG.size()-1)]
