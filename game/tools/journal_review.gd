extends SceneTree
const Book=preload("res://record_book.gd")
const HUD=preload("res://combat_hud.gd")
const Fighter=preload("res://combat_fighter.gd")
var output: String
var book: Book
func _initialize() -> void:
	call_deferred("_run")
func shot(name: String) -> void:
	if book.modulate.a<0.999:
		await create_timer(0.18).timeout
	for i in range(3):
		await process_frame
		await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image()
	if img==null or img.is_empty() or img.save_png(output.path_join(name+".png"))!=OK:
		push_error("Cannot capture "+name)
		quit(1)
func _run() -> void:
	output=ProjectSettings.globalize_path("user://journal-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	root.min_size=Vector2i.ZERO
	book=Book.new()
	root.add_child(book)
	var records: Dictionary={"0:0:0":12.0,"0:20:1":6.0,"0:0:2":15.0,"1:0":30.0,"5:0":18.0,"6:120":8.0,"6:160":5.0,"6:180":1.0,"9:0":30.0,"3:0":12.0,"4:0":4.0,"2:0":2.0}
	var events: Array=[[1200,0,0,0,12],[2000,6,80,0,5],[3500,4,0,0,4]]
	var advanced: Dictionary={"6":{"sets":32,"quality":0.96,"reps":170,"volume":8200.0,"relative":1.4,"fastest":0.81,"fastest_kg":60.0}}
	var samples: Array=[]
	for i in range(10):
		var sample: Array=[]
		sample.resize(16+Book.Balance.EXERCISE_COUNT)
		sample.fill(0.0)
		sample[0]=float(i)*400.0
		sample[1]=50.0+1.6*float(i)
		samples.append(sample)
	var people: Array=[{"name":"Ты","records":records},{"name":"Макс","records":{"0:0:0":18.0}},{"name":"Илья","records":{"0:0:0":9.0}}]
	var sample_fight: Dictionary={
		"rating":1184,"peak":1220,"wins":12,"losses":5,"draws":2,"streak":3,"best_streak":5,"cups":1,"finals":2,
		"skills":[68.0,52.0,74.0],
		"career_stats":{
			"bouts":28.0,"wins":18.0,"losses":8.0,"draws":2.0,
			"damage":1940.0,"received":1210.0,"attempts":420.0,"clean":276.0,
			"blocks":84.0,"attempts_against":350.0,"spent":8400.0,
			"knockdowns":22.0,"knockdowns_received":12.0,"ko_wins":9.0,"ko_losses":4.0,
			"seconds":1800.0,"dodges":63.0,"ground_hits":17.0
		},
		"history":[
			{"time":"2026-12-09T08:00:00","name":"Макс","mode":"ranked","outcome":"win","method":"ko","delta":16,"hits":9,"against":3,"seconds":48,"details":{"damage":78.0,"knockdowns":2.0}},
			{"time":"2026-12-08T19:30:00","name":"Илья","mode":"cup","outcome":"win","method":"points","delta":12,"hits":12,"against":7,"seconds":90,"details":{"damage":96.0,"knockdowns":1.0}},
			{"time":"2026-12-08T18:00:00","name":"Сергей","mode":"practice","outcome":"loss","method":"ko","delta":0,"hits":4,"against":11,"seconds":63,"details":{"damage":44.0,"knockdowns":0.0}}
		]
	}
	var profile: Dictionary={
		"mass":64.4,"training":3600.0,"height":182,
		"strength":[55,62,58,49,53,60],"endurance":[68,72,65,58,64,70],"fatigue":[8,12,5,4,7,9],
		"grip":61.0,"grip_endurance":67.0,"grip_fatigue":8.0,"power":72.0,"power_fatigue":11.0,
		"mastery":[100.0,92.0,84.0,76.0,68.0,61.0,54.0,47.0,40.0,33.0,26.0,19.0,12.0,8.0,5.0,2.0,0.0,0.0,0.0,0.0,0.0,0.0],
		"fight":sample_fight
	}
	book.open_book(records,advanced,people,samples,events,profile)
	for page in range(Book.TAB_NAMES.size()):
		book.select_page(page)
		await shot("page_%d"%page)
	book.open_exercise(6)
	await shot("bench_detail")
	book.select_page(Book.ACHIEVEMENTS)
	book.change_status(1)
	await shot("completed")
	book.select_page(Book.HISTORY)
	book.history_metric.select(1)
	book.rebuild_loads()
	await shot("history_chart")
	root.size=Vector2i(1024,768)
	book.select_page(Book.OVERVIEW)
	await shot("compact")
	book.open_book({}, {}, [], [], [])
	await shot("empty")
	book.hide()
	var hud=HUD.new()
	root.add_child(hud)
	await process_frame
	var player=Fighter.new()
	var enemy=Fighter.new()
	player.configure({})
	enemy.configure({})
	player.health=78.0
	player.stamina=62.0
	player.balance=0.82
	player.clean_hits=6
	player.attacks_started=9
	player.blocks=3
	player.knockdowns=1
	player.dodges_started=4
	enemy.health=54.0
	enemy.stamina=49.0
	enemy.balance=0.64
	enemy.attacks_started=10
	enemy.knockdowns=2
	hud.set_mode("ranked","","Претендент")
	hud.render(player,enemy,"Макс","Контратака · точные удары","",42.0,"Давление")
	hud.show()
	hud.live_stats.hide()
	await shot("combat_before")
	hud.live_stats.show()
	await shot("combat_after")
	print("Journal and combat HUD render complete")
	quit(0)
