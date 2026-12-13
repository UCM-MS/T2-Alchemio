extends RefCounted

const INTAKE_OFFSET := 19.0
const INTAKE_HALF_WIDTH := 11.0

# Local +X follows the robot. One reversible timeline drives the grille, pod and tip.
static func draw(canvas: CanvasItem, origin: Vector2, factor: float, extension: float, sucking := true, tint := Callable()) -> void:
	var opening := smoothstep(0.0, 0.42, extension)
	if opening < 1.0:
		_draw_intake(canvas, origin, factor, opening, sucking, tint)
	var pod := smoothstep(0.06, 0.54, extension)
	if pod <= 0.001:
		return
	var slide := smoothstep(0.32, 0.90, extension)
	var flare := smoothstep(0.64, 1.0, extension)
	var ink := _color(Color("102838"), tint)
	var blue := _color(Color("137aa6"), tint)
	var aqua := _color(Color("34e2eb"), tint)
	var pearl := _color(Color("edfffa"), tint)
	var shadow := _color(Color("7db9c6"), tint)
	var pivot := origin + Vector2(17, 0) * factor
	var scale := factor * pod
	var tip := 4.0 + 16.0 * slide + 1.3 * sin(PI * flare)
	if slide > 0.0:
		# Water channel, two sliding enamel covers and the illuminated front rim.
		_line(canvas, pivot, scale, Vector2.ZERO, Vector2(tip, 0), ink, 14)
		_line(canvas, pivot, scale, Vector2.ZERO, Vector2(tip, 0), blue, 10)
		_line(canvas, pivot, scale, Vector2.ZERO, Vector2(tip, 0), aqua, 4)
		_line(canvas, pivot, scale, Vector2.ZERO, Vector2(tip, -0.5), pearl, 1)
		for side: float in [-1.0, 1.0]:
			var end := Vector2(6.0 + 8.0 * slide, side * 4.5)
			_line(canvas, pivot, scale, Vector2(1, side * 5.3), end, ink, 6)
			_line(canvas, pivot, scale, Vector2(1, side * 5.3), end, pearl if side < 0 else shadow, 3.2)
		var lip := Vector2(0, 4.5 + 2.4 * flare)
		var head := Vector2(tip, 0)
		_line(canvas, pivot, scale, head - lip, head + lip, ink, 6.4)
		lip.y -= 1.7
		_line(canvas, pivot, scale, head - lip, head + lip, blue.lerp(aqua, flare), 3.2)
		_line(canvas, pivot, scale, head - lip, head - lip * 0.24, pearl, 3.2)
	# Domed water cell with a large, high-contrast droplet for the field scale.
	canvas.draw_circle(pivot, 10.4 * scale, ink, true, -1.0, true)
	canvas.draw_circle(pivot, 8.6 * scale, shadow, true, -1.0, true)
	canvas.draw_arc(pivot, 7.7 * scale, 2.85, 5.8, 24, pearl, 1.8 * scale, true)
	canvas.draw_circle(pivot, 6.9 * scale, ink, true, -1.0, true)
	canvas.draw_circle(pivot, 5.8 * scale, blue, true, -1.0, true)
	canvas.draw_arc(pivot, 5.0 * scale, 0.35, 2.64, 18, aqua, 1.4 * scale, true)
	var drop := pivot + Vector2(0, 0.95) * scale
	canvas.draw_circle(drop, 2.85 * scale, pearl, true, -1.0, true)
	canvas.draw_colored_polygon(PackedVector2Array([
		pivot + Vector2(0, -4.8) * scale, drop + Vector2(2.5, -1.3) * scale,
		drop - Vector2(2.5, 1.3) * scale]), pearl)
	canvas.draw_circle(drop + Vector2(1, 0.8) * scale, 0.8 * scale, aqua, true, -1.0, true)
	if extension > 0.42 and extension < 1.0:
		# Bubbles trace the same short path in reverse when folding away.
		var t := (extension - 0.42) / 0.58
		for i in 3:
			var side := 1.0 if i == 1 else -1.0
			var offset := Vector2(tip + (4 + 3 * i) * t, side * (3 + 9 * t - i * 2))
			var radius := (1.2 + i * 0.32) * sin(t * PI) * factor
			canvas.draw_circle(pivot + offset * factor, radius, aqua, true, -1.0, true)
			canvas.draw_circle(pivot + offset * factor - Vector2.ONE * radius * 0.3, radius * 0.38, pearl, true, -1.0, true)

static func _draw_intake(canvas: CanvasItem, origin: Vector2, factor: float, opening: float, sucking: bool, tint: Callable) -> void:
	var ink := _color(Color("162432"), tint)
	var light := _color(Color("ff9d45") if sucking else Color("b28764"), tint)
	var half := INTAKE_HALF_WIDTH * (1.0 - opening)
	var split := opening * 12.0
	var base := origin + Vector2(-4.0 * opening, 0) * factor
	for side: float in [-1.0, 1.0]:
		var inner := Vector2(21, side * split)
		var outer := Vector2(21, side * (split + half))
		_line(canvas, base, factor, inner - Vector2(4, 0), outer - Vector2(4, 0), ink, 8)
		_line(canvas, base, factor, inner, inner.lerp(outer, 9.0 / 11.0), light, 2)
		for i in 3:
			var tooth := inner.lerp(outer, i * 4.0 / 11.0)
			_line(canvas, base, factor, tooth - Vector2(5, 0), tooth - Vector2(1, 0), light, 1.5 * (1.0 - opening))

static func _color(color: Color, tint: Callable) -> Color:
	return tint.call(color) if tint.is_valid() else color

static func _line(canvas: CanvasItem, origin: Vector2, factor: float, a: Vector2, b: Vector2, color: Color, width: float) -> void:
	canvas.draw_line(origin + a * factor, origin + b * factor, color, width * factor, true)
