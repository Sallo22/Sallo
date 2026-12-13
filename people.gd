extends Node3D
const Form = preload("res://surface.gd")
const SKIN = ["d39a78","ebbc9e","a56546","daab83","865441","e7a97f"]
const HAIR = ["3c2a23","382d29","141515","875436","312123","c4935e","553424"]
const JACKETS = ["b4956e","585552","75415a","38615c","96473b","295777","b4b1a3","2b3441","c97f37","515737"]
const PANTS = ["2c3748","3d5060","525253","24252d"]
const NAVY = "192944"
const BADGE = "ffcc79"
const IVORY = "eee7db"
const BLACK = "191c24"
const ROLES = ["","Контролёр","Охрана","Полиция","Касса","Машинист"]
static var library := {}
var role := 0
var variant := 0
var skin: String
var hair: String
var coat: String
var pants: String
var torso: MeshInstance3D
var head: MeshInstance3D
var legs := []
var knees := []
var arms := []
var elbows := []
var phase := 0.0
var seated := false
var health := 100
var flash := 0.0
var fright := 0.0
var response := 0.0
var fallen := 0.0
var notice := 0.0
var chat_left := 0.0
var stagger := Vector3.ZERO
var anchor := Vector3.ZERO
var pinned := false
var bruise: MeshInstance3D
var lids: MeshInstance3D
var jaw: MeshInstance3D
var looking := false
var shadow: MeshInstance3D
var wave := 0.0

func part(parent: Node3D,center: Vector3,key: String,build: Callable) -> MeshInstance3D:
	if not library.has(key):
		var form := Form.new()
		build.call(form)
		library[key] = form.finish()
	var m := MeshInstance3D.new()
	m.mesh = library[key]
	parent.add_child(m)
	m.position = center
	m.visibility_range_end = 63.0
	return m

func make(id: int, job := 0):
	variant = posmod(id,15)
	role = job
	skin = SKIN[(variant+job)%SKIN.size()]
	hair = HAIR[(variant*3+job)%HAIR.size()]
	coat = JACKETS[variant%JACKETS.size()] if role==0 else ["","8b2739","343d42",NAVY,"277873","314775"][role]
	pants = PANTS[variant%PANTS.size()] if role==0 else NAVY
	var pattern := str(variant)+"_"+str(role)
	torso = part(self,Vector3(0,0.919,0),"body"+pattern,body_mesh)
	head = part(torso,Vector3(0,0.586,0.013),"face"+pattern,face_mesh)
	head.visibility_range_end = 63
	bruise = part(head,Vector3(0.048,0.12,0.091),"bruise",mark_face)
	bruise.hide()
	jaw = part(head,Vector3(0,0.076,0.099),"mouth",mouth)
	jaw.visibility_range_end = 10
	lids = part(head,Vector3(0,0.14,0.10),"lids"+skin,eyelids)
	lids.visibility_range_end = 5.2
	lids.hide()
	bruise.visibility_range_end = 9
	shadow = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.14,0.79)
	var dark := ShaderMaterial.new()
	dark.shader = preload("res://shade.gdshader")
	quad.material = dark
	shadow.mesh = quad
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	shadow.position.y = 0.028
	for s in [-1,1]:
		var leg := part(self,Vector3(s*0.094,0.915,0),"leg"+pants,thigh_mesh)
		legs.append(leg)
		knees.append(part(leg,Vector3(0,-0.43,0),"calf"+pants+str(role>0),calf_mesh))
		var arm := part(torso,Vector3(s*0.216,0.485,0),"sleeve"+coat,sleeve_mesh)
		arms.append(arm)
		elbows.append(part(arm,Vector3(0,-0.295,0),"hand"+skin+coat,forearm_mesh))
	var height := 0.935+posmod(id*19,15)*0.009
	if role>0: height = 0.98 if role==1 else 1.035
	scale = Vector3(0.94+posmod(id,5)*0.035,height,height)
	phase = id*1.347
	pose(0,0)

func eyelids(f: Form):
	for s in [-1,1]:
		f.oval(Vector3(s*0.036,0,0.002),Vector3(0.018,0.009,0.005),skin)
		f.oval(Vector3(s*0.036,-0.002,0.006),Vector3(0.015,0.002,0.002),BLACK)

func mouth(f: Form):
	f.oval(Vector3.ZERO,Vector3(0.019,0.002,0.004),"663937")
