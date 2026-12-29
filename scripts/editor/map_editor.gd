extends Control

const TOOLS := [
	["select", "Выбор"],
	["concrete_barrier", "Блок half"],
	["concrete_barrier_wall", "Блок full"],
	["car", "Машина"],
	["shop_office", "Магазин"],
	["window", "Окно"],
	["erase", "Ластик"],
]

var doc := ZZMapDocument.new()
var tool := "concrete_barrier"
var rot := 0

@onready var view = $View
@onready var status: Label = $SideScroll/Side/Status
@onready var report: RichTextLabel = $SideScroll/Side/Report
@onready var width_edit: SpinBox = $SideScroll/Side/SizeRow/Width
@onready var height_edit: SpinBox = $SideScroll/Side/SizeRow/Height
@onready var file_dialog: FileDialog = $FileDialog
@onready var http: HTTPRequest = $HTTP
@onready var bg_preset: OptionButton = $SideScroll/Side/BgPreset
@onready var bg_bind: OptionButton = $SideScroll/Side/BgBind
@onready var bg_texture: LineEdit = $SideScroll/Side/BgTexture
@onready var bg_color: ColorPickerButton = $SideScroll/Side/BgColor

var _save_mode := true
var _place_mod := false


func _ready() -> void:
	view.tool = tool
	view.bind_document(doc)
	view.cell_pressed.connect(_on_cell_pressed)
	view.cell_hovered.connect(_on_cell_hovered)
	view.object_dropped.connect(_on_object_dropped)
	view.object_selected.connect(_on_object_selected)
	width_edit.value = doc.width
	height_edit.value = doc.height
	_fill_tools()
	bg_preset.clear()
	bg_preset.add_item("Заправка")
	bg_preset.add_item("Сумерки")
	bg_preset.add_item("Цвет")
	bg_preset.item_selected.connect(_on_bg_preset)
	bg_bind.clear()
	bg_bind.add_item("grid")
	bg_bind.add_item("stretch")
	bg_bind.item_selected.connect(_on_bg_bind)
	bg_texture.text_submitted.connect(_on_bg_texture)
	bg_texture.focus_exited.connect(func(): _on_bg_texture(bg_texture.text))
	bg_color.color_changed.connect(_on_bg_color)
	$SideScroll/Side/CoverOverlay.toggled.connect(func(on: bool): _on_overlay_toggled("cover", on))
	$SideScroll/Side/LosOverlay.toggled.connect(func(on: bool): _on_overlay_toggled("los", on))
	$SideScroll/Side/RotateBtn.pressed.connect(_rotate)
	file_dialog.current_dir = ProjectSettings.globalize_path("res://data/maps")
	_load_default_map()
	_sync_bg_controls()
	http.request_completed.connect(_on_validate_done)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.ctrl_pressed and key.keycode == KEY_Z:
			_undo()
		elif key.ctrl_pressed and key.keycode == KEY_Y:
			_redo()
		elif key.keycode == KEY_R:
			_rotate()
		elif key.keycode == KEY_SPACE:
			if _typing():
				return
			view.set_layers(not view.layers_on)
			_refresh_status("Слои без объектов" if view.layers_on else "Объекты")
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_ESCAPE:
			_back()


func _process(_delta: float) -> void:
	var held: bool = view.left_ctrl_held()
	_place_mod = held
	if held and view.is_place_tool(tool):
		var cell: Vector2i = view.cell_under_cursor()
		if cell != view.hover:
			view.hover = cell
		_on_cell_hovered(cell)
	elif view.preview_kind != "":
		view.clear_place_preview()


func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit or focus is SpinBox


func _fill_tools() -> void:
	var box: VBoxContainer = $SideScroll/Side/Tools
	for child in box.get_children():
		child.queue_free()
	for item in TOOLS:
		var btn := Button.new()
		btn.text = str(item[1])
		btn.toggle_mode = true
		btn.button_pressed = str(item[0]) == tool
		var id := str(item[0])
		btn.pressed.connect(func():
			tool = id
			view.tool = id
			for child in box.get_children():
				if child is Button:
					(child as Button).button_pressed = (child as Button).text == btn.text
			_refresh_status("Кисть: %s" % btn.text)
			_on_cell_hovered(view.cell_under_cursor())
		)
		box.add_child(btn)


