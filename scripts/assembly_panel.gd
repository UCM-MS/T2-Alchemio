extends VBoxContainer
signal return_requested
signal completed(result: Dictionary)
signal new_collection_requested
signal collection_requested
signal menu_requested
signal unstable_completed(id: String)
signal discovery_requested(id: String)
const UI = preload("res://scripts/workspace_ui.gd")
const DragPreview = preload("res://scripts/molecule_drag_preview.gd")
const BoardScene = preload("res://scenes/assembly_board.tscn")
const HelpDialog = preload("res://scripts/help_dialog.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const CONTROLS_HELP := """Ľavé tlačidlo
Potiahni atóm alebo molekulu. Ak má atóm otvorené elektrónové vrstvy, presunie sa iba on. Prvý klik ukáže vonkajšiu vrstvu, druhý všetky vrstvy a tretí ich skryje.

Pravé tlačidlo
Potiahni z jedného atómu na druhý a pusť. Opakovaním pridáš druhú a tretiu čiaru väzby.

Odstránenie väzby
Klikni na čiaru a použi tlačidlo Odstrániť väzbu alebo kláves Delete.

Inventár
Potiahni voľný atóm alebo rozpoznanú molekulu do inventára vľavo. Kartu môžeš potiahnuť späť na plochu. Do laboratória sa prenesie iba obsah inventára."""
const DUET_IMAGE = preload("res://assets/hydrogen_duet.svg")
const BOND_HELP := """Vľavo má každý vodík vo svojej jedinej vrstve jeden elektrón. Vpravo ich vodíky zdieľajú ako spoločný pár. Každý si započíta oba elektróny (duet). Jeden spoločný pár tvorí jednu jednoduchú kovalentnú väzbu H–H.

Pri skladaní spočítaj červené bodky na vonkajšej vrstve. Vodík potrebuje do duetu 2 elektróny. Pri kyslíku, dusíku a uhlíku pomáha pravidlo oktetu (8 elektrónov): kyslíku zvyčajne chýbajú 2, dusíku 3 a uhlíku 4. Dvojitá väzba zdieľa dva páry, trojitá tri."""
var board: Control
var status: Label
var notice: Label
var workspace: HBoxContainer
var stock: VBoxContainer
var stock_names := {}
var controls: VBoxContainer
var finish_button: Button
var confirmation: ConfirmationDialog
var result_page: VBoxContainer
var delete_button: Button
var result: Dictionary = {}
var heading: Label
var canvas_label: Label
var assembly_goal: Label
var goal_list: VBoxContainer
var goal_cards: Dictionary = {}
var research: RefCounted
var collection_button: Button
var back_button: Button
var tutorial_mode := false
var instability_dialog: AcceptDialog
var instability_text: Label
var unstable_discovery_id := ""

func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var tabs := UI.nav(self, "Skladanie", true)
	tabs["Menu"].pressed.connect(func(): menu_requested.emit())
	collection_button = tabs["Kolekcia"]
	collection_button.disabled = false
	collection_button.pressed.connect(func(): board.cancel_interaction(); collection_requested.emit())
	back_button = tabs["Hracia plocha"]
	back_button.disabled = false
	back_button.pressed.connect(func(): board.cancel_interaction(); return_requested.emit())
	var page := UI.page(self)
	page.add_theme_constant_override("separation", 32)
	heading = UI.heading(page, "PRACOVNÁ PLOCHA", "Skladanie molekúl")
	var help: Button = tabs["Pomoc"]
	workspace = UI.row(page, 12)
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stock_panel := UI.panel(workspace)
	stock_panel.custom_minimum_size.x = 244
	var tray := UI.column(stock_panel, 14)
	UI.label(tray, "INVENTÁR", 13, UI.MUTED, true)
	var stock_hint := UI.label(tray, "Potiahni atóm alebo molekulu medzi plochou a inventárom.", 13, UI.MUTED)
	stock_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.divider(tray)
	UI.label(tray, "DOSTUPNÉ ČASTICE", 13, UI.MUTED, true)
	stock = UI.scroll_column(tray)
	for item in AlphaCatalog.stock_items(AlphaCatalog.load_data()):
		stock_names[item.id] = item.name
	var canvas := UI.panel(workspace, UI.CANVAS)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := UI.column(canvas, 0)
	canvas_label = UI.label(center, "MOLEKULÁRNA PLOCHA", 13, UI.MUTED, true)
	var sidebar := UI.panel(workspace)
	sidebar.custom_minimum_size.x = 246
	controls = UI.column(sidebar, 8)
	var goal_heading := UI.row(controls, 6)
	var goal_title := UI.label(goal_heading, "CIEĽ SKLADANIA", 13, UI.MUTED, true)
	goal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assembly_goal = UI.label(goal_heading, "", 13, UI.MUTED)
	UI.divider(controls)
	UI.label(controls, "Objav tieto látky", 13, UI.MUTED)
	goal_list = UI.scroll_column(controls)
	delete_button = UI.button(controls, "×    Odstrániť väzbu")
	delete_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	delete_button.hide()
	delete_button.pressed.connect(func(): board.delete_selected_bond())
	var help_dialog := HelpDialog.new()
	add_child(help_dialog)
	help_dialog.illustration.texture = DUET_IMAGE
	var help_arrow := help_dialog.add_button("Kovalentná väzba →", true)
	help.pressed.connect(func():
		help_arrow.visible = not tutorial_mode
		help_arrow.text = "Kovalentná väzba →"
		help_dialog.illustration.hide()
		var message := CONTROLS_HELP
		if tutorial_mode:
			message = "Prvý klik na O ukáže vonkajšiu vrstvu, druhý všetky vrstvy a tretí ich skryje.\n\nMedzi dvoma O potiahni pravým tlačidlom dvakrát, aby vzniklo O₂. Červenú väzbu vyber kliknutím a zruš klávesom Delete.\n\nO₂ potiahni ľavým tlačidlom do inventára. Tretie O nechaj na ploche."
		help_dialog.open("Ovládanie", message)
	)
	help_arrow.pressed.connect(func():
		var show_bonds := help_dialog.title != "Kovalentná väzba"
		help_arrow.text = "← Ovládanie" if show_bonds else "Kovalentná väzba →"
		help_dialog.title = "Kovalentná väzba" if show_bonds else "Ovládanie"
		help_dialog.text_label.text = BOND_HELP if show_bonds else CONTROLS_HELP
		help_dialog.illustration.visible = show_bonds
		help_dialog.scroll.scroll_vertical = 0
	)
	board = BoardScene.instantiate()
	board.inventory_target = stock_panel
	board.inventory_changed.connect(_refresh_stock)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.changed.connect(_update_status)
	board.feedback.connect(_show_notice)
	board.bond_selection_changed.connect(func(has_selection: bool): delete_button.visible = has_selection)
	board.instability_changed.connect(func(running: bool):
		back_button.disabled = running or tutorial_mode
		collection_button.disabled = running or tutorial_mode
		help.disabled = running
	)
	board.unstable_completed.connect(_show_instability_result)
	center.add_child(board)
	notice = UI.label(center, "", 14, UI.MUTED)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_show_notice("")
	UI.label(controls, "VÝSLEDOK", 13, UI.MUTED, true)
	status = UI.label(controls, "", 13, UI.MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	finish_button = UI.button(controls, "Dokončiť skladanie")
	UI.primary(finish_button)
	finish_button.pressed.connect(request_finish)
	confirmation = ConfirmationDialog.new()
	confirmation.exclusive = true
	confirmation.title = "Dokončiť skladanie?"
	confirmation.ok_button_text = "Dokončiť"
	confirmation.cancel_button_text = "Ešte upraviť"
	confirmation.confirmed.connect(finalize_assembly)
	add_child(confirmation)
	result_page = VBoxContainer.new()
	result_page.add_theme_constant_override("separation", 20)
	result_page.hide()
	page.add_child(result_page)
	instability_dialog = AcceptDialog.new()
	instability_dialog.exclusive = true
	instability_dialog.ok_button_text = "Pokračovať"
	instability_dialog.add_theme_stylebox_override("panel", UI.box(UI.RARE_PANEL, UI.RARE, 16, 16, 2))
	var message_scroll := ScrollContainer.new()
	message_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	message_scroll.custom_minimum_size = Vector2(490, 190)
	instability_dialog.add_child(message_scroll)
	var message := UI.column(message_scroll, 12)
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	instability_text = UI.label(message, "", 16, UI.TEXT)
	instability_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instability_dialog.add_button("Pozrieť v kolekcii", true).pressed.connect(func():
		instability_dialog.hide()
		discovery_requested.emit(unstable_discovery_id)
	)
	add_child(instability_dialog)

func _show_instability_result(id: String) -> void:
	for substance in research.catalog.substances:
		if substance.id != id:
			continue
		unstable_discovery_id = id
		unstable_completed.emit(id)
		instability_dialog.title = "Pozor · " + str(substance.display_formula)
		instability_text.text = "Správne poskladaný model · skrytý objav v kolekcii\n\n" + str(substance.fact)
		instability_dialog.popup_centered(Vector2i(560, 270))
		return

func begin(records: Array[Dictionary]) -> void:
	board.load_atoms(records)
	_refresh_stock()

func configure_tutorial() -> void:
	tutorial_mode = true
	board.configure_tutorial()
	heading.text = "Skladanie O₂"
	canvas_label.text = "KOVALENTNÉ VÄZBY"
	assembly_goal.text = "O₂"
	var hint := UI.label(goal_list, "Zostav O₂. Tretie O nechaj na ploche.", 14, UI.TEXT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back_button.disabled = true
	collection_button.disabled = true

func tutorial_stock() -> Dictionary:
	var products := {}
	for item in board.graph.packed_items.values():
		products[item.stock_id] = products.get(item.stock_id, 0) + 1
	return products

func tutorial_ready_to_finish() -> bool:
	return tutorial_stock() == TutorialContent.ASSEMBLY_PRODUCTS and board.graph.bonds.is_empty()

func configure_goals(progress: RefCounted) -> void:
	research = progress
	var targets: Array = research.catalog.progression[research.stage_id()].assembly_targets
	assembly_goal.text = "%d látok" % targets.size() if targets.size() >= 5 else "%d látky" % targets.size()
	for id in targets:
		for substance in research.catalog.substances:
			if substance.id != id:
				continue
			var padding := 6 if targets.size() >= 5 else 9
			var card := UI.panel(goal_list, UI.CARD, padding, 14)
			card.custom_minimum_size.y = 45 if targets.size() >= 5 else 50
			var line := UI.row(card, 8)
			UI.badge(line, substance.display_formula, 33 if targets.size() >= 5 else 35)
			var title := UI.label(line, substance.name, 14, UI.TEXT, true)
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var check_mark := UI.label(line, "✓", 16, UI.TEAL, true)
			check_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			goal_cards[id] = {"panel": card, "check": check_mark}
			break
	_refresh_goals()

func _refresh_goals() -> void:
	if research == null:
		return
	var products: Dictionary = board.graph.preview().products
	for id in goal_cards:
		var entry: Dictionary = goal_cards[id]
		var found: bool = research.researched.has(id) or products.has(id)
		if entry.check.visible != found or not entry.has("styled"):
			entry.panel.add_theme_stylebox_override("panel", UI.box(UI.ACTIVE if found else UI.CARD, UI.TEAL if found else UI.EDGE, 14, 9, 2))
			entry.check.visible = found
			entry.styled = true

func _refresh_stock() -> void:
	for child in stock.get_children():
		stock.remove_child(child)
		child.queue_free()
	if board.graph.packed_items.is_empty():
		var message := "Ľavým tlačidlom sem potiahni O₂." if tutorial_mode else "Inventár je prázdny."
		var hint := UI.label(stock, message, 13, UI.MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var stacks := {}
	for id in board.graph.packed_items:
		var item: Dictionary = board.graph.packed_items[id]
		if not stacks.has(item.stock_id):
			stacks[item.stock_id] = []
		stacks[item.stock_id].append(id)
	var stock_ids := stacks.keys()
	stock_ids.sort_custom(func(first: String, second: String) -> bool:
		var first_size: int = board.graph.packed_items[stacks[first][0]].atoms.size()
		var second_size: int = board.graph.packed_items[stacks[second][0]].atoms.size()
		return first < second if first_size == second_size else first_size < second_size)
	for stock_id in stock_ids:
		var first: int = stacks[stock_id][0]
		var formula: String = board.graph.packed_items[first].formula
		var card := UI.panel(stock, UI.CARD, 10, 18)
		card.add_theme_stylebox_override("panel", UI.stock_card_style())
		card.custom_minimum_size.y = 72
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		card.tooltip_text = "Potiahni jednu položku späť na voľné miesto na ploche."
		card.set_drag_forwarding(_drag_stored.bind(first, card), Callable(), Callable())
		var line := UI.row(card, 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.badge(line, formula, 42)
		var detail := UI.column(line, 3)
		detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var title := UI.label(detail, stock_names[stock_id], 15, UI.TEXT, true)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var kind := "ATÓM" if board.graph.packed_items[first].atoms.size() == 1 else "MOLEKULA"
		UI.label(detail, "%s  ·  ×%d" % [kind, stacks[stock_id].size()], 11, UI.MUTED)

func _drag_stored(_point: Vector2, id: int, card: Control) -> Variant:
	if not board.graph.packed_items.has(id):
		return null
	var preview := DragPreview.new(board.graph.packed_items[id], board.positions, board.RADIUS)
	card.set_drag_preview(preview)
	return {"board": board, "id": id}

func _show_notice(message: String) -> void:
	notice.text = message if not message.is_empty() else "Väzby vznikajú potiahnutím medzi atómami."

func _update_status() -> void:
	if status == null:
		return
	var counts := {}
	for item in board.graph.packed_items.values():
		counts[item.formula] = counts.get(item.formula, 0) + 1
	var portions := PackedStringArray()
	for formula in counts:
		portions.append("%s × %d" % [formula, counts[formula]])
	var prefix := "V inventári: " if tutorial_mode else "Do laboratória: "
	status.text = "Atómy na ploche: %d\n%s" % [
		board.graph.atoms.size(), prefix + ", ".join(portions) if not portions.is_empty() else "V inventári: 0"]
	_refresh_goals()
	finish_button.disabled = not _can_finish()

func _can_finish() -> bool:
	if board.graph.finalized or not board.unstable_group.is_empty():
		return false
	if tutorial_mode:
		return tutorial_ready_to_finish()
	return not board.graph.atoms.is_empty() or not board.graph.packed_items.is_empty()

func request_finish() -> void:
	if not _can_finish():
		return
	board.cancel_interaction()
	if not tutorial_mode and not board.graph.atoms.is_empty():
		confirmation.dialog_text = "Na ploche zostáva %d atómov vrátane atómov v molekulách. Zahodia sa. Do laboratória prenesieš iba položky v inventári (%d)." % [board.graph.atoms.size(), board.graph.packed_items.size()]
		confirmation.popup_centered(Vector2i(540, 180))
	else:
		finalize_assembly()

func finalize_assembly() -> void:
	if board.graph.finalized or not board.unstable_group.is_empty() or (tutorial_mode and not tutorial_ready_to_finish()):
		return
	result = board.graph.finalize()
	confirmation.hide()
	if tutorial_mode:
		board.queue_redraw()
		_refresh_stock()
		_update_status()
		completed.emit(result.duplicate(true))
		return
	workspace.hide()
	result_page.show()
	heading.text = "Výsledok skladania"
	for id in result.products:
		_label(result_page, "%s × %d" % [stock_names[id], result.products[id]], 23)
	if result.products.is_empty():
		_label(result_page, "Inventár bol prázdny.", 21)
	_label(result_page, "Odhodené atómy: %d" % result.discarded_atoms.size(), 18)
	_label(result_page, "Porcie boli pridané do zásoby.", 17)
	var next := _button(result_page, "Nový zber")
	next.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	next.pressed.connect(func(): new_collection_requested.emit())
	completed.emit(result.duplicate(true))

func _label(parent: Node, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func _button(parent: Node, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	return button
