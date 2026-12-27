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

	# 3. Drag cost estimator (road upgrade diff, locked bus stop, protected outside connection)
	city.funds = 2500
	var oc_y: int = int(city.outside_connection.y)
	var est_upg := Sim.compute_drag_cost(city, [Vector2i(2, oc_y), Vector2i(3, oc_y)], "avenue")
	_assert(int(est_upg.valid_count) == 2 and int(est_upg.cost) == 30 and bool(est_upg.affordable), "avenue upgrade drag diff = $30")
	city.funds = 10
	var est_poor := Sim.compute_drag_cost(city, [Vector2i(2, oc_y)], "highway")
	_assert(not bool(est_poor.affordable) and int(est_poor.cost) == 35, "drag cost detects insufficient funds")
	var est_oc := Sim.compute_drag_cost(city, [Vector2i(0, oc_y)], Constants.TOOLS.BULLDOZE)
	_assert(int(est_oc.valid_count) == 0 and not str(est_oc.reason).is_empty(), "drag cost flags protected outside_connection")
	var est_bus := Sim.compute_drag_cost(city, [Vector2i(2, oc_y)], "bus_stop")
	_assert(int(est_bus.valid_count) == 0 and not str(est_bus.reason).is_empty(), "drag cost explains locked bus stop")

	# 4. Modifiers formatting & HistoryChart smoke check
	_assert(HudUI.format_modifiers_text({"modifiers": []}) == "", "empty modifiers text")
	var mod_txt := HudUI.format_modifiers_text({"modifiers": [{"label": "Фестиваль", "happiness": 8, "months_left": 4}]})
	_assert(mod_txt.contains("Фестиваль") and mod_txt.contains("+8") and mod_txt.contains("4 мес"), "modifiers text formatted")

	var ChartScript := load("res://src/history_chart.gd")
	var chart: Control = ChartScript.new()
	chart.set_history([])
	chart.set_history([{"tick": 1, "population": 24, "funds": 2500}])
	chart.set_history([
		{"tick": 1, "population": 24, "funds": 2500},
		{"tick": 2, "population": 36, "funds": 2610},
		{"tick": 3, "population": 48, "funds": 2740},
	])
	chart.free()

	# 5. Settings ConfigFile persistence roundtrip
	var tmp_cfg := "user://test_sunvale_settings.cfg"
	_assert(MainScript.save_settings({"quality_level": 1, "day_cycle_enabled": false, "sound_enabled": false}, tmp_cfg), "save_settings succeeds")
	var loaded_cfg := MainScript.load_settings(tmp_cfg)
	_assert(int(loaded_cfg.quality_level) == 1, "loaded quality_level == 1")
	_assert(not bool(loaded_cfg.day_cycle_enabled), "loaded day_cycle_enabled == false")
	_assert(not bool(loaded_cfg.sound_enabled), "loaded sound_enabled == false")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))

	# 6. Display stretch aspect must expand so mobile screens trigger compact HUD
	_assert(str(ProjectSettings.get_setting("display/window/stretch/aspect", "")) == "expand", "stretch aspect is expand for mobile")

	# 7. Modal mutual exclusion, road upgrade hints, pause badge, and HistoryChart happiness curve fallback
	hud.open_modal(hud._modal_budget)
	_assert(hud._modal_budget.visible and not hud._modal_save.visible, "open_modal shows budget")
	hud.open_modal(hud._modal_save)
	_assert(hud._modal_save.visible and not hud._modal_budget.visible, "open_modal closes budget when opening save")
	hud.close_all_modals()
	var st_road: Dictionary = CityState.get_tile(city, 2, oc_y)
	_assert(HudUI.format_road_upgrade_hint(st_road).contains("Авеню +$15"), "street upgrade hint shows avenue diff")
	_assert(HudUI.format_road_upgrade_hint(st_road).contains("Шоссе +$35"), "street upgrade hint shows highway diff")
	hud.refresh(city, {"tool": "inspect", "overlay": "none", "paused": true, "sim_speed": 1, "hover_tile": null, "selected_tile": null, "preview_tiles": [], "is_painting": false, "status_msg": ""})
	_assert(hud._cal_label.text.contains("Пауза"), "calendar label displays pause indicator")
	var ChartScript2 := load("res://src/history_chart.gd")
	var chart2: Control = ChartScript2.new()
	chart2.set_history([
		{"tick": 1, "population": 24, "funds": 2500},
		{"tick": 2, "population": 36, "funds": 2620, "happiness": 78},
	])
	_assert(is_equal_approx(ChartScript2.normalize_series_value(50.0, 50.0, 50.0), 0.5), "flat HistoryChart series centers at 0.5")
	_assert(is_equal_approx(ChartScript2.normalize_series_value(75.0, 50.0, 100.0), 0.5), "HistoryChart midpoint normalizes to 0.5")
	chart2.free()

	# 8. Task 3: event modal closes underlying modals, mobile inspector docks bottom, transit buttons reflect unlock, budget splits transit
	var compact_lay := HudUI.get_inspector_layout(true)
	var desktop_lay := HudUI.get_inspector_layout(false)
	_assert(is_equal_approx(float(compact_lay.anchor_top), 1.0), "compact inspector anchors above bottom dock")
	_assert(is_equal_approx(float(desktop_lay.anchor_top), 0.0), "desktop inspector anchors top-right")
	hud.open_modal(hud._modal_budget)
	city.pending_event = {"id": "festival", "tick": 6}
	hud._sync_event_modal(city)
	_assert(hud._modal_event.visible and not hud._modal_budget.visible, "event modal closes open budget modal")
	city.pending_event = null
	hud._sync_event_modal(city)
	var bus_btn: Button = hud._tool_buttons["bus_stop"]
	_assert(bus_btn.text.contains("360"), "locked bus button shows unlock population threshold")
	city.completed_milestones.append("town")
	hud.refresh(city, {"tool": "inspect", "overlay": "none", "paused": false, "sim_speed": 1, "hover_tile": null, "selected_tile": null, "preview_tiles": [], "is_painting": false, "status_msg": ""})
	_assert(not bus_btn.text.contains("360"), "unlocked bus button removes lock threshold")
	_assert(hud._bud_labels.has("tr_upk") and hud._bud_labels.has("tr_net"), "budget displays transit upkeep and net lines")

	# 9. Run 7 Tasks 4-5: modal ScrollContainers, emit_intro=false, partial drag toast, error color, road jam tag, landscape layout
	_assert(hud._modal_cards.size() == 5, "all 5 modals registered with scroll metadata")
	for mc in hud._modal_cards:
		_assert((mc as Dictionary).get("scroll", null) is ScrollContainer, "modal wrapped in ScrollContainer")
	var intro_emitted := [false]
	hud.intro_dismissed.connect(func() -> void: intro_emitted[0] = true)
	hud.show_story_intro()
	_assert(hud.is_intro_open(), "is_intro_open true when intro visible")
	hud.close_all_modals(false)
	_assert(not intro_emitted[0], "close_all_modals(false) suppresses intro_dismissed")
	var insp_closed := [false]
	hud.inspector_close_requested.connect(func() -> void: insp_closed[0] = true)
	hud._insp_close_btn.pressed.emit()
	_assert(insp_closed[0], "inspector close button emits inspector_close_requested")
	var p_city := Sim.create_city(2026, 24, 18, false)
	p_city.funds = 25
	for px in [2, 3, 4]:
		CityState.get_tile(p_city, px, 5).terrain = Constants.TERRAIN.GRASS
	hud.refresh(p_city, {"tool": "road", "overlay": "none", "paused": false, "sim_speed": 1, "hover_tile": null, "selected_tile": null, "preview_tiles": [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5)], "is_painting": true, "status_msg": ""})
	_assert(hud._status_label.text.contains("Хватает на 1 из 3"), "partial affordability drag preview shown")
	hud.refresh(p_city, {"tool": "inspect", "overlay": "none", "paused": false, "sim_speed": 1, "hover_tile": null, "selected_tile": null, "preview_tiles": [], "is_painting": false, "status_msg": "Ошибка", "status_is_error": true})
	_assert(hud._status_label.get_theme_color("font_color") == HudUI.TEXT_NEG, "error toast uses TEXT_NEG color")
	var jam_road: Dictionary = CityState.get_tile(city, 2, oc_y)
	jam_road.traffic = 40
	hud.refresh_inspector(city, {"tool": "inspect", "overlay": "none", "paused": false, "sim_speed": 1, "hover_tile": Vector2i(2, oc_y), "selected_tile": Vector2i(2, oc_y), "preview_tiles": [], "is_painting": false, "status_msg": ""})
	_assert(hud._insp_body.text.contains("(ПРОБКА)"), "road inspector flags congestion >=85%")
	var land_lay := HudUI.get_inspector_layout(true, true)
	_assert(float(land_lay.offset_top) > float(HudUI.get_inspector_layout(true, false).offset_top), "landscape phone inspector sits tighter above compact dock")

	hud.free()

	if _failed:
		quit(1)
		return
	print("ALL UI SMOKE & INSPECTOR TESTS PASSED")
	quit(0)
