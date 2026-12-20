extends Node2D
class_name ZZProjectileBolt

var tint: Color = Color(1, 0.85, 0.35)


func _ready() -> void:
	z_index = 12
	var poly := Polygon2D.new()
	var r := 5.0
	var pts := PackedVector2Array()
	for i in 8:
		var a := TAU * float(i) / 8.0
		pts.append(Vector2(cos(a) * r, sin(a) * r))
	poly.polygon = pts
	poly.color = tint
	add_child(poly)
