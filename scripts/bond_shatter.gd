extends RefCounted

const GLASS_COLORS := [Color("dcf6ff"), Color("a6e2fc"), Color("bbaaff"), Color("806bb5")]
var shards: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

func add_bond(start: Vector2, end: Vector2) -> void:
	var direction := start.direction_to(end)
	var normal := direction.orthogonal()
	var columns := clampi(ceili(start.distance_to(end) / 8.0), 6, 18)
	var previous_top := start - normal * 4.5
	var previous_bottom := start + normal * 4.5
	for column in range(1, columns + 1):
		var point := start.lerp(end, float(column) / columns)
		var top := point - normal * rng.randf_range(3.0, 6.0)
		var bottom := point + normal * rng.randf_range(3.0, 6.0)
		_add_shard(previous_top, previous_bottom, top, direction, -normal)
		_add_shard(previous_bottom, bottom, top, direction, normal)
		previous_top = top
		previous_bottom = bottom

func add_radial(radius: float, tint: Color) -> void:
	var points := PackedVector2Array()
	for index in 12:
		var angle := TAU * index / 12.0
		points.append(Vector2.from_angle(angle) * radius * rng.randf_range(0.82, 1.0))
	for index in points.size():
		var outer := points[index]
		var next := points[(index + 1) % points.size()]
		var middle := (outer + next) * rng.randf_range(0.20, 0.30)
		var outward := (outer + next).normalized()
		var color := tint.lerp(Color("ce98ff"), rng.randf_range(0.05, 0.65))
		_add_shard(middle, outer, next, outward.orthogonal(), outward, color.lightened(0.16))
		_add_shard(Vector2.ZERO, outer, middle, outward.orthogonal(), outward, color.darkened(0.18))

func _add_shard(a: Vector2, b: Vector2, c: Vector2, direction: Vector2, normal: Vector2, tint := Color.TRANSPARENT) -> void:
	var center := (a + b + c) / 3.0
	shards.append({
		"center": center,
		"corners": PackedVector2Array([a - center, b - center, c - center]),
		"velocity": normal * rng.randf_range(26.0, 112.0) + direction * rng.randf_range(-48.0, 48.0),
		"spin": rng.randf_range(-8.0, 8.0),
		"color": GLASS_COLORS[rng.randi_range(0, GLASS_COLORS.size() - 1)] if tint == Color.TRANSPARENT else tint,
	})

func draw(canvas: CanvasItem, elapsed: float, opacity: float) -> void:
	var spread := (1.0 - exp(-2.8 * elapsed)) / 2.8
	for shard in shards:
		var center: Vector2 = shard.center + shard.velocity * spread + Vector2.DOWN * elapsed * elapsed * 22.0
		var points := PackedVector2Array()
		for corner: Vector2 in shard.corners:
			points.append(center + corner.rotated(shard.spin * elapsed))
		var color: Color = shard.color
		canvas.draw_colored_polygon(points, Color(color, opacity))
		canvas.draw_line(points[0], points[1], Color(0.92, 0.96, 1.0, opacity * 0.75), 1.0, true)
