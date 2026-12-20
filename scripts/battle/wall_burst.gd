extends Node2D
class_name ZZWallBurst

var _t: float = 0.0
var _core: Polygon2D
var _sparks: Array[Polygon2D] = []


func _ready() -> void:
	z_index = 12
	_core = _make_dot(8.0, Color(0.95, 0.8, 0.4, 0.9))
	add_child(_core)
	for i in 6:
		var s := _make_dot(3.2, Color(0.75, 0.55, 0.25, 1.0))
		add_child(s)
		_sparks.append(s)


func _make_dot(r: float, col: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 8:
		var a := TAU * float(i) / 8.0
		pts.append(Vector2(cos(a) * r, sin(a) * r))
	poly.polygon = pts
	poly.color = col
	return poly


func run() -> void:
	var tw := create_tween()
	tw.tween_method(_set_t, 0.0, 1.0, 0.28)
	await tw.finished
	queue_free()


func _set_t(v: float) -> void:
	_t = v
	var a := 1.0 - _t
	var r := 8.0 + _t * 22.0
	if _core:
		_core.scale = Vector2.ONE * (r / 8.0)
		_core.color.a = a * 0.85
	for i in _sparks.size():
		var ang := TAU * float(i) / 6.0 + _t * 2.0
		var dist := 10.0 + _t * 28.0
		_sparks[i].position = Vector2(cos(ang) * dist, sin(ang) * dist)
		_sparks[i].color.a = a
