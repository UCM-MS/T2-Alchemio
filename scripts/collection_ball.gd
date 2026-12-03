extends Node2D

const RADIUS := 16.0
const WAVE_SAMPLES := 36
const WAVELENGTH := 24.0
const WAVE_SPEED := TAU * 2.4
const FLIGHT_SOUND_PATH := "res://assets/gamma_flight.wav"
const CLASH_SOUND_PATH := "res://assets/gamma_clash.wav"
const TAIL_X := -43.0
static var flight_sound: AudioStreamWAV
static var clash_sound: AudioStreamWAV
var velocity := Vector2.ZERO
var barrier_deflected := false
var wave_phase := 0.0
var flight_audio_enabled := false
var flight_player: AudioStreamPlayer2D
var dissolve_elapsed := -1.0
var dissolve_duration: float
var dissolve_heading := 0.0

func begin_dissolve(contact: Vector2, incoming_direction: Vector2, duration: float, play_sound: bool) -> void:
	set_flight_sound_enabled(false)
	dissolve_elapsed = 0.0
	dissolve_duration = duration
	dissolve_heading = incoming_direction.angle() if velocity.is_zero_approx() else velocity.angle()
	position = contact - Vector2.from_angle(dissolve_heading) * RADIUS
	if play_sound and DisplayServer.get_name() != "headless":
		if clash_sound == null:
			if FileAccess.file_exists(CLASH_SOUND_PATH):
				clash_sound = AudioStreamWAV.load_from_file(CLASH_SOUND_PATH)
			elif ResourceLoader.exists(CLASH_SOUND_PATH, "AudioStreamWAV"):
				clash_sound = load(CLASH_SOUND_PATH)
		if clash_sound != null:
			var player := AudioStreamPlayer2D.new()
			player.position.x = RADIUS
			player.position = player.position.rotated(dissolve_heading)
			player.stream = clash_sound
			player.max_distance = 700.0
			player.volume_db = -4.0
			add_child(player)
			player.play()
	queue_redraw()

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
	if dissolve_elapsed >= 0.0:
		dissolve_elapsed += delta
		if dissolve_elapsed >= dissolve_duration:
			queue_free()
			return
	wave_phase = fposmod(wave_phase + WAVE_SPEED * delta, TAU)
	queue_redraw()

func _draw() -> void:
	var dissolving := dissolve_elapsed >= 0.0
	var dissolved := clampf(dissolve_elapsed / dissolve_duration, 0.0, 1.0) if dissolving else 0.0
	draw_set_transform(Vector2.ZERO, dissolve_heading if dissolving else velocity.angle())
	var travel := (RADIUS - TAIL_X) * dissolved
	var wave := PackedVector2Array()
	var front := PackedVector2Array()
	for index in range(WAVE_SAMPLES + 1):
		var fraction := float(index) / WAVE_SAMPLES
		var x := lerpf(TAIL_X, RADIUS - travel, fraction)
		var progress := inverse_lerp(TAIL_X, RADIUS, x)
		var envelope := smoothstep(0.0, 0.48, progress) * (1.0 - 0.65 * smoothstep(0.86, 1.0, progress))
		var y := 11.5 * envelope * sin(TAU * x / WAVELENGTH - wave_phase)
		if dissolving:
			y *= 1.0 - smoothstep(0.78, 1.0, fraction)
		var point := Vector2(x + travel, y)
		wave.append(point)
		if progress >= 14.0 / WAVE_SAMPLES:
			front.append(point)
	var opacity := 1.0 - smoothstep(0.68, 1.0, dissolved)
	draw_polyline(wave, Color(0.67, 0.45, 0.95, 0.28 * opacity), 9.0, true)
	draw_polyline(wave, Color(0.67, 0.45, 0.95, 0.67 * opacity), 2.0, true)
	if front.size() > 1:
		draw_polyline(front, Color(0.81, 0.61, 1.0, opacity), 4.0, true)
		draw_polyline(front, Color(0.97, 0.91, 1.0, opacity), 1.6, true)
	if dissolving:
		var spark := opacity * (0.65 + 0.35 * sin(wave_phase * 3.0))
		draw_circle(Vector2(RADIUS, 0.0), 7.0 * opacity, Color(0.78, 0.48, 1.0, 0.38 * spark), true, -1.0, true)
		draw_circle(Vector2(RADIUS, 0.0), 3.0 * opacity, Color(1.0, 0.92, 1.0, spark), true, -1.0, true)
