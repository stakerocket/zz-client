extends RefCounted

## Настройки визуальных моделей персонажей.
## Чтобы добавить модель, добавьте запись в MODELS с новым id и путём к сцене.
## Неуказанные параметры берутся из значений по умолчанию ниже.
## По умолчанию ожидается скелет Mixamo и те же названия анимаций, что у rider.
const DEFAULT_ID := "rider"

const MODELS := {
	"rider": {
		"scene": preload("res://assets/units/rider/rider.glb"),
		## World meters: rider/rider.glb AABB Y ≈1.00 → scale 1.801 ≈ 1.80 m tall.
		"scale": 1.801,
		"height": 1.80,
		## Rifle idle soles sit 7.12 mm above y=0. Drop the mesh so the gap is 1 mm.
		"foot_sink": 0.00612,
		"yaw_offset": 0.0,
		## Fixed nameplate heights with clearance for the backpack, movement and turns.
		"nameplate_heights": {
			"stand": 2.15,
			"run": 2.15,
			"sit": 1.93,
			"cover": 1.36,
		},
	},
}

class Settings extends RefCounted:
	var scene: PackedScene = preload("res://assets/units/rider/rider.glb")
	var scale: float = 1.801
	var height: float = 1.80
	var foot_sink: float = 0.00612
	var yaw_offset: float = 0.0
	var nameplate_heights: Dictionary = {
		"stand": 2.15,
		"run": 2.15,
		"sit": 1.93,
		"cover": 1.36,
	}
	## glTF metallic/roughness factors. 1.0 keeps rider2_rm channels at 1:1.
	var metallic: float = 1.0
	var roughness: float = 1.0
	var metallic_specular: float = 0.30
	var normal_scale: float = 0.95
	var bone_prefix: String = "mixamorig_"
	var hips_bone: String = "Hips"
	## Logical animation name -> animation name in the model.
	var animations: Dictionary = {}
	var animation_speeds: Dictionary = {
		"walk": 0.93,
		"rifle_walk": 1.35,
		"rifle_run": 1.28,
		"pistol_walk": 0.63,
		"pistol_run": 1.86,
		"crouch_walk": 1.16,
	}
	## Farthest corpse point, model space at yaw 0. Reach is world meters after scaling.
	var death_falls: Dictionary = {
		"death1": {"local": Vector3(0.98455, 0.0, 0.17513), "reach": 2.35},
		"death2": {"local": Vector3(-0.11365, 0.0, -0.99352), "reach": 1.32},
		"death3": {"local": Vector3(-0.41078, 0.0, 0.91174), "reach": 2.43},
	}

	var chest_heights: Dictionary = {}

	func chest_height(posture: String) -> float:
		if chest_heights.has(posture):
			return float(chest_heights[posture])
		match posture:
			"sit":
				return height * 0.40
			"cover":
				return height * 0.31
			_:
				return height * 0.62

	func nameplate_height(posture: String) -> float:
		return float(nameplate_heights.get(posture, nameplate_heights.get("stand", 2.15)))


static var _cache: Dictionary = {}


static func get_settings(id: String = DEFAULT_ID) -> Settings:
	var key := id
	if key == "":
		key = DEFAULT_ID
	if not MODELS.has(key):
		push_warning("Unknown unit model '%s', using '%s'" % [key, DEFAULT_ID])
		key = DEFAULT_ID
	if _cache.has(key):
		return _cache[key] as Settings
	var settings := Settings.new()
	var values: Dictionary = MODELS[key]
	for property in values:
		if property in ["nameplate_heights", "animations", "animation_speeds", "death_falls"]:
			var merged: Dictionary = (settings.get(property) as Dictionary).duplicate(true)
			merged.merge(values[property], true)
			settings.set(property, merged)
		else:
			settings.set(property, values[property])
	var heights: Dictionary = values.get("nameplate_heights", {})
	if heights.has("stand") and not heights.has("run"):
		settings.nameplate_heights["run"] = heights["stand"]
	_cache[key] = settings
	return settings
