extends RefCounted
const Line = preload("res://line.gd")
enum { NONE, DUEL, STEADY, SIGNAL }
const NAMES = ["", "Дуэль", "Ровный ход", "Световая серия"]
const REWARD = [0,350,180,250]
const TRACK := 1500.
var mode := NONE
var clock := 0.
var travelled := 0.
var rival := 0.
var rival_speed := 0.
var cruise := 0.
var held := 0.
var count := 0
var gate := 0.
var gate_span := 0.
var scored := false
var wins := 0
var best := 0.
var result := ""
var result_time := 0.
var round_id := 0

func begin(id: int,s):
	if id<1 or id>3 or not s.roam or s.off>0.: return
	mode = id
	clock = 0.
	travelled = 0.
	round_id += 1
	held = 0.
	count = 0
	result_time = 0.
	rival = 0.
	rival_speed = s.speed
	cruise = float([75,95,115,130,150][s.rng.randi_range(0,4)])
	gate = maxf(330.,s.speed*5.)
	gate_span = 0.
	scored = false
	s.auto_stop = false
	if id==DUEL:
		s.boost_cd = 0.
		s.notice("Соперник слева   •   Ускорься кнопкой «Форсаж»",3.)
	elif id==STEADY: s.notice("Держи скорость в зелёной зоне 8 секунд")
	else: s.notice("Три арки   •   Нажимай гудок в зелёной зоне")

func reset():
	mode = NONE
	result_time = 0.

func finish(s,won: bool):
	if won:
		wins += 1
		s.cash += REWARD[mode]
		result = "%s   •   +%d ₽"%[NAMES[mode],REWARD[mode]]
		if mode==DUEL:
			if best<=0. or clock<best: best = clock
			result = "Победа за %.1f с   •   +350 ₽"%clock
	else: result = ["","Соперник финишировал первым","Время вышло","Пропущена арка"][mode]
	result_time = 3.3
	mode = NONE

func green() -> bool:
	return mode==SIGNAL and not scored and gate<=gate_span and gate>0.

func horn():
	if green():
		scored = true
		count += 1

func tick(s,dt: float,metres: float):
	result_time = maxf(0.,result_time-dt)
	if mode==NONE: return
	if s.off>0.: reset(); return
	clock += dt
	travelled += metres
	match mode:
		DUEL:
			var before := rival
			var power: float = Line.POWER[s.kind]*(1.11+.17*sin(clock*.81))
			rival_speed = move_toward(rival_speed,Line.DIAL_KMH[s.kind]/3.6+7.,dt*power)
			var incline := Line.slope(s.distance-travelled+rival)
			rival += rival_speed*dt/sqrt(1.+incline*incline)
			if travelled>=TRACK or rival>=TRACK:
				var our_fraction := (TRACK-(travelled-metres))/maxf(.000001,metres)
				var their_fraction := (TRACK-before)/maxf(.000001,rival-before)
				finish(s,our_fraction<=their_fraction)
		STEADY:
			held = minf(8.,held+dt) if absf(s.kmh-cruise)<=5. else maxf(0.,held-dt*1.6)
			if held>=7.999: finish(s,true)
			elif clock>55.: finish(s,false)
		SIGNAL:
			gate -= metres
			gate_span = maxf(96.,s.speed*1.45)
			if gate<=0.:
				if not scored: finish(s,false)
				elif count==3: finish(s,true)
				else:
					gate = maxf(390.,s.speed*4.4)
					scored = false

func summary(s) -> String:
	match mode:
		DUEL:
			return "Финиш  %d м     /     Отрыв  %+d м"%[ceili(TRACK-travelled),roundi(travelled-rival)]
		STEADY: return "%d–%d км/ч   •   %.1f / 8 с   •   %d с"%[int(cruise)-5,int(cruise)+5,held,ceili(55.-clock)]
		SIGNAL:
			if scored: return "Сигнал принят   •   %d из 3"%count
			return ("ГУДОК   •   " if green() else "Арка %d/3   •   "%(count+1))+"%d м"%ceili(gate)
	return result
