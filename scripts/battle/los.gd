extends RefCounted
class_name ZZLos

## Offset col/row math matching server (flat-top odd-q, Fallout-style).
## All balance numbers come from server `rules` (lobby_state / battle_start / state.rules).
## No balance hardcoding — empty until apply_rules().

static var _rules: Dictionary = {}
static var _item_catalog: Dictionary = {} # { items: [], by_id: {} }

# even / odd col deltas — must match server oddqNeighborDirs (axial-derived).
# Wrong RBG copy used to allow hex_distance=2 “neighbors” → path skipped cells.
const NEIGHBOR_DIRS := [
	[Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, 1)],
	[Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)],
]


static func apply_rules(rules: Dictionary) -> void:
	if rules.is_empty():
		return
	for k in rules.keys():
		var key := str(k)
		if key == "default_weapon":
			apply_weapon(rules[k])
			continue
		_rules[key] = rules[k]


static func apply_weapon(w: Variant) -> void:
	if typeof(w) != TYPE_DICTIONARY:
		return
	var wd: Dictionary = w
	if wd.has("shoot_ap"):
		_rules["shoot_ap"] = int(wd["shoot_ap"])
	if wd.has("range"):
		_rules["weapon_range"] = int(wd["range"])
	if wd.has("damage_min"):
		_rules["damage_min"] = int(wd["damage_min"])
	if wd.has("damage_max"):
		_rules["damage_max"] = int(wd["damage_max"])
	if wd.has("accuracy"):
		_rules["weapon_accuracy"] = float(wd["accuracy"])
	if wd.has("mag_size"):
		_rules["weapon_mag_size"] = int(wd["mag_size"])
	if wd.has("reload_ap"):
		_rules["weapon_reload_ap"] = int(wd["reload_ap"])


