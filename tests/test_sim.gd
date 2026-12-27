extends SceneTree

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")


var _failed: bool = false
var _fail_code: int = 0


func _assert(cond: bool, msg: String, code: int = 1) -> void:
	if not cond:
		if not _failed:
			_fail_code = code
		_failed = true
		printerr("FAIL: " + msg)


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

	# 10. Real JS-format save WITHOUT outsideConnection synthesizes west road/bridge link
	var js_grid: Array = []
	for jy in range(6):
		var jrow: Array = []
		for jx in range(8):
			var jtype: String = "road" if (jy == 3 and jx >= 3 and jx <= 6) else ("residential" if (jy == 2 and jx == 4) else "empty")
			var jterr: String = "water" if jx == 1 else "grass"
			jrow.append({"x": jx, "y": jy, "terrain": jterr, "variant": 0, "type": jtype, "level": 1 if jtype == "residential" else 0, "growth": 0})
		js_grid.append(jrow)
	var js_raw := JSON.stringify({"version": 1, "name": "JsCity", "seed": 7, "width": 8, "height": 6, "tick": 3, "funds": 1500, "taxRate": 9, "grid": js_grid})
	var js_city := Sim.deserialize_city(js_raw)
	_assert(not js_city.is_empty(), "JS save without outsideConnection loads", 30)
	_assert(js_city.outside_connection != null, "synthesized outside_connection created", 31)
	_assert(CityState.get_tile(js_city, 1, 3).type == Constants.TILE_TYPE.BRIDGE, "synthesized link builds bridge over water", 32)
	_assert(bool(CityState.get_tile(js_city, 4, 2).connected), "residential tile connected via synthesized west link", 33)

	# 11. Malformed/null/oversized save validation, atomic file save & .corrupt backup
	_assert(Sim.deserialize_city("not json {{{").is_empty(), "invalid JSON returns empty dict", 34)
	_assert(Sim.deserialize_city(JSON.stringify({"width": 200, "height": 18, "grid": []})).is_empty(), "oversized width rejected", 35)
	_assert(Sim.deserialize_city(JSON.stringify({"width": 2, "height": 2, "grid": []})).is_empty(), "undersized width rejected", 36)
	var dirty_grid: Array = []
	for dy in range(4):
		var drow: Array = []
		for dx in range(4):
			drow.append({"x": dx, "y": dy, "terrain": "lava", "variant": null, "type": "spaceship", "level": null, "growth": null, "outside_connection": (dx == 0 and dy == 0), "transit_stop": "rocket"})
		dirty_grid.append(drow)
	var dirty_city := Sim.deserialize_city(JSON.stringify({
		"width": 4, "height": 4, "seed": null, "tick": null, "funds": null, "tax_rate": null, "taxRate": 12,
		"history": ["bad", {"tick": 1, "population": 10, "funds": 100}],
		"completed_milestones": [123, "hamlet"], "modifiers": ["bad"], "event_log": [42], "grid": dirty_grid,
	}))
	_assert(not dirty_city.is_empty(), "save with null scalars and bad enums sanitized instead of crashing", 37)
	_assert(int(dirty_city.tax_rate) == 12, "null snake_case tax_rate falls back to camelCase taxRate", 38)
	_assert(dirty_city.outside_connection == null, "outside_connection not stamped on non-road tile", 39)
	_assert((dirty_city.completed_milestones as Array).size() == 1 and (dirty_city.history as Array).size() == 1, "array entry types filtered", 40)
	var tmp_save := "user://test_run7_save.json"
	_assert(Sim.save_city_to_file(defer_c, tmp_save), "atomic save succeeds", 41)
	var reloaded_f: Variant = Sim.load_city_from_file(tmp_save)
	_assert(reloaded_f is Dictionary and not (reloaded_f as Dictionary).is_empty() and not Sim.last_load_was_corrupt, "atomic save reloads cleanly", 42)
	var bf := FileAccess.open(tmp_save, FileAccess.WRITE)
	bf.store_string("{corrupt")
	bf.close()
	var bad_loaded: Variant = Sim.load_city_from_file(tmp_save)
	_assert(bad_loaded == null and Sim.last_load_was_corrupt and FileAccess.file_exists(tmp_save + ".corrupt"), "corrupt save sets flag and backs up .corrupt", 43)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save + ".corrupt"))

	# 12. Debt freezes growth & unpowered residential stays capped at level 1
	var debt_c := Sim.create_city(2026, 24, 18, true)
	var debt_h: Dictionary = {}
	for dy_r in range(int(debt_c.height)):
		for dx_r in range(int(debt_c.width)):
			var cand: Dictionary = debt_c.grid[dy_r][dx_r]
			if cand.type == Constants.TILE_TYPE.RESIDENTIAL:
				debt_h = cand
				break
		if not debt_h.is_empty():
			break
	_assert(not debt_h.is_empty(), "starter city contains residential tile", 44)
	debt_h.growth = 90
	debt_c.funds = -500
	Sim.step_simulation(debt_c, func() -> float: return 0.5)
	_assert(int(debt_h.level) == 1 and int(debt_h.growth) <= 90, "debt freezes zone growth and level up", 44)
	var nopwr := Sim.create_city(2026, 24, 18, false)
	_connect_edge_road(nopwr, 5, 5)
	var nh: Dictionary = CityState.get_tile(nopwr, 3, 4)
	nh.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(nopwr, 3, 4, Constants.TOOLS.RESIDENTIAL)
	nh.level = 1
	nh.growth = 95
	Sim.step_simulation(nopwr, func() -> float: return 0.9)
	_assert(not bool(nh.powered) and int(nh.level) == 1, "unpowered residential capped at level 1", 45)

	# 13. Clinic & park raise happiness; industrial smog lowers happiness
	var hc := Sim.create_city(2026, 24, 18, false)
	hc.funds = 5000
	_connect_edge_road(hc, 5, 14)
	var h_near: Dictionary = CityState.get_tile(hc, 3, 4)
	var h_far: Dictionary = CityState.get_tile(hc, 13, 4)
	for ht in [h_near, h_far]:
		ht.terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(hc, int(ht.x), int(ht.y), Constants.TOOLS.RESIDENTIAL)
		ht.level = 1
	CityState.get_tile(hc, 3, 6).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(hc, 3, 6, Constants.TOOLS.CLINIC)
	Sim.recompute_simulation_fields(hc)
	_assert(int(h_near.happiness) > int(h_far.happiness), "clinic raises nearby residential happiness", 46)
	var hap_clean: int = int(h_far.happiness)
	CityState.get_tile(hc, 12, 4).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(hc, 12, 4, Constants.TOOLS.INDUSTRIAL)
	CityState.get_tile(hc, 12, 4).level = 2
	Sim.recompute_simulation_fields(hc)
	var smog_before: float = float(h_far.pollution)
	_assert(int(h_far.happiness) < hap_clean and smog_before > 0.0, "industrial smog lowers nearby happiness", 47)
	CityState.get_tile(hc, 13, 6).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(hc, 13, 6, Constants.TOOLS.PARK)
	Sim.recompute_simulation_fields(hc)
	_assert(float(h_far.pollution) < smog_before, "park reduces nearby smog", 48)

	# 14. Tax shifts raise/lower revenue and shift happiness/demand inversely
	var tx_lo := Sim.create_city(2026, 24, 18, true)
	var tx_hi := Sim.create_city(2026, 24, 18, true)
	Sim.set_tax_rate(tx_lo, 5)
	Sim.set_tax_rate(tx_hi, 15)
	_assert(int(tx_hi.budget.total_revenue) > int(tx_lo.budget.total_revenue), "higher tax raises revenue", 49)
	_assert(int(tx_lo.metrics.happiness) > int(tx_hi.metrics.happiness), "lower tax improves happiness", 50)
	_assert(int(tx_lo.demand.residential) > int(tx_hi.demand.residential), "lower tax boosts residential demand", 51)

	# 15. Disconnected level-2 building decays down to level 1
	var dec_c := Sim.create_city(2026, 24, 18, false)
	var dec_h: Dictionary = CityState.get_tile(dec_c, 6, 6)
	dec_h.terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(dec_c, 6, 6, Constants.TOOLS.RESIDENTIAL)
	dec_h.level = 2
	dec_h.growth = 0
	Sim.step_simulation(dec_c, func() -> float: return 0.1)
	_assert(int(dec_h.level) == 1, "disconnected zone with 0 growth decays down a level", 52)

	# 16. Exact MapGen.generate_terrain(2026) parity with sunvale-city-builder/src/mapgen.js
	var MapGenScript := preload("res://src/map_gen.gd")
	var mg: Array = MapGenScript.generate_terrain(2026, 24, 18)
	var w_cnt: int = 0
	var f_cnt: int = 0
	var g_cnt: int = 0
	var v_sum: int = 0
	var fnv: int = 2166136261
	for my in range(18):
		for mx in range(24):
			var mt: Dictionary = mg[my][mx]
			var terr: String = str(mt.terrain)
			var ch: int = 71 # 'G'
			if terr == "water":
				w_cnt += 1
				ch = 87 # 'W'
			elif terr == "forest":
				f_cnt += 1
				ch = 70 # 'F'
			else:
				g_cnt += 1
			v_sum += int(mt.variant)
			fnv = ((fnv ^ ch) * 16777619) & 0xFFFFFFFF
			fnv = ((fnv ^ int(mt.variant)) * 16777619) & 0xFFFFFFFF
	_assert(w_cnt == 32 and f_cnt == 36 and g_cnt == 364 and v_sum == 662 and fnv == 1648869237, "MapGen(2026) matches JS reference byte-for-byte (fnv=%d)" % fnv, 53)

	if _failed:
		quit(_fail_code)
		return
	print("ALL STAGE 2 SIM TESTS PASSED")
	quit(0)
