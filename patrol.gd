extends RefCounted

enum Phase { CALM, INSPECTOR, SECURITY, POLICE, NEXT_STOP }
const FARE := 40
const PENALTY := 2000
var game
var state := Phase.CALM
var paid := false
var incident := false
var inside := false
var passed := false
var show_until := 0.0
var escort := false
var walks := []
var stage_time := 0.0

func setup(scene):
	game = scene
	for hall in game.world.stations:
		var homes := []
		for npc in hall.crew: homes.append(npc.position)
		walks.append(homes)

func hall():
	return game.world.stations[game.station]

func near_gate() -> bool:
	return absf(game.offset.x-13.5)<3.35 and absf(game.offset.z-4)<2.16

func near_desk() -> bool:
	return game.offset.x>16.5 and game.offset.x<23.85 and game.offset.z>6.04

func opened() -> bool:
	return paid or passed or inside or game.t<show_until

func afford() -> bool:
	return game.stat("cash")>=FARE

func status() -> String:
	match state:
		Phase.INSPECTOR: return "Проверка билета"
		Phase.SECURITY: return "Охрана"
		Phase.POLICE,Phase.NEXT_STOP: return "Патруль"
	if paid: return "Билет куплен"
	if game.stat("debt")>0: return "Долг %d ₽"%game.stat("debt")
	return "Касса   •   40 ₽" if game.offset.x>13.5 else "Платформа"

func ticket():
	if incident:
		game.screen.hide()
		return
	if paid:
		game.screen.hide()
		return
	if not afford():
		shift()
		return
	game.add_stat("cash",-FARE)
	game.store()
	paid = true
	show_until = game.t+8
	passed = false
	state = Phase.CALM
	game.screen.hide()
	game.audio.note(1.28)
	game.toast("Билет на руках    •    Проход открыт")

func shift():
	game.clear_page("Справочная")
	game.caption("Помоги в зале и получи 100 ₽.\nПодойди к табло у дальней стены.",16)
	game.button("Взять поручение",begin_shift,game.menu,true)
	game.button("Закрыть",game.screen.hide,game.menu)

func begin_shift():
	escort = true
	game.screen.hide()
	game.toast("Табло у стены напротив касс",4.0)

func shift_near() -> bool:
	return escort and game.offset.x>15.9 and game.offset.x<22.6 and game.offset.z< -1.65

func earn():
	if not shift_near(): return
	escort = false
	game.add_stat("cash",100)
	game.store()
	game.toast("Табло проверено    •    +100 ₽")

func pay_debt():
	if game.stat("debt")<=0: return
	var money := mini(game.stat("cash"),game.stat("debt"))
	game.add_stat("cash",-money)
	game.add_stat("debt",-money)
	game.store()
	game.screen.hide()
	game.toast("Оплачено %d ₽"%money)

func cashier():
	game.clear_page("Касса   •   "+game.world.NAMES[game.station])
	game.caption("Баланс   %d ₽     /     Долг   %d ₽"%[game.stat("cash"),game.stat("debt")],15)
	if not paid: game.button("Купить билет   •   40 ₽",ticket,game.menu,true)
	else: game.caption("Билет действует до прибытия")
	if game.stat("debt")>0 and game.stat("cash")>0:
		game.button("Внести платёж",pay_debt,game.menu)
	game.button("Подработка в зале",shift,game.menu)
	game.button("Закрыть",game.screen.hide,game.menu)

func gate():
	game.clear_page("Турникеты   •   М3" if game.platform else "Следующий перегон")
	game.caption("Одна поездка   40 ₽")
	if afford(): game.button("Купить билет   •   40 ₽",ticket,game.menu,true)
	elif game.platform: game.button("Взять подработку",shift,game.menu)
	else: game.caption("Пополнить баланс можно в кассе",14)
	game.button("Пройти без билета",breach,game.menu)
	game.button("Назад",game.screen.hide,game.menu)

func breach():
	if paid: return
	passed = true
	show_until = game.t+5
	state = Phase.INSPECTOR if game.platform else Phase.NEXT_STOP
	stage_time = 0.0
	game.screen.hide()
	game.toast("Контролёр   •   Покажите билет, пожалуйста" if game.platform else "Проверка на следующей станции")
	game.audio.note(0.65)

func advance(next: int):
	state = next
	stage_time = 0
	game.screen.hide()
	if state in [Phase.SECURITY,Phase.POLICE]:
		game.yaw = PI/2 if game.offset.x>8 else 1.06
		game.pitch = -0.035
	if state==Phase.SECURITY: game.toast("Контролёр вызвал охрану")
	if state==Phase.POLICE: game.toast("К вам идёт патруль")

