extends SceneTree

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const HudUI = preload("res://src/hud_ui.gd")
const MainScript = preload("res://main.gd")

var _failed: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed = true
		printerr("FAIL: " + msg)
		quit(1)


func _init() -> void:
	# 1. Verify main.tscn and main.gd load cleanly
	var scene_res := load("res://main.tscn")
	_assert(scene_res != null and scene_res is PackedScene, "main.tscn loads as PackedScene")
	_assert(MainScript != null, "main.gd preloads cleanly")

	# 2. Build HudUI and check modal lifecycle + tile formatting + growth blockers
	var hud := HudUI.new()
	hud._build_ui()
	_assert(not hud.has_open_modal(), "no modal open initially")
	hud.show_story_intro()
	_assert(hud.has_open_modal(), "has_open_modal true after show_story_intro")
	_assert(hud.close_all_modals(), "close_all_modals closes intro")
	_assert(not hud.has_open_modal(), "no modal open after close_all_modals")

	var bridge_ave := {
		"type": Constants.TILE_TYPE.BRIDGE,
		"terrain": Constants.TERRAIN.WATER,
		"road_tier": 1,
		"level": 0,
	}
	var bridge_hwy := {
		"type": Constants.TILE_TYPE.BRIDGE,
		"terrain": Constants.TERRAIN.WATER,
		"road_tier": 2,
		"level": 0,
	}
	_assert(hud._format_tile_name(bridge_ave) == "Мост (авеню)", "bridge avenue label")
	_assert(hud._format_tile_name(bridge_hwy) == "Мост (шоссе)", "bridge highway label")

	var city := Sim.create_city(2026, 24, 18, true)
	var oc_tile: Dictionary = CityState.get_tile(city, 0, int(city.outside_connection.y))
	_assert(hud._format_tile_name(oc_tile) == "Внешняя дорога", "outside connection road label")

	var disc_home := {
		"x": 5, "y": 5, "type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 0, "connected": false, "powered": false, "power_overload": false, "happiness": 60,
	}
	_assert(hud._growth_blocker_text(city, disc_home) == "нет связи с миром", "blocker: disconnected")

	var unpow_home := {
		"x": 5, "y": 5, "type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 1, "connected": true, "powered": false, "power_overload": false, "happiness": 60,
	}
	_assert(hud._growth_blocker_text(city, unpow_home) == "нужен свет", "blocker: unpowered lv>=1")

	var over_home := {
		"x": 5, "y": 5, "type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 1, "connected": true, "powered": false, "power_overload": true, "happiness": 60,
	}
	_assert(hud._growth_blocker_text(city, over_home) == "перегрузка сети", "blocker: power overload")

	var sad_home := {
		"x": 5, "y": 5, "type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 1, "connected": true, "powered": true, "power_overload": false, "happiness": 25,
	}
	_assert(hud._growth_blocker_text(city, sad_home) == "низкое счастье", "blocker: low happiness")

	city.funds = -50
	var debt_home := {
		"x": 5, "y": 5, "type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 1, "connected": true, "powered": true, "power_overload": false, "happiness": 75,
	}
	_assert(hud._growth_blocker_text(city, debt_home) == "казна в долге", "blocker: debt")

	hud.free()

	if _failed:
		quit(1)
		return
	print("ALL UI SMOKE & INSPECTOR TESTS PASSED")
	quit(0)
