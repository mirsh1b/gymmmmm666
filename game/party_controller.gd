extends Control
# One authority simulates the match; other clients render the same arena
# frames. The server owns membership, ring leases and input authentication.
const Battle=preload("res://gang_battle.gd")
const Wire=preload("res://arena_wire.gd")
const Gangs=preload("res://gang_system.gd")
const Origins=preload("res://npc_origins.gd")
const F=preload("res://combat_fighter.gd")
const MODES=["1v2","2v2","2v3","3v3","3v4","4v4","4v5","5v5"]
var game: Node
var menu: PanelContainer
var mode_select: OptionButton
var status_label: Label
var invite_button: Button
var accept_button: Button
var decline_button: Button
var ready_button: Button
var start_button: Button
var leave_button: Button
var launcher: Button
var notice: Label
var board: PanelContainer
var board_text: Label
var match_slot: int=-1
var token: String=""
var match_data: Dictionary={}
var battle: Battle
var return_position:=Vector3.ZERO
var return_yaw:=0.0
var seq:=0
var frame_seq:=0
var input_clock:=0.0
var send_clock:=0.0
var sim_accumulator:=0.0
var requested_attack:=0
var requested_target:=0
var last_hits:=0
var last_result: String=""
var last_winner: int=-2
var result_published:=false
var cached_frame:Array=[]
var cached_status:Array=[]
var status_clock:=0.0
var last_party_revision: int=-2
var local_serial:=0
var exit_pending:=false
var exit_clock:=0.0

func make_button(parent:Node,value:String,callback:Callable)->Button:
	var item:=Button.new()
	item.text=value
	item.custom_minimum_size.y=36
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

func make_label(parent:Node,value:String,points:int=16)->Label:
	var item:=Label.new()
	item.text=value
	item.add_theme_font_size_override("font_size",points)
	item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item

func setup(owner:Node)->void:
	game=owner
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	launcher=make_button(self,"Пати / бои [P]",open_menu)
	launcher.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	launcher.offset_left=-200
	launcher.offset_right=-16
	launcher.offset_top=85
	launcher.offset_bottom=121
	menu=PanelContainer.new()
	add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.offset_left=-245
	menu.offset_right=245
	menu.offset_top=-240
	menu.offset_bottom=240
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",8)
	menu.add_child(col)
	make_label(col,"КОМАНДНЫЕ БОИ",26)
	status_label=make_label(col,"",15)
	mode_select=OptionButton.new()
	for mode in MODES:
		mode_select.add_item(mode.replace("v"," × "))
	mode_select.select(1)
	mode_select.item_selected.connect(select_mode)
	col.add_child(mode_select)
	invite_button=make_button(col,"Пригласить друга",func(): command("invite"))
	var row:=HBoxContainer.new()
	col.add_child(row)
	accept_button=make_button(row,"Принять",func(): command("accept"))
	decline_button=make_button(row,"Отклонить",func(): command("decline"))
	ready_button=make_button(col,"Готов",toggle_ready)
	start_button=make_button(col,"Начать бой",start_selected)
	leave_button=make_button(col,"Покинуть пати",func(): command("leave"))
	make_label(col,"Тренировочные бои · до 10 бойцов · пати: 2 игрока + NPC",13)
	notice=make_label(col,"",13)
	make_button(col,"Закрыть [P / Esc]",close_menu)
	menu.hide()
	board=PanelContainer.new()
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	board.offset_left=-390
	board.offset_right=390
	board.offset_top=14
	board.offset_bottom=158
	var info:=VBoxContainer.new()
	board.add_child(info)
	board_text=make_label(info,"",14)
	board_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var hints:=make_label(info,"WASD — движение · ЛКМ / Q — удар · Shift — блок · Space — уклонение · Tab — фиксация цели до нокаута · B / Esc — выход",12)
	hints.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	board.hide()
	refresh_menu()

