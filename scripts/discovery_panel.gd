extends AcceptDialog

signal entry_selected(id: String)

const UI = preload("res://scripts/workspace_ui.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")
const POLYOXIDE_CARD := "polyoxide_collection"

var research: RefCounted
var current_id := ""
var pending: Array[String] = []
var catalog := Catalog.load_data()
var detail: VBoxContainer
var entries: VBoxContainer
var counter: Label
var search: LineEdit
var sections := {"Prvky": true, "Látky": true, "Skryté objavy": true}
var selected := ""
var selected_buttons := {}

func _ready() -> void:
	theme = UI.theme()
	# Individual entries must not resize the full-screen collection window.
	wrap_controls = false
	exclusive = true
	borderless = true
	title = "Kolekcia"
	ok_button_text = "Späť do hry"
	add_theme_stylebox_override("panel", UI.box(UI.BG, UI.BG, 0, 0, 0))
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)
	var page := UI.page(layout)
	var columns := UI.row(page, 26)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_stretch_ratio = 1.85
	columns.add_child(detail_scroll)
	detail = UI.column(detail_scroll, 12)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.alignment = BoxContainer.ALIGNMENT_CENTER
	var library := UI.column(columns, 12)
	library.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar := UI.row(library, 6)
	UI.label(bar, "Kolekcia", 16, UI.TEXT, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counter = UI.label(bar, "", 13, UI.MUTED)
	search = LineEdit.new()
	search.placeholder_text = "Hľadať v kolekcii"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_value: String): _refresh_list())
	library.add_child(search)
	entries = UI.scroll_column(library)
	get_parent().get_viewport().size_changed.connect(_fit_window)

func _fit_window() -> void:
	if visible:
		position = Vector2i.ZERO
		size = Vector2i(get_parent().get_viewport().get_visible_rect().size)

func _open() -> void:
	if not visible:
		popup(Rect2i(Vector2i.ZERO, Vector2i(get_parent().get_viewport().get_visible_rect().size)))
	_fit_window()

func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _substance_cards() -> Array:
	var cards: Array = []
	var polyoxide_ids := PackedStringArray()
	var polyoxides_unlocked := false
	for item in catalog.substances:
		if item.get("transient", false):
			polyoxide_ids.append(item.id)
			polyoxides_unlocked = polyoxides_unlocked or research.researched.has(item.id)
		elif research.researched.has(item.id):
			cards.append(item)
	if polyoxides_unlocked:
		cards.append({
			"id": POLYOXIDE_CARD,
			"name": "Polyoxid dvoch vodíkov",
			"formula": "H2O3+",
			"display_formula": "H₂O₃+",
			"model": "H–O–…–O–H",
			"fact": "Reťazec má aspoň tri atómy kyslíka a na každom konci jeden vodík. Pri rozpade na ploche prasknú väzby O–O.",
			"transient": true,
			"variants": polyoxide_ids,
		})
	return cards

func _refresh_list() -> void:
	_clear(entries)
	selected_buttons.clear()
	var cards := _substance_cards()
	var visible_total: int = catalog.elements.size()
	for item in catalog.substances:
		if not _is_hidden_discovery(item):
			visible_total += 1
	visible_total += cards.filter(_is_hidden_discovery).size()
	counter.text = "%d / %d objavené" % [cards.size() + research.available_elements.size(), visible_total]
	var matches := 0
	var query := search.text.strip_edges()
	for group in sections:
		var is_element: bool = group == "Prvky"
		var is_hidden_group: bool = group == "Skryté objavy"
		var items: Array = []
		for record in (catalog.elements if is_element else cards):
			if not is_element and _is_hidden_discovery(record) != is_hidden_group:
				continue
			if is_element and record.id not in research.available_elements:
				continue
			var formula: String = record.get("symbol", record.get("display_formula", ""))
			var terms := "%s %s %s" % [record.name, formula, record.get("formula", "")]
			if query.is_empty() or terms.containsn(query):
				items.append(record)
		matches += items.size()
		var expanded: bool = sections[group] or not query.is_empty()
		if items.is_empty() and (is_hidden_group or not query.is_empty()):
			continue
		var section := UI.button(entries, "%s   %s   ·   %d" % ["⌄" if expanded else "›", group.to_upper(), items.size()])
		section.alignment = HORIZONTAL_ALIGNMENT_LEFT
		section.disabled = items.is_empty() or not query.is_empty()
		if is_hidden_group:
			section.add_theme_color_override("font_color", UI.RARE)
		section.pressed.connect(_toggle_group.bind(group))
		if expanded:
			for item in items:
				_entry(item, is_element)
	if matches == 0:
		UI.label(entries, "Žiadne výsledky", 15, UI.MUTED)

