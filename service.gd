extends RefCounted
const Line = preload("res://line.gd")
const FACES = ["Марина","Даня","Роман","Лера","Макс","Саша","Антон","Инна","Артём","Ольга","Юра","Женя"]
const VOICES = {
 "air":["Вот это ветер!","Слышите, как гудит мост?","Какой вид за стеклом!","Ничего себе скорость!"],
 "bend":["Ой! Меня со скамейки скинуло!","Тише на поворотах!","Это поезд или американские горки?","Помогите, у меня чемодан упал!"],
 "brake":["Осторожнее, пожалуйста!","Кофе на куртке. Отлично…","Я чуть не упал!","Можно хоть предупредить?"],
 "miss":["Стойте! Мне здесь выходить!","Это была моя станция!","Диспетчеру уже звонят.","Вы куда нас везёте?"],
 "bird":["Вы это видели?!","Что так грохнуло?","Птицы прямо перед нами!"],
 "calm":["Спасибо, так намного лучше.","Вот теперь едем спокойно.","Красивый вид сегодня!","Здорово, успеваю на встречу."],
 "door":["Откройте! Мне надо поговорить!","Машинист, что происходит?","Я требую объяснений!"],
 "safe":["Все целы?","Сядьте, пожалуйста!","Пригнитесь!"]
}
var kind := 0
var start := 0
var distance := 0.
var next_mark := 0.
var index := 0
var last_good := 0.
var kmh := 0.
var desired := 0.
var free_run := false
var continuous := false
var accel := 0.
var speed := 0.
var clock := 0.
var auto_stop := false
var roam := false
var stabilizer := true
var venting := false
var side := 1
var left_open := 0.
var right_open := 0.
var coasting := false
var boost_left := 0.
var boost_cd := 0.
var challenge := preload("res://challenge.gd").new()
var rain := false
var wipers := false
var blade := 0.
var wetness := 0.
var rain_strength := 0.
var rain_travel := 0.
var cabin_light := false
var emergency := false
var doors := 0.
var opening := false
var boarding := 0.
var dwell := 0.
var closing := -1.
var stop_count := 0
var logbook := [0,0,0,0,0,0]
var best_chain := 0
var chain := 0
var smooth := 0
var row_pay := 0
var jolts := 0
var last_incident := 0
var missed := 0
var cash := 0
var seats := 0
var event := ""
var event_time := 0.
var speech := ""
var talker := -1
var previous_line := ""
var talk_time := 0.
var hush := 0.
var stress := 0.
var crowd_panic := 0.
var knocking := false
var walk := 0.
var knock_time := 0.
var guard := 0.
var intercom := 0.
var cabin_guest := 0
var horns := 0.
var bird_at := 0.
var flew := false
var feather := 0.
var escaped_birds := 0
var hits := 0
var next_talk := 0.
var squeal := 0.
var wear := 0.
var bend_risk := 0.
var lean := 0.
var shake := 0.
var off := 0.
var failed := false
var patrol := false
var police_gap := 0.
var close_time := 0.
var intercepted := false
var probation := false
var revokes := 0
var peak := 0.
var quiet_time := 0.
var brake_was := false
var urgent_time := 0.
var line_serial := 0
var rng := RandomNumberGenerator.new()

func setup(train_id: int,station: int,assist: bool,seed_value:=0):
	kind = train_id
	start = station
	auto_stop = assist
	if seed_value: rng.seed = seed_value
	else: rng.randomize()
	distance = Line.MARK[station]
	last_good = distance
	next_mark = Line.ahead(distance)
	index = (station+1)%6
	seats = rng.randi_range(38,63)
	bird_at = distance+rng.randf_range(430.,755.)
	next_talk = rng.randf_range(13.,23.)
	notice("Путь свободен   •   Выбери скорость",3.1)

func notice(msg: String,period:=2.8):
	event = msg
	event_time = period

