extends Node2D

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const CityRenderer = preload("res://src/city_renderer.gd")

var city: Dictionary
var renderer := CityRenderer.new()
var time_sec: float = 0.0
var rng := RandomNumberGenerator.new()

var state := {
	"tool": Constants.TOOLS.INSPECT,
	"overlay": Constants.OVERLAYS.NONE,
	"paused": false,
	"hover_tile": null,
	"selected_tile": null,
	"preview_tiles": [],
	"drag_start": null,
	"is_painting": false,
	"is_panning": false,
	"status_msg": "",
	"status_timer": 0.0,
}


func _ready() -> void:
	rng.randomize()
	city = CityState.create_city(2026, Constants.GRID_WIDTH, Constants.GRID_HEIGHT, true)
	get_viewport().size_changed.connect(_on_viewport_resized)
	renderer.fit_to_city(city, get_viewport_rect().size)
	queue_redraw()


func _on_viewport_resized() -> void:
	renderer.fit_to_city(city, get_viewport_rect().size)
	queue_redraw()


func _process(delta: float) -> void:
	var dt := minf(0.05, delta)
	if not bool(state.paused):
		time_sec += dt
	if float(state.status_timer) > 0.0:
		state.status_timer = maxf(0.0, float(state.status_timer) - dt)
		if float(state.status_timer) == 0.0:
			state.status_msg = ""
	renderer.sync_cars(city, dt, bool(state.paused))
	queue_redraw()


func _set_tool(tool_id: String) -> void:
	state.tool = tool_id
	state.preview_tiles = []
	state.is_painting = false
	state.drag_start = null


func _show_status(msg: String) -> void:
	state.status_msg = msg
	state.status_timer = 2.6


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
			renderer.fit_to_city(city, get_viewport_rect().size)
		elif kc == KEY_EQUAL or kc == KEY_KP_ADD:
			renderer.zoom_at(get_viewport_rect().size * 0.5, 1.2)
		elif kc == KEY_MINUS or kc == KEY_KP_SUBTRACT:
			renderer.zoom_at(get_viewport_rect().size * 0.5, 0.83)
		elif kc == KEY_SPACE:
			state.paused = not bool(state.paused)
		elif kc == KEY_U:
			_cycle_hovered_zone_level()
		elif kc == KEY_N:
			var new_seed := rng.randi_range(1000, 999999)
			city = CityState.create_city(new_seed, Constants.GRID_WIDTH, Constants.GRID_HEIGHT, true)
			state.selected_tile = null
			state.preview_tiles = []
			renderer.cars.clear()
			renderer.fit_to_city(city, get_viewport_rect().size)
			_show_status("Новая карта #%d" % new_seed)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			renderer.zoom_at(mb.position, 1.12)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			renderer.zoom_at(mb.position, 0.89)
			return

		var is_pan_btn := (
			mb.button_index == MOUSE_BUTTON_RIGHT
			or mb.button_index == MOUSE_BUTTON_MIDDLE
			or (mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed)
		)
		if is_pan_btn:
			state.is_panning = mb.pressed
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			var tile_pos := renderer.screen_to_tile(mb.position)
			if mb.pressed:
				if str(state.tool) == Constants.TOOLS.INSPECT:
					if CityState.get_tile(city, tile_pos.x, tile_pos.y) != null:
						state.selected_tile = tile_pos
					return
				state.is_painting = true
				state.drag_start = tile_pos
				state.preview_tiles = _compute_drag_tiles(tile_pos, tile_pos)
			else:
				if bool(state.is_painting):
					var to_commit: Array = state.preview_tiles.duplicate()
					state.is_painting = false
					state.drag_start = null
					state.preview_tiles = []
					_commit_tiles(to_commit)
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if bool(state.is_panning):
			renderer.pan_by(mm.relative)
			return
		var tile_pos := renderer.screen_to_tile(mm.position)
		state.hover_tile = tile_pos
		if bool(state.is_painting) and state.drag_start != null:
			state.preview_tiles = _compute_drag_tiles(state.drag_start, tile_pos)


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
		CityState.recompute_basic_fields(city)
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
		var res := CityState.apply_tool(city, pt.x, pt.y, tool_id)
		if bool(res.ok) and str(res.get("action", "")) != "inspect":
			built_count += 1
		elif not bool(res.ok):
			last_fail = str(res.get("reason", ""))

	if built_count == 0 and not last_fail.is_empty() and coords.size() == 1:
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
			return "Ветрогенератор ⚡"
		Constants.TILE_TYPE.CLINIC:
			return "Клиника ✚"
	return str(tile.type)


func _draw() -> void:
	var view_size := get_viewport_rect().size
	renderer.draw_city(self, view_size, city, state, time_sec)

	# Lightweight Stage 1 status strip in screen coordinates (full HUD is Stage 4)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var font := ThemeDB.fallback_font
	var tool_id := str(state.tool)
	var meta: Dictionary = Constants.TOOL_META.get(tool_id, {})
	var tool_label := str(meta.get("label", tool_id))
	var tool_cost := int(meta.get("cost", 0))

	var top_text := "Sunvale · Этап 1: Карта %d×%d и рендер · Население: %d · Казна: $%d" % [
		int(city.width),
		int(city.height),
		int(city.metrics.population),
		int(city.funds),
	]
	var top_w := font.get_string_size(top_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24.0
	draw_rect(Rect2(16.0, 12.0, top_w, 28.0), Color(24.0 / 255.0, 18.0 / 255.0, 32.0 / 255.0, 0.72))
	draw_rect(Rect2(16.0, 12.0, top_w, 28.0), Color(1.0, 238.0 / 255.0, 196.0 / 255.0, 0.35), false, 1.0)
	draw_string(font, Vector2(28.0, 31.0), top_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#fff7ed"))

	var tile_info := ""
	var inspect_target: Variant = state.hover_tile if state.hover_tile != null else state.selected_tile
	if inspect_target != null and inspect_target is Vector2i:
		var t: Variant = CityState.get_tile(city, inspect_target.x, inspect_target.y)
		if t != null:
			tile_info = " · [%d,%d] %s" % [t.x, t.y, _format_tile_name(t)]

	var cost_suffix := " ($%d)" % tool_cost if tool_cost > 0 else ""
	var bot_text := "Инструмент [1–9, X]: %s%s%s · ПКМ: панорама · Колесо: масштаб · F: вписать · U: ур. зоны · N: новая карта" % [
		tool_label,
		cost_suffix,
		tile_info,
	]
	if not str(state.status_msg).is_empty():
		bot_text = "%s   |   %s" % [str(state.status_msg), bot_text]

	var bot_w := minf(view_size.x - 32.0, font.get_string_size(bot_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 24.0)
	var bot_x := (view_size.x - bot_w) * 0.5
	var bot_y := view_size.y - 40.0
	draw_rect(Rect2(bot_x, bot_y, bot_w, 28.0), Color(24.0 / 255.0, 18.0 / 255.0, 32.0 / 255.0, 0.74))
	draw_rect(Rect2(bot_x, bot_y, bot_w, 28.0), Color(1.0, 238.0 / 255.0, 196.0 / 255.0, 0.35), false, 1.0)
	draw_string(font, Vector2(bot_x + 12.0, bot_y + 19.0), bot_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fef3c7"))