func _load_default_map() -> void:
	var path := "res://data/maps/duel_yard.json"
	if FileAccess.file_exists(path):
		var raw := FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY:
			doc.from_dict(parsed)
			width_edit.value = doc.width
			height_edit.value = doc.height
			view.bind_document(doc)
			_refresh_status("Загружена duel_yard")
			return
	doc.width = 72
	doc.height = 62
	view.bind_document(doc)


func _rotate() -> void:
	if view.selected_object >= 0:
		doc.push_undo()
		var err := doc.rotate_object(view.selected_object)
		if err != "":
			doc.abort_edit()
			_refresh_status(err)
		else:
			_refresh_status("Поворот объекта %d" % int(doc.objects[view.selected_object].get("rot", 0)))
		var keep: int = view.selected_object
		view.rebuild()
		view.set_selected_object(keep)
		return
	rot = (rot + 1) % 6
	_refresh_status("Поворот %d" % rot)
	_on_cell_hovered(view.cell_under_cursor())


func _clear_selection() -> void:
	view.set_selected_object(-1)
	view.los_from = Vector2i(-1, -1)


func _on_object_selected(index: int) -> void:
	if index < 0 or index >= doc.objects.size():
		return
	_refresh_status("Выбран %s" % str(doc.objects[index].get("kind", "")))


func _on_cell_pressed(cell: Vector2i) -> void:
	if cell.x < 0:
		if not view.left_ctrl_held():
			_clear_selection()
			_refresh_status("Выделение снято")
		return
	if tool == "erase":
		doc.push_undo()
		if not doc.erase_at(cell.x, cell.y):
			doc.abort_edit()
			_refresh_status("Клетка %d,%d" % [cell.x, cell.y])
		else:
			_clear_selection()
			_refresh_status("Снято %d,%d" % [cell.x, cell.y])
		view.clear_place_preview()
		view.rebuild()
		return
	if view.left_ctrl_held():
		if not view.is_place_tool(tool):
			return
		doc.push_undo()
		var err := doc.place_object(tool, cell, rot)
		if err != "":
			doc.abort_edit()
			_refresh_status(err)
			return
		_refresh_status("%s на %d,%d" % [tool, cell.x, cell.y])
		view.rebuild()
		_on_cell_hovered(view.cell_under_cursor())
		return
	var idx := doc.cell_object_index(cell.x, cell.y)
	if idx >= 0:
		view.set_selected_object(idx)
		view.los_from = cell
		_refresh_status("Выбран %s" % str(doc.objects[idx].get("kind", "")))
		return
	_clear_selection()
	view.los_from = cell
	view.refresh_marks()
	_refresh_status("Клетка %d,%d" % [cell.x, cell.y])


func _on_object_dropped(index: int, from_cell: Vector2i, to_cell: Vector2i) -> void:
	doc.push_undo()
	var err := doc.shift_object(index, from_cell, to_cell)
	if err != "":
		doc.abort_edit()
		_refresh_status(err)
	else:
		_refresh_status("Сдвинуто на %d,%d" % [to_cell.x, to_cell.y])
	view.rebuild()
	if err == "":
		view.set_selected_object(index)


func _on_cell_hovered(cell: Vector2i) -> void:
	if cell.x >= 0 and view.left_ctrl_held() and view.is_place_tool(tool):
		if view.preview_kind == tool and view.preview_rot == rot and view.preview_start == cell and not view.preview_cells.is_empty():
			return
		view.hover = cell
		view.set_place_preview(tool, cell, rot)
	else:
		view.clear_place_preview()


func _on_resize_pressed() -> void:
	doc.push_undo()
	var notes := doc.resize(int(width_edit.value), int(height_edit.value))
	width_edit.value = doc.width
	height_edit.value = doc.height
	view.rebuild()
	_refresh_status("Размер %d×%d" % [doc.width, doc.height])
	if not notes.is_empty():
		report.text = "\n".join(notes)


func _on_bg_preset(index: int) -> void:
	doc.push_undo()
	match index:
		1:
			doc.background = {"preset": "dusk", "texture": "", "color": "#2a2420", "bind": str(doc.background.get("bind", "grid"))}
		2:
			doc.background = {"preset": "color", "texture": "", "color": str(doc.background.get("color", "#3a342c")), "bind": "stretch"}
		_:
			doc.background = {
				"preset": "gas_station",
				"texture": "res://assets/maps/backgrounds/gas_station.jpg",
				"color": "#3a342c",
				"bind": "grid",
			}
	_sync_bg_controls()
	view.refresh_background()


