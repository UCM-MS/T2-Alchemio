extends Node2D

const RADIUS := 16.0
const WAVE_SAMPLES := 36
const WAVELENGTH := 24.0
const WAVE_SPEED := TAU * 2.4
const FLIGHT_SOUND_PATH := "res://assets/gamma_flight.wav"
static var flight_sound: AudioStreamWAV
var velocity := Vector2.ZERO
var wave_phase := 0.0
var flight_audio_enabled := false
var flight_player: AudioStreamPlayer2D

func set_flight_sound_enabled(enabled: bool) -> void:
	if flight_audio_enabled == enabled:
		return
	flight_audio_enabled = enabled
	if DisplayServer.get_name() == "headless":
		return
	if not enabled:
		if flight_player != null:
			flight_player.stop()
		return
	if flight_player == null:
		if flight_sound == null:
			if FileAccess.file_exists(FLIGHT_SOUND_PATH):
				flight_sound = AudioStreamWAV.load_from_file(FLIGHT_SOUND_PATH)
			elif ResourceLoader.exists(FLIGHT_SOUND_PATH, "AudioStreamWAV"):
				flight_sound = load(FLIGHT_SOUND_PATH)
			if flight_sound == null:
				return
			flight_sound.loop_end = roundi(flight_sound.get_length() * flight_sound.mix_rate)
			flight_sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		flight_player = AudioStreamPlayer2D.new()
		flight_player.stream = flight_sound
		flight_player.max_distance = 480.0
		flight_player.attenuation = 1.4
		flight_player.panning_strength = 1.9
		flight_player.volume_db = -11.0
		add_child(flight_player)
	flight_player.play(fmod(float(get_instance_id()), 100.0) / 100.0)

func _process(delta: float) -> void:
	wave_phase = fposmod(wave_phase + WAVE_SPEED * delta, TAU)
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, velocity.angle())
	var wave := PackedVector2Array()
	for index in range(WAVE_SAMPLES + 1):
		var progress := float(index) / WAVE_SAMPLES
		var x := lerpf(-43.0, RADIUS, progress)
		var envelope := smoothstep(0.0, 0.48, progress) * (1.0 - 0.65 * smoothstep(0.86, 1.0, progress))
		var y := 11.5 * envelope * sin(TAU * x / WAVELENGTH - wave_phase)
		wave.append(Vector2(x, y))
	var front := wave.slice(14)
	draw_polyline(wave, Color("#ac72f348"), 9.0, true)
	draw_polyline(wave, Color("#ac72f3aa"), 2.0, true)
	draw_polyline(front, Color("#cf9bff"), 4.0, true)
	draw_polyline(front, Color("#f8e9ff"), 1.6, true)