func mark_face(f: Form):
	f.oval(Vector3.ZERO,Vector3(0.024,0.012,0.005),"87525b",Vector3(0,0.42,0.17))
func thigh_mesh(f: Form):
	f.shape(Vector3.ZERO,[[-0.48,0.018,0.022],[-0.45,0.074,0.079],[-0.4,0.078,0.09],[-0.37,0.074,0.085],[-0.18,0.092,0.105],[-0.035,0.103,0.126],[0.051,0.078,0.09],[0.063,0.01,0.01]],pants)

func calf_mesh(f: Form):
	f.shape(Vector3.ZERO,[[-0.422,0.044,0.052],[-0.396,0.077,0.083],[-0.364,0.067,0.077],[-0.344,0.071,0.078],[-0.28,0.065,0.068],[-0.146,0.078,0.093,-0.016],[-0.05,0.074,0.079],[0.014,0.071,0.087],[0.054,0.01,0.013]],pants)
	var shoe := BLACK if role>0 else "504a43"
	f.shape(Vector3(0,-0.437,0.052),[[-0.042,0.003,0.003],[-0.04,0.069,0.139],[-0.012,0.07,0.14],[0.008,0.066,0.134],[0.024,0.01,0.01]],BLACK if role>0 else IVORY,Vector3.ZERO,14,0.78)
	f.shape(Vector3(0,-0.439,0.04),[[-0.015,0.068,0.136],[0.02,0.068,0.133],[0.05,0.066,0.096,-0.03],[0.08,0.063,0.073,-0.04],[0.086,0.01,0.01]],shoe)

func sleeve_mesh(f: Form):
	f.shape(Vector3.ZERO,[[-0.344,0.02,0.02],[-0.31,0.062,0.064],[-0.268,0.068,0.071],[-0.242,0.063,0.068],[-0.078,0.078,0.091],[0.004,0.076,0.085],[0.048,0.049,0.064],[0.065,0.008,0.018]],coat)
	if role==1:
		f.shape(Vector3.ZERO,[[-0.176,0.075,0.082],[-0.155,0.078,0.085]],BADGE)
	if role==2:
		f.shape(Vector3.ZERO,[[-0.19,0.073,0.081],[-0.15,0.077,0.084]],"c1cbbe")
	if role==3:
		f.shape(Vector3.ZERO,[[-0.178,0.076,0.081],[-0.11,0.078,0.088]],"263b68")
		f.shape(Vector3.ZERO,[[-0.163,0.077,0.083],[-0.15,0.078,0.086]],"d04b54")

func forearm_mesh(f: Form):
	f.shape(Vector3.ZERO,[[-0.269,0.036,0.034],[-0.263,0.051,0.048],[-0.225,0.05,0.046],[-0.213,0.058,0.055],[-0.11,0.069,0.066],[-0.035,0.069,0.07],[0.018,0.062,0.064],[0.044,0.018,0.018]],coat)
	if role>0:
		f.shape(Vector3.ZERO,[[-0.242,0.055,0.051],[-0.232,0.057,0.053]],BADGE if role!=2 else IVORY)
		f.shape(Vector3.ZERO,[[-0.225,0.055,0.053],[-0.217,0.059,0.057]],BLACK)
	else:
		f.shape(Vector3.ZERO,[[-0.244,0.054,0.051],[-0.224,0.056,0.051]],Color(coat).lightened(0.14).to_html(false))
	f.oval(Vector3(0,-0.319,0),Vector3(0.036,0.089,0.048),skin)
	f.oval(Vector3(0,-0.312,0.041),Vector3(0.02,0.044,0.018),skin,Vector3(-0.3,0,0))

