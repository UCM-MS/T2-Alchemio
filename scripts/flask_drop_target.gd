extends Control
signal portion_dropped(id: String)
var inventory: RefCounted
var accepted_substances: Array[String] = []
var can_load: Callable
var highlighted := false

func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	var accepted: bool = inventory != null and data is Dictionary and data.get("type") == "laboratory_portion" and data.get("inventory") == inventory and inventory.stock.get(data.get("id"), 0) > 0
	if accepted and not accepted_substances.is_empty():
		accepted = data.id in accepted_substances
	if accepted and can_load.is_valid():
		accepted = can_load.call(data.id)
	if highlighted != accepted:
		highlighted = accepted
		queue_redraw()
	return accepted

func _drop_data(position: Vector2, data: Variant) -> void:
	if _can_drop_data(position, data):
		portion_dropped.emit(data.id)
	highlighted = false
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END or what == NOTIFICATION_MOUSE_EXIT:
		highlighted = false
		queue_redraw()
