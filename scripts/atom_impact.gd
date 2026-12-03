extends Node2D

const BondShatter = preload("res://scripts/bond_shatter.gd")
const SOUND_PATH := "res://assets/atom_impact.wav"
const DURATION := 0.55
static var impact_sound: AudioStreamWAV
var fragments := BondShatter.new()
var elapsed := 0.0
var duration: float

func _init(radius: float, tint: Color, effect_duration: float = DURATION) -> void:
	duration = effect_duration
	fragments.add_radial(radius, tint)
	z_index = 4

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if impact_sound == null:
		if FileAccess.file_exists(SOUND_PATH):
			impact_sound = AudioStreamWAV.load_from_file(SOUND_PATH)
		elif ResourceLoader.exists(SOUND_PATH, "AudioStreamWAV"):
			impact_sound = load(SOUND_PATH)
	if impact_sound != null:
		var player := AudioStreamPlayer2D.new()
		player.stream = impact_sound
		player.volume_db = -6.0
		add_child(player)
		player.play()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= duration:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var fragment_time := elapsed * DURATION / duration
	var opacity := 1.0 - smoothstep(0.09, DURATION, fragment_time)
	var flash := 1.0 - smoothstep(0.0, 0.18, elapsed)
	if flash > 0.0:
		draw_arc(Vector2.ZERO, 15.0 + elapsed * 135.0, 0.0, TAU, 40, Color(0.82, 0.62, 1.0, flash), 2.0, true)
	fragments.draw(self, fragment_time, opacity)
