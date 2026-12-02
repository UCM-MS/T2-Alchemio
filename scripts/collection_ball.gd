extends Node2D

const RADIUS := 16.0
const WAVE_SAMPLES := 36
const WAVELENGTH := 24.0
const WAVE_SPEED := TAU * 2.4
var velocity := Vector2.ZERO
var wave_phase := 0.0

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
