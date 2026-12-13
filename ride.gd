extends RefCounted
# Game units are metres and seconds. Positive pitch raises the virtual front wheel.
const TITLES = ["RUSH 14","VOLT E","AXIS 17"]
const TOP = [23.,27.,31.]
const DRIVE = [9.6,12.4,11.0]
const COST = [0,280,610]
const LIMIT_X := 48.0
const LIMIT_Z := 104.
const RAMPS = [[0.,35.,9.,8.,1.68],[-22.,-18.,11.,10.,2.55],[22.,-47.,10.,-9.,1.98],[0.,-80.,13.,12.,3.18],[-28.,74.,10.,-9.,2.16],[25.,55.,11.,-12.,3.2],[-1.,-18.,12.,-7.,1.32]]
const GATES = [Vector2(0,48),Vector2(0,19),Vector2(-20,-2),Vector2(-22,-45),Vector2(-12,-94),Vector2(19,-94),Vector2(24,-20),Vector2(25,41),Vector2(22,79),Vector2(-6,87)]
var model := 0
var upgrades := [0,0,0]
var pos := Vector3(0,0,76)
var speed := 0.
var yaw := 0.
var pitch := 0.
var omega := 0.
var steer := 0.
var lean := 0.
var lift := 0.
var spring := 0.
var air := false
var air_time := 0.
var pitch_air := 0.
var trick := 0.
var spin := 0.
var spin_bias := 1.
var trick_id := 0
var trick_done := false
var trick_next := 0
var track := 0.
var wheelie := 0.
var longest := 0.
var score := 0
var pending := 0.
var combo := 1
var expiry := 0.
var combo_time := 0.
var message := ""
var message_time := 0.
var crash := 0.
var coins := 0
var gate := 0
var laps := 0
var elapsed := 0.
var timed := false
var done := false
var windup := 0.
var thump := 0.
var prev_ramp := -1
var altitude := 0.
var angle_base := 0.
var travel := 0.
var marks := 0
var last_gate := 0.

func reset(race: bool):
	pos = Vector3(0,0,76)
	yaw = 0.
	speed = 0.
	steer = 0.
	track = 0.
	longest = 0.
	score = 0
	coins = 0
	gate = 0
	laps = 0
	marks = 0
	elapsed = 0.
	travel = 0.
	last_gate = 0.
	timed = race
	done = false
	message_time = 0.
	combo_time = 0.
	windup = 0.
	thump = 0.
	clear_pose()

func clear_pose():
	air = false
	air_time = 0.
	trick = 0.
	trick_done = false
	trick_next = 0
	spin = 0.
	omega = 0.
	pitch = 0.
	pitch_air = 0.
	lean = 0.
	spring = 0.
	lift = 0.
	wheelie = 0.
	crash = 0.
	altitude = 0.
	angle_base = 0.
	prev_ramp = -1
	combo = 1
	expiry = 0.
	pending = 0.

func forward() -> Vector3:
	return Vector3(-sin(yaw),0,-cos(yaw))

func checkpoint() -> Vector2:
	return GATES[gate]

func report(s: String,sec:=1.15):
	message = s
	message_time = sec

func recover():
	clear_pose()
	speed = 0.
	pos.y = 0.
	pos.x = clampf(pos.x,-41.,41.)
	pos.z = clampf(pos.z,-96.,96.)
	if absf(pos.x)>38 or absf(pos.z)>93: yaw = atan2(pos.x,pos.z)
	if ramp_at(pos)>=0:
		var r: Array = RAMPS[ramp_at(pos)]
		pos.z = r[1]+r[3]*0.79
		yaw = 0. if r[3]>0 else PI
	windup = 0.

func fall():
	if crash>0: return
	crash = 1.16
	pending = 0.
	expiry = 0.
	combo = 1
	wheelie = 0.
	trick = 0.
	spin = 0.
	report("Срыв",1.14)
	thump = 1.

func credit(points: float,what: String):
	var award := maxi(1,roundi(points*combo))
	score += award
	coins += maxi(1,int(award/(36. if what=="Ворота" else 15.)))
	combo_time = 3.8
	report(what+"   +"+str(award))
	combo = mini(combo+1,6)
	expiry = 3.8

func bank():
	if pending>=9.: credit(pending,"Вилли")
	pending = 0.
	wheelie = 0.

func perform(dir: float):
	if done or crash>0 or trick>0: return
	if air and not trick_done:
		trick_id = 3
		spin_bias = signf(dir) if dir!=0 else 1.
		trick = 0.001
		trick_done = true
	elif not air and pitch>0.38:
		trick_id = trick_next%3
		trick_next += 1
		trick = 0.001
	else:
		report("Трюк доступен в воздухе или на заднем колесе",1.6)

func ramp_at(q: Vector3) -> int:
	for i in RAMPS.size():
		var r: Array = RAMPS[i]
		if absf(q.x-r[0])<r[2]*0.5 and absf(q.z-r[1])<=absf(r[3])*0.5: return i
	return -1

func ramp_h(r: Array,z: float) -> float:
	var u := clampf(0.5-(z-r[1])/r[3],0.,1.)
	return r[4]*u*(0.62+0.38*u)

