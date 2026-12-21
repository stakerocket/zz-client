extends SceneTree

## Slice the Novolus rig sheet into transparent part PNGs.
## godot --headless --path client --script res://assets/units/novolus/slice_rig_sheet.gd

const SHEET := "D:/OSPanel/home/zonezero/client/assets/units/novolus/rig_parts/source_sheet.png"
const OUT := "D:/OSPanel/home/zonezero/client/assets/units/novolus/rig_parts"
const PAD := 4
const MIN_AREA := 24
const WHITE_MIN := 0.90

## Stable names by island origin on this sheet. Preview is handled separately.
const PARTS := {
	"309,58": "head_helmet",
	"493,54": "torso_vest",
	"712,76": "pelvis_belt",
	"363,264": "arm_left_upper",
	"453,271": "arm_left_shoulder",
	"354,369": "arm_left_lower",
	"681,276": "arm_right_upper",
	"763,266": "arm_right_shoulder",
	"666,378": "arm_right_lower",
	"771,366": "arm_right_hand",
	"107,437": "leg_left_upper",
	"223,432": "leg_right_upper",
	"81,572": "leg_left_lower",
	"265,549": "leg_right_lower",
	"413,516": "backpack",
	"596,555": "weapon_minigun",
	"817,480": "weapon_ammo_belt",
}


func _init() -> void:
	var sheet := Image.new()
	var err := sheet.load(SHEET)
	if err != OK:
		push_error("sheet load failed")
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	var keyed := _key_white(sheet)
	var islands := _islands(keyed)
	DirAccess.make_dir_recursive_absolute(OUT + "/cropped")
	DirAccess.make_dir_recursive_absolute(OUT + "/canvas")

	var preview: Dictionary = {}
	var parts: Array[Dictionary] = []
	for island in islands:
		if int(island["x"]) < 260 and int(island["y"]) < 80 and int(island["h"]) > 200:
			preview = island
			continue
		var key := "%d,%d" % [int(island["x"]), int(island["y"])]
		if not PARTS.has(key):
			print("UNNAMED ", key, " ", island["w"], "x", island["h"], " area ", island["area"])
			continue
		island["name"] = PARTS[key]
		parts.append(island)

	if preview.is_empty():
		push_error("preview island not found")
		quit(1)
		return

	var preview_img := _extract(keyed, preview, PAD)
	preview_img.save_png(OUT + "/preview_assembled.png")

	var max_w := preview_img.get_width()
	var max_h := preview_img.get_height()
	var saved: Array[Dictionary] = []
	for part in parts:
		var crop := _extract(keyed, part, PAD)
		var part_name := str(part["name"])
		if part_name == "head_helmet":
			crop = _strip_neck(crop)
		crop.save_png(OUT + "/cropped/" + part_name + ".png")
		max_w = maxi(max_w, crop.get_width())
		max_h = maxi(max_h, crop.get_height())
		saved.append({
			"name": part_name,
			"image": crop,
			"src": [int(part["x"]), int(part["y"]), int(part["w"]), int(part["h"])],
		})

	for item in saved:
		var canvas := _on_canvas(item["image"], max_w, max_h)
		canvas.save_png(OUT + "/canvas/" + str(item["name"]) + ".png")

	_write_manifest(preview_img, saved, max_w, max_h)
	print("sliced ", saved.size(), " parts")
	quit()


