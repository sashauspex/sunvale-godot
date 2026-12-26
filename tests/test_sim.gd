extends SceneTree

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")


var _failed: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed = true
		printerr("FAIL: " + msg)
		quit(1)


func _connect_edge_road(city: Dictionary, y: int, max_x: int) -> void:
	for x in range(0, max_x + 1):
		var t: Dictionary = CityState.get_tile(city, x, y)
		t.terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(city, x, y, Constants.TOOLS.ROAD)
	var edge: Dictionary = CityState.get_tile(city, 0, y)
	edge.outside_connection = true
	city.outside_connection = {"x": 0, "y": y, "dir": "west"}
	Sim.recompute_simulation_fields(city)


func _init() -> void:
	# 1. Starter hamlet powered & positive population/jobs
	var city := Sim.create_city(2026, 24, 18, true)
	_assert(int(city.metrics.population) > 0, "starter population > 0")
	_assert(int(city.metrics.commercial_jobs) > 0, "starter jobs > 0")
	_assert(int(city.metrics.power_coverage) == 100, "starter power coverage == 100")
	_assert(int(city.metrics.power_capacity) >= 240, "starter power capacity >= 240")
	_assert(int(city.budget.service_upkeep) > 0, "turbine upkeep charged")
	_assert(city.outside_connection != null, "outside connection set")

	# 2. Isolated road network is NOT connected and zones do NOT grow
	var iso := Sim.create_city(2026, 24, 18, false)
	for x in range(4, 9):
		CityState.get_tile(iso, x, 5).terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(iso, x, 5, Constants.TOOLS.ROAD)
	var iso_r: Dictionary = CityState.get_tile(iso, 5, 4)
	iso_r.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(iso, 5, 4, Constants.TOOLS.RESIDENTIAL)
	iso_r.growth = 80
	Sim.step_simulation(iso, func() -> float: return 0.5)
	_assert(not bool(iso_r.connected), "isolated zone must stay unconnected")
	_assert(int(iso_r.growth) < 80, "isolated zone growth must decay")

	# 3. Connected road BFS traffic from R to I
	var tc := Sim.create_city(2026, 24, 18, false)
	_connect_edge_road(tc, 2, 5)
	var r_tile: Dictionary = CityState.get_tile(tc, 1, 1)
	r_tile.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(tc, 1, 1, Constants.TOOLS.RESIDENTIAL)
	r_tile.level = 1
	var i_tile: Dictionary = CityState.get_tile(tc, 5, 1)
	i_tile.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(tc, 5, 1, Constants.TOOLS.INDUSTRIAL)
	i_tile.level = 1
	Sim.step_simulation(tc, func() -> float: return 0.5)
	_assert(bool(r_tile.connected) and bool(i_tile.connected), "edge-linked zones connected")
	_assert(int(CityState.get_tile(tc, 3, 2).traffic) > 0, "commute traffic on mid road")

	# 4. Power cap & brownout, plus second turbine clears overload
	var pc := Sim.create_city(2026, 24, 18, false)
	pc.funds = 5000
	_connect_edge_road(pc, 3, 10)
	CityState.get_tile(pc, 5, 2).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(pc, 5, 2, Constants.TOOLS.POWER)
	var center_h: Dictionary = CityState.get_tile(pc, 5, 4)
	center_h.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(pc, 5, 4, Constants.TOOLS.RESIDENTIAL)
	center_h.level = 2
	for x in [2, 3, 4, 6, 7, 8]:
		var h: Dictionary = CityState.get_tile(pc, x, 4)
		h.terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(pc, x, 4, Constants.TOOLS.RESIDENTIAL)
		h.level = 3
	var shop: Dictionary = CityState.get_tile(pc, 9, 4)
	shop.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(pc, 9, 4, Constants.TOOLS.COMMERCIAL)
	shop.level = 1
	shop.growth = 95
	Sim.step_simulation(pc, func() -> float: return 0.5)
	_assert(int(pc.metrics.power_overloaded_zones) > 0, "power overload triggered")
	_assert(bool(shop.power_overload) and not bool(shop.powered), "shop browned out")
	Sim.step_simulation(pc, func() -> float: return 0.9)
	_assert(int(shop.level) == 1, "browned-out shop capped at lv 1")
	CityState.get_tile(pc, 7, 2).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(pc, 7, 2, Constants.TOOLS.POWER)
	Sim.step_simulation(pc, func() -> float: return 0.5)
	_assert(int(pc.metrics.power_overloaded_zones) == 0, "second turbine clears overload")

	# 5. Debt interest and growth freeze
	var dc := Sim.create_city(2026, 24, 18, true)
	dc.funds = -1000
	Sim.step_simulation(dc, func() -> float: return 0.5)
	_assert(int(dc.budget.debt_interest) > 0, "debt interest charged")

	# 6. Batched apply_tool(..., false) matches eager per-tile recompute
	var eager := Sim.create_city(2026, 24, 18, true)
	var batch := Sim.create_city(2026, 24, 18, true)
	var cy_b: int = int(eager.outside_connection.y)
	for x in range(10, 14):
		CityState.get_tile(eager, x, cy_b).terrain = Constants.TERRAIN.GRASS
		CityState.get_tile(batch, x, cy_b).terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(eager, x, cy_b, Constants.TOOLS.ROAD, true)
		Sim.apply_tool(batch, x, cy_b, Constants.TOOLS.ROAD, false)
	Sim.recompute_simulation_fields(batch)
	_assert(int(batch.metrics.road_count) == int(eager.metrics.road_count), "batch road_count matches eager")
	_assert(int(batch.budget.net_income) == int(eager.budget.net_income), "batch net_income matches eager")
	_assert(int(batch.funds) == int(eager.funds), "batch funds matches eager")

	# 7. Bridge drag-cost over water charges bridge cost ($60)
	var wc := Sim.create_city(2026, 24, 18, false)
	CityState.get_tile(wc, 10, 8).terrain = Constants.TERRAIN.WATER
	CityState.get_tile(wc, 11, 8).terrain = Constants.TERRAIN.GRASS
	var est_mix := Sim.compute_drag_cost(wc, [Vector2i(10, 8), Vector2i(11, 8)], Constants.TOOLS.ROAD)
	_assert(int(est_mix.valid_count) == 2 and int(est_mix.cost) == 75, "road+bridge drag cost = $60+$15=$75")

	# 8. Legacy camelCase save deserialization (missing road_tier/transit_stop/happiness)
	var legacy_grid: Array = []
	for ly in range(4):
		var lrow: Array = []
		for lx in range(4):
			lrow.append({"x": lx, "y": ly, "terrain": "water" if lx == 3 else "grass", "variant": 0, "type": "road" if (ly == 1 and lx <= 1) else "empty", "level": 0, "growth": 0})
		legacy_grid.append(lrow)
	var legacy_json := JSON.stringify({
		"version": 1, "name": "OldTown", "seed": 42, "width": 4, "height": 4,
		"tick": 5, "funds": 1800, "taxRate": 11, "outsideConnection": {"x": 0, "y": 1, "dir": "west"},
		"completedMilestones": ["hamlet"], "grid": legacy_grid,
		"history": [{"tick": 4, "population": 12, "funds": 1750}],
	})
	var leg := Sim.deserialize_city(legacy_json)
	_assert(not leg.is_empty(), "legacy camelCase save loads cleanly")
	_assert(int(leg.tax_rate) == 11, "legacy taxRate parsed")
	_assert((leg.completed_milestones as Array).has("hamlet"), "legacy completedMilestones parsed")
	_assert(bool(CityState.get_tile(leg, 0, 1).connected), "legacy outsideConnection connects road")
	_assert(int(CityState.get_tile(leg, 0, 1).get("road_tier", -1)) == 0, "legacy road_tier defaults to 0")

	# 9. CityState.apply_tool(..., false) skips redundant per-tile BFS recompute during drag strokes
	var defer_c := Sim.create_city(2026, 24, 18, true)
	var d_cy: int = int(defer_c.outside_connection.y)
	var d_x: int = 10
	CityState.get_tile(defer_c, d_x, d_cy).terrain = Constants.TERRAIN.GRASS
	var prev_roads: int = int(defer_c.metrics.road_count)
	CityState.apply_tool(defer_c, d_x, d_cy, Constants.TOOLS.ROAD, false)
	_assert(int(defer_c.metrics.road_count) == prev_roads, "deferred CityState.apply_tool skips immediate recompute")
	Sim.recompute_simulation_fields(defer_c)
	_assert(int(defer_c.metrics.road_count) == prev_roads + 1, "explicit recompute updates road_count")

	if _failed:
		quit(1)
		return
	print("ALL STAGE 2 SIM TESTS PASSED")
	quit(0)