func step(dt: float,axes: Vector2,gas: float,brake: float):
	if done: return
	elapsed += dt
	message_time -= dt
	thump = move_toward(thump,0.,dt*3.1)
	if timed and elapsed>=90.:
		if crash<=0. and not air: bank()
		done = true
		return
	if crash>0.:
		crash -= dt
		lean = lerpf(lean,1.39,minf(1.,dt*6.))
		pitch = lerpf(pitch,0.,dt*4.)
		speed = move_toward(speed,0.,dt*25.)
		pos.y = maxf(0.,pos.y-dt*9.)
		if crash<=0.: recover()
		return
	if pitch<0.24 and not air: expiry -= dt
	if expiry<=0: combo = 1
	combo_time = move_toward(combo_time,0.,dt)
	if trick>0.:
		trick += dt/(0.66 if trick_id==3 else 0.92)
		if trick_id==3: spin = TAU*smoothstep(0.,1.,trick)*spin_bias
		if trick>=1.:
			if trick_id!=3 and pitch>0.27 and not air:
				pending += 84.
				report(["Одна рука","Кан-кан","Без рук"][trick_id])
			trick = 0.
			spin = 0.
	var cap: float = TOP[model]+upgrades[0]*1.3
	var power: float = DRIVE[model]+upgrades[0]*0.63
	if not air:
		var resist := 0.76+0.049*speed+power*0.80*pow(speed/cap,2)
		speed = clampf(speed+dt*(power*gas-resist-brake*(16.5+upgrades[2]*1.9)),0.,cap)
	steer = lerpf(steer,axes.x,1.-exp(-dt*8.))
	var turning := steer*minf(speed*0.70,2.18-speed*0.031)*(0.79 if pitch>0.37 else 1.)
	yaw -= dt*turning*(0.27 if air else 1.)
	lean = lerpf(lean,-steer*minf(speed*0.065,0.64),1.-exp(-dt*6.))
	track += dt*speed/0.314
	travel += dt*speed
	var prev_pos := pos
	pos += forward()*speed*dt
	if absf(pos.x)>LIMIT_X or absf(pos.z)>LIMIT_Z:
		pos.x = clampf(pos.x,-LIMIT_X,LIMIT_X)
		pos.z = clampf(pos.z,-LIMIT_Z,LIMIT_Z)
		if speed>10. or air:
			fall()
		else:
			yaw = atan2(pos.x,pos.z)
			speed *= 0.35
			report("Разворот")
		return
	var current := ramp_at(pos)
	var floor_y := 0.
	var incline := 0.
	if current>=0:
		var ramp: Array = RAMPS[current]
		floor_y = ramp_h(ramp,pos.z)
		var last_height := ramp_h(ramp,prev_pos.z)
		if not air and floor_y-prev_pos.y>0.32:
			fall()
			return
		incline = atan2(floor_y-last_height,maxf(0.001,speed*dt))
	if not air and prev_pos.y-floor_y>0.20:
		air = true
		air_time = 0.
		trick_done = false
		lift = maxf(0.,speed*sin(angle_base))*1.12
		pitch_air = pitch+angle_base
		omega = clampf(omega,-0.6,0.6)
		angle_base = 0.
	if air:
		air_time += dt
		lift -= 12.6*dt
		pos.y += lift*dt
		omega += dt*(axes.y*3.4-omega*2.9-pitch_air*3.4-0.43)
		pitch_air = clampf(pitch_air+omega*dt,-1.47,1.65)
		pitch = pitch_air
		if pos.y<=floor_y:
			pos.y = floor_y
			if absf(pitch)>1.11 or (trick>0. and trick_id==3 and trick<0.79):
				fall()
				return
			air = false
			angle_base = incline
			spring = minf(0.105,absf(lift)*0.009)
			thump = clampf(absf(lift)*0.077,0.15,0.83)
			pitch = maxf(0.,pitch)
			omega = -0.3
			spin = 0.
			trick = 0.
			if air_time>0.27: credit(air_time*82.+(220. if trick_done else 0.),"Вращение 360°" if trick_done else "Прыжок")
	else:
		angle_base = lerpf(angle_base,incline,1.-exp(-dt*17.))
		pos.y = floor_y
		var assist: float = upgrades[1]
		var target := maxf(axes.y,0.)*1.22*smoothstep(0.6,4.,speed)
		if axes.y>0.91 and pitch>1.0 and gas>0.5:
			windup = minf(1.,windup+dt*0.64)
		else: windup = maxf(0.,windup-dt*1.43)
		target += windup*(0.56-0.047*assist)
		target -= maxf(0.,-axes.y)*0.46+brake*0.5
		omega += ((target-pitch)*22.-omega*(6.4+assist*0.48))*dt
		pitch += omega*dt
		if pitch>1.47:
			fall()
			return
		if pitch<0.:
			if omega< -1.6:
				spring = 0.064
				thump = 0.43
			pitch = 0.
			omega = 0.
		if pitch>0.32 and speed>1.:
			wheelie += speed*dt
			pending += dt*(speed*(0.83+pitch)+3.)
			longest = maxf(longest,wheelie)
		elif pitch<0.12 or speed<0.9: bank()
	spring = move_toward(spring,0.,dt*0.39)
	prev_ramp = current
	altitude = pos.y-floor_y
	if timed and Vector2(pos.x,pos.z).distance_to(checkpoint())<5.4:
		if gate==GATES.size()-1: laps += 1
		gate = (gate+1)%GATES.size()
		last_gate = elapsed
		marks += 1
		credit(105. if gate else 420.,"Ворота" if gate else "Круг")
