extends RefCounted
# Route chainage in metres. Only the two short legs and the tunnel have bends.
const MARK = [0.,3200.,4160.,7520.,8480.,9600.]
const SPAN = [3200.,960.,3360.,960.,1120.,2880.]
const LOOP := 12480.
const STRAIGHT = ["Городская прямая","","Морской мост","","","Озёрная прямая"]
const NAMES = ["Сити","Белый бор","Причал","Янтарная","Глубина","Высота"]
const PLACES = ["Стеклянный вокзал","Зимний лес","Морской порт","Красные скалы","Подземная линия","Горное озеро"]
const TINT = ["24a899","bb3936","2571ab","cc6634","7947c4","3d9d67"]
const SWING = [0.,-161.,0.,-137.,102.,0.]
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
	var m := fposmod(d,LOOP)
	if m<MARK[3]:
		if m<MARK[1]: return 0
		return 1 if m<MARK[2] else 2
	if m<MARK[4]: return 3
	return 4 if m<MARK[5] else 5
static func ahead(d: float) -> float:
	var i := segment(d)
	return floorf(d/LOOP)*LOOP+MARK[i]+SPAN[i]
static func nearest(d: float) -> float:
	var i := segment(d)
	var here: float = floorf(d/LOOP)*LOOP+MARK[i]
	return here if d-here<SPAN[i]*.5 else here+SPAN[i]
static func station(d: float) -> int:
	return segment(nearest(d))
static func straight_left(d: float) -> float:
	var i := segment(d)
	if SWING[i]!=0.: return 0.
	var remaining := ahead(d)-d
	if i==5: remaining+=SPAN[0]
	return remaining
static func phase(d: float) -> float:
	return clampf((fposmod(d,LOOP)-MARK[segment(d)]-120.)/720.,0.,1.)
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
	var i := segment(d)
	var swing: float = SWING[i]
	if swing==0.: return 0.
	var u: float = (fposmod(d,LOOP)-MARK[i]-120.)/720.
	if u<=0. or u>=1.: return 0.
	var grade := swing*PI/720.*sin(u*TAU)
	return swing*2.*PI*PI/(720.*720.)*cos(u*TAU)/pow(1.+grade*grade,1.5)
static func position_near(d: float,ref: float) -> float:
	return ref+wrapf(d-ref,-LOOP*.5,LOOP*.5)
