extends RefCounted
## Personal, durable career milestones; never currencies or state of the shared world.
## Transient set/duel snapshots cannot authorize a reward by opening a menu.
const Progress=preload("res://progression.gd")
const IDS:=["pull10","pb","mentor","together","prep","rival","muscle_up","district"]
const DEFS:={
	"pull10":["Первые десять","Сделай 10 чистых подтягиваний с собственным весом за один подход.",10,35],
	"pb":["Сильнее, чем вчера","Улучши уже установленный личный рекорд для того же упражнения, веса и хвата. Первый результат — отправная точка.",1,35],
	"mentor":["Наставник","Покажи новичку упражнение: установи рекорд рядом с ним, затем останься рядом, пока этот же новичок успешно повторит упражнение.",1,55],
	"together":["Тренировка вдвоём","Договорись со спортсменом о совместном подходе. У обоих должен быть положительный засчитанный результат.",1,45],
	"prep":["На старт","Сделай по одному чистому подходу в подтягиваниях и жиме лёжа и ещё один в любой из этих двух дисциплин. Затем выступи на официальном старте с ненулевым результатом.",4,65],
	"rival":["Сильный соперник","На старте категории «Сильнейшие» опереди участника, который сам завершил попытку и набрал очки. Также подойдёт подтверждённая победа в финале официального кубка.",1,90],
	"muscle_up":["Над перекладиной","Выполни первый чистый строгий выход силой без дополнительного веса. Выход с раскачкой не считается.",1,60],
	"district":["Лучший спортсмен района","Стань единоличным победителем обоих районных зачётов категории «Сильнейшие»: воркаут и зал. Все соперники должны закончить попытки.",2,180],
}
const SOCIAL:={"mentor":"mentored_rookie","together":"shared_workout"}
var receipts:Dictionary={}
var best_pull:=0
var prep_count:=0
var prep_kinds:=0
var district_wins:=0
var prepared_entry:=""
var counter_scope:=""
var baselines:Dictionary={}
var notices:Array=[]
var dirty:=false

static func n(v:Variant,hi:int)->int:
	if not (v is int or v is float) or not is_finite(float(v)):return 0
	return clampi(int(v),0,hi)

func snapshot()->Dictionary:
	return {"version":1,"receipts":receipts.duplicate(),"best_pull":best_pull,"prep_count":prep_count,"prep_kinds":prep_kinds,"district_wins":district_wins,"prepared_entry":prepared_entry,"scope":counter_scope,"baselines":baselines.duplicate()}

func restore(raw:Variant,records:Dictionary,wallet)->void:
	receipts.clear();baselines.clear();counter_scope="";prepared_entry="";prep_count=0;prep_kinds=0;district_wins=0;notices.clear();dirty=false
	best_pull=n(Progress.best(records,0,0.),10)
	if raw is Dictionary and raw.get("version")==1:
		var saved:Variant=raw.get("receipts",{})
		if saved is Dictionary:
			for id in IDS:
				if saved.has(id) and (saved[id] is int or saved[id] is float) and is_finite(float(saved[id])) and float(saved[id])>=0.0:
					receipts[id]=n(saved[id],int(DEFS[id][3]))
		best_pull=maxi(best_pull,n(raw.get("best_pull"),10));prep_count=n(raw.get("prep_count"),3);prep_kinds=n(raw.get("prep_kinds"),3);district_wins=n(raw.get("district_wins"),3)
		if raw.get("scope") is String:counter_scope=str(raw.scope).left(80)
		if raw.get("prepared_entry") is String:prepared_entry=str(raw.prepared_entry).left(88)
		var stored:Variant=raw.get("baselines")
		if stored is Dictionary:
			for id in SOCIAL:
				if stored.get(id) is int or stored.get(id) is float:
					if is_finite(float(stored[id])) and float(stored[id])>=0.:baselines[id]=n(stored[id],1000000000)
	else:
		# Verified old records survive; loading is never a paid gameplay event.
		if best_pull>=10:receipts.pull10=0
		if Progress.best(records,2,0.)>=1.:receipts.muscle_up=0
	# If recovering a partial/old quest row, also respect the existing wallet journal.
	for id in IDS:
		if not receipts.has(id) and wallet.paid_events.has(key(id)):receipts[id]=0

static func key(id:String)->String:return "career.sport.v1:"+id

func award(id:String,wallet)->bool:
	if not DEFS.has(id) or receipts.has(id):return false
	var def:Array=DEFS[id]
	receipts[id]=wallet.credit_once(key(id),int(def[3]),"Задание: "+str(def[0]))
	var actual:=int(receipts[id])
	notices.append(str(def[0])+(" · +%d ₽"%actual if actual>0 else ""))
	dirty=true
	return true

func set_completed(ex:int,kg:float,reps:int,hold:float,verified:float,previous:float,after:float,official:bool,wallet,static_set:bool=false)->void:
	if not is_finite(verified) or verified<=0. or (reps<=0 and hold<1.):return
	if ex==0 and is_zero_approx(kg) and reps>best_pull:
		best_pull=mini(10,reps);dirty=true
	if ex==0 and is_zero_approx(kg) and reps>=10:award("pull10",wallet)
	if ex==2 and is_zero_approx(kg) and reps>=1:award("muscle_up",wallet)
	if is_finite(previous) and is_finite(after) and previous>0. and after>previous:
		if (not static_set and reps>0) or (static_set and hold>=1. and floori(after*10.)>floori(previous*10.)):award("pb",wallet)
	if not official and not receipts.has("prep") and reps>0 and ex in [0,6]:
		var prev_kinds:=prep_kinds;var prev_count:=prep_count
		prep_kinds|=1 if ex==0 else 2;prep_count=mini(3,prep_count+1)
		dirty=dirty or prev_kinds!=prep_kinds or prev_count!=prep_count