func say(key: String,force:=false):
	if not force and (talk_time>0. or hush>0.): return
	var options: Array = VOICES[key]
	var i := rng.randi_range(0,options.size()-1)
	if options[i]==previous_line: i = (i+1)%options.size()
	previous_line = options[i]
	talker = cabin_guest if key=="door" else rng.randi_range(0,FACES.size()-1)
	speech = FACES[talker]+"  ·  "+previous_line
	talk_time = 3.2
	hush = 4.7
	line_serial += 1

func left() -> float:
	return next_mark-distance

func at_stop() -> bool:
	return absf(distance-Line.nearest(distance))<=35.

func station() -> int:
	return Line.station(distance)

func can_open() -> bool:
	return at_stop() and speed<.07 and off==0. and not intercepted

func moving_allowed() -> bool:
	return (roam or free_run or venting) and off==0. and not intercepted

func sheltered() -> bool:
	return free_run or (roam and stabilizer)

func coast():
	if off>0. or intercepted: return
	if speed<.1:
		notice("Выбег доступен в движении")
		return
	boost_left = 0.
	emergency = false
	auto_stop = false
	continuous = false
	coasting = not coasting
	desired = roundf(kmh)
	notice("Выбег   •   Тяга отключена" if coasting else "Скорость удерживается")

func boost():
	if not roam or boost_cd>0. or off>0.: return
	if (opening or doors>.001) and not venting:
		notice("Сначала закрой двери",1.4)
		return
	auto_stop = false
	emergency = false
	coasting = false
	boost_left = 4.
	boost_cd = 14.
	notice("Форсаж   •   4 секунды",1.3)

func doors_action():
	if venting or not can_open() or (moving_allowed() and (desired>0. or continuous or boost_left>0.)):
		if moving_allowed():
			venting = true
			opening = not opening
			closing = -1.
			boarding = 0.
			notice("Двери открываются   •   Стекло поднято" if opening else "Двери закрываются",1.6)
			if opening and speed>8.: say("air")
			return
	if not can_open():
		notice("Двери доступны на остановке",1.55)
		return
	opening = not opening
	closing = -1.
	desired = 0.
	continuous = false
	free_run = false
	speed = 0.
	accel = 0.
	kmh = 0.
	emergency = false
	notice("Посадка пассажиров" if opening else "Двери закрываются",1.65)

func target(value: float,free_drive:=false,endless:=false):
	if failed or intercepted or off>0. or not is_finite(value): return
	if (opening or doors>.01) and not venting:
		if boarding>0. and next_mark-distance<=35.:
			notice("Заверши посадку")
			return
		opening = false
		closing = -1.
	emergency = false
	coasting = false
	boost_left = 0.
	desired = maxf(0.,roundf(value))
	continuous = free_drive and endless
	free_run = free_drive and (continuous or desired>0. or speed>0.)
	if free_run:
		patrol = false
		close_time = 0.
		probation = false
		bend_risk = 0.
		notice("Свободный разгон   •   Тормоз для остановки",2.)

func target_text() -> String:
	return "—" if coasting else ("∞" if continuous else Line.speed_text(desired))

# Avoid a loop per skipped stop. Keep the world near the origin even after
# long high-speed runs and move the bird event by the same whole laps.
func advance_express():
	if left()>=-35.: return
	chain = 0
	var shift := floorf(distance/Line.LOOP)*Line.LOOP
	distance -= shift
	bird_at -= shift
	next_mark = Line.ahead(distance-35.000001)
	index = Line.segment(next_mark)
	boarding = 0.

func stop_now():
	coasting = false
	boost_left = 0.
	if speed>11. and not emergency:
		jolts += 1
		stress = minf(100.,stress+13.)
		say("brake")
		crowd_panic = .6
	desired = 0.
	continuous = false
	emergency = true
	notice("Экстренное торможение",1.75)

func call_guard():
	guard = 8.
	crowd_panic = 1.
	stress = maxf(0.,stress-28.)
	knocking = false
	knock_time = 0.
	say("safe",true)
	notice("Охрана у кабины   •   Проход свободен",2.5)

