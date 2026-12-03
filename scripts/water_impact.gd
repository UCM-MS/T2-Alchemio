extends Node2D

const BondShatter = preload("res://scripts/bond_shatter.gd")
const POP_DURATION := 0.32
const SHARDS_HOLD := 1.0
const SHARDS_FADE := 0.75
const POP_SOUND := "res://assets/water_bubble_pop.wav"
const BOND_SOUND := "res://assets/bond_shatter.wav"
static var samples := {}

var shatter := BondShatter.new()
var elapsed := 0.0
var pop_radius := 0.0

func _ready() -> void:
	z_index = 4
	if DisplayServer.get_name() == "headless":
		return
	var path := POP_SOUND if pop_radius > 0.0 else BOND_SOUND
	if not samples.has(path):
		if FileAccess.file_exists(path):
			samples[path] = AudioStreamWAV.load_from_file(path)
		elif ResourceLoader.exists(path, "AudioStreamWAV"):
			samples[path] = load(path)
	var stream: AudioStream = samples.get(path)
	if stream != null:
		var player := AudioStreamPlayer2D.new()
		player.stream = stream
		player.volume_db = -5.0
		add_child(player)
		player.play()

func _process(delta: float) -> void:
	elapsed += delta
	var duration := POP_DURATION if pop_radius > 0.0 else SHARDS_HOLD + SHARDS_FADE
	if elapsed >= duration:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	if pop_radius <= 0.0:
		shatter.draw(self, elapsed, 1.0 - smoothstep(SHARDS_HOLD, SHARDS_HOLD + SHARDS_FADE, elapsed))
		return
	var alpha := 1.0 - elapsed / POP_DURATION
	for i in 12:
		var ray := Vector2.from_angle(i * TAU / 12.0)
		var point := ray * (pop_radius + elapsed * (54.0 + 5.0 * (i % 3)))
		draw_circle(point, 1.1 + alpha * 1.8, Color(0.66, 0.98, 0.92, alpha), true, -1.0, true)