func body_mesh(f: Form):
	f.shape(Vector3.ZERO,[[-0.09,0.11,0.075],[-0.057,0.18,0.127],[0.06,0.184,0.131],[0.12,0.147,0.12]],pants)
	f.shape(Vector3.ZERO,[[0.50,0.063,0.064],[0.66,0.059,0.057]],skin)
	f.shape(Vector3.ZERO,[[-0.032,0.1,0.10],[-0.02,0.197,0.148],[0.033,0.197,0.148],[0.048,0.203,0.152],[0.19,0.173,0.134],[0.33,0.198,0.149],[0.435,0.22,0.138],[0.493,0.226,0.115],[0.535,0.176,0.089],[0.559,0.081,0.077],[0.56,0.022,0.023]],coat,Vector3.ZERO,18,0.84)
	f.shape(Vector3.ZERO,[[0.505,0.099,0.095],[0.559,0.103,0.087],[0.588,0.079,0.082]],coat if not role else IVORY)
	for side in [-1,1]:
		f.oval(Vector3(side*0.12,0.123,0.111),Vector3(0.013,0.075,0.009),BLACK,Vector3(0,0,-0.31*side))
		if role>0:
			f.oval(Vector3(side*0.152,0.53,0),Vector3(0.065,0.015,0.04),NAVY)
			f.oval(Vector3(side*0.146,0.545,0),Vector3(0.021,0.005,0.022),BADGE)
			f.oval(Vector3(side*0.104,0.37,0.135),Vector3(0.06,0.015,0.008),BLACK)
	f.oval(Vector3(0,0.256,0.145),Vector3(0.005,0.253,0.008),BLACK)
	if role>0:
		for s in [-1,1]:
			f.oval(Vector3(0.056*s,0.461,0.121),Vector3(0.031,0.083,0.022),IVORY,Vector3(0,0,-0.512*s))
			f.oval(Vector3(0.081*s,0.44,0.121),Vector3(0.031,0.096,0.023),Color(coat).lightened(0.087).to_html(false),Vector3(0,0,-0.455*s))
		for y in [0.147,0.211,0.275]:
			f.oval(Vector3(0,y,0.144),Vector3(0.009,0.009,0.007),BADGE)
		f.oval(Vector3(0,0.408,0.152),Vector3(0.021,0.12,0.012),NAVY if role!=3 else BLACK)
		f.oval(Vector3(0.105,0.334,0.14),Vector3(0.026,0.036,0.009),BADGE)
		f.oval(Vector3(-0.10,0.414,0.128),Vector3(0.05,0.014,0.011),IVORY)
		f.shape(Vector3.ZERO,[[0.052,0.204,0.156],[0.095,0.20,0.154]],BLACK,Vector3.ZERO,16,0.84)
		f.oval(Vector3(0,0.073,0.157),Vector3(0.041,0.023,0.009),STEEL_COLOR)
	elif variant%3!=1:
		f.shape(Vector3(0,0.255,-0.166),[[-0.20,0.09,0.05],[-0.18,0.158,0.082],[0.125,0.156,0.094],[0.211,0.12,0.066],[0.229,0.01,0.01]],"272e3b",Vector3.ZERO,14,0.65)
		for s in [-1,1]:
			f.oval(Vector3(0.133*s,0.349,0.124),Vector3(0.024,0.171,0.025),"272e3b",Vector3(-0.07,0,0.115*s))
			f.oval(Vector3(0.129*s,0.469,0.071),Vector3(0.024,0.091,0.026),"272e3b",Vector3(-0.85,0,0))
	else:
		f.oval(Vector3(0,0.493,-0.108),Vector3(0.153,0.089,0.094),coat)

	if not role and variant%4==0:
		var scarf: String = ["ca885b","e7c89a","af4840","608b98"][variant/4]
		f.shape(Vector3.ZERO,[[0.506,0.101,0.111],[0.529,0.136,0.124],[0.557,0.132,0.116],[0.568,0.145,0.122],[0.598,0.081,0.075]],scarf,Vector3(0,0,0.087),18)
		f.oval(Vector3(-0.066,0.409,0.155),Vector3(0.055,0.155,0.018),scarf,Vector3(-0.271,0,-0.117))
	elif not role and variant%4==1:
		f.shape(Vector3.ZERO,[[0.17,0.186,0.154],[0.20,0.189,0.159],[0.21,0.194,0.157]],IVORY)
		f.shape(Vector3.ZERO,[[0.214,0.196,0.159],[0.23,0.199,0.162]],"273440")
	elif not role and variant%4==2:
		f.oval(Vector3(0.032,0.315,0.154),Vector3(0.027,0.328,0.015),"222b38",Vector3(0,0,-0.566))
		f.shape(Vector3(-0.065,0.18,0.168),[[-0.081,0.085,0.049],[-0.062,0.14,0.06],[0.063,0.14,0.055],[0.086,0.112,0.041]],"27333b",Vector3(0,0,-0.219),14,0.47)
		f.oval(Vector3(-0.063,0.209,0.225),Vector3(0.062,0.007,0.006),IVORY,Vector3(0,0,-0.219))