func _key_white(src: Image) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var bg := PackedByteArray()
	bg.resize(w * h)
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append(Vector2i(x, 0))
		stack.append(Vector2i(x, h - 1))
	for y in h:
		stack.append(Vector2i(0, y))
		stack.append(Vector2i(w - 1, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h:
			continue
		var i := p.y * w + p.x
		if bg[i] == 1:
			continue
		var c := src.get_pixel(p.x, p.y)
		if minf(c.r, minf(c.g, c.b)) < WHITE_MIN:
			continue
		bg[i] = 1
		stack.append(Vector2i(p.x + 1, p.y))
		stack.append(Vector2i(p.x - 1, p.y))
		stack.append(Vector2i(p.x, p.y + 1))
		stack.append(Vector2i(p.x, p.y - 1))

	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var c := src.get_pixel(x, y)
			if bg[y * w + x] == 1:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var fringe := _touches_bg(bg, w, h, x, y)
			if fringe and minf(c.r, minf(c.g, c.b)) > 0.55:
				## Unmix a white matte so dark line art does not keep a pale halo.
				var white := minf(c.r, minf(c.g, c.b))
				var alpha := clampf((1.0 - white) / 0.45, 0.0, 1.0)
				if alpha < 0.04:
					out.set_pixel(x, y, Color(0, 0, 0, 0))
					continue
				var inv := 1.0 - alpha
				var r := clampf((c.r - inv) / alpha, 0.0, 1.0)
				var g := clampf((c.g - inv) / alpha, 0.0, 1.0)
				var b := clampf((c.b - inv) / alpha, 0.0, 1.0)
				out.set_pixel(x, y, Color(r, g, b, alpha))
			else:
				out.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	return out


func _touches_bg(bg: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				return true
			if bg[ny * w + nx] == 1:
				return true
	return false


func _islands(img: Image) -> Array[Dictionary]:
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var out: Array[Dictionary] = []
	for y in h:
		for x in w:
			var i0 := y * w + x
			if seen[i0] == 1 or img.get_pixel(x, y).a < 0.08:
				continue
			var q: Array[Vector2i] = [Vector2i(x, y)]
			seen[i0] = 1
			var min_x := x
			var max_x := x
			var min_y := y
			var max_y := y
			var area := 0
			var pixels: Array[Vector2i] = []
			while not q.is_empty():
				var p: Vector2i = q.pop_back()
				area += 1
				pixels.append(p)
				min_x = mini(min_x, p.x)
				max_x = maxi(max_x, p.x)
				min_y = mini(min_y, p.y)
				max_y = maxi(max_y, p.y)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
					var n: Vector2i = p + d
					if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
						continue
					var ni := n.y * w + n.x
					if seen[ni] == 1 or img.get_pixel(n.x, n.y).a < 0.08:
						continue
					seen[ni] = 1
					q.append(n)
			if area < MIN_AREA:
				continue
			out.append({
				"x": min_x,
				"y": min_y,
				"w": max_x - min_x + 1,
				"h": max_y - min_y + 1,
				"area": area,
				"pixels": pixels,
			})
	return out


func _extract(img: Image, island: Dictionary, pad: int) -> Image:
	## Copy only this island. Neighbor parts can overlap the bounding box.
	var x0 := maxi(0, int(island["x"]) - pad)
	var y0 := maxi(0, int(island["y"]) - pad)
	var r := mini(img.get_width(), int(island["x"]) + int(island["w"]) + pad)
	var b := mini(img.get_height(), int(island["y"]) + int(island["h"]) + pad)
	var out := Image.create(r - x0, b - y0, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var pixels: Array = island["pixels"]
	for p in pixels:
		var pt: Vector2i = p
		out.set_pixel(pt.x - x0, pt.y - y0, img.get_pixel(pt.x, pt.y))
	return out


func _on_canvas(src: Image, cw: int, ch: int) -> Image:
	var canvas := Image.create(cw, ch, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	var ox := int((cw - src.get_width()) / 2)
	var oy := int((ch - src.get_height()) / 2)
	canvas.blit_rect(src, Rect2i(0, 0, src.get_width(), src.get_height()), Vector2i(ox, oy))
	return canvas


func _write_manifest(preview: Image, parts: Array[Dictionary], canvas_w: int, canvas_h: int) -> void:
	var files := {}
	files["preview_assembled.png"] = {
		"w": preview.get_width(),
		"h": preview.get_height(),
	}
	for part in parts:
		var crop: Image = part["image"]
		files[str(part["name"]) + ".png"] = {
			"w": crop.get_width(),
			"h": crop.get_height(),
			"source_box": part["src"],
			"cropped": "cropped/" + str(part["name"]) + ".png",
			"canvas": "canvas/" + str(part["name"]) + ".png",
		}
	var manifest := {
		"source": "source_sheet.png",
		"padding_px": PAD,
		"canvas": {"w": canvas_w, "h": canvas_h, "align": "center"},
		"files": files,
		"z_order": [
			"backpack",
			"leg_left_upper",
			"leg_left_lower",
			"leg_right_upper",
			"leg_right_lower",
			"arm_left_upper",
			"arm_left_shoulder",
			"arm_left_lower",
			"pelvis_belt",
			"torso_vest",
			"head_helmet",
			"arm_right_upper",
			"arm_right_shoulder",
			"arm_right_lower",
			"arm_right_hand",
			"weapon_minigun",
			"weapon_ammo_belt",
		],
		"joints_on_preview": {
			"neck": [80, 78],
			"shoulder_left": [46, 102],
			"shoulder_right": [112, 108],
			"elbow_left": [40, 140],
			"elbow_right": [132, 140],
			"minigun_grip": [134, 150],
		},
	}
	var f := FileAccess.open(OUT + "/rig_manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(manifest, "\t"))
	f.close()


func _strip_neck(src: Image) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var neck := PackedByteArray()
	neck.resize(w * h)
	var stack: Array[Vector2i] = []
	## Seed from the peach neck only. Goggle lenses sit higher and stay untouched.
	for y in range(100, h):
		for x in w:
			if _is_neck(src.get_pixel(x, y)):
				stack.append(Vector2i(x, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 86 or p.x >= w or p.y >= h:
			continue
		var i := p.y * w + p.x
		if neck[i] == 1:
			continue
		if not _is_neck(src.get_pixel(p.x, p.y)):
			continue
		neck[i] = 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			stack.append(p + d)

	var filters := _filter_mask(src, neck)

	var keep := Image.create(w, h, false, Image.FORMAT_RGBA8)
	keep.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			if neck[y * w + x] == 1 and filters[y * w + x] == 0:
				continue
			keep.set_pixel(x, y, src.get_pixel(x, y))

	## Drop the neck outline: dark or leftover warm pixels that touch the removed neck
	## and do not also touch the mask, hose, or filters.
	for _pass in 3:
		var drop: Array[Vector2i] = []
		for y in range(96, h):
			for x in w:
				var c := keep.get_pixel(x, y)
				if c.a < 0.08 or filters[y * w + x] == 1:
					continue
				if not _touches_neck_or_empty(keep, neck, w, h, x, y):
					continue
				if _touches_solid_mask(keep, w, h, x, y):
					continue
				if _is_neck(c) or _is_outline(c):
					drop.append(Vector2i(x, y))
		for p in drop:
			keep.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
			neck[p.y * w + p.x] = 1

	## Peel thin neck-outline tails that still hang off the hose and the mask.
	for _peel in 12:
		var tips: Array[Vector2i] = []
		for y in range(96, h):
			for x in w:
				if keep.get_pixel(x, y).a < 0.08 or filters[y * w + x] == 1:
					continue
				if not _near_removed(neck, w, h, x, y):
					continue
				if _opaque_neighbors(keep, w, h, x, y) > 2:
					continue
				tips.append(Vector2i(x, y))
		if tips.is_empty():
			break
		for p in tips:
			keep.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
			neck[p.y * w + p.x] = 1

	## Chin spike under the filters. Keep the gray canister bottoms.
	for y in range(121, h):
		for x in w:
			if filters[y * w + x] == 1:
				continue
			if keep.get_pixel(x, y).a >= 0.08:
				keep.set_pixel(x, y, Color(0, 0, 0, 0))

	## Left neck outline hangs below the hose and is split from it by a gap.
	_drop_hanging_left_outline(keep)

	_restore_filter_rims(keep, src)
	_restore_left_filter_curve(keep, src)
	_drop_chin_spike(keep)

	return _recrop(keep, 4)


func _restore_filter_rims(keep: Image, src: Image) -> void:
	var w := keep.get_width()
	var h := keep.get_height()
	for y in range(108, mini(h, 124)):
		for x in range(55, w):
			if keep.get_pixel(x, y).a >= 0.08:
				continue
			var c := src.get_pixel(x, y)
			if c.a < 0.08 or _is_neck(c):
				continue
			if _is_filter_gray(c):
				keep.set_pixel(x, y, c)
	for _pass in 2:
		for y in range(108, mini(h, 123)):
			for x in range(55, w):
				if keep.get_pixel(x, y).a >= 0.08:
					continue
				var c := src.get_pixel(x, y)
				if c.a < 0.08 or _is_neck(c) or not _is_outline(c):
					continue
				if _touches_kept_gray(keep, w, h, x, y):
					keep.set_pixel(x, y, c)


func _restore_left_filter_curve(keep: Image, src: Image) -> void:
	var w := keep.get_width()
	var h := keep.get_height()
	for _pass in 4:
		for y in range(112, mini(h, 122)):
			for x in range(56, 78):
				if keep.get_pixel(x, y).a >= 0.08:
					continue
				var c := src.get_pixel(x, y)
				if c.a < 0.08 or _is_neck(c):
					continue
				if c.r > 0.58 and c.g > 0.40:
					continue
				if not _touches_opaque(keep, w, h, x, y):
					continue
				keep.set_pixel(x, y, c)


func _touches_opaque(img: Image, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if img.get_pixel(nx, ny).a >= 0.2:
				return true
	return false


func _touches_kept_gray(img: Image, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if _is_filter_gray(img.get_pixel(nx, ny)):
				return true
	return false


func _drop_chin_spike(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(121, h):
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a < 0.08:
				continue
			if y == 121 and x >= 72 and _is_filter_gray(c):
				continue
			img.set_pixel(x, y, Color(0, 0, 0, 0))


func _filter_mask(src: Image, neck: PackedByteArray) -> PackedByteArray:
	var w := src.get_width()
	var h := src.get_height()
	var mask := PackedByteArray()
	mask.resize(w * h)
	var stack: Array[Vector2i] = []
	for y in range(96, h):
		for x in range(55, w):
			if neck[y * w + x] == 1:
				continue
			if _is_filter_gray(src.get_pixel(x, y)):
				stack.append(Vector2i(x, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 50 or p.y < 96 or p.x >= w or p.y >= h:
			continue
		var i := p.y * w + p.x
		if mask[i] == 1 or neck[i] == 1:
			continue
		var c := src.get_pixel(p.x, p.y)
		if c.a < 0.08 or _is_neck(c):
			continue
		if not _is_filter_gray(c) and not _is_outline(c):
			continue
		## Dark rim joins the canister only when it touches the gray body.
		if _is_outline(c) and not _is_filter_gray(c) and not _touches_filter_gray(src, w, h, p.x, p.y):
			continue
		mask[i] = 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			stack.append(p + d)
	return mask


func _is_filter_gray(c: Color) -> bool:
	if c.a < 0.2:
		return false
	if maxf(c.r, maxf(c.g, c.b)) < 0.28:
		return false
	return absf(c.r - c.g) < 0.12 and absf(c.g - c.b) < 0.12 and absf(c.r - c.b) < 0.14


func _touches_filter_gray(src: Image, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if _is_filter_gray(src.get_pixel(nx, ny)):
				return true
	return false


func _drop_hanging_left_outline(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var seed := Vector2i(-1, -1)
	for y in range(h - 1, 90, -1):
		for x in range(0, 40):
			if img.get_pixel(x, y).a >= 0.08:
				seed = Vector2i(x, y)
				break
		if seed.x >= 0:
			break
	if seed.x < 0:
		return
	var stack: Array[Vector2i] = [seed]
	var seen := {}
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 91 or p.x >= 40 or p.y >= h:
			continue
		var key := p.y * w + p.x
		if seen.has(key):
			continue
		seen[key] = true
		if img.get_pixel(p.x, p.y).a < 0.08:
			continue
		img.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			stack.append(p + d)


func _near_removed(neck: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-3, 4):
		for ox in range(-3, 4):
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if neck[ny * w + nx] == 1:
				return true
	return false


func _opaque_neighbors(img: Image, w: int, h: int, x: int, y: int) -> int:
	var n := 0
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if img.get_pixel(nx, ny).a >= 0.08:
				n += 1
	return n


func _touches_neck_or_empty(img: Image, neck: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				return true
			if neck[ny * w + nx] == 1:
				return true
	return false


func _touches_solid_mask(img: Image, w: int, h: int, x: int, y: int) -> bool:
	for oy in range(-2, 3):
		for ox in range(-2, 3):
			if ox == 0 and oy == 0:
				continue
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var c := img.get_pixel(nx, ny)
			if c.a < 0.35:
				continue
			if _is_outline(c) or _is_neck(c):
				continue
			return true
	return false


func _is_neck(c: Color) -> bool:
	if c.a < 0.2:
		return false
	## Peach neck and its brown shadow. Hose and filters are cooler or grayer.
	if c.r < 0.38:
		return false
	if c.r < c.g + 0.04:
		return false
	if c.r < c.b + 0.10:
		return false
	if c.g > c.r - 0.02 and absf(c.r - c.b) < 0.18:
		return false
	return true


func _is_outline(c: Color) -> bool:
	if c.a < 0.08:
		return false
	return maxf(c.r, maxf(c.g, c.b)) < 0.42


func _recrop(src: Image, pad: int) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var min_x := w
	var min_y := h
	var max_x := -1
	var max_y := -1
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a < 0.08:
				continue
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
	min_x = maxi(0, min_x - pad)
	min_y = maxi(0, min_y - pad)
	max_x = mini(w - 1, max_x + pad)
	max_y = mini(h - 1, max_y + pad)
	return src.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))