func online()->bool:
	return is_instance_valid(game.online_connection)

func net_ready()->bool:
	return online() and game.online_connection.ready_online and game.online_connection.party_supported

func role()->String:
	return str(game.online_connection.role) if online() else "local"

func state()->Dictionary:
	return game.online_connection.party_state if net_ready() else {}

func menu_visible()->bool:
	return is_instance_valid(menu) and menu.visible

func in_bout()->bool:
	return match_slot>=0

func available()->bool:
	return game.session_ready and not game.returning_to_menu and not game.mounted and not game.combat.active and game.watch_id<0 and game.death_time<=0.0 and game.slip_time<=0.0 and not game.npc_crowd.duel_active() and not game.wardrobe_open and game.arena.pending.is_empty()

func open_menu()->void:
	if not available() or game.modal_ui_open():
		return
	menu.show()
	notice.text=last_result
	refresh_menu()
	game.sync_hud_visibility()

func close_menu()->void:
	if not menu_visible():
		return
	# Closing the lobby retracts readiness so a player cannot be silently
	# pulled from another activity into a match.
	if role() in state().get("ready",[]):
		command("ready",{"value":false})
	menu.hide()
	game.sync_menu_keys()
	game.sync_hud_visibility()

func command(action:String,extra:Dictionary={})->void:
	if not net_ready():
		notice.text="Обнови сервер и подключись к другу."
		return
	var packet:Dictionary={"type":"party_command","action":action}
	packet.merge(extra,true)
	if game.online_connection.send(packet)!=OK:
		notice.text="Команда не отправлена. Проверь соединение."

func select_mode(index:int)->void:
	if state().get("leader","")==role() and state().get("members",[]).size()==2:
		command("mode",{"mode":MODES[index]})
	refresh_menu()

func toggle_ready()->void:
	command("ready",{"value":role() not in state().get("ready",[])})

func refresh_menu()->void:
	var p:Dictionary=state()
	var members:Array=p.get("members",[])
	var leader:String=str(p.get("leader",""))
	var incoming:bool=p.get("invite","")==role()
	var member:bool=role() in members
	var joined:bool=member and members.size()==2
	var is_leader:bool=leader==role()
	var ready:Array=p.get("ready",[])
	if joined:
		var mode_index:int=MODES.find(str(p.get("mode","2v2")))
		mode_select.select(maxi(1,mode_index))
	mode_select.set_item_disabled(0,member)
	mode_select.disabled=joined and not is_leader
	invite_button.visible=net_ready() and members.is_empty() and game.online_connection.count==2
	accept_button.visible=incoming
	decline_button.visible=incoming
	ready_button.visible=joined
	ready_button.text="Отменить готовность" if role() in ready else "Готов к бою"
	leave_button.visible=member
	start_button.disabled=incoming or (member and (not joined or not is_leader or ready.size()!=2)) or (online() and not net_ready())
	if incoming:
		status_label.text="Друг приглашает в пати."
	elif joined:
		var partner:String="guest" if role()=="host" else "host"
		var own_ready:String="готов" if role() in ready else "не готов"
		var partner_ready:String="готов" if partner in ready else "ожидает"
		var selected_mode:String=MODES[clampi(mode_select.selected,0,MODES.size()-1)]
		status_label.text="Пати: 2/2 · ты: %s · друг: %s\n%s · режим %s · до 10 бойцов"%[own_ready,partner_ready,"Ты — лидер" if is_leader else "Друг — лидер",selected_mode]
	elif member:
		status_label.text="Ожидание ответа друга…"
	elif online() and not net_ready():
		status_label.text="Для командных боёв нужен обновлённый сервер."
	else:
		status_label.text="Соло с NPC · до 10 бойцов"
	if not member and not incoming and net_ready():
		status_label.text+="\nМожно пригласить друга."

