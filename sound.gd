extends Node
var emitters := []
var gusts: AudioStreamPlayer
var chime := 0
var signal_count := 0
var voices := PackedStringArray()
var said := 0
var knock := 0.
var door := false
var speech := true
var muted := false
var hit := 0.
var off := false
var voice_time := 0.

func audio(mode: int) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var frames := 44100 if mode<3 else 24255
	var raw := PackedByteArray()
	raw.resize(frames*2)
	var gust := 0.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7134
	for i in frames:
		var t := float(i)/w.mix_rate
		gust = lerpf(gust,rng.randf_range(-1.,1.),.156)
		var y := 0.
		match mode:
			0:
				var p := exp(-48*fposmod(t,.51))+exp(-50*fposmod(t+.404,.51))
				y = .17*sin(TAU*48.*t)+gust*(.48+p)+.22*sin(TAU*106.*t)*p+.054*sin(TAU*209.*t)
			1: y = .2*sin(TAU*(540.*t+74.*sin(TAU*t)))+.18*sin(TAU*(691.*t+71.*sin(TAU*t)))
			2: y = gust*.66+.1*sin(TAU*(t*1041.+4.*sin(18.*t)))
			3: y = (.37*sin(TAU*202.*t)+.24*sin(TAU*258.*t)+.14*sin(TAU*404.*t)+.07*sin(TAU*606.*t))*smoothstep(0.,.09,t)*(1.-smoothstep(.64,1.05,t))
			4: y = .43*sin(686.*TAU*t)*exp(-9.*t)+(.33*sin(1029.*TAU*t)*exp(-9.*(t-.23)) if t>.23 else 0.)
			5:
				var a := fmod(t,.22)
				if t<.66: y = (.69*sin(TAU*118.*a)+gust*1.52)*exp(-27.*a)
			6: y = gust*exp(-5.*t)+.55*sin(TAU*(173.*t-91.*t*t))*exp(-8.*t)
			7: y = gust*.55*sin(PI*t)+.18*sin(TAU*541.*t)*exp(-7.*t)
		raw.encode_s16(i*2,roundi(clampf(y,-1.,1.)*31000))
	w.data = raw
	if mode<3:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = frames
	return w

func _ready():
	if DisplayServer.get_name()=="headless": return
	for i in 8:
		var a := AudioStreamPlayer.new()
		add_child(a)
		a.stream = audio(i)
		a.volume_db = -70 if i<3 else -10.
		if i<3: a.play()
		emitters.append(a)
	gusts = AudioStreamPlayer.new()
	add_child(gusts)
	gusts.stream=emitters[2].stream
	gusts.volume_db=-70.
	gusts.pitch_scale=.74
	gusts.play()
	if OS.has_feature("ios"): voices = DisplayServer.tts_get_voices_for_language("ru")

func stop_all():
	for a in emitters: a.stop()
	if not emitters.is_empty(): gusts.stop()

func play(id: int,pitch:=1.):
	if emitters.is_empty() or muted: return
	emitters[id].pitch_scale = pitch
	emitters[id].play()

func mute(toggle: bool):
	muted = toggle
	AudioServer.set_bus_mute(0,muted)
	if muted and not voices.is_empty(): DisplayServer.tts_stop()

func update(s,driving: bool,dt: float):
	if emitters.is_empty(): return
	emitters[0].pitch_scale = minf(3.4,.57+s.speed*.024)
	emitters[0].volume_db = (-41.+minf(s.speed*.83,24.)) if driving else -70.
	emitters[1].volume_db = (-12.-s.police_gap*.108) if driving and s.patrol else -70.
	emitters[2].volume_db = -58.+41.*s.squeal if driving else -70.
	var wind: float = clampf(s.speed/45.,0.,1.)*float(s.doors)*float(s.venting)
	var loudness: float = minf(1.,wind+s.rain_strength*.44)
	gusts.volume_db = linear_to_db(.0003+loudness*.21) if driving else -70.
	gusts.pitch_scale = .68+wind*.31
	if not driving: return
	if s.challenge.wins>chime or s.challenge.count>signal_count: play(4,1.46)
	signal_count=s.challenge.count
	chime=s.challenge.wins
	knock -= dt
	if s.walk==1. and s.knocking and knock<=0.:
		play(5)
		knock = 2.67
	if s.opening!=door:
		door = s.opening
		play(7,.98 if door else .82)
		if door: play(4)
	if s.feather>hit or (not off and s.off>0.): play(6)
	off = s.off>0.
	hit = s.feather
	if s.line_serial!=said and not muted and speech and not voices.is_empty():
		said = s.line_serial
		if s.talk_time>0.:
			DisplayServer.tts_speak(s.previous_line,voices[s.talker%voices.size()],82,.88+.05*(s.talker%6),1.04 if s.stress<40 else 1.17,0,true)
