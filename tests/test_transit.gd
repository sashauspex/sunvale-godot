extends SceneTree

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const Transit = preload("res://src/transit.gd")


var _failed: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed = true
		printerr("FAIL: " + msg)
		quit(1)


func _init() -> void:
	var city := Sim.create_city(2026, 24, 18, true)
	var cy: int = int(city.outside_connection.y)

	# 1. Street upgrade to Avenue (diff cost = 30 - 15 = 15) and Highway (diff = 50 - 30 = 20)
	var road_t: Dictionary = CityState.get_tile(city, 2, cy)
	var funds0: int = int(city.funds)
	var r1 := Sim.apply_tool(city, 2, cy, "avenue")
	_assert(bool(r1.ok), "upgrade street to avenue")
	_assert(int(road_t.get("road_tier", 0)) == 1, "road tier is avenue (1)")
	_assert(int(city.funds) == funds0 - 15, "avenue upgrade paid diff $15")
	_assert(Transit.get_road_capacity(road_t) == 80, "avenue capacity 80")

	var r2 := Sim.apply_tool(city, 2, cy, "highway")
	_assert(bool(r2.ok), "upgrade avenue to highway")
	_assert(int(road_t.get("road_tier", 0)) == 2, "road tier is highway (2)")
	_assert(int(city.funds) == funds0 - 35, "highway upgrade paid diff $20")
	_assert(Transit.get_road_capacity(road_t) == 130, "highway capacity 130")

	# 2. Bus stop locked before 'town' milestone, tram locked before 'city' milestone
	var locked_bus := Sim.apply_tool(city, 2, cy, "bus_stop")
	_assert(not bool(locked_bus.ok), "bus stop locked before town")

	(city.completed_milestones as Array).append("town")
	var b1 := Sim.apply_tool(city, 2, cy, "bus_stop")
	var b2 := Sim.apply_tool(city, 5, cy, "bus_stop")
	_assert(bool(b1.ok) and bool(b2.ok), "bus stops placed once town unlocked")
	_assert((city.get("transit_routes", []) as Array).size() == 1, "bus route formed along connected road")
	_assert(int(city.budget.transit_revenue) > 0, "bus fares generate revenue")
	_assert(int(city.budget.transit_upkeep) == 12, "two bus stops charge $12 upkeep")

	var locked_tram := Sim.apply_tool(city, 3, cy, "tram_stop")
	_assert(not bool(locked_tram.ok), "tram stop locked before city")

	(city.completed_milestones as Array).append("city")
	var t1 := Sim.apply_tool(city, 3, cy, "tram_stop")
	var t2 := Sim.apply_tool(city, 6, cy, "tram_stop")
	_assert(bool(t1.ok) and bool(t2.ok), "tram stops placed once city unlocked")
	_assert((city.get("transit_routes", []) as Array).size() == 2, "bus and tram routes active")

	# 3. Roundtrip save/load preserves road tiers and transit stops
	var restored := Sim.deserialize_city(Sim.serialize_city(city))
	var r_road: Dictionary = CityState.get_tile(restored, 2, cy)
	_assert(int(r_road.get("road_tier", 0)) == 2, "road_tier preserved in save")
	_assert(str(r_road.get("transit_stop", "")) == "bus", "transit_stop preserved in save")

	# 4. Route loop path has no duplicate closing endpoint (avoids stalling on stop 0)
	for rt in (city.get("transit_routes", []) as Array):
		var rpath: Array = rt.path
		_assert(rpath.size() >= 2 and rpath[rpath.size() - 1] != rpath[0], "route path loop has no closing duplicate")

	# 5. Overlapping same-kind stops do not multiplicatively stack traffic reduction
	var ov_city := Sim.create_city(2026, 24, 18, true)
	(ov_city.completed_milestones as Array).append("town")
	var oc_y: int = int(ov_city.outside_connection.y)
	Sim.apply_tool(ov_city, 4, oc_y, "bus_stop")
	var tr_one: int = int(CityState.get_tile(ov_city, 5, oc_y).traffic)
	Sim.apply_tool(ov_city, 5, oc_y, "bus_stop")
	Sim.apply_tool(ov_city, 6, oc_y, "bus_stop")
	var tr_three: int = int(CityState.get_tile(ov_city, 5, oc_y).traffic)
	_assert(tr_three == tr_one, "overlapping bus stops do not stack traffic reduction")

	# 6. Bulldozing a road with a transit stop removes only the stop first
	var b_stop := Sim.apply_tool(ov_city, 5, oc_y, Constants.TOOLS.BULLDOZE)
	_assert(bool(b_stop.ok) and str(b_stop.get("action", "")) == "bulldoze_stop", "bulldoze removes stop first")
	_assert(CityState.is_road_like(CityState.get_tile(ov_city, 5, oc_y)), "road stays intact after stop bulldoze")
	_assert(str(CityState.get_tile(ov_city, 5, oc_y).get("transit_stop", "")) == "", "stop cleared")

	# 7. Outside connection road itself still cannot be bulldozed
	var b_oc := Sim.apply_tool(ov_city, 0, oc_y, Constants.TOOLS.BULLDOZE)
	_assert(not bool(b_oc.ok), "outside_connection road protected from bulldoze")

	# 8. Single stop yields zero ticket revenue; active bus+tram routes count riders once at highest fare (55% share)
	var dual_city := Sim.create_city(2026, 24, 18, true)
	(dual_city.completed_milestones as Array).append("town")
	(dual_city.completed_milestones as Array).append("city")
	var dy: int = int(dual_city.outside_connection.y)
	var pop_total: int = int(dual_city.metrics.population)
	Sim.apply_tool(dual_city, 6, dy, "bus_stop")
	_assert(int(dual_city.budget.transit_revenue) == 0, "single bus stop without route earns $0 fares")
	_assert(int(dual_city.metrics.transit_riders) == 0, "single bus stop without route has 0 riders")
	# Placing tram_stop on top of existing bus_stop must be blocked
	var overwrite_res := Sim.apply_tool(dual_city, 6, dy, "tram_stop")
	_assert(not bool(overwrite_res.ok), "tram_stop cannot silently overwrite bus_stop")
	_assert(str(CityState.get_tile(dual_city, 6, dy).get("transit_stop", "")) == "bus", "existing bus_stop preserved on blocked overwrite")
	Sim.apply_tool(dual_city, 8, dy, "bus_stop")
	var rev_bus: int = int(dual_city.budget.transit_revenue)
	_assert(rev_bus > 0, "active 2-stop bus route earns ticket revenue")
	Sim.apply_tool(dual_city, 7, dy, "tram_stop")
	Sim.apply_tool(dual_city, 9, dy, "tram_stop")
	var expected_riders: int = int(roundf(float(pop_total) * 0.55))
	_assert(int(dual_city.metrics.transit_riders) == expected_riders, "overlapping bus+tram counts connected riders once (55% share)")
	_assert(int(dual_city.budget.transit_revenue) > rev_bus, "tram raises fare from bus rate")
	_assert(int(dual_city.budget.transit_revenue) == int(floor(float(pop_total) * 0.55 * 1.8 + 0.5)), "overlapping bus+tram bills tram fare once per active rider")
	# Separate transit_upkeep from service_upkeep
	_assert(int(dual_city.budget.transit_upkeep) == 2 * 6 + 2 * 12, "transit_upkeep sums bus and tram stops")
	_assert(int(dual_city.budget.service_upkeep) == int(city.budget.service_upkeep), "service_upkeep excludes transit upkeep")

	# 9. Nearest-neighbor ordering keeps 3+ stops ordered tightly
	var nn_ordered := Transit._order_stops_nearest([{"x": 0, "y": 0}, {"x": 10, "y": 0}, {"x": 2, "y": 0}])
	_assert(int(nn_ordered[1].x) == 2 and int(nn_ordered[2].x) == 10, "nearest-neighbor orders closest stop next")

	if _failed:
		quit(1)
		return
	print("ALL ROAD TIER & TRANSIT TESTS PASSED")
	quit(0)
