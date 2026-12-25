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
	# 1. Milestone pays one-time grant and advances goal progress
	var city := Sim.create_city(2026, 24, 18, true)
	var goal0 := Sim.get_goal_progress(city)
	_assert(str(goal0.current_title) == "Хутор", "initial status is Хутор")
	_assert(goal0.next != null and str(goal0.next.id) == "hamlet", "first target is hamlet")

	var guard: int = 0
	while not (city.completed_milestones as Array).has("hamlet") and guard < 24:
		guard += 1
		Sim.step_simulation(city, func() -> float: return 0.5)
		if city.pending_event != null:
			Sim.resolve_event(city, 1)
	_assert((city.completed_milestones as Array).has("hamlet"), "hamlet milestone reached")
	var goal1 := Sim.get_goal_progress(city)
	_assert(str(goal1.current_title) == "Посёлок", "status updated to Посёлок")
	_assert(goal1.next != null and str(goal1.next.id) == "village", "next target is village")

	# 2. City event appears, resolving applies funds/modifier and schedules next event
	var ec := Sim.create_city(2026, 24, 18, true)
	var eg: int = 0
	while ec.pending_event == null and eg < 12:
		eg += 1
		Sim.step_simulation(ec, func() -> float: return 0.5)
	var ev_var: Variant = Sim.get_pending_event(ec)
	_assert(ev_var != null, "event pending by month 6")
	var ev: Dictionary = ev_var
	_assert((ev.choices as Array).size() == 2, "event has 2 choices")
	var funds_before: int = int(ec.funds)
	var res := Sim.resolve_event(ec, 0)
	_assert(bool(res.ok), "resolve_event ok")
	_assert(ec.pending_event == null, "pending_event cleared")
	_assert(int(ec.funds) == funds_before + int(ev.choices[0].funds), "funds delta applied")
	_assert(int(ec.next_event_tick) > int(ec.tick), "next event scheduled")

	# 3. Clinic capacity (300) stops serving excess residential tiles
	var cc := Sim.create_city(2026, 24, 18, false)
	cc.funds = 5000
	_connect_edge_road(cc, 3, 10)
	CityState.get_tile(cc, 5, 2).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(cc, 5, 2, Constants.TOOLS.POWER)
	CityState.get_tile(cc, 6, 2).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(cc, 6, 2, Constants.TOOLS.POWER)
	CityState.get_tile(cc, 4, 2).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(cc, 4, 2, Constants.TOOLS.CLINIC)
	var clinic_tile: Dictionary = CityState.get_tile(cc, 4, 2)
	for x in [2, 3, 4, 5, 6, 7, 8]:
		var h: Dictionary = CityState.get_tile(cc, x, 4)
		h.terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(cc, x, 4, Constants.TOOLS.RESIDENTIAL)
		h.level = 3
	Sim.step_simulation(cc, func() -> float: return 0.5)
	_assert(int(clinic_tile.service_capacity) == 300, "clinic cap 300")
	_assert(int(clinic_tile.service_load) <= 300, "clinic load <= 300")
	_assert(bool(clinic_tile.service_overloaded), "clinic overloaded")
	_assert(int(cc.metrics.clinic_overloaded_zones) > 0, "excess homes overcrowded")

	CityState.get_tile(cc, 7, 2).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(cc, 7, 2, Constants.TOOLS.CLINIC)
	Sim.step_simulation(cc, func() -> float: return 0.5)
	_assert(int(cc.metrics.clinic_overloaded_zones) == 0, "second clinic clears overload")

	# 4. Save/load serialization roundtrip preserves outside_connection and mandate state
	var sc := Sim.create_city(2026, 24, 18, true)
	Sim.set_tax_rate(sc, 11.0)
	for i in range(7):
		Sim.step_simulation(sc, func() -> float: return 0.5)
	var restored := Sim.deserialize_city(Sim.serialize_city(sc))
	_assert(not restored.is_empty(), "deserialized city non-empty")
	_assert(restored.outside_connection != null, "outside_connection preserved")
	_assert(int(restored.tick) == int(sc.tick), "tick preserved")
	_assert(int(restored.funds) == int(sc.funds), "funds preserved")
	_assert(int(restored.tax_rate) == 11, "tax_rate preserved")
	_assert(int(restored.metrics.population) == int(sc.metrics.population), "population preserved")
	_assert(int(restored.budget.net_income) == int(sc.budget.net_income), "net_income preserved")

	if _failed:
		quit(1)
		return
	print("ALL STAGE 3+4 MANDATE & SAVE TESTS PASSED")
	quit(0)
