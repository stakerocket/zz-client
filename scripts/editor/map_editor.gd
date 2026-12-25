extends Control

const TOOLS := [
	["select", "Выбор"],
	["concrete_barrier", "Блок half"],
	["concrete_barrier_wall", "Блок full"],
	["car", "Машина"],
	["shop_office", "Магазин"],
	["window", "Окно"],
	["spawn", "Спавн"],
	["road", "Дорога"],
	["rubble", "Щебень"],
	["concrete", "Бетон"],
	["erase", "Ластик"],
]
const SURFACE_TOOLS := ["road", "rubble", "concrete"]

var doc := ZZMapDocument.new()
var tool := "concrete_barrier"
var rot := 0
var spawn_id := "p1"

@onready var canvas: ZZMapCanvas = $Root/Canvas
@onready var status: Label = $Root/SideScroll/Side/Status
@onready var report: RichTextLabel = $Root/SideScroll/Side/Report
@onready var width_edit: SpinBox = $Root/SideScroll/Side/SizeRow/Width
@onready var height_edit: SpinBox = $Root/SideScroll/Side/SizeRow/Height
@onready var file_dialog: FileDialog = $FileDialog
@onready var http: HTTPRequest = $HTTP
@onready var bg_preset: OptionButton = $Root/SideScroll/Side/BgPreset
@onready var bg_bind: OptionButton = $Root/SideScroll/Side/BgBind
@onready var bg_texture: LineEdit = $Root/SideScroll/Side/BgTexture
@onready var bg_color: ColorPickerButton = $Root/SideScroll/Side/BgColor

var _save_mode := true


func _ready() -> void:
	canvas.set_document(doc)
	canvas.cell_pressed.connect(_on_cell_pressed)
	canvas.cell_hovered.connect(_on_cell_hovered)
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
	$Root/SideScroll/Side/CoverOverlay.toggled.connect(func(on: bool): _on_overlay_toggled("cover", on))
	$Root/SideScroll/Side/LosOverlay.toggled.connect(func(on: bool): _on_overlay_toggled("los", on))
	$Root/SideScroll/Side/SpawnOverlay.toggled.connect(func(on: bool): _on_overlay_toggled("spawn", on))
	$Root/SideScroll/Side/RotateBtn.pressed.connect(_rotate)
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
		elif key.keycode == KEY_ESCAPE:
			_back()


func _fill_tools() -> void:
	var box: VBoxContainer = $Root/SideScroll/Side/Tools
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
			for child in box.get_children():
				if child is Button:
					(child as Button).button_pressed = (child as Button).text == btn.text
			_refresh_status("Кисть: %s" % btn.text)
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
			canvas.set_document(doc)
			_refresh_status("Загружена duel_yard")
			return
	doc.width = 72
	doc.height = 62
	doc.place_spawn("p1", 2, 2)
	doc.place_spawn("p2", 8, 2)
	canvas.set_document(doc)


func _rotate() -> void:
	rot = (rot + 1) % 6
	_refresh_status("Поворот %d" % rot)
	if canvas.hover.x >= 0:
		_on_cell_hovered(canvas.hover)


func _on_cell_pressed(cell: Vector2i, _button: int) -> void:
	canvas.selected = cell
	if tool == "select":
		canvas.los_from = cell
		canvas.queue_redraw()
		_refresh_status("Клетка %d,%d" % [cell.x, cell.y])
		return
	doc.push_undo()
	var err := ""
	if tool == "erase":
		if not doc.erase_at(cell.x, cell.y):
			doc.abort_edit()
	elif tool == "spawn":
		err = doc.place_spawn(spawn_id, cell.x, cell.y)
		if err == "":
			spawn_id = "p2" if spawn_id == "p1" else "p1"
	elif tool in SURFACE_TOOLS:
		doc.place_surface(tool, cell.x, cell.y)
	else:
		err = doc.place_object(tool, cell, rot)
	if err != "":
		doc.abort_edit()
		_refresh_status(err)
	else:
		_refresh_status("%s на %d,%d" % [tool, cell.x, cell.y])
	canvas.preview_cells.clear()
	canvas.queue_redraw()


func _on_cell_hovered(cell: Vector2i) -> void:
	canvas.preview_cells.clear()
	if cell.x >= 0 and tool in ["concrete_barrier", "concrete_barrier_wall", "car", "shop_office", "window"]:
		canvas.preview_cells = doc.footprint_cells(tool, cell, rot)
	canvas.queue_redraw()


func _on_resize_pressed() -> void:
	doc.push_undo()
	var notes := doc.resize(int(width_edit.value), int(height_edit.value))
	width_edit.value = doc.width
	height_edit.value = doc.height
	canvas.queue_redraw()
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
	canvas.refresh_background()


func _on_bg_bind(index: int) -> void:
	doc.push_undo()
	doc.background["bind"] = "stretch" if index == 1 else "grid"
	canvas.refresh_background()


func _on_bg_texture(text: String) -> void:
	if str(doc.background.get("texture", "")) == text:
		return
	doc.push_undo()
	doc.background["texture"] = text
	canvas.refresh_background()


func _on_bg_color(color: Color) -> void:
	doc.background["color"] = "#%s" % color.to_html(false)
	canvas.queue_redraw()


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
			canvas.show_cover = on
		"los":
			canvas.show_los = on
		"spawn":
			canvas.show_spawns = on
	canvas.queue_redraw()


func _undo() -> void:
	if doc.undo():
		width_edit.value = doc.width
		height_edit.value = doc.height
		_sync_bg_controls()
		canvas.refresh_background()
		_refresh_status("Отмена")


func _redo() -> void:
	if doc.redo():
		width_edit.value = doc.width
		height_edit.value = doc.height
		_sync_bg_controls()
		canvas.refresh_background()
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
		canvas.refresh_background()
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
