extends Node
var synth := AudioStreamPlayer.new()
var wind := AudioStreamPlayer.new()
var hit := AudioStreamPlayer.new()
var chime := AudioStreamPlayer.new()
var electric := AudioStreamPlayer.new()
var muted := false
var phase := 0.
var previous := 0.
var previous_score := 0
var available := false

func wave(mode: int) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var frames := 22050 if mode<3 else 7500
	var raw := PackedByteArray()
	raw.resize(frames*2)
	var gust := 0.
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for i in frames:
		var t := float(i)/w.mix_rate
		var phi := TAU*49.*t
		gust = lerpf(gust,rng.randf_range(-1.,1.),.129)
		var y := 0.
		match mode:
			0:
				var p := phi+.11*sin(TAU*3.*t)
				y = .39*sin(p)+.21*sin(p*2.)+.105*sin(p*4.)+.11*sin(p*5.)+.08*sin(p*8.)+.31*gust
			1: y = .4*sin(3.*phi)+.12*sin(6.*phi)+.06*sin(12.*phi)+.2*gust
			2: y = gust
			3: y = (.66*sin((124.-173.*t)*TAU*t)+gust*1.35)*exp(-17.*t)
			4: y = .43*sin(686.*TAU*t)*exp(-13.*t)+(.33*sin(1029.*TAU*t)*exp(-12.*(t-.085)) if t>.085 else 0.)
		raw.encode_s16(i*2,roundi(clampf(y,-1.,1.)*31000))
	w.data = raw
	if mode<3:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = frames
	return w

func _ready():
	available = DisplayServer.get_name()!="headless"
	var all := [synth,electric,wind,hit,chime]
	for i in all.size():
		var a: AudioStreamPlayer = all[i]
		add_child(a)
		if not available: continue
		a.stream = wave(i)
		a.volume_db = -55.
		if i<3: a.play()
	chime.volume_db = -14.
	hit.volume_db = -14.

func silence(off: bool):
	muted = off
	AudioServer.set_bus_mute(0,muted)

func tick(sim,gas: float,live: bool,dt: float):
	if not available: return
	var target: float = .69+sim.speed*.085+gas*.52
	phase = lerpf(phase,target,1.-exp(-dt*5.7))
	synth.volume_db = (-21.+gas*5.) if live and sim.model!=1 else -75.
	synth.pitch_scale = maxf(.54,phase*(.79 if sim.model==2 else 1.))
	electric.volume_db = -28.+gas*6. if live and sim.model==1 else -75.
	electric.pitch_scale = .68+phase
	wind.volume_db = -42.+minf(25.,sim.speed) if live else -75.
	wind.pitch_scale = .73+sim.speed*.019
	if live and sim.thump>previous+.18:
		hit.pitch_scale = .78+.28*sim.thump
		hit.play()
		if OS.has_feature("ios") and sim.thump>.78: Input.vibrate_handheld(18)
	if live and sim.score>previous_score:
		chime.pitch_scale = .91+sim.combo*.067
		chime.play()
	previous = sim.thump
	previous_score = sim.score