static func apply_item_catalog(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var cat: Dictionary = raw
	if cat.is_empty():
		return
	var by_id: Dictionary = {}
	var items: Array = cat.get("items", [])
	for it in items:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var id := str(it.get("id", ""))
		if id != "":
			by_id[id] = it
	_item_catalog = {
		"items": items,
		"by_id": by_id,
	}
	# Prefer first catalog weapon / medkit params (ids are data-driven).
	for it in items:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		if str(it.get("type", "")) != "weapon":
			continue
		var params: Variant = it.get("params", {})
		if typeof(params) == TYPE_DICTIONARY:
			apply_weapon({
				"shoot_ap": params.get("shoot_ap", 0),
				"range": params.get("range", 0),
				"damage_min": params.get("damage_min", 0),
				"damage_max": params.get("damage_max", 0),
				"accuracy": params.get("accuracy", 0.0),
				"mag_size": params.get("mag_size", 0),
				"reload_ap": params.get("reload_ap", 0),
			})
		break
	for it2 in items:
		if typeof(it2) != TYPE_DICTIONARY:
			continue
		if str(it2.get("type", "")) != "medkit":
			continue
		var mp: Variant = it2.get("params", {})
		if typeof(mp) == TYPE_DICTIONARY:
			if mp.has("use_ap"):
				_rules["medkit_ap"] = int(mp["use_ap"])
			if mp.has("heal_min"):
				_rules["medkit_heal_min"] = int(mp["heal_min"])
			if mp.has("heal_max"):
				_rules["medkit_heal_max"] = int(mp["heal_max"])
		break


static func has_item_catalog() -> bool:
	return not _item_catalog.is_empty()


static func catalog_items() -> Array:
	return _item_catalog.get("items", [])


static func item_def(item_id: String) -> Dictionary:
	var by_id: Dictionary = _item_catalog.get("by_id", {})
	var d: Variant = by_id.get(item_id, {})
	return d if typeof(d) == TYPE_DICTIONARY else {}


static func can_use_quick_slot(item_id: String) -> bool:
	var params: Variant = item_def(item_id).get("params", {})
	if typeof(params) != TYPE_DICTIONARY:
		return false
	var value: Variant = params.get("quick_slot", false)
	return typeof(value) == TYPE_BOOL and value


## Quick-slot items that stay selected and aim at a cell, like a grenade.
static func quick_aim(item_id: String) -> bool:
	var params: Variant = item_def(item_id).get("params", {})
	if typeof(params) != TYPE_DICTIONARY:
		return false
	var value: Variant = params.get("quick_aim", false)
	return typeof(value) == TYPE_BOOL and value


static func weapon_caliber(weapon_id: String) -> String:
	var p: Variant = item_def(weapon_id).get("params", {})
	if typeof(p) == TYPE_DICTIONARY:
		return str(p.get("caliber", ""))
	return ""


static func ammo_caliber(ammo_id: String) -> String:
	var p: Variant = item_def(ammo_id).get("params", {})
	if typeof(p) != TYPE_DICTIONARY:
		return ""
	var c := str(p.get("caliber", ""))
	if c != "":
		return c
	## Legacy: weapon_id → that weapon's caliber.
	var wid := str(p.get("weapon_id", ""))
	if wid != "":
		return weapon_caliber(wid)
	return ""


static func ammo_id_for_weapon(weapon_id: String) -> String:
	if weapon_id == "":
		return ""
	var cal := weapon_caliber(weapon_id)
	var items: Array = _item_catalog.get("items", [])
	for it in items:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		if str(it.get("type", "")) != "ammo":
			continue
		var id := str(it.get("id", ""))
		if cal != "" and ammo_caliber(id) == cal:
			return id
		## Legacy fallback.
		var params: Variant = it.get("params", {})
		if typeof(params) == TYPE_DICTIONARY and str(params.get("weapon_id", "")) == weapon_id:
			return id
	return ""


static func ammo_fits_weapon(ammo_id: String, weapon_id: String) -> bool:
	if ammo_id == "" or weapon_id == "":
		return false
	var wp: Variant = item_def(weapon_id).get("params", {})
	if typeof(wp) == TYPE_DICTIONARY and bool(wp.get("melee", false)):
		return false
	if typeof(wp) == TYPE_DICTIONARY and wp.has("ammo_ids"):
		var allowed: Variant = wp.get("ammo_ids", [])
		if typeof(allowed) == TYPE_ARRAY:
			for a in allowed:
				if str(a) == ammo_id:
					return true
			return false
	var cal := weapon_caliber(weapon_id)
	if cal == "":
		return false
	return ammo_caliber(ammo_id) == cal


static func unarmed_weapon() -> Dictionary:
	var w: Variant = _rules.get("unarmed_weapon", {})
	if typeof(w) == TYPE_DICTIONARY and int((w as Dictionary).get("shoot_ap", 0)) > 0:
		return (w as Dictionary).duplicate()
	return {}


static func is_melee_weapon(weapon_id: String) -> bool:
	if weapon_id == "unarmed":
		return true
	var wp: Variant = item_def(weapon_id).get("params", {})
	return typeof(wp) == TYPE_DICTIONARY and bool(wp.get("melee", false))


## Ammo fixed damage (params.damage; legacy damage_min fallback).
static func ammo_damage(ammo_id: String) -> int:
	if ammo_id == "":
		return 0
	var ap: Variant = item_def(ammo_id).get("params", {})
	if typeof(ap) != TYPE_DICTIONARY:
		return 0
	var d := int(ap.get("damage", 0))
	if d <= 0:
		d = int(ap.get("damage_min", 0))
	return maxi(0, d)


## Catalog body damage + fixed loaded ammo (or first ammo of caliber if ammo_id empty).
static func total_weapon_damage(weapon_id: String, loaded_ammo_id: String = "") -> Vector2i:
	var wp: Variant = item_def(weapon_id).get("params", {})
	var body_min := 0
	var body_max := 0
	if typeof(wp) == TYPE_DICTIONARY:
		body_min = int(wp.get("damage_min", 0))
		body_max = int(wp.get("damage_max", 0))
	var ammo_id := loaded_ammo_id
	if ammo_id == "":
		ammo_id = ammo_id_for_weapon(weapon_id)
	var a := ammo_damage(ammo_id)
	return Vector2i(body_min + a, body_max + a)


static func rules() -> Dictionary:
	return _rules


static func has_rules() -> bool:
	return not _rules.is_empty()


static func rule_f(key: String) -> float:
	return float(_rules.get(key, 0.0))


static func rule_i(key: String) -> int:
	return int(_rules.get(key, 0))


static func default_stat() -> int:
	return rule_i("default_stat")


static func compute_max_hp(endurance: int = -1) -> int:
	if endurance < 0:
		endurance = default_stat()
	var hp := rule_i("hp_base") + rule_i("hp_per_endurance") * endurance
	return maxi(1, hp)


static func compute_max_ap(strength: int = -1, agility: int = -1, endurance: int = -1) -> int:
	var d := default_stat()
	if strength < 0:
		strength = d
	if agility < 0:
		agility = d
	if endurance < 0:
		endurance = d
	var raw := (
		rule_f("ap_from_strength") * float(strength)
		+ rule_f("ap_from_agility") * float(agility)
		+ rule_f("ap_from_endurance") * float(endurance)
	)
	return maxi(0, int(floor(raw)))


static func compute_carry_weight(strength: int = -1) -> int:
	if strength < 0:
		strength = default_stat()
	return rule_i("carry_weight_base") + rule_i("carry_weight_per_strength") * strength


static func weapon_range() -> int:
	return rule_i("weapon_range")


static func range_hit_penalty(distance: int) -> float:
	var wr := weapon_range()
	if distance < 1 or wr < 1:
		return 1.0
	if distance <= wr:
		return 0.0
	return rule_f("range_over_hit_per_hex") * float(distance - wr)


static func wall_key(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


static func _half(n: int) -> int:
	return n >> 1


static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col, row - _half(col - (col & 1)))


static func axial_to_offset(q: int, r: int) -> Vector2i:
	return Vector2i(q, r + _half(q - (q & 1)))


static func is_hex_neighbor(acol: int, arow: int, bcol: int, brow: int) -> bool:
	var dirs: Array = NEIGHBOR_DIRS[acol & 1]
	for d in dirs:
		var delta: Vector2i = d
		if acol + delta.x == bcol and arow + delta.y == brow:
			return true
	return false


static func hex_neighbors(col: int, row: int) -> Array:
	var out: Array = []
	for d in NEIGHBOR_DIRS[col & 1]:
		var delta: Vector2i = d
		out.append(Vector2i(col + delta.x, row + delta.y))
	return out


static func hex_distance(acol: int, arow: int, bcol: int, brow: int) -> int:
	var a := offset_to_axial(acol, arow)
	var b := offset_to_axial(bcol, brow)
	var dq := a.x - b.x
	var dr := a.y - b.y
	return (absi(dq) + absi(dq + dr) + absi(dr)) / 2


static func hex_line(x0: int, y0: int, x1: int, y1: int) -> Array:
	var n := hex_distance(x0, y0, x1, y1)
	if n == 0:
		return [Vector2i(x0, y0)]
	var a_off := offset_to_axial(x0, y0)
	var b_off := offset_to_axial(x1, y1)
	var a := Vector3(float(a_off.x), float(-a_off.x - a_off.y), float(a_off.y))
	var b := Vector3(float(b_off.x), float(-b_off.x - b_off.y), float(b_off.y))
	var cells: Array = []
	for i in range(n + 1):
		var t := float(i) / float(n)
		var c := a.lerp(b, t)
		var axial := _cube_round(c.x, c.y, c.z)
		cells.append(axial_to_offset(axial.x, axial.y))
	return cells


static func _cube_round(fx: float, fy: float, fz: float) -> Vector2i:
	var rx := int(round(fx))
	var ry := int(round(fy))
	var rz := int(round(fz))
	var x_diff := absf(float(rx) - fx)
	var y_diff := absf(float(ry) - fy)
	var z_diff := absf(float(rz) - fz)
	if x_diff > y_diff and x_diff > z_diff:
		rx = -ry - rz
	elif y_diff > z_diff:
		ry = -rx - rz
	else:
		rz = -rx - ry
	return Vector2i(rx, rz)


## Straight shot ray over flat-top hexes of radius 1. Mirrors server hex_ray.go.
const HEX_RAY_EPS := 1e-9
## How deep the ray must go into a hex (or a whole prop) to count.
const HEX_RAY_MIN_PEN := 0.28
const HEX_RAY_SAMPLES := 32
const HEX_HALF_FLAT := 0.8660254037844386 # sqrt(3)/2
const HEX_UNIT_X: Array[float] = [1.0, 0.5, -0.5, -1.0, -0.5, 0.5]
const HEX_UNIT_Z: Array[float] = [0.0, HEX_HALF_FLAT, HEX_HALF_FLAT, 0.0, -HEX_HALF_FLAT, -HEX_HALF_FLAT]


## Hexes the straight ray enters deeply enough; edge touches and shallow skims do not count.
## objects: wall_key -> object id. Neighbor cells with the same id form one solid prop,
## so a ray along the edge between them does not slip through.
static func hex_ray(x0: int, y0: int, x1: int, y1: int, objects: Dictionary = {}) -> Array:
	var start := Vector2i(x0, y0)
	var end := Vector2i(x1, y1)
	if start == end:
		return [start]
	var ax := 1.5 * float(x0)
	var az := 2.0 * HEX_HALF_FLAT * (float(y0) + 0.5 * float(x0 & 1))
	var bx := 1.5 * float(x1)
	var bz := 2.0 * HEX_HALF_FLAT * (float(y1) + 0.5 * float(x1 & 1))
	var hits: Array = []
	for col in range(mini(x0, x1) - 1, maxi(x0, x1) + 2):
		var cx := 1.5 * float(col)
		var x_lo := maxf(minf(ax, bx), cx - 1.0)
		var x_hi := minf(maxf(ax, bx), cx + 1.0)
		if x_lo > x_hi + HEX_RAY_EPS:
			continue
		var z0 := az
		var z1 := bz
		if absf(bx - ax) > HEX_RAY_EPS:
			var k := (bz - az) / (bx - ax)
			z0 = az + k * (x_lo - ax)
			z1 = az + k * (x_hi - ax)
		var shift := 0.5 * float(col & 1)
		var row_lo := int(floor((minf(z0, z1) - HEX_HALF_FLAT) / (2.0 * HEX_HALF_FLAT) - shift))
		var row_hi := int(ceil((maxf(z0, z1) + HEX_HALF_FLAT) / (2.0 * HEX_HALF_FLAT) - shift))
		for row in range(row_lo, row_hi + 1):
			var c := Vector2i(col, row)
			if c == start or c == end:
				continue
			var cz := 2.0 * HEX_HALF_FLAT * (float(row) + shift)
			# Hex-local segment: from (lx, lz) along (bx - ax, bz - az).
			var span := _segment_touches_hex(ax - cx, az - cz, bx - ax, bz - az)
			if span.is_empty():
				continue
			if _ray_enters_hex(ax - cx, az - cz, bx - ax, bz - az, span[0], span[1], c, objects):
				hits.append({"cell": c, "t0": span[0]})
	hits.sort_custom(func(p, q):
		if absf(float(p.t0) - float(q.t0)) > HEX_RAY_EPS:
			return float(p.t0) < float(q.t0)
		if p.cell.x != q.cell.x:
			return p.cell.x < q.cell.x
		return p.cell.y < q.cell.y
	)
	var out: Array = [start]
	for h in hits:
		out.append(h.cell)
	out.append(end)
	return out


## Clip to the closed hex: [t0, t1], or empty when there is no contact.
static func _segment_touches_hex(lx: float, lz: float, dx: float, dz: float) -> Array[float]:
	var t0 := 0.0
	var t1 := 1.0
	for i in 6:
		var j := (i + 1) % 6
		var ex := HEX_UNIT_X[j] - HEX_UNIT_X[i]
		var ez := HEX_UNIT_Z[j] - HEX_UNIT_Z[i]
		var c0 := ex * (lz - HEX_UNIT_Z[i]) - ez * (lx - HEX_UNIT_X[i])
		var cd := ex * dz - ez * dx
		if absf(cd) < HEX_RAY_EPS:
			if c0 < -HEX_RAY_EPS:
				return []
			continue
		var t := (-HEX_RAY_EPS - c0) / cd
		if cd > 0.0:
			t0 = maxf(t0, t)
		else:
			t1 = minf(t1, t)
		if t0 > t1:
			return []
	return [t0, t1]


static func _ray_enters_hex(lx: float, lz: float, dx: float, dz: float, t0: float, t1: float, c: Vector2i, objects: Dictionary) -> bool:
	var outer: Array[int] = []
	for i in 6:
		if not _same_object(objects, c, _hex_edge_neighbor(c, i)):
			outer.append(i)
	for s in HEX_RAY_SAMPLES + 1:
		var t := t0 + (t1 - t0) * float(s) / float(HEX_RAY_SAMPLES)
		var px := lx + dx * t
		var pz := lz + dz * t
		var depth := INF
		for i in outer:
			depth = minf(depth, _hex_edge_distance(px, pz, i))
		if depth + HEX_RAY_EPS >= HEX_RAY_MIN_PEN:
			return true
	return false


## Distance from a hex-local point to edge i (edge length is 1).
static func _hex_edge_distance(px: float, pz: float, i: int) -> float:
	var j := (i + 1) % 6
	var ex := HEX_UNIT_X[j] - HEX_UNIT_X[i]
	var ez := HEX_UNIT_Z[j] - HEX_UNIT_Z[i]
	var qx := px - HEX_UNIT_X[i]
	var qz := pz - HEX_UNIT_Z[i]
	var u := clampf(qx * ex + qz * ez, 0.0, 1.0)
	var rx := qx - ex * u
	var rz := qz - ez * u
	return sqrt(rx * rx + rz * rz)


## Cell across edge i (between vertices i and i+1).
static func _hex_edge_neighbor(c: Vector2i, i: int) -> Vector2i:
	var odd := c.x & 1
	match i:
		0:
			return Vector2i(c.x + 1, c.y + odd)
		1:
			return Vector2i(c.x, c.y + 1)
		2:
			return Vector2i(c.x - 1, c.y + odd)
		3:
			return Vector2i(c.x - 1, c.y - 1 + odd)
		4:
			return Vector2i(c.x, c.y - 1)
		_:
			return Vector2i(c.x + 1, c.y - 1 + odd)


static func _same_object(objects: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	if objects.is_empty():
		return false
	var id_a: Variant = objects.get(wall_key(a.x, a.y))
	if id_a == null:
		return false
	var id_b: Variant = objects.get(wall_key(b.x, b.y))
	return id_b != null and id_a == id_b


## walls: wall_key -> kind, objects: wall_key -> object id.
static func obstacles_on_shot(walls: Dictionary, objects: Dictionary, x0: int, y0: int, x1: int, y1: int) -> Array:
	var out: Array = []
	if walls.is_empty():
		return out
	var cells := hex_ray(x0, y0, x1, y1, objects)
	for c in cells:
		var cell: Vector2i = c
		if cell.x == x0 and cell.y == y0:
			continue
		if cell.x == x1 and cell.y == y1:
			continue
		var key := wall_key(cell.x, cell.y)
		if walls.has(key):
			out.append({"x": cell.x, "y": cell.y, "kind": str(walls[key])})
	return out


static func first_wall_on_shot(walls: Dictionary, objects: Dictionary, x0: int, y0: int, x1: int, y1: int) -> Variant:
	var obs := obstacles_on_shot(walls, objects, x0, y0, x1, y1)
	if obs.is_empty():
		return null
	var o: Dictionary = obs[0]
	return Vector2i(int(o.x), int(o.y))


## Mirrors server EvaluateShot. Stats/coeffs only from applied rules + args.
## Returns {blocked, chance, wall, soft, distance}.
static func evaluate_shot(
	walls: Dictionary,
	objects: Dictionary,
	x0: int, y0: int, x1: int, y1: int,
	shooter_posture: String,
	target_posture: String,
	shooter_marksmanship: int = -1,
	target_agility: int = -1
) -> Dictionary:
	var dist := hex_distance(x0, y0, x1, y1)
	var dstat := default_stat()
	if shooter_marksmanship < 0:
		shooter_marksmanship = dstat
	if target_agility < 0:
		target_agility = dstat

	var obs := obstacles_on_shot(walls, objects, x0, y0, x1, y1)
	for o in obs:
		if _is_full_cover_kind(str(o.kind)):
			return {
				"blocked": true,
				"chance": 0.0,
				"wall": Vector2i(int(o.x), int(o.y)),
				"soft": false,
				"distance": dist,
			}
	var path_obs: Array = []
	for o in obs:
		if _shooter_soft_cover(objects, o, x0, y0):
			continue
		path_obs.append(o)
	if target_posture == "cover" and not path_obs.is_empty():
		var first: Dictionary = path_obs[0]
		return {
			"blocked": true,
			"chance": 0.0,
			"wall": Vector2i(int(first.x), int(first.y)),
			"soft": false,
			"distance": dist,
		}

	var defense := 0.0
	var soft_wall := Vector2i(-1, -1)
	var has_soft := false
	for o in path_obs:
		var kind := str(o.kind)
		if not _is_soft_cover_kind(kind):
			continue
		var d := _soft_defense(target_posture, kind)
		if not has_soft or d > defense:
			defense = d
			soft_wall = Vector2i(int(o.x), int(o.y))
			has_soft = true
	if not has_soft:
		defense = _open_defense(target_posture)

	var pose := rule_f("hit_pose_bonus_stand")
	match shooter_posture:
		"sit":
			pose = rule_f("hit_pose_bonus_sit")
		"run":
			pose = rule_f("hit_pose_bonus_run")
	var mark := float(maxi(0, shooter_marksmanship)) * rule_f("hit_per_accuracy_stat")
	var dodge := float(maxi(0, target_agility)) * rule_f("dodge_per_agility")
	if target_posture == "run":
		dodge += rule_f("hit_pose_dodge_run")
	var chance := (
		rule_f("weapon_accuracy")
		+ rule_f("shooter_skill") * rule_f("shooter_skill_mod")
		- range_hit_penalty(dist)
		+ pose
		- defense
		+ mark
		- dodge
	)
	chance = clampf(chance, 0.0, rule_f("hit_chance_cap"))
	return {
		"blocked": false,
		"chance": chance,
		"wall": soft_wall,
		"soft": has_soft,
		"distance": dist,
	}


static func _open_defense(target_posture: String) -> float:
	if target_posture == "cover":
		return rule_f("def_cover_open")
	if target_posture == "sit":
		return rule_f("def_sit_open")
	return rule_f("def_stand_open")


## Cover tier: full / half / window (object kind → rules). Mirrors server ObstacleKind.Tier.
static func cover_tier(kind: String) -> String:
	match kind:
		"concrete_barrier_wall", "block_wall", "full", "shop_office":
			return "full"
		"window":
			return "window"
		_:
			return "half" # concrete_barrier, car, block, half, unknown


static func _is_full_cover_kind(kind: String) -> bool:
	return cover_tier(kind) == "full"


static func _is_half_cover_kind(kind: String) -> bool:
	return cover_tier(kind) == "half"


## Mirrors server ShooterCoverIgnoreDistance.
const SHOOTER_COVER_IGNORE_DISTANCE := 1


static func _shooter_soft_cover(objects: Dictionary, o: Dictionary, x0: int, y0: int) -> bool:
	if not _is_soft_cover_kind(str(o.kind)):
		return false
	var start := Vector2i(int(o.x), int(o.y))
	if hex_distance(start.x, start.y, x0, y0) <= SHOOTER_COVER_IGNORE_DISTANCE:
		return true
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for n in hex_neighbors(c.x, c.y):
			var next: Vector2i = n
			if seen.has(next):
				continue
			if _same_object(objects, c, next):
				if hex_distance(next.x, next.y, x0, y0) <= SHOOTER_COVER_IGNORE_DISTANCE:
					return true
				seen[next] = true
				queue.append(next)
	return false


static func _is_soft_cover_kind(kind: String) -> bool:
	## half or window — affects chance / miss VFX; does not hard-block.
	var t := cover_tier(kind)
	return t == "half" or t == "window"


static func _soft_defense(target_posture: String, kind: String) -> float:
	var window := cover_tier(kind) == "window"
	if target_posture == "sit":
		return rule_f("def_sit_window") if window else rule_f("def_sit_half")
	if window:
		return rule_f("def_stand_window")
	return rule_f("def_stand_half")


static func can_shoot_from(posture: String) -> bool:
	# Match server: cover blocks; run allowed with hit_pose_bonus_run penalty.
	return posture == "stand" or posture == "sit" or posture == "run"
