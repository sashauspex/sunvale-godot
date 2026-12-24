extends Node3D

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const CityRenderer3D = preload("res://src/city_renderer_3d.gd")

const SIM_STEP_INTERVAL_SEC: float = 3.6

var city: Dictionary
var renderer: CityRenderer3D
var time_sec: float = 0.0
var sim_accumulator: float = 0.0
var rng := RandomNumberGenerator.new()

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
}

var _cursor_dirty: bool = true
var _known_milestones: int = 0

# HUD nodes
var _hud_layer: CanvasLayer
var _top_label: Label
var _status_label: Label
var _hint_label: Label
var _tool_buttons: Dictionary = {}


func _ready() -> void:
	rng.randomize()
	city = Sim.create_city(2026, Constants.GRID_WIDTH, Constants.GRID_HEIGHT, true)
	_known_milestones = (city.get("completed_milestones", []) as Array).size()

	renderer = CityRenderer3D.new()
	renderer.name = "CityRenderer3D"
	add_child(renderer)
	renderer.rebuild_city(city)
	renderer.focus_starter_city(city)

	_build_hud()
	_refresh_hud()


func _process(delta: float) -> void:
	var dt := minf(0.05, delta)
	if not bool(state.paused):
		time_sec += dt
		var spd: int = int(state.sim_speed)
		if spd > 0 and Sim.get_pending_event(city) == null:
			sim_accumulator += dt * float(spd)
			while sim_accumulator >= SIM_STEP_INTERVAL_SEC:
				sim_accumulator -= SIM_STEP_INTERVAL_SEC
				_advance_month()
				if Sim.get_pending_event(city) != null:
					break

	if float(state.status_timer) > 0.0:
		state.status_timer = maxf(0.0, float(state.status_timer) - dt)
		if float(state.status_timer) == 0.0:
			state.status_msg = ""
			_refresh_hud()

	_process_camera_keys(dt)

	renderer.sync_cars(city, dt, bool(state.paused))
	renderer.update_animations(dt, bool(state.paused), time_sec)

	if _cursor_dirty:
		_cursor_dirty = false
		renderer.update_cursor_and_previews(city, state)
		_refresh_hud()


func _advance_month() -> void:
	if Sim.get_pending_event(city) != null:
		var ev_var: Variant = Sim.get_pending_event(city)
		if ev_var != null:
			_show_status("Событие: %s" % str((ev_var as Dictionary).title))
		return
	Sim.step_simulation(city)
	var ms_arr: Array = city.get("completed_milestones", [])
	if ms_arr.size() > _known_milestones:
		_known_milestones = ms_arr.size()
		var elog: Array = city.get("event_log", [])
		if not elog.is_empty():
			_show_status(str((elog[elog.size() - 1] as Dictionary).get("text", "")))
	var pending_ev: Variant = Sim.get_pending_event(city)
	if pending_ev != null:
		_show_status("Событие: %s (выбор появится в HUD этапа 4)" % str((pending_ev as Dictionary).title))
	renderer.sync_city_tiles(city)
	_refresh_hud()


func _process_camera_keys(dt: float) -> void:
	var pan_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan_vec.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan_vec.y -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan_vec.x += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan_vec.x -= 1.0
	if pan_vec.length_squared() > 0.0:
		renderer.pan_world(pan_vec.normalized(), dt, city)

	var yaw_dir := 0.0
	if Input.is_key_pressed(KEY_Q):
		yaw_dir -= 1.0
	if Input.is_key_pressed(KEY_E):
		yaw_dir += 1.0
	if absf(yaw_dir) > 0.0:
		renderer.orbit_by(Vector2(yaw_dir * 180.0 * dt, 0.0))


func _set_tool(tool_id: String) -> void:
	state.tool = tool_id
	state.preview_tiles = []
	state.is_painting = false
	state.drag_start = null
	_cursor_dirty = true
	_refresh_hud()


func _show_status(msg: String) -> void:
	state.status_msg = msg
	state.status_timer = 2.6
	_refresh_hud()


func _input(event: InputEvent) -> void:
	# Ensure drag states always release even if pointer ends over HUD controls
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				state.is_orbiting = false
				state.is_panning = false
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				state.is_panning = false
			elif mb.button_index == MOUSE_BUTTON_LEFT and bool(state.is_painting):
				var to_commit: Array = state.preview_tiles.duplicate()
				state.is_painting = false
				state.drag_start = null
				state.preview_tiles = []
				_commit_tiles(to_commit)
				_cursor_dirty = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.keycode
		if kc >= KEY_1 and kc <= KEY_9:
			var idx: int = kc - KEY_1
			if idx < Constants.TOOL_ORDER.size():
				_set_tool(Constants.TOOL_ORDER[idx])
		elif kc == KEY_X:
			_set_tool(Constants.TOOLS.BULLDOZE)
		elif kc == KEY_F:
			renderer.focus_starter_city(city)
		elif kc == KEY_G:
			renderer.fit_to_city(city)
		elif kc == KEY_EQUAL or kc == KEY_KP_ADD:
			renderer.zoom_by(0.85)
		elif kc == KEY_MINUS or kc == KEY_KP_SUBTRACT:
			renderer.zoom_by(1.16)
		elif kc == KEY_SPACE:
			state.paused = not bool(state.paused)
			_show_status("Пауза" if bool(state.paused) else "Симуляция активна")
		elif kc == KEY_M:
			_advance_month()
			_show_status("Месяц: %s" % Sim.format_calendar(int(city.tick)))
		elif kc == KEY_U:
			_cycle_hovered_zone_level()
		elif kc == KEY_N:
			_generate_new_map()
		return

	if event is InputEventMouseButton:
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
				return
			state.is_painting = true
			state.drag_start = tile_pos
			state.preview_tiles = _compute_drag_tiles(tile_pos, tile_pos)
			_cursor_dirty = true
		return

	if event is InputEventMouseMotion:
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
		if bool(state.is_painting) and state.drag_start != null:
			var next_preview := _compute_drag_tiles(state.drag_start, tile_pos)
			if next_preview != state.preview_tiles:
				state.preview_tiles = next_preview
				_cursor_dirty = true


