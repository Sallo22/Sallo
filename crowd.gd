extends Node
const Person = preload("res://people.gd")
const Form = preload("res://surface.gd")
const LINES = [
	["Осторожно, я с чемоданом!", "Сегодня тут не протолкнуться.", "Мне до Речной. А вам?", "У окна есть свободные места.", "Дождь обещали после шести.", "Слышишь? Стрела идёт.", "Сейчас бы кофе.", "Вот и мой поезд."],
	["Билеты для проверки, пожалуйста.", "Следующая станция — Речная."],
	["Проходите по одному.", "В зале работает касса."],
	["Добрый вечер. Вам помочь?", "Пункт полиции рядом с табло."],
	["Билет на одну поездку стоит сорок рублей.", "Добрый вечер. До какой станции?"],
	["Хочешь вести? Бери игровой пульт.", "Скорость можно менять на пульте."]
]
const NAMES = ["Дима","Женя","Лера","Максим","Марина","Миша","Олег","Антон","Никита","Катя","Илья","Вика","Денис","Тимур","Саша"]
var game
var target: Person
var nearby := []
var words := Label.new()
var subtitle_end := 0.0
var next_talk := 2.8
var voice_ids := PackedStringArray()
var voice_on := true
var arms: Array[Node3D] = []
var punch_time := -1.0
var sequence := 0
var active := false
var previous := -2.0
var hit_applied := false
var hearts := 100
var hurt := 0.0
var fatigue := 0.0
var queued := false
var reset_time := 0.0
var vignette := ColorRect.new()
var director := 0
var mark := Label.new()
var cooldown := 0.0

func setup(session):
	game = session
	game.ui.add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.color = Color(0.65,0.12,0.06,0.0)
	for item in [words,mark]:
		game.ui.add_child(item)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_theme_font_size_override("font_size",16)
		item.add_theme_constant_override("outline_size",6)
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.hide()
	if OS.has_feature("ios") and DisplayServer.get_name()!="headless":
		voice_ids = DisplayServer.tts_get_voices_for_language("ru")
	for s in [-1,1]:
		var form := Form.new()
		form.shape(Vector3.ZERO,[[-0.91,0.113,0.111],[-0.48,0.084,0.093],[-0.26,0.091,0.086],[-0.12,0.084,0.078],[-0.08,0.073,0.074],[-0.05,0.078,0.073],[-0.025,0.055,0.056]],"233044",Vector3.ZERO,18)
		form.shape(Vector3.ZERO,[[-0.076,0.078,0.076],[-0.055,0.079,0.079]],"debe87")
		form.shape(Vector3.ZERO,[[-0.049,0.054,0.052],[0.023,0.057,0.052],[0.089,0.071,0.058],[0.126,0.066,0.044],[0.139,0.012,0.018]],"bf8565")
		for knuckle in 4:
			var x := (knuckle-1.5)*0.032
			form.oval(Vector3(x,0.121-absf(x)*0.14,0),Vector3(0.018,0.035,0.051),"d59c77",Vector3(0.3,0,0))
			form.oval(Vector3(x,0.099,-0.044),Vector3(0.016,0.033,0.018),"bc8061")
		form.oval(Vector3(-0.049*s,0.079,-0.041),Vector3(0.023,0.054,0.029),"d6a17d",Vector3(-0.51,0,0.54*s))
		var arm := MeshInstance3D.new()
		arm.mesh = form.finish()
		game.eye.add_child(arm)
		arm.hide()
		arms.append(arm)

func refresh_people():
	nearby.clear()
	if game.drone or game.deck.live: return
	if game.platform:
		var hall = game.patrol.hall()
		nearby.append_array(hall.crew)
		nearby.append_array(hall.public_flow)
		for p in game.world.pedestrians:
			if p[0].visible: nearby.append(p[0])
	else:
		nearby.append_array(game.world.seat_people)
		nearby.append_array(game.world.riders)
		if game.console.in_cab: nearby.append(game.world.driver)

func blocked(a: Vector3,b: Vector3) -> bool:
	if not game.platform: return false
	if (a.x-13.5)*(b.x-13.5)<0 and (not game.patrol.opened() or absf(a.z-game.train_z-4)>0.57): return true
	for wall in [11.15,26.0]:
		if (a.x-wall)*(b.x-wall)<0 and absf(a.z-game.train_z-4)>2.38: return true
	return false

