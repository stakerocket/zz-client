extends Node3D

## Small blood puddle under a fallen body.

static var _texture: ImageTexture

var _mesh: MeshInstance3D


func _ready() -> void:
	add_to_group("blood_puddle")
	top_level = true
	if _texture == null:
		_texture = _make_texture()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _texture
	mat.albedo_color = Color(1, 1, 1, 1)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.render_priority = 1
	var quad := QuadMesh.new()
	quad.size = Vector2(1.014, 0.806)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = quad
	_mesh.material_override = mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.rotation.x = -PI * 0.5
	_mesh.rotation.y = randf() * TAU
	_mesh.scale = Vector3(0.35, 0.35, 0.35)
	add_child(_mesh)
	var tw := create_tween()
	tw.tween_property(_mesh, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _make_texture() -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var u := (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(size) * 2.0 - 1.0
			var ang := atan2(v, u)
			var wobble := 0.10 * sin(ang * 3.0 + 0.7) + 0.06 * sin(ang * 5.0 - 1.4)
			var r := sqrt(u * u + v * v)
			var edge := 0.78 + wobble
			var a := 1.0 - smoothstep(edge - 0.18, edge, r)
			var shade := 0.82 + 0.18 * (1.0 - minf(r, 1.0))
			img.set_pixel(x, y, Color(0.30 * shade, 0.018 * shade, 0.014 * shade, a * 0.96))
	return ImageTexture.create_from_image(img)
