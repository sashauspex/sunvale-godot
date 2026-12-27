extends Node3D

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const CityRenderer3D = preload("res://src/city_renderer_3d.gd")
const HudUI = preload("res://src/hud_ui.gd")
const AudioManager = preload("res://src/audio_manager.gd")

const SIM_STEP_INTERVAL_SEC: float = 3.6
const AUTOSAVE_INTERVAL_SEC: float = 15.0
const SAVE_PATH: String = "user://sunvale_save.json"
const SETTINGS_PATH: String = "user://sunvale_settings.cfg"

var city: Dictionary
var renderer: CityRenderer3D
var hud: HudUI
var audio: AudioManager
var time_sec: float = 0.0
var sim_accumulator: float = 0.0
var autosave_accumulator: float = 0.0
var rng := RandomNumberGenerator.new()

var _prefs := {
	"quality_level": 2,
	"day_cycle_enabled": true,
	"sound_enabled": true,
}

var state := {
	"tool": Constants.TOOLS.INSPECT,
	"overlay": Constants.OVERLAYS.NONE,
	"paused": false,
	"sim_speed": 1,
	"hover_tile": null,
	"selected_tile": null,
	"preview_tiles": [],
	"drag_start": null,
	"is_painting": false,
	"is_orbiting": false,
	"is_panning": false,
	"status_msg": "",
	"status_timer": 0.0,
	"status_is_error": false,
}

var _cursor_dirty: bool = true
var _hud_dirty: bool = true
var _insp_dirty: bool = false
var _overlay_dirty: bool = true
var _known_milestones: int = 0
var _known_families: int = 0
var _save_dirty: bool = false
var _speed_before_event: int = -1

# Multi-touch gesture state (Issue #3 owner mobile/touch requirement)
var _touches: Dictionary = {}
var _touch_start_pos: Dictionary = {}
var _touch_moved_px: float = 0.0
var _two_finger_active: bool = false
var _had_multi_touch: bool = false
var _touch_prev_dist: float = 0.0
var _touch_prev_angle: float = 0.0
var _touch_prev_center: Vector2 = Vector2.ZERO


func _get_story_families(c: Dictionary) -> int:
	var st: Variant = c.get("story", null)
	if st is Dictionary:
		return int((st as Dictionary).get("families_arrived", 0))
	return 0


func _cancel_active_gestures() -> void:
	state.is_painting = false
	state.drag_start = null
	state.preview_tiles = []
	state.is_orbiting = false
	state.is_panning = false
	_cursor_dirty = true
	_hud_dirty = true


static func load_settings(path: String = SETTINGS_PATH) -> Dictionary:
	var out := {
		"quality_level": 2,
		"day_cycle_enabled": true,
		"sound_enabled": true,
	}
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		out["quality_level"] = clampi(int(cfg.get_value("graphics", "quality_level", 2)), 0, 2)
		out["day_cycle_enabled"] = bool(cfg.get_value("graphics", "day_cycle_enabled", true))
		out["sound_enabled"] = bool(cfg.get_value("audio", "sound_enabled", true))
	return out