func separate_walkers():
	# Animation is sampled in the local space of each carriage or building.
	# Resolve close pairs on the floor plane before choosing a conversation partner.
	var occupied := [game.eye.global_position]
	for npc in nearby:
		if npc.role!=0 or npc.seated or npc.wave>0 or npc.response>0 or npc.fallen>0:
			occupied.append(npc.global_position)
	for npc in nearby:
		if npc.role!=0 or npc.seated or npc.wave>0 or npc.response>0 or npc.fallen>0: continue
		var point: Vector3 = npc.global_position
		var floor_point := Vector2(point.x,point.z)
		for j in occupied.size():
			var other: Vector3 = occupied[j]
			var delta := floor_point-Vector2(other.x,other.z)
			var radius := 0.81 if j==0 else 0.565
			if delta.length_squared()>=radius*radius: continue
			if delta.length_squared()<0.00001: delta = Vector2.RIGHT
			if not game.platform:
				var side := 1.0 if delta.y>=0 else -1.0
				floor_point.y = other.z+side*sqrt(maxf(0,radius*radius-delta.x*delta.x))
			else:
				floor_point += delta.normalized()*(radius-delta.length())
		point.x = floor_point.x
		point.z = floor_point.y
		npc.global_position = point
		occupied.append(point)

func scan():
	target = null
	var best := 5.0
	for person in nearby:
		if not person.is_visible_in_tree() or person.fallen>0: continue
		var point: Vector3 = person.global_position+Vector3.UP*1.35
		var delta: Vector3 = point-game.eye.global_position
		var distance := delta.length()
		var alignment: float = -game.eye.global_basis.z.dot(delta.normalized())
		var rank: float = distance+(1.0-alignment)*2.1
		if distance<2.85 and alignment>0.63 and rank<best and not blocked(game.eye.global_position,point):
			target = person
			best = rank

func say(npc: Person,line: String,interrupt := false):
	if not is_instance_valid(npc): return
	if not interrupt and game.t<subtitle_end: return
	var speaker: String = Person.ROLES[npc.role] if npc.role>0 else NAMES[npc.variant]
	words.text = speaker+"    •    "+line
	subtitle_end = game.t+2.55
	next_talk = game.t+randf_range(6.6,10.4)
	npc.chat_left = 1.65
	if voice_on and not voice_ids.is_empty() and not AudioServer.is_bus_mute(0):
		DisplayServer.tts_speak(line,voice_ids[npc.variant%voice_ids.size()],72,0.91+0.032*(npc.variant%7),1.01,0,interrupt)

func talk():
	if not is_instance_valid(target): return
	var p := target
	p.wave = 1.4
	var d: Vector3 = game.eye.global_position-p.global_position
	if not p.seated: p.rotation.y = atan2(d.x,d.z)
	if p.role==4:
		game.patrol.cashier()
		return
	if p.role==5:
		say(p,"Здесь можно взять управление. Садись справа.",true)
		return
	if p.role==1 and game.patrol.state==1:
		game.patrol.dialogue()
		return
	var replies: Array = LINES[p.role]
	director += 1
	var line: String = replies[(p.variant+director)%replies.size()]
	if p.role==1 and game.patrol.paid: line="Билет в порядке. Счастливого пути!"
	if p.fright>0: line="Оставь меня в покое!"
	say(p,line,true)

func punch():
	if game.screen.visible or game.drone or game.deck.live or game.sitting or game.greeting: return
	if punch_time>=0:
		queued = true
		return
	if fatigue>0.92 or hearts==0: return
	sequence = (sequence+1)%3 if game.t-previous<1.6 else 0
	punch_time = 0.0
	hit_applied = false
	previous = game.t
	fatigue += 0.135
	game.audio.effect(false)

