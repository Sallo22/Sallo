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
var chain := -1
var leg: Node3D
var queued_kick := false
const DURATIONS := [0.37,0.49,0.445,0.625]
const MOMENTS := [0.39,0.46,0.43,0.52]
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
	var shoe := Form.new()
	shoe.shape(Vector3.ZERO,[[-0.50,0.107,0.103],[-0.38,0.092,0.098],[-0.27,0.084,0.092],[-0.17,0.079,0.078],[-0.12,0.084,0.077],[-0.085,0.069,0.065],[-0.064,0.078,0.069],[-0.033,0.061,0.057],[0,0.055,0.052]],"263444",Vector3.ZERO,24)
	shoe.shape(Vector3.ZERO,[[-0.036,0.063,0.064],[-0.016,0.062,0.061],[0.012,0.053,0.058]],"0d1621",Vector3.ZERO,20)
	shoe.shape(Vector3.ZERO,[[-0.017,0.065,0.065],[0.022,0.068,0.085,-0.019],[0.072,0.07,0.126,-0.06],[0.114,0.073,0.145,-0.075],[0.134,0.068,0.141,-0.075]],"151e27",Vector3.ZERO,28,0.74)
	shoe.shape(Vector3.ZERO,[[0.106,0.073,0.144,-0.075],[0.128,0.076,0.148,-0.075],[0.147,0.074,0.148,-0.075],[0.151,0.068,0.141,-0.075]],"d1c9b5",Vector3.ZERO,28,0.71)
	for i in 5: shoe.oval(Vector3(0,0.014+0.011*i,-0.089-0.017*i),Vector3(0.048,0.005,0.005),"b9b6aa",Vector3(0.,0.07*(i%2),0.),12)
	for s in [-1,1]:
		shoe.oval(Vector3(0.068*s,0.079,-0.058),Vector3(0.006,0.017,0.056),"ba693f",Vector3(-0.26,0,0))
	leg = preload("res://palms.gd").mesh_node(game.eye,shoe)
	leg.hide()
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
		var arm := preload("res://palms.gd").new()
		game.eye.add_child(arm)
		arm.build(s)
		arm.scale = Vector3.ONE*1.14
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
	if (a.x-13.5)*(b.x-13.5)<0 and (not game.patrol.opened() or not game.patrol.hall().in_lane(a.z-game.train_z)): return true
	for wall in [11.15,26.0]:
		if (a.x-wall)*(b.x-wall)<0 and absf(a.z-game.train_z-4)>(3.56 if wall<12 else 2.12): return true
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

func kick():
	punch(true)

func punch(by_foot := false):
	if game.screen.visible or game.drone or game.deck.live or game.sitting or game.greeting: return
	if punch_time>=0:
		queued = true
		queued_kick = by_foot
		return
	if fatigue>0.92 or hearts==0: return
	if not by_foot: chain = (chain+1)%3
	sequence = 3 if by_foot else chain
	punch_time = 0.0
	hit_applied = false
	previous = game.t
	fatigue += 0.21 if by_foot else 0.135
	game.audio.effect(false)

func impact():
	if not is_instance_valid(target): return
	var npc := target
	var delta: Vector3 = game.eye.global_position-npc.global_position
	delta.y = 0
	if delta.length()>(2.13 if sequence==3 else 1.92) or npc.fallen>0: return
	game.audio.effect(true)
	if OS.has_feature("mobile"): Input.vibrate_handheld(24)
	npc.flash = 0.43
	npc.wave = 0
	npc.health -= [24,26,32,28][sequence]
	npc.rotation.y = atan2(delta.x,delta.z)
	npc.bruise.show()
	npc.bruise.scale = Vector3.ONE*clampf((110.0-npc.health)/75.0,0.72,1.3)
	game.add_stat("clashes",1)
	if npc.health<=0:
		npc.fallen = 1.0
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
		if not game.platform and not game.patrol.following: game.patrol.board_chase()

