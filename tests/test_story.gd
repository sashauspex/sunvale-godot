extends SceneTree

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const Story = preload("res://src/story.gd")


var _failed: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed = true
		printerr("FAIL: " + msg)
		quit(1)


func _init() -> void:
	var city := Sim.create_story_city(2026)
	_assert(int(city.metrics.population) == 0, "story start has no prebuilt population")
	_assert(int(city.funds) == Constants.INITIAL_FUNDS + Story.FOUNDING_GRANT, "founding grant applied")
	_assert(city.outside_connection != null, "outside_connection preserved on story start")
	_assert(city.get("story", null) != null, "story dict present")

	var cy: int = int(city.outside_connection.y)
	_assert(CityState.get_tile(city, 0, cy - 1).terrain != Constants.TERRAIN.FOREST, "camp tent tile (0, cy-1) clear of forest")
	_assert(CityState.get_tile(city, 1, cy - 1).terrain != Constants.TERRAIN.FOREST, "camp tent tile (1, cy-1) clear of forest")
	for x in range(2, 6):
		CityState.get_tile(city, x, cy).terrain = Constants.TERRAIN.GRASS
		Sim.apply_tool(city, x, cy, Constants.TOOLS.ROAD)
	CityState.get_tile(city, 3, cy - 1).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(city, 3, cy - 1, Constants.TOOLS.RESIDENTIAL)
	CityState.get_tile(city, 4, cy - 1).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(city, 4, cy - 1, Constants.TOOLS.RESIDENTIAL)
	CityState.get_tile(city, 5, cy - 1).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(city, 5, cy - 1, Constants.TOOLS.POWER)
	CityState.get_tile(city, 4, cy + 1).terrain = Constants.TERRAIN.GRASS
	Sim.apply_tool(city, 4, cy + 1, Constants.TOOLS.COMMERCIAL)

	var steps := Story.get_tutorial_steps(city)
	for s in steps:
		_assert(bool(s.done), "story tutorial step done: " + str(s.id))

	Sim.step_simulation(city, func() -> float: return 0.5)
	var st: Dictionary = city.story
	_assert(int(st.get("families_arrived", 0)) == 1, "first founder family arrived")

	var restored := Sim.deserialize_city(Sim.serialize_city(city))
	_assert(restored.get("story", null) != null, "story survives save/load")
	_assert(int((restored.story as Dictionary).get("families_arrived", 0)) == 1, "families count preserved")
	_assert(not bool((restored.story as Dictionary).get("intro_seen", true)), "intro_seen=false preserved before dismissal")
	(restored.story as Dictionary)["intro_seen"] = true
	var restored2 := Sim.deserialize_city(Sim.serialize_city(restored))
	_assert(bool((restored2.story as Dictionary).get("intro_seen", false)), "intro_seen=true preserved after dismissal")

	for _i in range(6):
		Sim.step_simulation(restored, func() -> float: return 0.5)
	_assert(int((restored.story as Dictionary).get("families_arrived", 0)) == Story.FOUNDER_FAMILIES.size(), "families cap at FOUNDER_FAMILIES.size()")

	if _failed:
		quit(1)
		return
	print("ALL STORY START TESTS PASSED")
	quit(0)