const STEEL_COLOR = "96938d"
func face_mesh(f: Form):
	f.shape(Vector3.ZERO,[[0.012,0.025,0.027,0.04],[0.026,0.057,0.069,0.025],[0.065,0.079,0.088,0.011],[0.115,0.091,0.104],[0.16,0.09,0.11,-0.002],[0.202,0.089,0.11,-0.007],[0.24,0.069,0.088,-0.008],[0.256,0.036,0.059],[0.26,0.005,0.01]],skin,Vector3.ZERO,18)
	f.shape(Vector3(0,0.094,0.102),[[-0.001,0.012,0.009],[0.009,0.019,0.019,0.005],[0.021,0.014,0.017],[0.053,0.009,0.008],[0.069,0.006,0.006]],skin,Vector3(-0.11,0,0),14)
	if role==1 or (not role and variant%3==0):
		for s in [-1,1]:
			f.oval(Vector3(s*0.089,0.059,0.026),Vector3(0.015,0.139,0.039),hair,Vector3(0.10,0,0.034*s))
			f.oval(Vector3(s*0.095,0.096,0.025),Vector3(0.009,0.014,0.007),BADGE)
	f.oval(Vector3(0,0.078,0.101),Vector3(0.024,0.004,0.005),"994e43")
	f.oval(Vector3(0,0.074,0.101),Vector3(0.019,0.004,0.004),"bb7363")
	f.oval(Vector3(0,0.025,0.034),Vector3(0.063,0.018,0.05),Color(skin).darkened(0.22).to_html(false))
	if variant in [2,8,11]:
		f.shape(Vector3.ZERO,[[0.014,0.03,0.033,0.042],[0.022,0.061,0.079,0.025],[0.046,0.077,0.091,0.012],[0.071,0.084,0.093,0.007]],hair)
	for s in [-1,1]:
		f.oval(Vector3(0.09*s,0.121,-0.004),Vector3(0.015,0.03,0.021),skin)
		var eye_x: float = 0.036*s
		f.oval(Vector3(eye_x,0.144,0.094),Vector3(0.022,0.013,0.005),Color(skin).darkened(0.25).to_html(false))
		f.oval(Vector3(eye_x-0.001,0.141,0.104),Vector3(0.002,0.002,0.001),IVORY,Vector3.ZERO,6)
		f.oval(Vector3(eye_x,0.139,0.097),Vector3(0.017,0.006,0.005),"dfd8cc")
		f.oval(Vector3(eye_x,0.139,0.101),Vector3(0.006,0.006,0.003),BLACK)
		f.oval(Vector3(eye_x,0.145,0.101),Vector3(0.017,0.0025,0.004),hair)
		f.oval(Vector3(0.01*s,0.098,0.112),Vector3(0.005,0.003,0.005),"985c46")
		f.oval(Vector3(eye_x,0.155,0.098),Vector3(0.023,0.004,0.005),hair,Vector3(0,0,0.08*s))
	f.oval(Vector3(0,0.189,-0.046),Vector3(0.097,0.088,0.083),hair)
	f.oval(Vector3(0,0.228,0.009),Vector3(0.101,0.057,0.113),hair,Vector3(0,0,0.08))
	if role==1 or (role==0 and variant%3==0):
		f.oval(Vector3(0,0.112,-0.09),Vector3(0.091,0.163,0.071),hair)
		for s in [-1,1]: f.oval(Vector3(s*0.088,0.117,-0.023),Vector3(0.022,0.105,0.06),hair)
	if not role and variant in [3,5,8,13]:
		f.oval(Vector3(0,0.144,0.114),Vector3(0.025,0.0025,0.003),BLACK)
		for s in [-1,1]:
			var x: float = s*0.04
			for i in 12:
				var angle := TAU*i/12.0
				f.oval(Vector3(x+0.029*cos(angle),0.139+0.021*sin(angle),0.113),Vector3(0.002,0.009,0.002),BLACK,Vector3(0,0,angle),6)
			f.oval(Vector3(s*0.081,0.145,0.052),Vector3(0.003,0.003,0.066),BLACK,Vector3(0,-0.217*s,0))
	if not role and variant in [0,5,9]:
		f.shape(Vector3.ZERO,[[0.153,0.101,0.131],[0.169,0.112,0.133],[0.203,0.114,0.132],[0.209,0.107,0.123],[0.265,0.105,0.104],[0.306,0.076,0.072],[0.32,0.008,0.007]],"363b4b" if variant!=9 else "ae613d", Vector3.ZERO,18)
	elif role in [1,2,3,5] or (role==0 and variant%3==1):
		var fabric := coat if role!=3 else "13213a"
		f.shape(Vector3.ZERO,[[0.184,0.106,0.123],[0.22,0.109,0.126],[0.265,0.126,0.135],[0.291,0.101,0.109],[0.301,0.002,0.002]],fabric)
		f.oval(Vector3(0,0.193,0.104),Vector3(0.099,0.013,0.078),BLACK,Vector3(0.13,0,0))
		if role>0:
			f.shape(Vector3.ZERO,[[0.207,0.11,0.127],[0.218,0.111,0.128]],"c25247" if role==3 else BADGE)
			f.oval(Vector3(0,0.242,0.132),Vector3(0.018,0.022,0.006),BADGE)