func _is_hidden_discovery(item: Dictionary) -> bool:
	return item.get("hidden_discovery", false) or item.get("transient", false)

func _toggle_group(group: String) -> void:
	sections[group] = not sections[group]
	_refresh_list()

func _entry(item: Dictionary, is_element: bool) -> void:
	var symbol: String = item.symbol if is_element else item.display_formula
	var rare := _is_hidden_discovery(item)
	var button := UI.button(entries, "")
	button.custom_minimum_size.y = 51
	button.tooltip_text = item.name
	button.toggle_mode = true
	button.set_pressed_no_signal(item.id == selected)
	if rare:
		button.add_theme_stylebox_override("normal", UI.box(UI.RARE_PANEL, Color("795ca2"), 11, 9))
		button.add_theme_stylebox_override("hover", UI.box(Color("443358"), UI.RARE, 11, 9))
		button.add_theme_stylebox_override("pressed", UI.box(UI.RARE_PANEL, UI.RARE, 11, 9, 2))
	selected_buttons[item.id] = button
	var line := UI.row(button, 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 10
	line.offset_right = -10
	_badge(line, symbol, 42 if rare else 34, rare)
	var text := UI.column(line, 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.label(text, item.name, 15, UI.TEXT, true).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.label(text, "%s · prvok %03d" % [symbol, item.atomic_number] if is_element else symbol, 12, UI.RARE if rare else UI.MUTED)
	button.pressed.connect(_select_entry.bind(item, is_element))

func _select_entry(item: Dictionary, is_element: bool) -> void:
	current_id = item.id
	_display(item, is_element)
	entry_selected.emit(current_id)

func _display(item: Dictionary, is_element: bool, first := false) -> void:
	selected = item.id
	for id in selected_buttons:
		selected_buttons[id].set_pressed_no_signal(id == selected)
	_clear(detail)
	var line := UI.row(detail, 16)
	var symbol: String = item.symbol if is_element else item.display_formula
	var rare := _is_hidden_discovery(item)
	var image := CenterContainer.new()
	image.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(image)
	_badge(image, symbol, 172, rare)
	var divider := VSeparator.new()
	divider.custom_minimum_size.y = 230
	divider.add_theme_stylebox_override("separator", UI.box(UI.EDGE, UI.EDGE, 1, 1))
	line.add_child(divider)
	var info := UI.column(line, 10)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	if rare or first:
		UI.label(info, "SKRYTÝ OBJAV" if rare else "NOVÝ OBJAV", 13, UI.RARE if rare else UI.ACCENT, true)
	var name_label := UI.label(info, item.name, 28, UI.TEXT, true)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var metadata: String
	var description: String
	if is_element:
		metadata = "Prvok · Atómové číslo %d" % item.atomic_number
		description = "Relatívna atómová hmotnosť: približne %s\nSkupina: %d · Perióda: %d" % [item.relative_atomic_mass, item.group, item.period]
		if item.id == "C":
			description += "\nZberač teraz rozpoznáva prvok C. Nájdeš ho pri ďalšom zbere."
	else:
		metadata = ("Model väzieb: " if item.get("assembly", true) else "Model: ") + item.model
		description = item.fact
	for value in [metadata, description]:
		var label := UI.label(info, value, 16)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not is_element and item.id in Abilities.GARAGE_MODULES:
		var hint := "Garáž · %s\nSchopnosť nasadíš potiahnutím karty do slotu." % Abilities.MODULES[item.id].name
		if item.id == "water":
			hint += "\nObjav H₂O sprístupní pri zbere úlohu Pomôž robotovi."
		var garage_hint := UI.label(info, hint, 15, UI.MINT)
		garage_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _badge(parent: Control, symbol: String, diameter: int, rare: bool) -> void:
	var badge := UI.badge(parent, symbol, diameter)
	if rare:
		badge.add_theme_color_override("font_color", UI.RARE)
		badge.add_theme_stylebox_override("normal", UI.box(UI.RARE_PANEL, UI.RARE, diameter / 2, 0, 2))

func show_collection() -> void:
	current_id = ""
	search.clear()
	_refresh_list()
	for item in catalog.elements:
		if item.id in research.available_elements:
			_display(item, true)
			break
	_open()

func show_substance(id: String, first := false) -> void:
	for item in _substance_cards():
		if item.id == id or id in item.get("variants", []):
			current_id = item.id
			search.clear()
			sections["Skryté objavy" if _is_hidden_discovery(item) else "Látky"] = true
			_refresh_list()
			_display(item, false, first)
			_open()
			return

func show_element(id: String) -> void:
	if id not in research.available_elements:
		return
	for item in catalog.elements:
		if item.id == id:
			current_id = id
			search.clear()
			sections["Prvky"] = true
			_refresh_list()
			_display(item, true)
			_open()
			return
