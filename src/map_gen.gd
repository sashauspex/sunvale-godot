extends RefCounted

const Constants = preload("res://src/constants.gd")


class Mulberry32:
	var _a: int

	func _init(seed_val: int) -> void:
		var u := seed_val & 0xFFFFFFFF
		_a = 1 if u == 0 else u

	static func _u32(v: int) -> int:
		return v & 0xFFFFFFFF

	static func _s32(v: int) -> int:
		var u := v & 0xFFFFFFFF
		return u - 0x100000000 if (u & 0x80000000) != 0 else u

	static func _imul(a: int, b: int) -> int:
		return _s32(_s32(a) * _s32(b))

	func next() -> float:
		_a = _s32(_a)
		_a = _s32(_a + 0x6d2b79f5)
		var t := _imul(_a ^ (_u32(_a) >> 15), _s32(1 | _a))
		t = _s32(_s32(t + _imul(t ^ (_u32(t) >> 7), _s32(61 | t))) ^ t)
		return float(_u32(t ^ (_u32(t) >> 14))) / 4294967296.0


static func create_empty_tile(x: int, y: int, terrain: String = "grass", variant: int = 0) -> Dictionary:
	return {
		"x": x,
		"y": y,
		"terrain": terrain,
		"variant": variant,
		"type": Constants.TILE_TYPE.EMPTY,
		"level": 0,
		"growth": 0,
		"connected": false,
		"outside_connection": false,
		"traffic": 0,
		"pollution": 0.0,
		"park_bonus": 0.0,
		"happiness": 65,
		"population": 0,
		"jobs": 0,
		"powered": false,
		"power_overload": false,
		"clinic_covered": false,
		"clinic_overload": false,
		"service_load": 0,
		"service_capacity": 0,
		"service_overloaded": false,
	}


static func generate_terrain(seed_val: int = 2026, width: int = Constants.GRID_WIDTH, height: int = Constants.GRID_HEIGHT) -> Array:
	var rng := Mulberry32.new(seed_val)
	var grid: Array = []

	# River runs roughly vertically with a gentle sine meander across x ~ 62% of map
	var river_center_base := float(int(floor(float(width) * 0.62))) + (rng.next() * 2.0 - 1.0)
	var phase := rng.next() * TAU
	var freq := 0.34 + rng.next() * 0.1

	for y in range(height):
		var row: Array = []
		var river_center := river_center_base + sin(float(y) * freq + phase) * 2.1

		for x in range(width):
			var dist_to_river := absf(float(x) - river_center)
			var terrain: String = Constants.TERRAIN.GRASS

			if dist_to_river <= 0.95:
				terrain = Constants.TERRAIN.WATER
			elif dist_to_river > 2.2:
				var dx_hub := float(x - int(floor(float(width) * 0.3)))
				var dy_hub := float(y - int(floor(float(height) * 0.5)))
				var dist_from_start_hub := sqrt(dx_hub * dx_hub + dy_hub * dy_hub)
				var noise := (
					sin(float(x) * 0.65 + float(seed_val)) * cos(float(y) * 0.55 - float(seed_val) * 0.5)
					+ (rng.next() - 0.5) * 0.85
				)
				if dist_from_start_hub > 3.8 and noise > 0.58:
					terrain = Constants.TERRAIN.FOREST

			var variant := int(floor(rng.next() * 4.0))
			row.append(create_empty_tile(x, y, terrain, variant))

		grid.append(row)

	return grid