func impact():
	if not is_instance_valid(target): return
	var npc := target
	var delta: Vector3 = game.eye.global_position-npc.global_position
	delta.y = 0
	if delta.length()>1.92 or npc.fallen>0: return
	game.audio.effect(true)
	if OS.has_feature("mobile"): Input.vibrate_handheld(24)
	npc.flash = 0.43
	npc.wave = 0
	npc.health -= [24,26,32][sequence]
	npc.rotation.y = atan2(delta.x,delta.z)
	npc.bruise.show()
	npc.bruise.scale = Vector3.ONE*clampf((110.0-npc.health)/75.0,0.72,1.3)
	game.add_stat("clashes",1)
	if npc.health<=0:
		npc.fallen = 5.0
		npc.response = 0
		npc.fright = 0
		say(npc,"Всё, хватит!",true)
	elif npc.role in [2,3] or (npc.variant%3==0 and npc.role==0):
		if npc.response==0: npc.response = 0.68
		say(npc,"Назад!",true)
	else:
		npc.fright = 4.1
		say(npc,"Эй! Прекрати!",true)
	for person in nearby:
		if person!=npc and person.role==0 and not person.seated and person.global_position.distance_to(npc.global_position)<3.1:
			person.fright = 2.5
	if game.patrol.state!=game.patrol.Phase.POLICE:
		game.patrol.incident = true
		game.patrol.state = game.patrol.Phase.SECURITY if game.platform else game.patrol.Phase.NEXT_STOP
		game.patrol.stage_time = -1.9

func counter(npc: Person):
	if game.eye.global_position.distance_to(npc.global_position+Vector3.UP*1.4)>2.35: return
	hurt = 0.36
	hearts = maxi(0,hearts-23-npc.variant%12)
	game.audio.effect(true)
	if hearts==0:
		reset_time = game.t+1.85
		game.toast("Ты проиграл. Восстанавливаешься…",2)
		if game.platform:
			game.patrol.state = game.patrol.Phase.POLICE
			game.patrol.stage_time = -0.75

func motion(dt: float):
	fatigue = maxf(0,fatigue-dt*0.18)
	if punch_time>=0:
		punch_time += dt
		if punch_time>=0.163 and not hit_applied:
			hit_applied = true
			impact()
		if punch_time>=0.417:
			punch_time = -1
			if queued:
				queued = false
				punch()
	hurt = maxf(0,hurt-dt)
	vignette.color.a = hurt*0.67
	if hearts==0 and game.t>=reset_time: hearts = 62
	if game.t-previous>6 and hearts>0 and hearts<100 and game.t>cooldown:
		hearts += 1
		cooldown = game.t+0.18
	var raised: float = smoothstep(0.0,0.08,game.t-previous)*(1.0-smoothstep(1.34,1.83,game.t-previous))
	for i in 2:
		var hand := arms[i]
		hand.visible = raised>0.01 and active and not game.sitting
		if not hand.visible: continue
		var s := float(i*2-1)
		var phase := clampf(punch_time/0.409,0.0,1.0)
		var force := sin(phase*PI) if i==sequence%2 else 0.0
		var bend := sin(phase*TAU)*force if sequence==1 else 0.0
		var up := (force*0.155-bend*0.06) if sequence==2 else force*0.095
		hand.position = Vector3(s*(0.231-force*0.179+0.11*bend),-0.60+raised*0.409+up,-0.37-force*0.39)
		hand.rotation = Vector3(-0.4-force*0.94,0.17*s+0.42*bend,s*(0.27+0.35*force))

func frame(dt: float):
	active = not (game.drone or game.greeting or game.deck.live or game.screen.visible)
	if not active:
		for arm in arms: arm.hide()
		words.hide()
		mark.hide()
		punch_time = -1
		queued = false
		vignette.color.a = 0
		return
	refresh_people()
	for npc in nearby: npc.react(dt,game)
	separate_walkers()
	scan()
	motion(dt)
	var width: float = game.get_viewport().get_visible_rect().size.x
	if game.t>next_talk:
		if is_instance_valid(target):
			say(target,LINES[target.role].pick_random())
		else:
			var audible := []
			for p in nearby:
				if p.fallen<=0 and p.global_position.distance_to(game.eye.global_position)<6.5: audible.append(p)
			if not audible.is_empty():
				var person: Person = audible.pick_random()
				say(person,LINES[person.role].pick_random())
		next_talk = game.t+randf_range(5.5,8.0)
	if is_instance_valid(target):
		mark.text = Person.ROLES[target.role] if target.role>0 else NAMES[target.variant]
		if target.health<100: mark.text += "   •   "+str(maxi(0,target.health))
		mark.size = Vector2(260,30)
		mark.position = Vector2(width*0.5-130,109)
	mark.visible = is_instance_valid(target) and not game.sitting and game.t>=subtitle_end and not game.note.visible
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size = Vector2(width-444,50)
	words.position = Vector2(222,105 if game.note.visible else 62)
	words.visible = game.t<subtitle_end
	if hurt>0: game.eye.rotation.z += sin(hurt*15)*0.075
	if hearts==0: game.eye.position.y -= 0.63