func _generate_new_map() -> void:
	var new_seed := rng.randi_range(1000, 999999)
	city = Sim.create_city(new_seed, Constants.GRID_WIDTH, Constants.GRID_HEIGHT, true)
	sim_accumulator = 0.0
	state.selected_tile = null
	state.preview_tiles = []
	renderer.rebuild_city(city)
	renderer.focus_starter_city(city)
	_cursor_dirty = true
	_show_status("Новая карта #%d" % new_seed)


func _cycle_hovered_zone_level() -> void:
	var target: Variant = state.hover_tile if state.hover_tile != null else state.selected_tile
	if target == null or not (target is Vector2i):
		return
	var tile: Variant = CityState.get_tile(city, target.x, target.y)
	if tile == null:
		return
	if (
		tile.type == Constants.TILE_TYPE.RESIDENTIAL
		or tile.type == Constants.TILE_TYPE.COMMERCIAL
		or tile.type == Constants.TILE_TYPE.INDUSTRIAL
	):
		tile.level = (int(tile.level) + 1) % 4
		Sim.recompute_simulation_fields(city)
		renderer.sync_city_tiles(city)
		_show_status("Уровень зоны (%d, %d): ур. %d" % [tile.x, tile.y, tile.level])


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
	if tool_id == Constants.TOOLS.ROAD:
		var line := _get_line_tiles(start, end)
		var filtered: Array = []
		for p in line:
			if CityState.in_bounds(city, p.x, p.y):
				filtered.append(p)
		return filtered
	if tool_id == Constants.TOOLS.INSPECT:
		return []
	return _get_rect_tiles(start, end)


func _commit_tiles(coords: Array) -> void:
	if coords.is_empty():
		return
	var built_count := 0
	var last_fail := ""
	var tool_id := str(state.tool)
	for pt in coords:
		var res := Sim.apply_tool(city, pt.x, pt.y, tool_id)
		if bool(res.ok) and str(res.get("action", "")) != "inspect":
			built_count += 1
		elif not bool(res.ok):
			last_fail = str(res.get("reason", ""))

	if built_count > 0:
		renderer.sync_city_tiles(city)
		_refresh_hud()
	elif not last_fail.is_empty() and coords.size() == 1:
		_show_status(last_fail)


func _format_tile_name(tile: Dictionary) -> String:
	if tile.type == Constants.TILE_TYPE.EMPTY:
		if tile.terrain == Constants.TERRAIN.WATER:
			return "Река"
		if tile.terrain == Constants.TERRAIN.FOREST:
			return "Лес"
		return "Луг"
	match tile.type:
		Constants.TILE_TYPE.ROAD:
			return "Дорога"
		Constants.TILE_TYPE.BRIDGE:
			return "Мост"
		Constants.TILE_TYPE.RESIDENTIAL:
			return "Жильё (ур. %d)" % int(tile.level)
		Constants.TILE_TYPE.COMMERCIAL:
			return "Коммерция (ур. %d)" % int(tile.level)
		Constants.TILE_TYPE.INDUSTRIAL:
			return "Завод (ур. %d)" % int(tile.level)
		Constants.TILE_TYPE.PARK:
			return "Парк"
		Constants.TILE_TYPE.POWER:
			return "Ветряк ⚡"
		Constants.TILE_TYPE.CLINIC:
			return "Клиника ✚"
	return str(tile.type)