func candidates(count:int)->Array:
	var ids:Array=[]
	var roster:Array=game.combat.roster()
	if roster.size()!=30:
		return ids
	var checkpoint:Array=game.npc_crowd.agents if game.npc_crowd.authority else (game.online_connection.npc_checkpoint if online() else [])
	if checkpoint.size()!=roster.size():
		return ids
	var district:Dictionary=checkpoint[0].get("district_event",{})
	var reserved:Array=district.get("ids",[]) if str(district.get("stage","")) in ["sets","arena","cup"] else []
	var duel:Dictionary=checkpoint[0].get("duel_state",{})
	if str(duel.get("phase","")) in ["ready","player"]:
		reserved=reserved.duplicate()
		reserved.append(int(duel.get("id",-1)))
	for i in range(roster.size()):
		if i in reserved or game.arena.npc_slot(i)>=0 or i in Gangs.view(game.npc_crowd).get("ids",[]) or game.npc_crowd.talk_busy(i):
			continue
		var a:Dictionary=checkpoint[i]
		if bool(a.get("away",false)) or bool(a.get("arena_fighting",false)) or bool(a.get("gang_fighting",false)) or bool(a.get("challenge",false)) or int(a.get("station",-1))>=0 or str(a.get("phase","")) not in ["rest","social","social_walk"] or str(a.get("social_kind","")) in ["chat","chat_wait","argument","arena_prepare","invite"] or int(a.get("arena_ring",-1))>=0:
			continue
		ids.append(i)
	ids.shuffle()
	return ids.slice(0,count)

func start_selected()->void:
	if not available() or in_bout():
		return
	var mode:String=MODES[mode_select.selected]
	var sides:PackedStringArray=mode.split("v")
	if sides.size()!=2:
		notice.text="Неверный формат боя."
		return
	var west:int=int(sides[0])
	var east:int=int(sides[1])
	var members:Array=state().get("members",[])
	var human_count:int=2 if role() in members and members.size()==2 else 1
	var ids:Array=candidates(west+east-human_count)
	if ids.size()!=west+east-human_count:
		notice.text="Недостаточно свободных NPC."
		return
	if online():
		command("start",{"mode":mode,"ids":ids})
		return
	var slot:int=game.arena.free_slot()
	if slot<0:
		notice.text="Оба ринга заняты."
		return
	local_serial+=1
	var participants:Array=[-1]
	participants.append_array(ids)
	var s:Dictionary={"kind":"party","owner":game.arena.role(),"members":["local"],"participants":participants,"ids":ids,"mode":mode,"split":west,"token":game.economy.new_event_id("local-party"),"frame":[],"event":0,"pulse":0,"winner":-2,"profiles":{}}
	game.arena.slots[slot]=s
	enter_bout(slot,s)

func local_profile()->Dictionary:
	return {"role":role(),"growth":game.growth.duplicate(),"hair":game.hairstyle,"outfit":game.outfit.duplicate(),"height_cm":game.height_cm,"physique":game.physique.duplicate(true),"face_damage":game.face_damage.duplicate()}

func player_profile(member:String,s:Dictionary)->Dictionary:
	# Practice fighters use the same growth-derived stats on both clients.
	# Do not let a peer inject arbitrary strength/stamina/damage fields.
	var p:Dictionary=local_profile() if not online() else s.get("profiles",{}).get(member,{}).duplicate(true)
	p.role=member
	if online():
		var packet:Variant=p.get("physique",[])
		p.physique_packet=packet if packet is Array else []
		p.physique={}
	var growth:Array=p.get("growth",[0,0,0,0,0,0])
	p.growth=growth
	p.strength=[]
	p.endurance=[]
	for i in range(6):
		p.strength.append(30.0+float(growth[i])*38.0)
		p.endurance.append(30.0+float(growth[i])*24.0)
	p.power=32.0+float(growth[2])*30.0
	p.hair=int(p.get("hair",0))
	p.outfit=p.get("outfit",[0,0,0,0])
	return p

