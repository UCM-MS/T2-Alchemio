extends Node2D

enum Cue { CHARGE, VOLLEY, WATER, SHUTDOWN }

const RATE := 22050
const DURATION := [0.8, 0.35, 0.42, 1.65]
const GAIN_DB := [-9.0, -6.0, -6.0, -6.0]

static var samples: Dictionary[int, AudioStreamWAV] = {}
var players: Dictionary[int, AudioStreamPlayer2D] = {}

func play_charge(duration: float) -> void:
	if duration > 0.0:
		_play(Cue.CHARGE, DURATION[Cue.CHARGE] / duration)

func play_volley() -> void:
	if players.has(Cue.CHARGE):
		players[Cue.CHARGE].stop()
	_play(Cue.VOLLEY)

func play_water() -> void:
	_play(Cue.WATER)

func play_shutdown() -> void:
	if players.has(Cue.CHARGE):
		players[Cue.CHARGE].stop()
	_play(Cue.SHUTDOWN)

func stop_all() -> void:
	for player: AudioStreamPlayer2D in players.values():
		player.stop()

func _play(cue: Cue, pitch := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	if not players.has(cue):
		if not samples.has(cue):
			samples[cue] = _synthesize(cue)
		var player := AudioStreamPlayer2D.new()
		player.stream = samples[cue]
		player.max_distance = 1450.0
		player.attenuation = 0.8
		player.volume_db = GAIN_DB[cue]
		add_child(player)
		players[cue] = player
	players[cue].pitch_scale = pitch
	players[cue].play()

static func _synthesize(cue: Cue) -> AudioStreamWAV:
	var duration: float = DURATION[cue]
	var frames := roundi(RATE * duration)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	# Sound generation must not change the random sequence of the encounter.
	var rng := RandomNumberGenerator.new()
	rng.seed = 713
	var hiss := 0.0
	for i in frames:
		var t := float(i) / RATE
		var u := t / duration
		var sample := 0.0
		match cue:
			Cue.CHARGE:
				# Increasing pitch and pulse rate lead into the locked volley.
				var phase := TAU * t * (245.0 + 145.0 * u * u)
				var pulse := 0.72 + 0.28 * sin(TAU * t * (3.0 + 3.5 * u))
				sample = (0.50 * sin(phase) + 0.19 * sin(phase * 2.01)) * pulse * sqrt(u)
			Cue.VOLLEY:
				var thump := TAU * (94.0 * t + 5.0 * (1.0 - exp(-52.0 * t)))
				sample = (0.61 * sin(thump) + 0.24 * sin(2.04 * thump)) * exp(-12.0 * t)
			Cue.WATER:
				hiss = lerpf(hiss, rng.randf_range(-1.0, 1.0), 0.54)
				var drop := TAU * t * (425.0 + 1370.0 * t)
				sample = (0.52 * hiss + 0.27 * sin(drop)) * exp(-13.0 * t)
				sample += 0.17 * sin(TAU * 1740.0 * t) * exp(-8.0 * t)
			Cue.SHUTDOWN:
				# Spinning down, resolving into a soft open fifth.
				var rotor := TAU * t * (325.0 - 157.0 * u)
				var chime := sin(TAU * 293.66 * t) + 0.7 * sin(TAU * 440.0 * t)
				sample = 0.37 * sin(rotor) * exp(-2.7 * t)
				sample += 0.30 * chime * smoothstep(0.16, 0.42, t) * (1.0 - u)
		var fade := smoothstep(0.0, 0.003, t) * smoothstep(0.0, 0.025, duration - t)
		pcm.encode_s16(i * 2, roundi(sample * fade * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