func announce():
	if intercom>0.: return
	intercom = 12.
	knocking = false
	knock_time = 0.
	stress = maxf(0.,stress-23.)
	notice("Объявление   •   Следующая — "+Line.NAMES[index])
	say("calm",true)

func horn():
	challenge.horn()
	horns = 1.28
	if bird_at-distance<189. and bird_at>distance and not flew:
		flew = true
		escaped_birds += 1
		notice("Стая сменила курс",1.9)

func repair():
	if not can_open():
		notice("Ремонт доступен на станции после остановки")
		return
	wear = 0.
	squeal = 0.
	feather = 0.
	bend_risk = 0.
	notice("Состав проверен   •   Повреждения устранены")

func next_station():
	next_mark += Line.SPAN[index]
	index = (index+1)%6
	boarding = 0.

func serve():
	stop_count += 1
	logbook[index] = 1
	chain += 1
	best_chain = maxi(best_chain,chain)
	var incidents := hits+jolts+missed
	var gentle := incidents==last_incident and stress<25.
	if gentle: smooth += 1
	last_incident = incidents
	last_good = next_mark
	var pay := 90+roundi(45.*clampf(1.-absf(left())/35.,0.,1.))+roundi(40.*(1.-stress/100.))
	if probation:
		probation = false
		pay += 80
	revokes = 0
	if gentle: pay += 25
	if chain%6==0: pay += 300
	row_pay = pay
	cash += pay
	seats = clampi(seats+rng.randi_range(-12,19),24,98)
	if chain%6==0: notice("Круг без пропусков   +%d ₽"%pay,3.8)
	elif gentle: notice("Плавная поездка   +%d ₽"%pay,2.9)
	else: notice("Посадка завершена   +%d ₽"%pay,2.9)
	stress = maxf(0.,stress-26.)
	knocking = false
	wear = maxf(0.,wear-.12)
	if patrol and speed==0.: police_gap = minf(35.,police_gap)
	if stress<45.: say("calm")
	next_station()
	if auto_stop: closing = 2.4

func skip():
	missed += 1
	logbook[index] = -1
	chain = 0
	stress = minf(100.,stress+43.)
	say("miss",true)
	if not patrol:
		patrol = true
		police_gap = 176.
		close_time = 0.
		notice("Станция пропущена   •   Выслан патруль",3.1)
	else:
		police_gap = minf(52.,police_gap)
	if probation: revokes += 1
	next_station()

func resolve(inspect: bool):
	if not intercepted: return
	patrol = false
	intercepted = false
	close_time = 0.
	probation = inspect
	emergency = false
	stress = minf(stress,23.)
	knocking = false
	if inspect:
		notice("Проверка   •   Довези людей до следующей станции",4.)
	else:
		cash -= 250
		notice("Штраф 250 ₽   •   Путь свободен")

func reset_after_loss():
	coasting = false
	challenge.reset()
	boost_left = 0.
	boost_cd = 0.
	venting = false
	left_open = 0.
	right_open = 0.
	free_run = false
	continuous = false
	distance = last_good
	next_mark = Line.ahead(last_good)
	index = Line.segment(next_mark)
	desired = 0.
	kmh = 0.
	speed = 0.
	accel = 0.
	off = 0.
	shake = 0.
	lean = 0.
	bend_risk = 0.
	wear = 0.
	failed = false
	opening = false
	doors = 0.
	boarding = 0.
	closing = -1.
	intercepted = false
	patrol = false
	close_time = 0.
	probation = false
	knocking = false
	walk = 0.
	guard = 0.
	stress = 9.
	emergency = false
	squeal = 0.
	feather = 0.
	crowd_panic = 0.
	bird_at = distance+735.
	flew = false
	notice("Новый состав на станции "+Line.NAMES[station()])

func safe_speed(d: float) -> float:
	var cur := absf(Line.curvature(d))
	if cur<.00005: return INF
	return 3.6*sqrt(6.6*Line.GRIP[kind]*(1.-.34*wear)/cur)