func dialogue():
	if state==Phase.CALM or state==Phase.NEXT_STOP: return
	var actor = hall().crew[state-1]
	actor.wave = 1.1
	actor.rotation.y = atan2(game.offset.x-actor.position.x,game.offset.z-actor.position.z)
	var d: Vector3 = actor.position-game.offset
	game.yaw = atan2(-d.x,-d.z)
	game.pitch = -0.07
	game.eye.rotation = Vector3(game.pitch,game.yaw,0)
	if state==Phase.POLICE:
		game.clear_page("Полиция   •   М3")
		game.caption(("Конфликт на станции" if incident else "Проезд без билета")+"\nИгровой штраф   2 000 ₽\nНа руках   %d ₽"%game.stat("cash"))
		if game.stat("cash")>=PENALTY:
			game.button("Оплатить 2 000 ₽",resolve.bind(false),game.menu,true)
		game.button("Оформить в отделе",resolve.bind(true),game.menu)
		return
	if incident:
		game.clear_page("Сотрудник охраны")
		game.caption("Остановитесь. Патруль уже здесь.")
		game.button("Поговорить с полицией",advance.bind(Phase.POLICE),game.menu,true)
		return
	game.clear_page("Контролёр" if state==Phase.INSPECTOR else "Сотрудник охраны")
	game.caption("Вы прошли без билета.\nОформить поездку за 40 ₽?" if state==Phase.INSPECTOR else "Нужно решить вопрос с билетом.\nВызвать патруль?")
	if afford(): game.button("Оплатить поездку   •   40 ₽",ticket,game.menu,true)
	game.button("Отказаться",advance.bind(Phase.SECURITY if state==Phase.INSPECTOR else Phase.POLICE),game.menu)

func resolve(at_office: bool):
	if not at_office and game.stat("cash")<PENALTY: return
	if at_office: game.add_stat("debt",PENALTY)
	else: game.add_stat("cash",-PENALTY)
	game.add_stat("cases",1)
	incident = false
	game.store()
	game.screen.hide()
	state = Phase.CALM
	passed = false
	paid = false
	inside = false
	show_until = 0
	game.velocity = Vector3.ZERO
	game.offset = Vector3(15.81,1.63,-0.98)
	hall().crew[2].position = Vector3(15.75,0,-3.18)
	hall().crew[2].rotation.y = 0.0
	game.yaw = 0.12
	game.pitch = -0.08
	game.toast("В отделе оформили долг   •   2 000 ₽" if at_office else "Штраф оплачен",4.0)

func arrived():
	inside = true
	paid = false
	passed = false
	show_until = 0.0
	if state!=Phase.CALM:
		state = Phase.NEXT_STOP
		var officer = hall().crew[2]
		officer.position = Vector3(6,0,2.3)
		game.toast("На платформе ожидает патруль",4.0)

func position_changed(old: Vector3):
	if old.x>=13.5 and game.offset.x<13.5:
		inside = true
		game.audio.note(1.15)
	elif old.x<=13.5 and game.offset.x>13.5:
		inside = false
		show_until = game.t+2.3

func step(dt: float):
	if not game.platform: return
	if state==Phase.NEXT_STOP: advance(Phase.POLICE)
	var focus: Vector3 = game.offset-Vector3.UP*game.offset.y
	stage_time += dt
	for i in 3:
		var actor = hall().crew[i]
		var track: bool = i+1==state
		var destination: Vector3 = walks[game.station][i]
		if track: destination = focus
		elif i==2: destination.x += 1.7*sin(game.t*0.49)
		var dist: float = actor.position.distance_to(destination)
		var wait_time: float = [1.32,2.7,1.3][i]
		if actor.fallen>0: continue
		if track and dist<1.56 and stage_time>wait_time:
			if game.drone: game.land()
			game.silent = false
			game.ui.show()
			dialogue()
			return
		var path := destination
		if minf(actor.position.x,destination.x)<14.6 and maxf(actor.position.x,destination.x)>11.0:
			if absf(actor.position.z-4)>0.42 and (actor.position.x-13.5)*(destination.x-13.5)<0:
				path = Vector3(actor.position.x,0,4)
			elif absf(actor.position.x-13.5)<2.75 and absf(destination.x-13.5)>2.7:
				path.z = 4
		var delta: Vector3 = path-actor.position
		var pace: float = [2.65,3.8,4.0][i] if track else 0.92
		if dist>(1.32 if track else 0.11) and delta.length()>0.01:
			actor.position = actor.position.move_toward(path,dt*pace)
			actor.rotation.y = lerp_angle(actor.rotation.y,atan2(delta.x,delta.z),minf(1,dt*9))
			actor.pose(dt,pace)
		elif not track:
			actor.rotation.y = lerp_angle(actor.rotation.y,[2.13,1.1,0.64][i],minf(1,dt*4))