func _on_bg_bind(index: int) -> void:
	doc.push_undo()
	doc.background["bind"] = "stretch" if index == 1 else "grid"
	view.refresh_background()


func _on_bg_texture(text: String) -> void:
	if str(doc.background.get("texture", "")) == text:
		return
	doc.push_undo()
	doc.background["texture"] = text
	view.refresh_background()


func _on_bg_color(color: Color) -> void:
	doc.background["color"] = "#%s" % color.to_html(false)
	view.refresh_background()


func _sync_bg_controls() -> void:
	bg_texture.text = str(doc.background.get("texture", ""))
	bg_color.color = Color.from_string(str(doc.background.get("color", "#3a342c")), Color(0.23, 0.20, 0.17))
	bg_bind.select(1 if str(doc.background.get("bind", "grid")) == "stretch" else 0)
	match str(doc.background.get("preset", "gas_station")):
		"dusk":
			bg_preset.select(1)
		"color":
			bg_preset.select(2)
		_:
			bg_preset.select(0)


func _on_overlay_toggled(kind: String, on: bool) -> void:
	match kind:
		"cover":
			view.show_cover = on
		"los":
			view.show_los = on
	view.refresh_marks()


func _undo() -> void:
	if doc.undo():
		width_edit.value = doc.width
		height_edit.value = doc.height
		_sync_bg_controls()
		view.set_selected_object(-1)
		view.refresh_background()
		_refresh_status("Отмена")


func _redo() -> void:
	if doc.redo():
		width_edit.value = doc.width
		height_edit.value = doc.height
		_sync_bg_controls()
		view.set_selected_object(-1)
		view.refresh_background()
		_refresh_status("Повтор")


func _on_save_pressed() -> void:
	_save_mode = true
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.popup_centered()


func _on_load_pressed() -> void:
	_save_mode = false
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.popup_centered()


func _on_file_selected(path: String) -> void:
	if _save_mode:
		var local := doc.local_report()
		if not local.ok:
			_show_local(local)
			_refresh_status("Сохранение остановлено: карта невалидна")
			return
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_refresh_status("Не удалось сохранить")
			return
		f.store_string(doc.to_json())
		_refresh_status("Сохранено %s" % path)
		_validate_local()
	else:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			_refresh_status("Не удалось открыть")
			return
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if typeof(parsed) != TYPE_DICTIONARY:
			_refresh_status("Файл не JSON карты")
			return
		doc.push_undo()
		var notes := doc.from_dict(parsed)
		width_edit.value = doc.width
		height_edit.value = doc.height
		_sync_bg_controls()
		view.refresh_background()
		_refresh_status("Загружено %s" % path)
		if not notes.is_empty():
			report.text = "\n".join(notes)
		_validate_local()


func _show_local(local: Dictionary) -> void:
	var lines: PackedStringArray = []
	lines.append("Локально: %s" % ("ок" if local.ok else "ошибки"))
	for e in local.errors:
		lines.append(str(e))
	for u in local.unknown:
		lines.append("Неизвестно: %s" % str(u))
	report.text = "\n".join(lines)


func _validate_local() -> void:
	var local := doc.local_report()
	_show_local(local)
	var url := "http://127.0.0.1:8080/maps/validate"
	if ZZServerConfig.USE_PROD:
		url = "http://103.167.235.247:8080/maps/validate"
	http.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, doc.to_json())


func _on_validate_pressed() -> void:
	_validate_local()


func _on_validate_done(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		report.text += "\nСервер недоступен, оставлена локальная проверка"
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	var lines: PackedStringArray = [report.text, "Сервер: %s" % ("ок" if data.get("ok", false) else "ошибки")]
	for e in data.get("errors", []):
		lines.append(str(e.get("message", e)))
	for w in data.get("warnings", []):
		lines.append(str(w.get("message", w)))
	for u in data.get("unknown", []):
		lines.append("Неизвестно: %s" % str(u))
	report.text = "\n".join(lines)


func _back() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _refresh_status(text: String) -> void:
	status.text = text