func approach() -> float:
	if Line.straight_left(distance)>690.: return INF
	var limit := INF
	for j in 25:
		var ahead := float(j*28)
		var v := safe_speed(distance+ahead)
		limit = minf(limit,sqrt(v*v+2.*Line.BRAKE[kind]*.72*ahead*12.96))
	return limit

func weather(dt: float):
	var d := bird_at-distance
	if d<167. and d>0. and horns>0. and not flew:
		flew = true
		escaped_birds += 1
	if d<9. and not flew:
		flew = true
		if speed>14.:
			hits += 1
			feather = 2.6
			crowd_panic = 1.
			stress = minf(100.,stress+17.)
			wear = minf(1.,wear+.13)
			say("bird",true)
			notice("Удар по стеклу   •   Нужен осмотр")
	if d< -52.:
		bird_at = distance+rng.randf_range(1880.,3150.)
		if absf(Line.position_near(Line.MARK[4],bird_at)-bird_at)<355.: bird_at += 825.
		flew = false
	feather = maxf(0.,feather-dt)
	horns = maxf(0.,horns-dt)

func passengers(dt: float):
	hush -= dt
	talk_time -= dt
	guard = maxf(0.,guard-dt)
	intercom = maxf(0.,intercom-dt)
	crowd_panic = maxf(0.,crowd_panic-dt*.42)
	if bend_risk>.16:
		stress += dt*6.
		if hush<=0.: say("bend")
	elif not patrol and absf(accel)<1.9 and not knocking: stress -= dt*.54
	stress = clampf(stress,0.,100.)
	if stress>36. and not knocking and intercom==0. and guard==0.:
		cabin_guest = rng.randi_range(0,11)
		knocking = true
		knock_time = 0.
	walk = move_toward(walk,1. if knocking else 0.,dt*.39)
	if knocking and walk>=1.:
		if knock_time==0.:
			say("door",true)
			notice("Стук в дверь   •   Открой связь")
		knock_time += dt
		if knock_time>12.:
			knocking = false
			guard = 6.
			cash -= 45
			stress = 24.
			notice("Жалоба диспетчеру   −45 ₽",3.)
	if clock>=next_talk:
		if stress<30. and speed>3.: say("calm")
		next_talk = clock+rng.randf_range(23.,44.)

