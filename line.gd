extends RefCounted
const GAP := 960.
const LOOP := 5760.
const NAMES = ["Сити","Белый бор","Причал","Янтарная","Глубина","Высота"]
const PLACES = ["Стеклянный вокзал","Зимний лес","Морской порт","Красные скалы","Подземная линия","Горное озеро"]
const TINT = ["24a899","bb3936","2571ab","cc6634","7947c4","3d9d67"]
const SWING = [114.,-161.,93.,-137.,102.,-183.]
const TRACK = [0.,-6.1,-12.2,-18.3]
const ROSTER = ["Искра","Сапфир","Метеор","Ретро 82","Патруль"]
const TYPE = ["Электричка","Экспресс","Скоростной","Пригородный","Полиция"]
const HULL = ["d9e3df","fbf4e3","292d3a","234739","e3ebf2"]
const PAINT = ["e34c36","2583ba","f4a64d","f6c683","1754d2"]
# Baseline scale of the touch slider. It never limits traction.
const DIAL_KMH = [170,228,302,139]
static func speed_text(value: float) -> String:
	if value<1.e6: return str(roundi(value))
	var exponent := floori(log(value)/log(10.))
	return "%.1fe%d"%[value/pow(10.,exponent),exponent]
const POWER = [1.73,2.1,2.55,1.42]
const BRAKE = [2.4,2.92,3.54,2.05]
const GRIP = [1.,1.16,1.43,.88]
const LENGTH = [4,5,4,3]
static func segment(d: float) -> int:
	return posmod(floori(d/GAP),6)
static func phase(d: float) -> float:
	return clampf((fposmod(d,GAP)-120.)/720.,0.,1.)
static func lateral(d: float) -> float:
	return SWING[segment(d)]*.5*(1.-cos(phase(d)*TAU))
static func slope(d: float) -> float:
	return SWING[segment(d)]*PI/720.*sin(phase(d)*TAU)
static func yaw(d: float) -> float:
	return -atan(slope(d))
static func point(d: float,lane:=0.) -> Vector3:
	var a := yaw(d)
	return Vector3(lateral(d)+lane*cos(a),0.,-d-lane*sin(a))
static func curvature(d: float) -> float:
	var u := phase(d)
	if u<=0. or u>=1.: return 0.
	return SWING[segment(d)]*2.*PI*PI/(720.*720.)*cos(u*TAU)/pow(1.+slope(d)*slope(d),1.5)
static func position_near(d: float,ref: float) -> float:
	return ref+wrapf(d-ref,-LOOP*.5,LOOP*.5)