func pose(dt: float, pace: float):
	phase += dt*(1.9+pace*3.1)
	flash = maxf(0,flash-dt)
	chat_left = maxf(0,chat_left-dt)
	lids.visible = fallen>0 or fposmod(phase+variant*0.393,10.72)<0.264
	jaw.scale.y = 1+absf(sin(chat_left*17))*3.8 if chat_left>0 else 1.0
	torso.rotation.x = -flash*0.94
	if fallen>0:
		pace = 0.0
		if seated:
			torso.rotation.x = 0.91
			torso.rotation.z = 0.36
		else:
			rotation.x = lerpf(rotation.x,-1.44,minf(dt*6.8,1))
	else: rotation.x = move_toward(rotation.x,0,dt*4)
	shadow.visible = not seated
	var stride := minf(1.0,pace*0.93)
	var swing := sin(phase)*stride
	torso.rotation.y = -0.10*swing
	torso.position.y = 0.919+sin(phase*2)*0.003
	head.rotation.y = sin(phase*0.35)*0.13 if not looking else 0.0
	head.rotation.x = cos(phase*0.38)*0.03
	for i in 2:
		var side := 2*i-1
		var knee_bend := maxf(0,side*cos(phase))*stride
		legs[i].rotation.x = -1.49 if seated else swing*side*0.39-0.04
		knees[i].rotation.x = 1.48 if seated else 0.063+0.59*knee_bend
		arms[i].rotation.z = side*0.081
		arms[i].rotation.x = -0.21 if seated else swing*side*0.31+0.09
		elbows[i].rotation.x = -1.08 if seated else -0.26-stride*0.15
	if response>0:
		var extension := sin(PI*clampf((0.58-response)/0.42,0,1))
		arms[0].rotation.x = -0.5-extension*0.99
		elbows[0].rotation.x = -1.88+1.79*extension
		arms[1].rotation.x = -0.65
		elbows[1].rotation.x = -1.75
	elif fright>0 and seated:
		for i in 2:
			arms[i].rotation.x = -0.84
			elbows[i].rotation.x = -1.86
	elif wave>0:
		wave -= dt
		arms[1].rotation.x = -1.1
		elbows[1].rotation.x = -1.35

func react(dt: float,game):
	if fallen>0:
		if not seated: position.y = 0.045
		return
	if notice>0.0:
		notice -= dt
		var point: Vector3 = game.eye.global_position-global_position
		head.rotation.y = clampf(wrapf(atan2(point.x,point.z)-global_rotation.y,-PI,PI),-0.84,0.84)*smoothstep(0.,0.4,notice)
	if response>0:
		var before := response
		response = maxf(response-dt,0)
		if before>0.38 and response<=0.38: game.crowd.counter(self)
	if fright>0:
		fright = maxf(0.0,fright-dt)
		if not seated and role==0:
			var diff := global_position.z-float(game.eye.global_position.z)
			stagger.z = clampf(stagger.z+(1 if diff>=0 else -1)*dt*2.7,-5.5,5.5)
			rotation.y = 0 if diff>=0 else PI
	elif not stagger.is_zero_approx():
		stagger = stagger.move_toward(Vector3.ZERO,dt*2.4)
	if role==0 and not seated:
		if fallen>0 or response>0 or wave>0:
			if not pinned:
				pinned = true
				anchor = position + stagger
				anchor.y = 0.01
			stagger = anchor-position
		elif pinned:
			pinned = false
			stagger = anchor-position
		position += stagger
		if game.platform:
			var here: float = game.train_z if get_parent()==game.world else 0.0
			var bound := 32.0 if get_parent()==game.world else 6.7
			var center: float = here if bound>10 else 4.0
			position.z = clampf(position.z,center-bound,center+bound)
		else:
			position.z = clampf(position.z,-29.3,31.0)
