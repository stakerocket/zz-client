extends RefCounted
class_name ZZBattleCameraRig

## Fallout 1/2 dimetric look on the battle Camera2D.
## Classic 3D recipe (ortho, pitch 30°, yaw 45°, 2:1) is baked into the 2D ground
## projection: hex bbox width = 2 × height. Battle stays Camera2D — no Camera3D.
## Two zoom modes: combat default and overview. This rig never fits zoom to the map.

const PITCH_DEG := 30.0 ## 3D equivalent; 2:1 comes from Y squash, not a 3D tilt
const YAW_DEG := 45.0 ## 3D equivalent; map stays axis-aligned like Fallout 1/2
const TILE_ASPECT := 2.0 ## tile width / tile height
## Geometric flat-top hex height / width = √3 / 2. Squash Y so bbox is 2:1.
const DIMETRIC_Y_SCALE := 1.0 / sqrt(3.0)
const ZOOM_DEFAULT := 1.15
const ZOOM_OVERVIEW := 0.7
const ZOOM_START := ZOOM_DEFAULT


static func setup(cam: Camera2D) -> void:
	if cam == null:
		return
	cam.enabled = false
	cam.ignore_rotation = true
	cam.rotation = 0.0
	cam.position_smoothing_enabled = false
	cam.limit_smoothed = false
	cam.zoom = Vector2(ZOOM_START, ZOOM_START)


static func apply(cam: Camera2D, focus: Vector2, zoom: float) -> void:
	if cam == null:
		return
	var z := maxf(zoom, 0.01)
	cam.zoom = Vector2(z, z)
	cam.position = snap_focus(focus, z)


static func snap_focus(focus: Vector2, zoom: float) -> Vector2:
	## Retro pixel lock: camera sits on the zoom pixel grid.
	var z := maxf(zoom, 0.01)
	return (focus * z).round() / z


static func focus_hex(grid: ZZGridView, cell: Vector2i) -> Vector2:
	if grid == null:
		return Vector2.ZERO
	return grid.grid_to_world(cell.x, cell.y)


static func half_view(viewport_size: Vector2, zoom: float) -> Vector2:
	var z := maxf(zoom, 0.01)
	return viewport_size * 0.5 / z


static func clamp_focus(focus: Vector2, ground: Rect2, viewport_size: Vector2, zoom: float, edge_padding: float = 0.0) -> Vector2:
	return clamp_camera_to_ground(focus, ground, viewport_size, zoom, edge_padding, 0.0)


static func clamp_camera_to_ground(focus: Vector2, ground: Rect2, viewport_size: Vector2, zoom: float, edge_padding: float = 0.0, padding_top: float = 0.0) -> Vector2:
	## Keep the view on GroundLayer. Top may rise by padding_top screen px so crowns stay visible.
	## If the map is narrower than the view on an axis, center that axis.
	if ground.size.x < 1.0 or ground.size.y < 1.0:
		return focus
	var z := maxf(zoom, 0.01)
	var half := half_view(viewport_size, z)
	var pad := edge_padding
	var top_world := maxf(padding_top, 0.0) / z
	var out := focus
	if ground.size.x + pad * 2.0 <= half.x * 2.0 + 0.01:
		out.x = ground.get_center().x
	else:
		var min_x := ground.position.x + half.x - pad
		var max_x := ground.end.x - half.x + pad
		out.x = clampf(focus.x, min_x, max_x)
	var bound_top := ground.position.y - top_world
	var bound_bottom := ground.end.y + pad
	if bound_bottom - bound_top <= half.y * 2.0 + 0.01:
		out.y = (bound_top + bound_bottom) * 0.5
	else:
		var min_y := bound_top + half.y
		var max_y := bound_bottom - half.y
		out.y = clampf(focus.y, min_y, max_y)
	return out


static func sync_limits(cam: Camera2D, ground: Rect2, viewport_size: Vector2, zoom: float, edge_padding: float = 0.0, padding_top: float = 0.0) -> void:
	if cam == null:
		return
	cam.limit_smoothed = false
	if ground.size.x < 1.0 or ground.size.y < 1.0:
		return
	var z := maxf(zoom, 0.01)
	var half := half_view(viewport_size, z)
	var pad := edge_padding
	var top_world := maxf(padding_top, 0.0) / z
	var bound_top := ground.position.y - top_world
	var bound_bottom := ground.end.y + pad
	var bound_left := ground.position.x - pad
	var bound_right := ground.end.x + pad
	## Centered axes must not fight Camera2D limits.
	if ground.size.x + pad * 2.0 <= half.x * 2.0 + 0.01:
		cam.limit_left = -10000000
		cam.limit_right = 10000000
	else:
		cam.limit_left = int(floor(bound_left))
		cam.limit_right = int(ceil(bound_right))
	if bound_bottom - bound_top <= half.y * 2.0 + 0.01:
		cam.limit_top = -10000000
		cam.limit_bottom = 10000000
	else:
		cam.limit_top = int(floor(bound_top))
		cam.limit_bottom = int(ceil(bound_bottom))


static func view_world_rect(cam: Camera2D, viewport_size: Vector2, zoom: float) -> Rect2:
	var half := half_view(viewport_size, zoom)
	var center := cam.position if cam != null else Vector2.ZERO
	return Rect2(center - half, half * 2.0)
