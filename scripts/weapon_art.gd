extends RefCounted

const INTAKE_OFFSET := 19.0
const INTAKE_HALF_WIDTH := 11.0

static func draw(canvas: CanvasItem, origin: Vector2, factor: float, water: bool, sucking := true, tint := Callable()) -> void:
	if not water:
		var grille := Rect2(INTAKE_OFFSET - 6.0, -INTAKE_HALF_WIDTH, 8.0, INTAKE_HALF_WIDTH * 2.0)
		canvas.draw_rect(Rect2(origin + grille.position * factor, grille.size * factor), _color(Color("162432"), tint))
		var light := _color(Color("ff9d45") if sucking else Color("b28764"), tint)
		for y in range(-8, 9, 4):
			_line(canvas, origin, factor, Vector2(16.0, y), Vector2(20.0, y), light, 1.5)
		_line(canvas, origin, factor, Vector2(21.0, -9.0), Vector2(21.0, 9.0), light, 2.0)
		return
	var outline := _color(Color("172d42"), tint)
	var steel := _color(Color("438daa"), tint)
	var highlight := _color(Color("9be9ff"), tint)
	var mount := origin + Vector2(15, 0) * factor
	canvas.draw_circle(mount, 9.0 * factor, outline, true, -1.0, true)
	canvas.draw_circle(mount, 6.7 * factor, steel, true, -1.0, true)
	_line(canvas, origin, factor, Vector2(16, 0), Vector2(30, 0), outline, 13.0)
	_line(canvas, origin, factor, Vector2(18, 0), Vector2(28, 0), steel, 8.0)
	_line(canvas, origin, factor, Vector2(18, -2.7), Vector2(27, -2.7), highlight, 1.6)
	_line(canvas, origin, factor, Vector2(30, -5.0), Vector2(30, 5.0), outline, 5.0)
	_line(canvas, origin, factor, Vector2(30, -4.0), Vector2(30, 4.0), highlight, 2.1)

static func _color(color: Color, tint: Callable) -> Color:
	return tint.call(color) if tint.is_valid() else color

static func _line(canvas: CanvasItem, origin: Vector2, factor: float, a: Vector2, b: Vector2, color: Color, width: float) -> void:
	canvas.draw_line(origin + a * factor, origin + b * factor, color, width * factor, true)
