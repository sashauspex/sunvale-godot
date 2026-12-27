extends RefCounted

const Constants = preload("res://src/constants.gd")
const MapGen = preload("res://src/map_gen.gd")

const DIRS := [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]


static func is_road_like(tile: Variant) -> bool:
	if tile == null:
		return false
	return tile.type == Constants.TILE_TYPE.ROAD or tile.type == Constants.TILE_TYPE.BRIDGE


static func in_bounds(city: Dictionary, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < int(city.width) and y < int(city.height)


static func get_tile(city: Dictionary, x: int, y: int) -> Variant:
	if not in_bounds(city, x, y):
		return null
	return city.grid[y][x]


static func update_tile_capacity(tile: Dictionary) -> void:
	var lvl: int = clampi(int(tile.level), 0, 3)
	if tile.type == Constants.TILE_TYPE.RESIDENTIAL:
		tile.population = Constants.LEVEL_POPULATION[lvl]
		tile.jobs = 0
	elif tile.type == Constants.TILE_TYPE.COMMERCIAL:
		tile.population = 0
		tile.jobs = Constants.LEVEL_JOBS_C[lvl]
	elif tile.type == Constants.TILE_TYPE.INDUSTRIAL:
		tile.population = 0
		tile.jobs = Constants.LEVEL_JOBS_I[lvl]
	else:
		tile.population = 0
		tile.jobs = 0


static func create_city(
	seed_val: int = 2026,
	width: int = Constants.GRID_WIDTH,
	height: int = Constants.GRID_HEIGHT,
	starter: bool = true,
	city_name: String = "Sunvale"
) -> Dictionary:
	var city := {
		"version": 1,
		"name": city_name,
		"seed": seed_val,
		"width": width,
		"height": height,
		"tick": 0,
		"funds": Constants.INITIAL_FUNDS,
		"tax_rate": Constants.DEFAULT_TAX_RATE,
		"grid": MapGen.generate_terrain(seed_val, width, height),
		"demand": {"residential": 50, "commercial": 25, "industrial": 30},
		"metrics": {
			"population": 0,
			"commercial_jobs": 0,
			"industrial_jobs": 0,
			"total_jobs": 0,
			"happiness": 70,
			"traffic_load": 0,
			"congested_roads": 0,
			"road_count": 0,
			"bridge_count": 0,
			"park_count": 0,
			"unconnected_zones": 0,
			"power_coverage": 0,
			"clinic_coverage": 0,
			"power_capacity": 0,
			"power_demand": 0,
			"power_overloaded_zones": 0,
			"clinic_overloaded_zones": 0,
			"unemployment": 0,
		},
		"budget": {
			"residential_tax": 0,
			"commercial_tax": 0,
			"industrial_tax": 0,
			"total_revenue": 0,
			"road_upkeep": 0,
			"park_upkeep": 0,
			"service_upkeep": 0,
			"debt_interest": 0,
			"total_upkeep": 0,
			"net_income": 0,
		},
		"history": [],
		"completed_milestones": [],
		"pending_event": null,
		"next_event_tick": 6,
		"event_count": 0,
		"modifiers": [],
		"event_log": [],
		"outside_connection": null,
	}

	if starter:
		seed_starter_hamlet(city)

	recompute_basic_fields(city)
	return city


static func seed_starter_hamlet(city: Dictionary) -> void:
	var cx: int = int(floor(float(city.width) * 0.28))
	var cy: int = int(floor(float(city.height) * 0.5))

	# Main street continues west to the map edge: regional road to the
	# outside world. A road must come from somewhere and go somewhere
	# (owner feedback 2026-12-24) — no dead-end street in a vacuum.
	for x in range(0, cx + 4):
		var t: Variant = get_tile(city, x, cy)
		if t != null:
			if t.terrain == Constants.TERRAIN.WATER:
				t.type = Constants.TILE_TYPE.BRIDGE
			else:
				t.terrain = Constants.TERRAIN.GRASS
				t.type = Constants.TILE_TYPE.ROAD
	var edge: Variant = get_tile(city, 0, cy)
	if edge != null:
		edge.outside_connection = true
		city.outside_connection = {"x": 0, "y": cy, "dir": "west"}

	var starter_buildings := [
		{"x": cx - 1, "y": cy - 1, "type": Constants.TILE_TYPE.RESIDENTIAL, "level": 1},
		{"x": cx, "y": cy - 1, "type": Constants.TILE_TYPE.RESIDENTIAL, "level": 1},
		{"x": cx + 1, "y": cy + 1, "type": Constants.TILE_TYPE.COMMERCIAL, "level": 1},
		{"x": cx - 2, "y": cy + 1, "type": Constants.TILE_TYPE.PARK, "level": 0},
		{"x": cx + 3, "y": cy - 1, "type": Constants.TILE_TYPE.POWER, "level": 0},
	]

	for b in starter_buildings:
		var t: Variant = get_tile(city, b.x, b.y)
		if t != null and t.terrain != Constants.TERRAIN.WATER and t.type == Constants.TILE_TYPE.EMPTY:
			t.terrain = Constants.TERRAIN.GRASS
			t.type = b.type
			t.level = b.level
			t.growth = 20
			update_tile_capacity(t)


static func seed_story_landing(city: Dictionary) -> void:
	# Story start (Issue #5): untouched valley + mandatory edge road connection
	# where settlers' caravan arrives from the outside world. No prebuilt town.
	var cy: int = int(floor(float(city.height) * 0.5))
	for x in range(0, 2):
		var t: Variant = get_tile(city, x, cy)
		if t != null:
			if t.terrain == Constants.TERRAIN.WATER:
				t.type = Constants.TILE_TYPE.BRIDGE
			else:
				t.terrain = Constants.TERRAIN.GRASS
				t.type = Constants.TILE_TYPE.ROAD
	var edge: Variant = get_tile(city, 0, cy)
	if edge != null:
		edge.outside_connection = true
		city.outside_connection = {"x": 0, "y": cy, "dir": "west"}
	# Clear forest on the camp tent plot by the western entry
	for dx_camp in [0, 1]:
		var ct: Variant = get_tile(city, dx_camp, cy - 1)
		if ct != null and ct.terrain == Constants.TERRAIN.FOREST:
			ct.terrain = Constants.TERRAIN.GRASS
	# Clear a gentle meadow around the western landing & center clearing
	var cx: int = int(floor(float(city.width) * 0.28))
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var mt: Variant = get_tile(city, cx + dx, cy + dy)
			if mt != null and mt.terrain == Constants.TERRAIN.FOREST:
				mt.terrain = Constants.TERRAIN.GRASS


static func get_tool_cost(tile: Variant, tool: String) -> int:
	if tile == null:
		return 0
	if tool == Constants.TOOLS.ROAD and tile.terrain == Constants.TERRAIN.WATER:
		return int(Constants.TOOL_META[Constants.TOOLS.ROAD].bridge_cost)
	if Constants.TOOL_META.has(tool):
		return int(Constants.TOOL_META[tool].get("cost", 0))
	return 0


static func can_place_tool(city: Dictionary, x: int, y: int, tool: String) -> Dictionary:
	var tile: Variant = get_tile(city, x, y)
	if tile == null:
		return {"ok": false, "reason": "За пределами карты", "cost": 0}

	if tool == Constants.TOOLS.INSPECT:
		return {"ok": true, "reason": "", "cost": 0}

	if tool == Constants.TOOLS.BULLDOZE:
		var has_stop := not str(tile.get("transit_stop", "")).is_empty()
		if bool(tile.get("outside_connection", false)) and not has_stop:
			return {"ok": false, "reason": "Внешнее соединение снести нельзя — город отрежут от мира", "cost": 0}
		var bcost: int = int(Constants.TOOL_META[Constants.TOOLS.BULLDOZE].cost)
		if tile.type == Constants.TILE_TYPE.EMPTY and tile.terrain != Constants.TERRAIN.FOREST:
			return {"ok": false, "reason": "Сносить нечего", "cost": 0}
		if int(city.funds) < bcost:
			return {"ok": false, "reason": "Не хватает денег в казне", "cost": bcost}
		return {"ok": true, "reason": "", "cost": bcost}

	var cost := get_tool_cost(tile, tool)

	if tool == Constants.TOOLS.ROAD:
		if is_road_like(tile):
			return {"ok": false, "reason": "Здесь уже есть дорога", "cost": 0}
		if tile.type != Constants.TILE_TYPE.EMPTY:
			return {"ok": false, "reason": "Сначала снесите здание", "cost": 0}
		if int(city.funds) < cost:
			return {"ok": false, "reason": "Не хватает денег в казне", "cost": cost}
		return {"ok": true, "reason": "", "cost": cost}

	if tile.terrain == Constants.TERRAIN.WATER:
		return {"ok": false, "reason": "На воде строить нельзя (только мост)", "cost": 0}
	if tile.type != Constants.TILE_TYPE.EMPTY:
		return {"ok": false, "reason": "Клетка уже занята", "cost": 0}
	if int(city.funds) < cost:
		return {"ok": false, "reason": "Не хватает денег в казне", "cost": cost}
	return {"ok": true, "reason": "", "cost": cost}


static func apply_tool(city: Dictionary, x: int, y: int, tool: String, recompute: bool = true) -> Dictionary:
	var check := can_place_tool(city, x, y, tool)
	var tile: Variant = get_tile(city, x, y)
	if not bool(check.ok):
		var out := check.duplicate()
		out["tile"] = tile
		return out

	if tool == Constants.TOOLS.INSPECT:
		return {"ok": true, "action": "inspect", "cost": 0, "tile": tile}

	city.funds = int(city.funds) - int(check.cost)

	if tool == Constants.TOOLS.BULLDOZE:
		if is_road_like(tile) and not str(tile.get("transit_stop", "")).is_empty():
			tile["transit_stop"] = ""
			if recompute:
				recompute_basic_fields(city)
			return {"ok": true, "action": "bulldoze_stop", "cost": int(check.cost), "tile": tile}
		if tile.type != Constants.TILE_TYPE.EMPTY:
			tile.type = Constants.TILE_TYPE.EMPTY
			tile.level = 0
			tile.growth = 0
			tile.population = 0
			tile.jobs = 0
			tile.connected = false
			tile.traffic = 0
			tile["road_tier"] = 0
			tile["transit_stop"] = ""
		elif tile.terrain == Constants.TERRAIN.FOREST:
			tile.terrain = Constants.TERRAIN.GRASS
		if recompute:
			recompute_basic_fields(city)
		return {"ok": true, "action": "bulldoze", "cost": int(check.cost), "tile": tile}

	if tool == Constants.TOOLS.ROAD:
		if tile.terrain == Constants.TERRAIN.WATER:
			tile.type = Constants.TILE_TYPE.BRIDGE
		else:
			if tile.terrain == Constants.TERRAIN.FOREST:
				tile.terrain = Constants.TERRAIN.GRASS
			tile.type = Constants.TILE_TYPE.ROAD
		tile.level = 0
		tile.growth = 0
		tile.population = 0
		tile.jobs = 0
		if recompute:
			recompute_basic_fields(city)
		return {"ok": true, "action": "build", "cost": int(check.cost), "tile": tile}

	if tile.terrain == Constants.TERRAIN.FOREST:
		tile.terrain = Constants.TERRAIN.GRASS
	tile.type = tool
	tile.level = 0
	tile.growth = 0
	update_tile_capacity(tile)
	if recompute:
		recompute_basic_fields(city)
	return {"ok": true, "action": "build", "cost": int(check.cost), "tile": tile}


## Stage 1 lightweight connectivity & visual state calculation.
## Stage 2 (sim.gd) will replace/expand this with full capacity-enforced simulation.
static func recompute_basic_fields(city: Dictionary) -> void:
	var w: int = int(city.width)
	var h: int = int(city.height)
	var grid: Array = city.grid

	var power_plants: Array = []
	var parks: Array = []
	var industries: Array = []
	var pop: int = 0
	var road_count: int = 0
	var bridge_count: int = 0
	var park_count: int = 0

	for y in range(h):
		for x in range(w):
			var tile: Dictionary = grid[y][x]
			tile.pollution = 0.0
			tile.park_bonus = 0.0
			tile.powered = false
			tile.power_overload = false
			tile.clinic_covered = false
			tile.clinic_overload = false
			tile.service_load = 0
			tile.service_capacity = 0
			tile.service_overloaded = false

			if tile.type == Constants.TILE_TYPE.ROAD:
				road_count += 1
				tile.connected = false
			elif tile.type == Constants.TILE_TYPE.BRIDGE:
				bridge_count += 1
				tile.connected = false
			elif tile.type != Constants.TILE_TYPE.EMPTY:
				var has_road := false
				for d in DIRS:
					var nb: Variant = get_tile(city, x + d.x, y + d.y)
					if is_road_like(nb):
						has_road = true
						break
				tile.connected = has_road
				update_tile_capacity(tile)
				pop += int(tile.population)
				if tile.type == Constants.TILE_TYPE.POWER:
					power_plants.append(tile)
				elif tile.type == Constants.TILE_TYPE.PARK:
					park_count += 1
					parks.append(tile)
				elif tile.type == Constants.TILE_TYPE.INDUSTRIAL:
					industries.append(tile)
			else:
				tile.connected = false

	# Design rule: a road network counts only if it reaches the outside
	# connection at the map edge. BFS from the edge over road-like tiles;
	# zones grow only with access to that connected network (stage 2 sim
	# must enforce growth on tile.connected).
	var oc: Variant = city.get("outside_connection", null)
	if oc is Dictionary:
		var ox: int = int(oc.get("x", -1))
		var oy: int = int(oc.get("y", -1))
		if in_bounds(city, ox, oy):
			var seen := PackedByteArray()
			seen.resize(w * h)
			seen.fill(0)
			var queue: Array[Vector2i] = [Vector2i(ox, oy)]
			seen[oy * w + ox] = 1
			var head: int = 0
			while head < queue.size():
				var cur: Vector2i = queue[head]
				head += 1
				var ct: Dictionary = grid[cur.y][cur.x]
				if not is_road_like(ct):
					continue
				ct.connected = true
				for d in DIRS:
					var nx: int = cur.x + d.x
					var ny: int = cur.y + d.y
					if nx >= 0 and nx < w and ny >= 0 and ny < h:
						var nidx: int = ny * w + nx
						if seen[nidx] == 0:
							seen[nidx] = 1
							queue.append(Vector2i(nx, ny))
	var unconnected := 0
	for y2 in range(h):
		for x2 in range(w):
			var zt: Dictionary = grid[y2][x2]
			if zt.type != Constants.TILE_TYPE.EMPTY and not is_road_like(zt):
				var access := false
				for d in DIRS:
					var nb2: Variant = get_tile(city, x2 + d.x, y2 + d.y)
					if is_road_like(nb2) and bool(nb2.connected):
						access = true
						break
				zt.connected = access
				if not access and zt.type in [Constants.TILE_TYPE.RESIDENTIAL, Constants.TILE_TYPE.COMMERCIAL, Constants.TILE_TYPE.INDUSTRIAL]:
					unconnected += 1
	city.metrics.unconnected_zones = unconnected

	var power_radius: float = float(Constants.TOOL_META[Constants.TOOLS.POWER].radius) + 0.4
	for plant in power_plants:
		if not bool(plant.connected):
			continue
		for dy in range(-5, 6):
			for dx in range(-5, 6):
				if sqrt(float(dx * dx + dy * dy)) > power_radius:
					continue
				var t: Variant = get_tile(city, int(plant.x) + dx, int(plant.y) + dy)
				if t != null:
					t.powered = true

	for ind in industries:
		var strength: float = 10.0 + float(ind.level) * 8.0
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var dist := sqrt(float(dx * dx + dy * dy))
				if dist > 3.2:
					continue
				var t: Variant = get_tile(city, int(ind.x) + dx, int(ind.y) + dy)
				if t != null:
					t.pollution += strength * (1.0 - dist / 3.6)

	for park in parks:
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var dist := sqrt(float(dx * dx + dy * dy))
				if dist > 3.2:
					continue
				var t: Variant = get_tile(city, int(park.x) + dx, int(park.y) + dy)
				if t != null:
					var falloff := 1.0 - dist / 3.6
					t.park_bonus += 15.0 * falloff
					t.pollution = maxf(0.0, float(t.pollution) - 5.0 * falloff)

	city.metrics.population = pop
	city.metrics.road_count = road_count
	city.metrics.bridge_count = bridge_count
	city.metrics.park_count = park_count