func _make_panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HudLayer"
	add_child(_hud_layer)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root_ctrl)

	var panel_bg := Color(0.10, 0.07, 0.13, 0.78)
	var panel_border := Color(1.0, 0.92, 0.76, 0.35)

	# Top bar (left info + right camera buttons)
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 14.0
	top_bar.offset_top = 12.0
	top_bar.offset_right = -14.0
	top_bar.offset_bottom = 52.0
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(top_bar)

	var info_panel := PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", _make_panel_style(panel_bg, panel_border))
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	top_bar.add_child(info_panel)

	_top_label = Label.new()
	_top_label.add_theme_color_override("font_color", Color("#fff7ed"))
	_top_label.add_theme_font_size_override("font_size", 14)
	info_panel.add_child(_top_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	var cam_panel := PanelContainer.new()
	cam_panel.add_theme_stylebox_override("panel", _make_panel_style(panel_bg, panel_border))
	cam_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	top_bar.add_child(cam_panel)

	var cam_hbox := HBoxContainer.new()
	cam_hbox.add_theme_constant_override("separation", 6)
	cam_panel.add_child(cam_hbox)

	var btn_focus := Button.new()
	btn_focus.text = "К городу [F]"
	btn_focus.focus_mode = Control.FOCUS_NONE
	btn_focus.add_theme_font_size_override("font_size", 13)
	btn_focus.pressed.connect(func() -> void: renderer.focus_starter_city(city))
	cam_hbox.add_child(btn_focus)

	var btn_fit := Button.new()
	btn_fit.text = "Вся карта [G]"
	btn_fit.focus_mode = Control.FOCUS_NONE
	btn_fit.add_theme_font_size_override("font_size", 13)
	btn_fit.pressed.connect(func() -> void: renderer.fit_to_city(city))
	cam_hbox.add_child(btn_fit)

	var btn_new := Button.new()
	btn_new.text = "Новая карта [N]"
	btn_new.focus_mode = Control.FOCUS_NONE
	btn_new.add_theme_font_size_override("font_size", 13)
	btn_new.pressed.connect(_generate_new_map)
	cam_hbox.add_child(btn_new)

	# Bottom dock + status & hints
	var bottom_vbox := VBoxContainer.new()
	bottom_vbox.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_vbox.offset_left = 14.0
	bottom_vbox.offset_right = -14.0
	bottom_vbox.offset_top = -112.0
	bottom_vbox.offset_bottom = -10.0
	bottom_vbox.alignment = BoxContainer.ALIGNMENT_END
	bottom_vbox.add_theme_constant_override("separation", 6)
	bottom_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bottom_vbox)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_color_override("font_color", Color("#fde68a"))
	_status_label.add_theme_font_size_override("font_size", 14)
	bottom_vbox.add_child(_status_label)

	var dock_center := CenterContainer.new()
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_vbox.add_child(dock_center)

	var dock_panel := PanelContainer.new()
	dock_panel.add_theme_stylebox_override("panel", _make_panel_style(panel_bg, panel_border))
	dock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	dock_center.add_child(dock_panel)

	var dock_hbox := HBoxContainer.new()
	dock_hbox.add_theme_constant_override("separation", 5)
	dock_panel.add_child(dock_hbox)

	for tool_id in Constants.TOOL_ORDER:
		var meta: Dictionary = Constants.TOOL_META.get(tool_id, {})
		var label_str: String = str(meta.get("label", tool_id))
		var shortcut_str: String = str(meta.get("shortcut", ""))
		var cost_val: int = int(meta.get("cost", 0))
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.add_theme_font_size_override("font_size", 12)
		btn.text = "[%s] %s%s" % [shortcut_str, label_str, (" $%d" % cost_val) if cost_val > 0 else ""]
		btn.tooltip_text = str(meta.get("description", ""))
		var tid: String = str(tool_id)
		btn.pressed.connect(func() -> void: _set_tool(tid))
		dock_hbox.add_child(btn)
		_tool_buttons[tid] = btn

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 0.88))
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.text = "ЛКМ: строить/осмотр · ПКМ: орбита · СКМ/Shift+ПКМ/WASD: панорама · Колесо: зум · Q/E: поворот · U: ур. зоны · Space: пауза"
	bottom_vbox.add_child(_hint_label)


func _refresh_hud() -> void:
	if _top_label == null:
		return

	var tile_info := ""
	var inspect_target: Variant = state.hover_tile if state.hover_tile != null else state.selected_tile
	if inspect_target != null and inspect_target is Vector2i:
		var t: Variant = CityState.get_tile(city, inspect_target.x, inspect_target.y)
		if t != null:
			tile_info = " · [%d,%d] %s" % [t.x, t.y, _format_tile_name(t)]

	var net_val: int = int(city.budget.net_income)
	var net_sign: String = "+" if net_val >= 0 else ""
	_top_label.text = "%s · Нас.: %d (%d раб.) · Казна: $%d (%s$%d) · Сч.: %d%% · ⚡%d%% ✚%d%% · Тр.: %d%%%s" % [
		Sim.format_calendar(int(city.tick)),
		int(city.metrics.population),
		int(city.metrics.total_jobs),
		int(city.funds),
		net_sign,
		net_val,
		int(city.metrics.happiness),
		int(city.metrics.power_coverage),
		int(city.metrics.clinic_coverage),
		int(city.metrics.traffic_load),
		tile_info,
	]

	_status_label.text = str(state.status_msg)
	_status_label.visible = not str(state.status_msg).is_empty()

	var cur_tool := str(state.tool)
	for tid in _tool_buttons.keys():
		var btn: Button = _tool_buttons[tid]
		btn.button_pressed = (tid == cur_tool)
		if tid == cur_tool:
			btn.add_theme_color_override("font_color", Color("#fde047"))
		else:
			btn.remove_theme_color_override("font_color")