func step(dt: float):
	if failed or intercepted: return
	clock += dt
	event_time -= dt
	boost_left = maxf(0.,boost_left-dt)
	boost_cd = maxf(0.,boost_cd-dt)
	var sheltered_track := absf(Line.position_near(Line.MARK[4],distance)-distance)<153.
	rain_strength = move_toward(rain_strength,1. if rain and not sheltered_track else 0.,dt*1.6)
	rain_travel = fposmod(rain_travel+dt*(.08+clampf(speed*.021,0.,2.8)),1.)
	wetness = move_toward(wetness,rain_strength*(.18 if wipers else 1.),dt*(1.9 if wipers else .35))
	if wipers: blade = fposmod(blade+dt*4.36,TAU)
	elif blade>0.: blade = fposmod(blade+dt*4.36,TAU) if blade+dt*4.36<TAU else 0.
	if off>0.:
		off += dt
		speed = move_toward(speed,0.,dt*42.)
		distance += speed*dt
		kmh = speed*3.6
		shake = .067*maxf(0.,1.-off/1.94)
		if off>=2.1:
			failed = true
			speed = 0.
		return
	doors = move_toward(doors,1. if opening else 0.,dt*.92)
	if venting and not opening and doors==0.: venting = false
	if venting and opening and can_open() and speed==0. and desired==0. and not continuous and boost_left==0. and side==1:
		venting = false
		dwell = 0.
	left_open = move_toward(left_open,1. if venting and opening and side<=0 else 0.,dt*.92)
	right_open = move_toward(right_open,1. if opening and (not venting or side>=0) else 0.,dt*.92)
	if not opening or venting: dwell = 0.
	elif doors>=.998: dwell += dt
	if opening and not venting and speed==0. and right_open>=.998 and absf(left())<=35.:
		boarding += dt
		if boarding>=2.75: serve()
	elif not opening: boarding = 0.
	if closing>=0.:
		closing -= dt
		if closing<0.: opening = false
	var requested := speed+100. if continuous else desired/3.6
	var limit: float = Line.BRAKE[kind]
	if probation: requested = minf(requested,24.)
	if coasting:
		requested = maxf(0.,speed-1.)
		limit = minf(96.,.091+.000125*speed*speed)
	var locked := patrol and close_time>=2.4
	if locked:
		coasting = false
		limit = Line.BRAKE[kind]
		requested = 0.
	if auto_stop and not emergency and not free_run:
		requested = minf(requested,minf(approach()*.246,sqrt(2.*limit*.74*maxf(0.,left()-4.))))
		if left()<6.8 and absf(left())<=35.:
			requested = 0.
			if speed<.07 and not opening and not locked: doors_action()
	if boost_left>0. and not auto_stop:
		requested = maxf(requested,speed+25.)
	if not venting and (doors>.001 or opening): requested = 0.
	var power: float = Line.POWER[kind]
	var jerk := 9.3 if emergency or locked else 3.7
	if free_run:
		power = power*12.+minf(21.,speed*.09)
		limit = maxf(limit*12.,speed*.82)
		jerk = maxf(160.,speed*4.)
		if emergency: accel = minf(accel,0.)
	if boost_left>0.:
		power *= 1.46 if free_run else 4.5
		jerk = maxf(jerk,28.)
	if roam and emergency and not free_run:
		limit = maxf(limit,speed*.23)
		jerk = maxf(jerk,speed*2.2)
		accel = minf(0.,accel)
	if emergency or locked: limit *= 1.78
	var change := clampf((requested-speed)*2.8,-limit,power)
	accel = move_toward(accel,change,dt*jerk)
	var old_speed := speed
	speed = maxf(speed+accel*dt,0.)
	if (old_speed-requested)*(speed-requested)<=0. or absf(speed-requested)<.024:
		speed = requested
		accel = 0.
	if speed<.05 and requested==0.: speed = 0.
	kmh = speed*3.6
	if boost_left>0. and not continuous: desired = maxf(desired,roundf(kmh))
	if coasting:
		desired = roundf(kmh)
		if speed<.05: coasting = false
	peak = maxf(peak,kmh)
	var metres := speed*dt/sqrt(1.+pow(Line.slope(distance),2))
	distance += metres
	if free_run or roam:
		advance_express()
		if free_run and speed==0. and desired==0. and not continuous:
			free_run = false
			notice("Остановка   •   Свободный рейс" if roam else "Остановка   •   Обычный рейс")
	elif left()< -35.: skip()
	if patrol:
		police_gap = maxf(0.,police_gap-dt*clampf(15.-speed*.085,8.,15.))
		if police_gap<.1: close_time += dt
		if close_time>=2.4 and speed<=.05:
			intercepted = true
			desired = 0.
			return
	var bend := Line.curvature(distance)
	var force := speed*speed*absf(bend)
	var ratio: float = force/(6.6*Line.GRIP[kind]*(1.-wear*.34))
	if sheltered():
		bend_risk = 0.
		squeal = move_toward(squeal,clampf(ratio*.085,0.,.51),dt*2.)
	elif ratio>1.:
		if bend_risk==0.: jolts += 1
		bend_risk += dt*(.086+.285*minf(4.,ratio-1.))
		wear = minf(1.,wear+dt*.031)
		squeal = minf(1.,squeal+dt*1.6)
	else:
		bend_risk = maxf(0.,bend_risk-dt*.124)
		squeal = maxf(0.,squeal-dt*1.7)
	lean = lerpf(lean,clampf(bend*speed*speed*.009,-.15,.15),dt*4.)
	shake = .002+minf(.065,.019*pow(kmh/185.,1.56))+bend_risk*.042+wear*.011+feather*.009
	if bend_risk>=1.:
		challenge.reset()
		chain = 0
		jolts += 1
		off = .001
		crowd_panic = 1.
		say("safe",true)
		return
	challenge.tick(self,dt,metres)
	weather(dt)
	passengers(dt)