func enter_bout(slot:int,s:Dictionary)->void:
	if in_bout():
		return
	if not available() or (online() and not menu_visible()):
		if online():
			command("cancel_bout",{"token":str(s.get("token",""))})
		return
	match_slot=slot
	token=str(s.token)
	match_data=s.duplicate(true)
	return_position=game.athlete.position
	return_yaw=game.athlete.rotation.y
	seq=0
	frame_seq=0
	input_clock=0.10
	send_clock=0.10
	sim_accumulator=0.0
	requested_attack=0
	requested_target=0
	last_hits=0
	last_result=""
	last_winner=-2
	result_published=false
	cached_frame.clear()
	cached_status.clear()
	status_clock=0.10
	exit_pending=false
	exit_clock=0.0
	menu.hide()
	launcher.hide()
	board.show()
	game.resting=false
	game.scale_active=false
	game.preview_stage=-1
	game.net_walk_speed=0.0
	game.athlete.hide()
	if not online() or str(s.owner)==role():
		var profiles:Dictionary={}
		for member in s.members:
			profiles[-2 if str(member)=="guest" else -1]=player_profile(str(member),s)
		battle=Battle.new()
		battle.setup(game,game.combat.roster(),s.participants,Wire.CENTERS[slot],randi(),int(s.split),profiles,2.38)
	game.yard.set_camera_context(false,-1)
	game.yard.target=Wire.CENTERS[slot]+Vector3.UP*1.1
	game.sync_hud_visibility()

func handle_input(event:InputEvent)->bool:
	var press:bool=event is InputEventKey and event.pressed and not event.echo
	if in_bout():
		if press:
			match event.physical_keycode:
				KEY_B,KEY_ESCAPE:
					if not exit_pending:
						exit_pending=true
						exit_clock=0.0
						request_exit()
				KEY_Q: requested_attack=F.HEAVY
				KEY_SPACE: requested_attack=F.DODGE
				KEY_TAB: requested_target=mini(5,requested_target+1)
			return true
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				requested_attack=F.QUICK
			return true
		return false
	if menu_visible():
		if press and event.physical_keycode in [KEY_P,KEY_ESCAPE]:
			close_menu()
			return true
		# Allow Tab and UI input; game._input separately guards the menu.
		return false
	if press and event.physical_keycode==KEY_P and available() and not game.modal_ui_open():
		open_menu()
		return true
	return false

func input_packet()->Dictionary:
	seq+=1
	var focus:bool=DisplayServer.get_name()=="headless" or get_window().has_focus()
	var move:Array=[0.0,0.0]
	if focus and not exit_pending:
		move=[float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))]
	return {"type":"party_input","token":token,"seq":seq,"move":move,"guard":focus and not exit_pending and Input.is_physical_key_pressed(KEY_SHIFT),"attack":requested_attack if focus and not exit_pending else 0,"target":requested_target if focus and not exit_pending else 0}

func request_exit()->void:
	if online():
		command("cancel_bout",{"token":token})
	else:
		game.arena.release(match_slot)
		end_bout("Бой завершён.")

func end_bout(result:String)->void:
	var finished_token: String=token
	var won: bool=result.begins_with("Победа команды!") or last_winner==0 or (battle!=null and battle.winner==0)
	if won and not finished_token.is_empty():
		var cash: int=game.economy.credit_once("party:"+finished_token,35,"Победа в кооперативе")
		var contract_cash: int=game.economy.advance_contract("coop",game.total_training)
		if cash+contract_cash>0:
			result+=" · +%d ₽" % (cash+contract_cash)
			game.save_game()
	if battle!=null:
		battle.dispose()
		battle=null
	match_slot=-1
	token=""
	match_data.clear()
	board.hide()
	game.athlete.position=return_position
	game.walk_pos=return_position
	game.athlete.rotation.y=return_yaw
	game.athlete.show()
	game.athlete.walk(0.0,0.0,game.growth)
	game.yard.target=return_position+Vector3.UP*1.14
	last_result=result
	game.toast=result
	game.toast_time=4.0
	game.sync_menu_keys()
	game.sync_hud_visibility()