func enrolled(event_id:int,wallet)->void:
	# Freeze preparation at registration, before receiving a lane. Training AFTER signing
	# up must not retroactively qualify once the opposing athletes finish their sets.
	prepared_entry=""
	if event_id>0 and prep_count==3 and prep_kinds==3 and not receipts.has("prep"):
		prepared_entry=str(wallet.meet_scope)+":"+str(event_id)
		dirty=true

func meet_completed(last:Dictionary,wallet)->void:
	if last.get("completed")!=true or not (last.get("standings") is Array) or last.get("discipline") not in ["Зал","Воркаут"]:return
	var player:=-1.;var opposition:=[];var ready:=true;var player_rows:=0;var seen:={}
	for row in last.standings:
		if not row is Dictionary or not(row.get("score") is float or row.get("score") is int) or not is_finite(float(row.score)) or float(row.score)<0.:return
		if row.get("player")==true:
			player_rows+=1
			if row.get("done")!=true:return
			player=float(row.score)
		else:
			if not (row.get("id") is int or row.get("id") is float):return
			var id:=int(row.id)
			if id<0 or id>=30 or seen.has(id):return
			seen[id]=true
			ready=ready and row.get("done")==true
			if row.get("done")==true:opposition.append(float(row.score))
	if player_rows!=1 or player<=0. or opposition.is_empty():return
	if last.get("id") is int or last.get("id") is float:
		if not prepared_entry.is_empty() and prepared_entry==str(wallet.meet_scope)+":"+str(int(last.id)):
			award("prep",wallet);prepared_entry=""
	if last.get("tier")!=2:return
	var beats_someone:=false;var leads_all:=true
	for score:float in opposition:
		beats_someone=beats_someone or (score>0. and player>score)
		leads_all=leads_all and player>score
	if beats_someone:award("rival",wallet)
	if ready and leads_all and beats_someone and last.get("place")==1:
		var bit:=1 if last.discipline=="Воркаут" else 2
		if district_wins&bit==0:district_wins|=bit;dirty=true
		if district_wins==3:award("district",wallet)

func social_counters(scope:String,counts:Dictionary,wallet)->void:
	# Only changes since the first valid role/world-specific authoritative sample count.
	# Missing v2 profiles return -1 while a guest waits for the full initial replica.
	if scope.is_empty():return
	if scope!=counter_scope:counter_scope=scope;baselines.clear();dirty=true
	for id in SOCIAL:
		if receipts.has(id):continue
		var value:Variant=counts.get(id,-1)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.:continue
		var total:=n(value,1000000000)
		if not baselines.has(id) or total<int(baselines[id]):baselines[id]=total;dirty=true;continue
		if total>int(baselines[id]):award(id,wallet)

func rows(mentor_available:bool=true)->Array:
	var out:=[]
	for id in IDS:
		var def:Array=DEFS[id];var done:=receipts.has(id);var progress:=int(def[2]) if done else 0;var hint:=""
		if not done:
			match id:
				"mentor":
					if not mentor_available:hint="В этой версии мира подтверждение обучения новичка ещё недоступно."
				"pull10":progress=best_pull
				"prep":
					progress=mini(prep_count,2) if prep_kinds!=3 else prep_count
					hint="Подходы: %d / 3 · подтягивания: %s · жим: %s"%[prep_count,"да" if prep_kinds&1 else "нет","да" if prep_kinds&2 else "нет"]
				"district":
					progress=int(bool(district_wins&1))+int(bool(district_wins&2))
					hint="Воркаут: %s · зал: %s"%["победа" if district_wins&1 else "нет","победа" if district_wins&2 else "нет"]
		out.append({"id":id,"title":def[0],"condition":def[1],"target":def[2],"reward":def[3],"done":done,"paid":int(receipts.get(id,0)),"progress":progress,"hint":hint})
	return out

## Optional official-cup verdict. Called only AFTER ContestCareer records the final.
## It never replaces either of the two district disciplines.
func cup_completed(duel:Dictionary,wallet)->void:
	if duel.get("phase")!="done" or duel.get("confirmed")!=true or duel.get("more")!=false or duel.get("mode") not in [103,104]:return
	if not duel.get("rounds") is Array or duel.rounds.size()!=3:return
	var foes:={}
	for round_row in duel.rounds:
		if not round_row is Dictionary:return
		var rid:Variant=round_row.get("id")
		var mine:Variant=round_row.get("player");var rival:Variant=round_row.get("npc")
		if not (rid is int or rid is float) or not is_finite(float(rid)) or int(rid)!=rid or rid<0 or rid>=30 or foes.has(int(rid)):return
		if not (mine is int or mine is float) or not (rival is int or rival is float) or not is_finite(float(mine)) or not is_finite(float(rival)) or mine<=rival or rival<0.:return
		foes[int(rid)]=true
	var p:Variant=duel.get("player_score");var o:Variant=duel.get("npc_score")
	if not (p is int or p is float) or not (o is int or o is float):return
	if p==duel.rounds[-1].player and o==duel.rounds[-1].npc and float(o)>0.:award("rival",wallet)