func counter(npc: Person):
	if game.eye.global_position.distance_to(npc.global_position+Vector3.UP*1.4)>2.35: return
	hurt = 0.36
	hearts = maxi(0,hearts-23-npc.variant%12)
	game.audio.effect(true)
	if hearts==0:
		reset_time = game.t+0.52
		queued = false

func motion(dt: float):
	fatigue = maxf(0,fatigue-dt*0.18)
	if punch_time>=0:
		punch_time += dt
		if punch_time>=DURATIONS[sequence]*MOMENTS[sequence] and not hit_applied:
			hit_applied = true
			impact()
		if punch_time>=DURATIONS[sequence]:
			punch_time = -1
			if queued:
				queued = false
				punch(queued_kick)
	hurt = maxf(0,hurt-dt)
	vignette.color.a = hurt*0.67
	if hearts==0 and game.t>=reset_time:
		game.runner.lose("Ты потерял сознание")
		return
	if game.t-previous>6 and hearts>0 and hearts<100 and game.t>cooldown:
		hearts += 1
		cooldown = game.t+0.18
	var raised: float = smoothstep(0.0,0.092,game.t-previous)*(1.0-smoothstep(1.34,1.83,game.t-previous))
	var phase := clampf(punch_time/DURATIONS[sequence],0.,1.)
	var at: float = MOMENTS[sequence]
	var drive := smoothstep(0.04,at,phase)*(1.-smoothstep(at,0.964,phase))
	var windup := sin(PI*clampf(phase/0.26,0.,1.))
	var lift := sin(PI*phase)
	var twist: float = [-0.038,0.094,-0.065,0.086][sequence]*lift
	game.eye.rotation.z += twist*0.47
	game.eye.rotation.x += 0.024*drive-0.019*windup
	game.eye.rotation.y += twist*0.35
	leg.visible = sequence==3 and phase>0 and active
	if leg.visible:
		leg.position = Vector3(0.24-0.16*drive,-0.77+0.49*lift+0.14*drive,-0.26-0.49*drive)
		leg.rotation = Vector3(-0.72-0.72*drive,0.24*lift,0.22+0.51*drive)
	for i in 2:
		var hand := arms[i]
		hand.visible = raised>0.01 and active and not game.sitting
		if not hand.visible: continue
		var s := float(i*2-1)
		var base := Vector3(s*(0.187+0.005*sin(game.t*2.+i)),-0.64+raised*0.462+0.007*sin(game.t*3.+i),-0.311)
		var angle := Vector3(-0.43,0.20*s,0.31*s)
		var moving := i==sequence%2 and sequence!=3
		if moving:
			base += Vector3(0.025*s,-0.042,0.046)*windup
			match sequence:
				0:
					base += Vector3(0.127,0.109,-0.279)*drive
					angle += Vector3(-0.786,-0.064,-0.54)*drive
				1:
					base += Vector3(0.153*lift-0.327*drive,0.137*lift,-0.217*drive)
					angle += Vector3(-0.623,0.865,0.88)*drive
				2:
					base += Vector3(0.162*drive,0.173*drive-0.086*windup,-0.248*drive)
					angle += Vector3(-0.26,-0.14,1.42)*drive
		else:
			base += Vector3(0.044*s,-0.029 if sequence==3 else 0.035,0.018)*lift
			angle.z += 0.19*s*lift
		hand.pose(0.85+drive*0.15 if moving else 0.78,game.t)
		hand.position = base
		hand.rotation = angle

func frame(dt: float):
	active = not (game.drone or game.greeting or game.deck.live or game.screen.visible)
	if not active:
		leg.hide()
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
	if game.screen.visible: return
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
		mark.size = Vector2(260,30)
		mark.position = Vector2(width*0.5-130,109)
	mark.visible = is_instance_valid(target) and not game.sitting and game.t>=subtitle_end and not game.note.visible
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size = Vector2(width-444,50)
	words.position = Vector2(222,105 if game.note.visible else 62)
	words.visible = game.t<subtitle_end
	if hurt>0: game.eye.rotation.z += sin(hurt*15)*0.075
	if hearts==0: game.eye.position.y -= 0.63