func publish()->void:
	if battle==null:
		return
	var frame:Array=battle.frame()
	var status:Array=battle.status_frame()
	cached_frame=frame
	cached_status=status
	var s:Dictionary=game.arena.slots[match_slot]
	s.frame=frame
	s.status=status
	s.winner=battle.winner
	s.elapsed=battle.clock
	var event:int=1 if battle.hits>last_hits else 0
	if battle.winner!=-2 and not result_published:
		event=3
		last_winner=battle.winner
		last_result=result_text(battle.winner)
	last_hits=battle.hits
	if online():
		frame_seq+=1
		var sent:Error=game.online_connection.send({"type":"arena_frame","slot":match_slot,"token":token,"seq":frame_seq,"winner":battle.winner,"elapsed":battle.clock,"frame":frame,"status":status,"event":event})
		if sent==OK and event==3:
			result_published=true
	elif event>0:
		s.event=event
		s.pulse=int(s.get("pulse",0))+1
		result_published=result_published or event==3

func result_text(winner:int)->String:
	return "Победа команды!" if winner==0 else ("Поражение команды." if winner==1 else ("Ничья." if winner==-1 else "Бой прерван."))

func fighter_name(id:int)->String:
	var own:int=-2 if role()=="guest" else -1
	if id==own:
		return "Ты"
	if id<0:
		return "Друг"
	if id<game.combat.roster().size():
		return Origins.display_name(game.combat.roster()[id],id)
	return "Боец"

func render_status(s:Dictionary)->void:
	var frame:Array=s.get("frame",[])
	var status:Array=s.get("status",[])
	if battle!=null:
		# Local authority uses its live targets, never a delayed echo.
		frame=cached_frame
		status=cached_status
	var parts:Array=["",""]
	var own_index:int=-1
	var own:int=-2 if role()=="guest" else -1
	var split:int=int(s.get("split",1))
	for i in range(frame.size()):
		var f:Array=frame[i]
		var id:int=int(f[0])
		var label_text:String=fighter_name(id)
		var team:int=0 if i<split else 1
		var condition:String="%d%%"%roundi(float(f[4])*100.0)
		if status.size()==frame.size():
			match int(status[i][2]):
				F.KO: condition="КО"
				F.DOWN: condition="Нокдаун"
				F.GETUP: condition="Встаёт"
		parts[team]+="%s · %s  "%[label_text,condition]
		if id==own:
			own_index=i
			var position:=Vector3(float(f[1]),0,float(f[2]))
			if battle==null:
				var proxy_key:String="%d:%d:%s"%[match_slot,i,token]
				if game.arena.proxies.has(proxy_key):
					position=game.arena.proxies[proxy_key].position
			if battle==null:
				game.athlete.position=position
				game.athlete.rotation.y=float(f[3])
				game.yard.target=position+Vector3.UP*1.15
	var winner:int=battle.winner if battle!=null else int(s.get("winner",-2))
	var elapsed:float=battle.clock if battle!=null else float(s.get("elapsed",0.0))
	var line:String=result_text(winner) if winner!=-2 else "%s · %d с"%[str(s.get("mode","")).replace("v"," × "),ceili(maxf(0.0,Battle.LIMIT-elapsed))]
	board_text.text=line+"\nСВОИ: "+str(parts[0])+"\nСОПЕРНИКИ: "+str(parts[1])
	if own_index>=0 and status.size()==frame.size() and winner==-2:
		var target:int=int(status[own_index][1])
		var target_name:String="—"
		if target>=0 and target<frame.size():
			var target_id:int=int(frame[target][0])
			target_name=fighter_name(target_id)
		board_text.text+="\nВыносливость %d%% · Цель: %s"%[roundi(float(status[own_index][0])*100.0),target_name]
	if winner!=-2:
		last_winner=winner
		last_result=result_text(winner)
	if exit_pending:
		board_text.text+="\nВыход из боя…"

