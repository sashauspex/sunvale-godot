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

	if _failed:
		quit(1)
		return
	print("ALL ROAD TIER & TRANSIT TESTS PASSED")
	quit(0)