static func save_settings(prefs: Dictionary, path: String = SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality_level", clampi(int(prefs.get("quality_level", 2)), 0, 2))
	cfg.set_value("graphics", "day_cycle_enabled", bool(prefs.get("day_cycle_enabled", true)))
	cfg.set_value("audio", "sound_enabled", bool(prefs.get("sound_enabled", true)))
	return cfg.save(path) == OK


func _ready() -> void:
	rng.randomize()
	_prefs = load_settings(SETTINGS_PATH)
	var loaded: Variant = Sim.load_city_from_file(SAVE_PATH)
	var corrupt_save: bool = Sim.last_load_was_corrupt
	if loaded is Dictionary and not (loaded as Dictionary).is_empty():
		city = loaded
	else:
		city = Sim.create_story_city(2026, Constants.GRID_WIDTH, Constants.GRID_HEIGHT)
	_known_milestones = (city.get("completed_milestones", []) as Array).size()
	_known_families = _get_story_families(city)

	renderer = CityRenderer3D.new()
	renderer.name = "CityRenderer3D"
	add_child(renderer)
	renderer.set_quality_level(int(_prefs.quality_level))
	renderer.set_day_cycle_enabled(bool(_prefs.day_cycle_enabled))
	renderer.rebuild_city(city)
	renderer.sync_season(city)
	renderer.focus_starter_city(city)

	audio = AudioManager.new()
	audio.muted = not bool(_prefs.sound_enabled)
	add_child(audio)

	hud = HudUI.new()
	add_child(hud)
	_connect_hud_signals()
	hud.set_quality_selection(int(_prefs.quality_level))
	hud.set_vignette_visible(int(_prefs.quality_level) >= 1)
	hud.set_day_cycle_selection(bool(_prefs.day_cycle_enabled))
	hud.set_sound_selection(bool(_prefs.sound_enabled))
	_refresh_hud()
	if corrupt_save:
		hud.set_save_status("Повреждённое сохранение сохранено в .corrupt")
		_show_status("Сохранение повреждено (копия в .corrupt), начата новая долина", true)
	_check_pending_event_pause()
	_maybe_show_intro()


func _maybe_show_intro() -> void:
	var st: Variant = city.get("story", null)
	if st is Dictionary and not bool((st as Dictionary).get("intro_seen", false)):
		hud.show_story_intro()


func _connect_hud_signals() -> void:
	hud.tool_selected.connect(_set_tool)
	hud.overlay_selected.connect(_set_overlay)
	hud.speed_selected.connect(_set_speed)
	hud.step_month_requested.connect(_on_step_month_requested)
	hud.tax_rate_changed.connect(_on_tax_rate_changed)
	hud.save_requested.connect(_on_save_requested)
	hud.load_requested.connect(_on_load_requested)
	hud.new_starter_requested.connect(_on_new_starter_requested)
	hud.new_story_requested.connect(_on_new_story_requested)
	hud.new_random_requested.connect(_generate_new_map)
	hud.intro_dismissed.connect(_on_intro_dismissed)
	hud.focus_city_requested.connect(func() -> void: renderer.focus_starter_city(city))
	hud.fit_map_requested.connect(func() -> void: renderer.fit_to_city(city))
	hud.zoom_requested.connect(func(factor: float) -> void: renderer.zoom_by(factor))
	hud.event_choice_selected.connect(_on_event_choice_selected)
	hud.quality_changed.connect(_on_quality_changed)
	hud.day_cycle_toggled.connect(_on_day_cycle_toggled)
	hud.sound_toggled.connect(_on_sound_toggled)
	hud.inspector_close_requested.connect(func() -> void:
		state.selected_tile = null
		_cursor_dirty = true
		_insp_dirty = true
	)


func _on_sound_toggled(enabled: bool) -> void:
	_prefs["sound_enabled"] = enabled
	save_settings(_prefs, SETTINGS_PATH)
	if audio != null:
		audio.set_muted(not enabled)
		if enabled:
			audio.play_click()
	_show_status("Звук включён" if enabled else "Звук выключен")


func _on_day_cycle_toggled(enabled: bool) -> void:
	_prefs["day_cycle_enabled"] = enabled
	save_settings(_prefs, SETTINGS_PATH)
	renderer.set_day_cycle_enabled(enabled)
	_show_status("Цикл дня и заката: вкл" if enabled else "Освещение: постоянный мягкий закат")


func _on_intro_dismissed() -> void:
	var st: Variant = city.get("story", null)
	if st is Dictionary:
		var st_dict: Dictionary = st
		st_dict["intro_seen"] = true
		city["story"] = st_dict
		if Sim.save_city_to_file(city, SAVE_PATH):
			_save_dirty = false


func _on_new_story_requested() -> void:
	hud.close_all_modals(false)
	city = Sim.create_story_city(2026, Constants.GRID_WIDTH, Constants.GRID_HEIGHT)
	_known_milestones = (city.get("completed_milestones", []) as Array).size()
	_known_families = _get_story_families(city)
	_speed_before_event = -1
	state.paused = false
	sim_accumulator = 0.0
	state.selected_tile = null
	_cancel_active_gestures()
	renderer.rebuild_city(city)
	renderer.sync_season(city)
	renderer.focus_starter_city(city)
	_overlay_dirty = true
	_cursor_dirty = true
	if Sim.save_city_to_file(city, SAVE_PATH):
		_save_dirty = false
	_refresh_hud()
	_maybe_show_intro()


func _on_quality_changed(level: int) -> void:
	_prefs["quality_level"] = clampi(level, 0, 2)
	save_settings(_prefs, SETTINGS_PATH)
	renderer.set_quality_level(int(_prefs.quality_level))
	hud.set_vignette_visible(int(_prefs.quality_level) >= 1)
	var names := ["Низкое", "Среднее", "Высокое"]
	_show_status("Качество графики: %s" % names[int(_prefs.quality_level)])


func _process(delta: float) -> void:
	var dt := minf(0.05, delta)
	var intro_open: bool = (hud != null and hud.is_intro_open())
	if not bool(state.paused):
		time_sec += dt
		var spd: int = int(state.sim_speed)
		if spd > 0 and not intro_open and Sim.get_pending_event(city) == null:
			sim_accumulator += dt * float(spd)
			while sim_accumulator >= SIM_STEP_INTERVAL_SEC:
				sim_accumulator -= SIM_STEP_INTERVAL_SEC
				_advance_month()
				if Sim.get_pending_event(city) != null:
					sim_accumulator = 0.0
					break

	autosave_accumulator += dt
	if autosave_accumulator >= AUTOSAVE_INTERVAL_SEC:
		autosave_accumulator = 0.0
		if _save_dirty and Sim.save_city_to_file(city, SAVE_PATH):
			_save_dirty = false
			hud.set_save_status("Автосохранено (%s)" % Sim.format_calendar(int(city.tick)))

	if float(state.status_timer) > 0.0:
		state.status_timer = maxf(0.0, float(state.status_timer) - dt)
		if float(state.status_timer) == 0.0:
			state.status_msg = ""
			state.status_is_error = false
			_hud_dirty = true

	_process_camera_keys(dt)

	renderer.sync_cars(city, dt, bool(state.paused))
	renderer.sync_transit_vehicles(city, dt, bool(state.paused))
	renderer.sync_people(city, dt, bool(state.paused), time_sec)
	renderer.update_animations(dt, bool(state.paused), time_sec)
	if audio != null:
		audio.update_ambience(renderer.get_evening_factor(), int(city.metrics.population))

	if _overlay_dirty:
		_overlay_dirty = false
		renderer.update_overlay(city, str(state.overlay))

	if _cursor_dirty:
		_cursor_dirty = false
		renderer.update_cursor_and_previews(city, state)
		if _hud_dirty:
			_hud_dirty = false
			_insp_dirty = false
			_refresh_hud()
		elif _insp_dirty:
			_insp_dirty = false
			if hud != null:
				hud.refresh_inspector(city, state)
	elif _hud_dirty:
		_hud_dirty = false
		_insp_dirty = false
		_refresh_hud()
	elif _insp_dirty:
		_insp_dirty = false
		if hud != null:
			hud.refresh_inspector(city, state)


func _check_pending_event_pause() -> void:
	if Sim.get_pending_event(city) != null and _speed_before_event < 0:
		_speed_before_event = 0 if bool(state.paused) else int(state.sim_speed)
		state.paused = true
		sim_accumulator = 0.0
		_cancel_active_gestures()
		_refresh_hud()


func _advance_month() -> void:
	if Sim.get_pending_event(city) != null:
		_check_pending_event_pause()
		return
	Sim.step_simulation(city)
	_save_dirty = true
	var ms_arr: Array = city.get("completed_milestones", [])
	var showed_toast := false
	if ms_arr.size() > _known_milestones:
		_known_milestones = ms_arr.size()
		renderer.trigger_milestone_fireworks(city)
		if audio != null:
			audio.play_milestone()
		var elog: Array = city.get("event_log", [])
		var ms_text: String = ""
		for ei in range(elog.size() - 1, -1, -1):
			var entry_var: Variant = elog[ei]
			if entry_var is Dictionary:
				var txt: String = str((entry_var as Dictionary).get("text", ""))
				if txt.begins_with("Статус «"):
					ms_text = txt
					break
		if ms_text.is_empty() and not elog.is_empty() and elog[elog.size() - 1] is Dictionary:
			ms_text = str((elog[elog.size() - 1] as Dictionary).get("text", ""))
		if not ms_text.is_empty():
			_show_status(ms_text)
			showed_toast = true
	var fam_now := _get_story_families(city)
	if fam_now > _known_families:
		_known_families = fam_now
		if not showed_toast:
			var elog2: Array = city.get("event_log", [])
			if not elog2.is_empty() and elog2[elog2.size() - 1] is Dictionary:
				_show_status(str((elog2[elog2.size() - 1] as Dictionary).get("text", "")))
	_check_pending_event_pause()
	renderer.sync_city_tiles(city)
	if not showed_toast and audio != null and renderer.get_last_growth_count() > 0:
		audio.play_growth()
	renderer.sync_season(city)
	_overlay_dirty = true
	_refresh_hud()


func _on_step_month_requested() -> void:
	if Sim.get_pending_event(city) != null:
		_check_pending_event_pause()
		return
	sim_accumulator = 0.0
	_advance_month()
	_show_status("Месяц: %s" % Sim.format_calendar(int(city.tick)))


func _on_tax_rate_changed(rate: int) -> void:
	Sim.set_tax_rate(city, float(rate))
	_save_dirty = true
	_overlay_dirty = true
	_refresh_hud()


func _on_event_choice_selected(choice_idx: int) -> void:
	var res: Dictionary = Sim.resolve_event(city, choice_idx)
	if _speed_before_event >= 0:
		var restore := _speed_before_event
		_speed_before_event = -1
		if restore == 0:
			state.paused = true
		else:
			state.paused = false
			state.sim_speed = restore
	if bool(res.get("ok", false)):
		var ch: Dictionary = res.choice
		_show_status(str(ch.result))
	if Sim.save_city_to_file(city, SAVE_PATH):
		_save_dirty = false
	_overlay_dirty = true
	_refresh_hud()


func _on_save_requested() -> void:
	if Sim.save_city_to_file(city, SAVE_PATH):
		_save_dirty = false
		hud.set_save_status("Сохранено в %s" % SAVE_PATH)
		_show_status("Город сохранён")
	else:
		hud.set_save_status("Ошибка записи сохранения")
		_show_status("Не удалось сохранить город", true)


func _on_load_requested() -> void:
	var loaded: Variant = Sim.load_city_from_file(SAVE_PATH)
	if loaded is Dictionary and not (loaded as Dictionary).is_empty():
		hud.close_all_modals(false)
		city = loaded
		_known_milestones = (city.get("completed_milestones", []) as Array).size()
		_known_families = _get_story_families(city)
		_save_dirty = false
		_speed_before_event = -1
		state.paused = false
		sim_accumulator = 0.0
		state.selected_tile = null
		_cancel_active_gestures()
		renderer.rebuild_city(city)
		renderer.sync_season(city)
		renderer.focus_starter_city(city)
		_overlay_dirty = true
		_cursor_dirty = true
		hud.set_save_status("Загружен: %s" % Sim.format_calendar(int(city.tick)))
		_show_status("Сохранённый город загружен")
		_check_pending_event_pause()
	elif Sim.last_load_was_corrupt:
		hud.set_save_status("Файл сохранения повреждён (копия в .corrupt)")
		_show_status("Сохранение повреждено (копия в .corrupt)", true)
	else:
		hud.set_save_status("Сохранение пока отсутствует")
		_show_status("Сохранённого города пока нет", true)


func _on_new_starter_requested() -> void:
	hud.close_all_modals(false)
	city = Sim.create_city(2026, Constants.GRID_WIDTH, Constants.GRID_HEIGHT, true)
	_known_milestones = (city.get("completed_milestones", []) as Array).size()
	_known_families = _get_story_families(city)
	_speed_before_event = -1
	state.paused = false
	sim_accumulator = 0.0
	state.selected_tile = null
	_cancel_active_gestures()
	renderer.rebuild_city(city)
	renderer.sync_season(city)
	renderer.focus_starter_city(city)
	_overlay_dirty = true
	_cursor_dirty = true
	if Sim.save_city_to_file(city, SAVE_PATH):
		_save_dirty = false
	_show_status("Сброшено к стартовому городу")


func _process_camera_keys(dt: float) -> void:
	if hud != null and hud.has_open_modal():
		return
	var pan_vec := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		pan_vec.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		pan_vec.y -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		pan_vec.x += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		pan_vec.x -= 1.0
	if pan_vec.length_squared() > 0.0:
		renderer.pan_world(pan_vec.normalized(), dt, city)

	var yaw_dir := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		yaw_dir -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		yaw_dir += 1.0
	if absf(yaw_dir) > 0.0:
		renderer.orbit_by(Vector2(yaw_dir * 180.0 * dt, 0.0))


func _set_tool(tool_id: String) -> void:
	state.tool = tool_id
	state.preview_tiles = []
	state.is_painting = false
	state.drag_start = null
	_cursor_dirty = true
	_hud_dirty = true
	_refresh_hud()


func _set_overlay(overlay_id: String) -> void:
	state.overlay = overlay_id
	_overlay_dirty = true
	_refresh_hud()


func _set_speed(speed: int) -> void:
	if speed <= 0:
		state.paused = true
	else:
		state.paused = false
		state.sim_speed = speed
	_refresh_hud()


func _show_status(msg: String, is_error: bool = false) -> void:
	state.status_msg = msg
	state.status_is_error = is_error
	state.status_timer = 2.8
	_refresh_hud()


func _input(event: InputEvent) -> void:
	var modal_open: bool = (hud != null and hud.has_open_modal())
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.canceled:
			_touches.erase(st.index)
			_touch_start_pos.erase(st.index)
			state.is_painting = false
			state.drag_start = null
			state.preview_tiles = []
			if _touches.size() < 2:
				_two_finger_active = false
				_touch_prev_dist = 0.0
			if _touches.is_empty():
				_had_multi_touch = false
			_cursor_dirty = true
			_hud_dirty = true
			return
		if not st.pressed:
			var was_single: bool = (_touches.size() == 1 and not _two_finger_active and not _had_multi_touch and _touches.has(st.index))
			_touches.erase(st.index)
			_touch_start_pos.erase(st.index)
			if was_single and bool(state.is_painting):
				var to_commit_t: Array = state.preview_tiles.duplicate()
				state.is_painting = false
				state.drag_start = null
				state.preview_tiles = []
				if not modal_open:
					_commit_tiles(to_commit_t)
				_cursor_dirty = true
				_hud_dirty = true
			elif was_single and not modal_open and str(state.tool) == Constants.TOOLS.INSPECT and _touch_moved_px < 14.0:
				var tap_pos := renderer.screen_to_tile(st.position)
				if CityState.get_tile(city, tap_pos.x, tap_pos.y) != null:
					state.selected_tile = tap_pos
					_cursor_dirty = true
					_insp_dirty = true
			if _touches.size() < 2:
				_two_finger_active = false
				_touch_prev_dist = 0.0
			if _touches.is_empty():
				_had_multi_touch = false
		return

	# Ensure drag states always release even if pointer ends over HUD controls
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				state.is_orbiting = false
				state.is_panning = false
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				state.is_panning = false
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				state.is_panning = false
				if bool(state.is_painting):
					var to_commit: Array = state.preview_tiles.duplicate()
					state.is_painting = false
					state.drag_start = null
					state.preview_tiles = []
					if not modal_open:
						_commit_tiles(to_commit)
					_cursor_dirty = true
					_hud_dirty = true


func _handle_screen_touch(st: InputEventScreenTouch) -> void:
	if st.pressed:
		_touches[st.index] = st.position
		_touch_start_pos[st.index] = st.position
		if _touches.size() == 1:
			_touch_moved_px = 0.0
			_two_finger_active = false
			_had_multi_touch = false
			if str(state.tool) != Constants.TOOLS.INSPECT:
				var tile_pos := renderer.screen_to_tile(st.position)
				state.hover_tile = tile_pos
				state.is_painting = true
				state.drag_start = tile_pos
				state.preview_tiles = _compute_drag_tiles(tile_pos, tile_pos)
				_cursor_dirty = true
				_hud_dirty = true
		elif _touches.size() >= 2:
			_two_finger_active = true
			_had_multi_touch = true
			state.is_painting = false
			state.drag_start = null
			state.preview_tiles = []
			_cursor_dirty = true
			_hud_dirty = true
			var keys := _touches.keys()
			var p0: Vector2 = _touches[keys[0]]
			var p1: Vector2 = _touches[keys[1]]
			_touch_prev_dist = maxf(1.0, p0.distance_to(p1))
			_touch_prev_angle = (p1 - p0).angle()
			_touch_prev_center = (p0 + p1) * 0.5


func _handle_screen_drag(sd: InputEventScreenDrag) -> void:
	if not _touches.has(sd.index):
		return
	_touches[sd.index] = sd.position

	if _touches.size() >= 2:
		var keys := _touches.keys()
		var p0: Vector2 = _touches[keys[0]]
		var p1: Vector2 = _touches[keys[1]]
		var dist: float = maxf(1.0, p0.distance_to(p1))
		var angle: float = (p1 - p0).angle()
		var center: Vector2 = (p0 + p1) * 0.5
		if _touch_prev_dist > 1.0:
			renderer.zoom_by(clampf(_touch_prev_dist / dist, 0.80, 1.25))
			var ang_delta: float = wrapf(angle - _touch_prev_angle, -PI, PI)
			if absf(ang_delta) > 0.002:
				renderer.orbit_by(Vector2(-ang_delta * 165.0, 0.0))
			renderer.pan_by(center - _touch_prev_center, city)
		_touch_prev_dist = dist
		_touch_prev_angle = angle
		_touch_prev_center = center
		_two_finger_active = true
		_had_multi_touch = true
		return

	if _two_finger_active or _had_multi_touch:
		return

	_touch_moved_px += sd.relative.length()
	if str(state.tool) == Constants.TOOLS.INSPECT:
		renderer.pan_by(sd.relative, city)
		return
	if bool(state.is_painting) and state.drag_start != null:
		var tile_pos := renderer.screen_to_tile(sd.position)
		state.hover_tile = tile_pos
		var next_preview := _compute_drag_tiles(state.drag_start, tile_pos)
		if next_preview != state.preview_tiles:
			state.preview_tiles = next_preview
			_cursor_dirty = true
			_hud_dirty = true


func _unhandled_input(event: InputEvent) -> void:
	var modal_open: bool = (hud != null and hud.has_open_modal())
	if event is InputEventScreenTouch:
		if not modal_open:
			_handle_screen_touch(event as InputEventScreenTouch)
		return
	if event is InputEventScreenDrag:
		if not modal_open:
			_handle_screen_drag(event as InputEventScreenDrag)
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if kc == KEY_ESCAPE:
			var did_close := hud.close_all_modals()
			if not did_close and not hud.has_open_modal():
				_set_tool(Constants.TOOLS.INSPECT)
			return
		if modal_open:
			return
		if kc >= KEY_1 and kc <= KEY_9:
			var idx: int = kc - KEY_1
			if idx < Constants.TOOL_ORDER.size():
				_set_tool(Constants.TOOL_ORDER[idx])
		elif kc == KEY_X:
			_set_tool(Constants.TOOLS.BULLDOZE)
		elif kc == KEY_T:
			var next_t: String = Constants.OVERLAYS.NONE if str(state.overlay) == Constants.OVERLAYS.TRAFFIC else Constants.OVERLAYS.TRAFFIC
			_set_overlay(next_t)
		elif kc == KEY_H:
			var next_h: String = Constants.OVERLAYS.NONE if str(state.overlay) == Constants.OVERLAYS.HAPPINESS else Constants.OVERLAYS.HAPPINESS
			_set_overlay(next_h)
		elif kc == KEY_P:
			var next_p: String = Constants.OVERLAYS.NONE if str(state.overlay) == Constants.OVERLAYS.POLLUTION else Constants.OVERLAYS.POLLUTION
			_set_overlay(next_p)
		elif kc == KEY_V:
			var next_v: String = Constants.OVERLAYS.NONE if str(state.overlay) == Constants.OVERLAYS.SERVICES else Constants.OVERLAYS.SERVICES
			_set_overlay(next_v)
		elif kc == KEY_B:
			var next_b: String = Constants.OVERLAYS.NONE if str(state.overlay) == Constants.OVERLAYS.TRANSIT else Constants.OVERLAYS.TRANSIT
			_set_overlay(next_b)
		elif kc == KEY_F:
			renderer.focus_starter_city(city)
		elif kc == KEY_G:
			renderer.fit_to_city(city)
		elif kc == KEY_EQUAL or kc == KEY_KP_ADD:
			renderer.zoom_by(0.85)
		elif kc == KEY_MINUS or kc == KEY_KP_SUBTRACT:
			renderer.zoom_by(1.16)
		elif kc == KEY_SPACE:
			if Sim.get_pending_event(city) == null:
				state.paused = not bool(state.paused)
				_show_status("Пауза" if bool(state.paused) else "Симуляция активна")
		elif kc == KEY_M:
			_on_step_month_requested()
		elif kc == KEY_N and event.ctrl_pressed and event.shift_pressed:
			_generate_new_map()
		return

	if modal_open:
		return

	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			renderer.zoom_by(0.88)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			renderer.zoom_by(1.13)
			return

		var is_pan_btn := (
			mb.button_index == MOUSE_BUTTON_MIDDLE
			or (mb.button_index == MOUSE_BUTTON_RIGHT and mb.shift_pressed)
			or (mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed)
		)
		if is_pan_btn:
			state.is_panning = mb.pressed
			return

		if mb.button_index == MOUSE_BUTTON_RIGHT:
			state.is_orbiting = mb.pressed
			return

		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var tile_pos := renderer.screen_to_tile(mb.position)
			if str(state.tool) == Constants.TOOLS.INSPECT:
				if CityState.get_tile(city, tile_pos.x, tile_pos.y) != null:
					state.selected_tile = tile_pos
					_cursor_dirty = true
					_insp_dirty = true
				return
			state.is_painting = true
			state.drag_start = tile_pos
			state.preview_tiles = _compute_drag_tiles(tile_pos, tile_pos)
			_cursor_dirty = true
			_hud_dirty = true
		return

	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mm := event as InputEventMouseMotion
		if bool(state.is_orbiting):
			renderer.orbit_by(mm.relative)
			return
		if bool(state.is_panning):
			renderer.pan_by(mm.relative, city)
			return
		var tile_pos := renderer.screen_to_tile(mm.position)
		if state.hover_tile != tile_pos:
			state.hover_tile = tile_pos
			_cursor_dirty = true
			_insp_dirty = true
		if bool(state.is_painting) and state.drag_start != null:
			var next_preview := _compute_drag_tiles(state.drag_start, tile_pos)
			if next_preview != state.preview_tiles:
				state.preview_tiles = next_preview
				_cursor_dirty = true
				_hud_dirty = true


func _generate_new_map() -> void:
	hud.close_all_modals(false)
	var new_seed := rng.randi_range(1000, 999999)
	city = Sim.create_story_city(new_seed, Constants.GRID_WIDTH, Constants.GRID_HEIGHT)
	_known_milestones = (city.get("completed_milestones", []) as Array).size()
	_known_families = _get_story_families(city)
	_speed_before_event = -1
	state.paused = false
	sim_accumulator = 0.0
	state.selected_tile = null
	_cancel_active_gestures()
	renderer.rebuild_city(city)
	renderer.sync_season(city)
	renderer.focus_starter_city(city)
	_overlay_dirty = true
	_cursor_dirty = true
	if Sim.save_city_to_file(city, SAVE_PATH):
		_save_dirty = false
	_show_status("Новая долина #%d" % new_seed)
	_maybe_show_intro()


func _get_line_tiles(start: Vector2i, end: Vector2i) -> Array:
	var tiles: Array = []
	var dx := absi(end.x - start.x)
	var dy := absi(end.y - start.y)
	var cx := start.x
	var cy := start.y
	tiles.append(Vector2i(cx, cy))

	if dx >= dy:
		var sx := 1 if end.x >= start.x else -1
		while cx != end.x:
			cx += sx
			tiles.append(Vector2i(cx, cy))
		var sy := 1 if end.y >= start.y else -1
		while cy != end.y:
			cy += sy
			tiles.append(Vector2i(cx, cy))
	else:
		var sy := 1 if end.y >= start.y else -1
		while cy != end.y:
			cy += sy
			tiles.append(Vector2i(cx, cy))
		var sx := 1 if end.x >= start.x else -1
		while cx != end.x:
			cx += sx
			tiles.append(Vector2i(cx, cy))
	return tiles


func _get_rect_tiles(start: Vector2i, end: Vector2i) -> Array:
	var min_x := maxi(0, mini(start.x, end.x))
	var max_x := mini(int(city.width) - 1, maxi(start.x, end.x))
	var min_y := maxi(0, mini(start.y, end.y))
	var max_y := mini(int(city.height) - 1, maxi(start.y, end.y))
	var tiles: Array = []
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			tiles.append(Vector2i(x, y))
	return tiles


func _compute_drag_tiles(start: Vector2i, end: Vector2i) -> Array:
	var tool_id := str(state.tool)
	if tool_id == Constants.TOOLS.ROAD or tool_id == "avenue" or tool_id == "highway":
		var line := _get_line_tiles(start, end)
		var filtered: Array = []
		for p in line:
			if CityState.in_bounds(city, p.x, p.y):
				filtered.append(p)
		return filtered
	if tool_id == "bus_stop" or tool_id == "tram_stop":
		return [end] if CityState.in_bounds(city, end.x, end.y) else []
	if tool_id == Constants.TOOLS.INSPECT:
		return []
	return _get_rect_tiles(start, end)


func _commit_tiles(coords: Array) -> void:
	if coords.is_empty():
		return
	var built_count := 0
	var upgraded_any := false
	var puff_count := 0
	var last_fail := ""
	var tool_id := str(state.tool)
	var is_doze := (tool_id == Constants.TOOLS.BULLDOZE)
	for pt in coords:
		var res := Sim.apply_tool(city, pt.x, pt.y, tool_id, false)
		var act := str(res.get("action", ""))
		if bool(res.ok) and act != "inspect":
			built_count += 1
			if act == "upgrade_road" or act == "build_stop":
				upgraded_any = true
			if puff_count < 8:
				renderer.spawn_build_puff(pt.x, pt.y, is_doze or act == "bulldoze_stop")
				puff_count += 1
		elif not bool(res.ok):
			last_fail = str(res.get("reason", ""))

	if built_count > 0:
		_save_dirty = true
		Sim.recompute_simulation_fields(city)
		if audio != null:
			if is_doze:
				audio.play_bulldoze()
			elif upgraded_any:
				audio.play_upgrade()
			else:
				audio.play_build()
		renderer.sync_city_tiles(city)
		_overlay_dirty = true
		_refresh_hud()
	elif not last_fail.is_empty():
		if audio != null:
			audio.play_error()
		_show_status(last_fail, true)


func _refresh_hud() -> void:
	if hud != null:
		hud.refresh(city, state)