func tick(dt:float)->void:
	if not in_bout():
		launcher.visible=available() and not game.modal_ui_open()
		if net_ready():
			var p:Dictionary=state()
			if int(p.get("revision",-1))!=last_party_revision:
				last_party_revision=int(p.get("revision",-1))
				refresh_menu()
				if p.get("invite","")==role():
					game.toast="Приглашение в пати [P]"
					game.toast_time=6.0
			if not game.online_connection.party_error.is_empty():
				notice.text=game.online_connection.party_error
				game.toast=notice.text
				game.toast_time=4.0
				game.online_connection.party_error=""
			for i in range(2):
				var s:Dictionary=game.arena.slots[i]
				if s.get("kind","")=="party" and role() in s.get("members",[]):
					enter_bout(i,s)
					break
		if menu_visible():
			refresh_menu()
		return
	if online() and not net_ready():
		end_bout("Связь потеряна. Бой отменён.")
		return
	var s:Dictionary=game.arena.slots[match_slot]
	if str(s.get("token",""))!=token:
		end_bout(last_result if not last_result.is_empty() else "Командный бой завершён.")
		return
	if exit_pending:
		exit_clock+=dt
		if exit_clock>=2.0 and online():
			exit_clock=0.0
			command("cancel_bout",{"token":token})
	input_clock+=dt
	if input_clock>=0.05:
		input_clock=0.0
		var packet:=input_packet()
		if battle!=null:
			battle.accept_input(role(),packet)
			requested_attack=0
			requested_target=0
		elif online() and game.online_connection.send(packet)==OK:
			requested_attack=0
			requested_target=0
	if battle!=null:
		if online():
			for packet in game.online_connection.party_inputs:
				if str(packet.get("token",""))==token:
					battle.accept_input(str(packet.get("role","")),packet)
			game.online_connection.party_inputs.clear()
		sim_accumulator+=minf(dt,0.12)
		while sim_accumulator>=1.0/60.0:
			sim_accumulator-=1.0/60.0
			battle.step(1.0/60.0)
		send_clock+=dt
		if send_clock>=0.08:
			send_clock=0.0
			publish()
		if battle.finished:
			game.arena.release(match_slot)
			end_bout(last_result)
			return
	# Camera follows the live body or interpolated remote proxy; the compact
	# text HUD is rebuilt at snapshot frequency rather than every frame.
	if battle!=null:
		var own_id:int=-2 if role()=="guest" else -1
		var own_index:int=battle.ids.find(own_id)
		if own_index>=0:
			game.athlete.position=battle.actors[own_index].position
			game.athlete.rotation.y=battle.actors[own_index].rotation.y
			game.yard.target=game.athlete.position+Vector3.UP*1.15
	else:
		var own_id:int=-2 if role()=="guest" else -1
		var own_index:int=match_data.get("participants",[]).find(own_id)
		var proxy_key:String="%d:%d:%s"%[match_slot,own_index,token]
		if game.arena.proxies.has(proxy_key):
			game.athlete.position=game.arena.proxies[proxy_key].position
			game.athlete.rotation.y=game.arena.proxies[proxy_key].rotation.y
			game.yard.target=game.athlete.position+Vector3.UP*1.15
	status_clock+=dt
	if status_clock>=0.08:
		status_clock=0.0
		render_status(game.arena.slots[match_slot])

func shutdown()->void:
	if in_bout():
		request_exit()
		if in_bout():
			end_bout("Бой прерван.")
		if online():
			command("leave")
	elif role() in state().get("members",[]) or state().get("invite","")==role():
		command("leave")
