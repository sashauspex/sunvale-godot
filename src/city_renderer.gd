extends RefCounted

const Constants = preload("res://src/constants.gd")
const MapGen = preload("res://src/map_gen.gd")
const CityState = preload("res://src/city_state.gd")

const BASE_TILE: float = Constants.BASE_TILE

const GRASS_SHADES := [
	Color("#56c750"),
	Color("#4ebe4b"),
	Color("#62cf55"),
	Color("#47b547"),
	Color("#6bd459"),
	Color("#52c24d"),
	Color("#5cc953"),
	Color("#4ab848"),
]

const WATER_SHADES := [
	Color("#18c4c7"),
	Color("#14bac4"),
	Color("#1fcbd0"),
	Color("#12b1c1"),
]

const ROOF_PALETTE := [
	{
		"main": Color("#ef4444"),
		"dark": Color("#b91c1c"),
		"light": Color("#ff7b7b"),
		"ridge": Color("#ffe4e4"),
	},
	{
		"main": Color("#3b82f6"),
		"dark": Color("#1d4ed8"),
		"light": Color("#60a5fa"),
		"ridge": Color("#dbeafe"),
	},
	{
		"main": Color("#8b5cf6"),
		"dark": Color("#6d28d9"),
		"light": Color("#a78bfa"),
		"ridge": Color("#ede9fe"),
	},
	{
		"main": Color("#14b8a6"),
		"dark": Color("#0f766e"),
		"light": Color("#2dd4bf"),
		"ridge": Color("#ccfbf1"),
	},
]

const CAR_PALETTE := [
	Color("#fff7ed"),
	Color("#ef4444"),
	Color("#facc15"),
	Color("#38bdf8"),
	Color("#f97316"),
	Color("#a855f7"),
	Color("#2dd4bf"),
]

const FLOWER_COLORS := [
	Color("#fef08a"),
	Color("#fda4af"),
	Color("#fffbeb"),
	Color("#f9a8d4"),
]

const AWNING_COLORS := [
	Color("#0ea5e9"),
	Color("#14b8a6"),
	Color("#f43f5e"),
	Color("#6366f1"),
]

const SUNSET_SHADOW_SOFT := Color(54.0 / 255.0, 22.0 / 255.0, 62.0 / 255.0, 0.16)
const SUNSET_SHADOW_DEEP := Color(38.0 / 255.0, 16.0 / 255.0, 48.0 / 255.0, 0.28)

var camera_pos: Vector2 = Vector2.ZERO
var camera_zoom: float = 1.0
var cars: Array = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


static func tile_hash(x: int, y: int, salt: int = 0) -> int:
	var h: int = MapGen.Mulberry32._s32((x + 11) * 374761393 + (y + 17) * 668265263 + (salt + 1) * 2147483647)
	h = MapGen.Mulberry32._imul(h ^ (MapGen.Mulberry32._u32(h) >> 13), 1274126177)
	return MapGen.Mulberry32._u32(h ^ (MapGen.Mulberry32._u32(h) >> 16))


func fit_to_city(city: Dictionary, view_size: Vector2) -> void:
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	var world_w: float = float(city.width) * BASE_TILE
	var world_h: float = float(city.height) * BASE_TILE
	var padding: float = 48.0
	var zoom_x: float = (view_size.x - padding * 2.0) / world_w
	var zoom_y: float = (view_size.y - padding * 2.0) / world_h
	camera_zoom = clampf(minf(zoom_x, zoom_y), 0.55, 1.5)
	camera_pos = Vector2(
		(view_size.x - world_w * camera_zoom) * 0.5,
		(view_size.y - world_h * camera_zoom) * 0.5
	)


func screen_to_tile(screen_pos: Vector2) -> Vector2i:
	var world: Vector2 = (screen_pos - camera_pos) / camera_zoom
	return Vector2i(int(floor(world.x / BASE_TILE)), int(floor(world.y / BASE_TILE)))


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var old_zoom: float = camera_zoom
	var new_zoom: float = clampf(old_zoom * factor, 0.45, 2.4)
	var ratio: float = new_zoom / old_zoom
	camera_pos = screen_pos - (screen_pos - camera_pos) * ratio
	camera_zoom = new_zoom


func pan_by(delta: Vector2) -> void:
	camera_pos += delta


func _get_road_neighbors(city: Dictionary, x: int, y: int) -> Array:
	var out: Array = []
	for d in CityState.DIRS:
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if CityState.is_road_like(nb):
			out.append(nb)
	return out


func sync_cars(city: Dictionary, dt: float, paused: bool) -> void:
	var roads: Array = []
	var w: int = int(city.width)
	var h: int = int(city.height)
	for y in range(h):
		for x in range(w):
			var t: Dictionary = city.grid[y][x]
			if CityState.is_road_like(t):
				roads.append(t)

	if roads.is_empty():
		cars.clear()
		return

	var pop: int = int(city.metrics.population)
	var desired_cars: int = mini(65, maxi(2, int(round(float(pop) / 7.0)) + int(floor(float(roads.size()) / 4.0))))

	while cars.size() < desired_cars:
		var road: Dictionary = roads[_rng.randi_range(0, roads.size() - 1)]
		var neighbors := _get_road_neighbors(city, int(road.x), int(road.y))
		var target: Dictionary = neighbors[_rng.randi_range(0, neighbors.size() - 1)] if not neighbors.is_empty() else road
		cars.append({
			"x": int(road.x),
			"y": int(road.y),
			"tx": int(target.x),
			"ty": int(target.y),
			"progress": _rng.randf(),
			"color": CAR_PALETTE[_rng.randi_range(0, CAR_PALETTE.size() - 1)],
			"speed": 0.9 + _rng.randf() * 0.6,
		})

	if cars.size() > desired_cars:
		cars.resize(desired_cars)

	if paused:
		return

	for car in cars:
		var tile: Variant = CityState.get_tile(city, int(car.x), int(car.y))
		if not CityState.is_road_like(tile):
			var r: Dictionary = roads[_rng.randi_range(0, roads.size() - 1)]
			car.x = int(r.x)
			car.y = int(r.y)
			car.tx = int(r.x)
			car.ty = int(r.y)
			car.progress = 0.0
			continue

		var ratio: float = float(tile.traffic) / float(Constants.ROAD_CAPACITY)
		var slowdown: float = 0.35 if ratio > 0.9 else (0.65 if ratio > 0.55 else 1.0)
		car.progress = float(car.progress) + dt * float(car.speed) * slowdown * 1.45

		if float(car.progress) >= 1.0:
			var prev_x: int = int(car.x)
			var prev_y: int = int(car.y)
			car.x = int(car.tx)
			car.y = int(car.ty)
			car.progress = 0.0

			var neighbors := _get_road_neighbors(city, int(car.x), int(car.y))
			if neighbors.is_empty():
				car.tx = int(car.x)
				car.ty = int(car.y)
			else:
				var forward: Array = []
				for n in neighbors:
					if int(n.x) != prev_x or int(n.y) != prev_y:
						forward.append(n)
				var pool: Array = forward if not forward.is_empty() else neighbors
				var next_tile: Dictionary = pool[_rng.randi_range(0, pool.size() - 1)]
				car.tx = int(next_tile.x)
				car.ty = int(next_tile.y)


func draw_city(canvas: CanvasItem, view_size: Vector2, city: Dictionary, state: Dictionary, time_sec: float) -> void:
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Warm golden-hour sunset backdrop framing the diorama
	_draw_linear_gradient_rect(
		canvas,
		Rect2(0.0, 0.0, view_size.x, view_size.y),
		Color("#f8d3a4"),
		Color("#eeb698"),
		Color("#d69796")
	)

	# Warm solar glow from upper-left
	var halo_center := Vector2(view_size.x * 0.14, view_size.y * 0.08)
	var halo_radius: float = maxf(view_size.x, view_size.y) * 0.68
	_draw_radial_halo_3stop(
		canvas,
		halo_center,
		12.0,
		halo_radius,
		0.42,
		Color(1.0, 232.0 / 255.0, 152.0 / 255.0, 0.62),
		Color(1.0, 192.0 / 255.0, 118.0 / 255.0, 0.24),
		Color(1.0, 160.0 / 255.0, 118.0 / 255.0, 0.0)
	)

	# Apply camera transform for world space
	canvas.draw_set_transform(camera_pos, 0.0, Vector2(camera_zoom, camera_zoom))

	var w: int = int(city.width)
	var h: int = int(city.height)
	var world_w: float = float(w) * BASE_TILE
	var world_h: float = float(h) * BASE_TILE

	# Layered volumetric diorama drop shadow
	canvas.draw_rect(Rect2(11.0, 14.0, world_w, world_h), Color(72.0 / 255.0, 28.0 / 255.0, 56.0 / 255.0, 0.16))
	canvas.draw_rect(Rect2(5.0, 7.0, world_w, world_h), Color(46.0 / 255.0, 18.0 / 255.0, 44.0 / 255.0, 0.24))

	# 1. Base terrain & soft surveyor grid
	for y in range(h):
		for x in range(w):
			var tile: Dictionary = city.grid[y][x]
			var px: float = float(x) * BASE_TILE
			var py: float = float(y) * BASE_TILE

			if tile.terrain == Constants.TERRAIN.WATER:
				_draw_water_tile(canvas, city, tile, px, py, time_sec)
			else:
				_draw_grass_tile(canvas, tile, px, py)

			if tile.terrain != Constants.TERRAIN.WATER:
				canvas.draw_rect(
					Rect2(px, py, BASE_TILE, BASE_TILE),
					Color(18.0 / 255.0, 66.0 / 255.0, 28.0 / 255.0, 0.055),
					false,
					1.0
				)

			if tile.terrain == Constants.TERRAIN.FOREST and tile.type == Constants.TILE_TYPE.EMPTY:
				_draw_forest(canvas, px, py, int(tile.variant), x, y)

	# 2. Roads & Bridges
	for y in range(h):
		for x in range(w):
			var tile: Dictionary = city.grid[y][x]
			if CityState.is_road_like(tile):
				_draw_road(canvas, city, tile)

	# 3. Moving vehicles with warm sunset headlight cones
	for car in cars:
		var prog: float = float(car.progress)
		var cx: float = (float(car.x) + float(car.tx - car.x) * prog + 0.5) * BASE_TILE
		var cy: float = (float(car.y) + float(car.ty - car.y) * prog + 0.5) * BASE_TILE
		var dx: int = int(car.tx) - int(car.x)
		var dy: int = int(car.ty) - int(car.y)
		var ox: float = float(-dy) * 3.8 if dy != 0 else 0.0
		var oy: float = float(dx) * 3.8 if dx != 0 else 0.0
		var vpos := Vector2(cx + ox, cy + oy)
		var angle: float = 0.0 if (dx == 0 and dy == 0) else atan2(float(dy), float(dx))

		_draw_rotated_ellipse(canvas, vpos, angle, Vector2(5.0, 0.0), 3.6, 2.0, Color(1.0, 236.0 / 255.0, 150.0 / 255.0, 0.42))
		_draw_rotated_rect(canvas, vpos, angle, Rect2(-3.0, -1.2, 7.0, 4.5), Color(34.0 / 255.0, 16.0 / 255.0, 44.0 / 255.0, 0.34))
		_draw_rotated_rect(canvas, vpos, angle, Rect2(-3.6, -2.2, 7.2, 4.4), car.color)
		_draw_rotated_rect(canvas, vpos, angle, Rect2(0.4, -1.6, 1.8, 3.2), Color(15.0 / 255.0, 23.0 / 255.0, 42.0 / 255.0, 0.58))
		_draw_rotated_rect(canvas, vpos, angle, Rect2(-2.4, -1.5, 2.3, 1.4), Color(1.0, 1.0, 1.0, 0.48))

	# 4. Buildings & Parks
	for y in range(h):
		for x in range(w):
			var tile: Dictionary = city.grid[y][x]
			if tile.type == Constants.TILE_TYPE.EMPTY or CityState.is_road_like(tile):
				continue
			var px: float = float(x) * BASE_TILE
			var py: float = float(y) * BASE_TILE

			if tile.type == Constants.TILE_TYPE.PARK:
				_draw_park(canvas, px, py, time_sec, tile)
			elif tile.type == Constants.TILE_TYPE.POWER:
				_draw_power(canvas, px, py, time_sec, tile)
			elif tile.type == Constants.TILE_TYPE.CLINIC:
				_draw_clinic(canvas, px, py, tile)
			elif tile.type == Constants.TILE_TYPE.RESIDENTIAL:
				_draw_residential(canvas, px, py, tile, time_sec)
			elif tile.type == Constants.TILE_TYPE.COMMERCIAL:
				_draw_commercial(canvas, px, py, tile, time_sec)
			elif tile.type == Constants.TILE_TYPE.INDUSTRIAL:
				_draw_industrial(canvas, px, py, tile, time_sec)

	# 4b. Warm golden-hour sunset lighting wash
	_draw_linear_gradient_rect(
		canvas,
		Rect2(0.0, 0.0, world_w, world_h),
		Color(1.0, 206.0 / 255.0, 110.0 / 255.0, 0.19),
		Color(1.0, 168.0 / 255.0, 96.0 / 255.0, 0.06),
		Color(116.0 / 255.0, 44.0 / 255.0, 96.0 / 255.0, 0.12)
	)

	_draw_radial_halo_2stop(
		canvas,
		Vector2.ZERO,
		10.0,
		world_w * 0.52,
		Color(1.0, 232.0 / 255.0, 148.0 / 255.0, 0.18),
		Color(1.0, 200.0 / 255.0, 120.0 / 255.0, 0.0),
		world_w,
		world_h
	)

	# Subtle smog hint on heavily polluted tiles
	if state.get("overlay", Constants.OVERLAYS.NONE) == Constants.OVERLAYS.NONE:
		for y in range(h):
			for x in range(w):
				var tile: Dictionary = city.grid[y][x]
				if float(tile.pollution) >= 9.0:
					var alpha: float = minf(0.26, (float(tile.pollution) - 8.0) / 44.0)
					canvas.draw_rect(
						Rect2(float(x) * BASE_TILE, float(y) * BASE_TILE, BASE_TILE, BASE_TILE),
						Color(118.0 / 255.0, 72.0 / 255.0, 36.0 / 255.0, alpha)
					)

	# 4c. Status badges
	for y in range(h):
		for x in range(w):
			var tile: Dictionary = city.grid[y][x]
			if tile.type == Constants.TILE_TYPE.EMPTY or CityState.is_road_like(tile):
				continue
			var px: float = float(x) * BASE_TILE
			var py: float = float(y) * BASE_TILE

			if (
				(tile.type == Constants.TILE_TYPE.RESIDENTIAL or tile.type == Constants.TILE_TYPE.COMMERCIAL or tile.type == Constants.TILE_TYPE.INDUSTRIAL)
				and not bool(tile.powered)
				and int(tile.level) > 0
			):
				_draw_status_badge(
					canvas,
					px + 9.5,
					py + 9.5,
					Color("#7f1d1d") if bool(tile.power_overload) else Color("#1e293b"),
					Color("#f87171") if bool(tile.power_overload) else Color("#fde047"),
					Color("#fecaca") if bool(tile.power_overload) else Color("#fde047"),
					"⚡"
				)

			if (tile.type == Constants.TILE_TYPE.POWER or tile.type == Constants.TILE_TYPE.CLINIC) and bool(tile.connected) and bool(tile.service_overloaded):
				_draw_status_badge(canvas, px + BASE_TILE - 9.5, py + 9.5, Color("#dc2626"), Color.WHITE, Color.WHITE, "!")

			if not bool(tile.connected):
				_draw_status_badge(canvas, px + BASE_TILE - 9.5, py + 9.5, Color("#f59e0b"), Color.WHITE, Color("#1e293b"), "!")

	# 6. Placement preview (drag tiles or hover tile + radius preview)
	var preview_tiles: Array = state.get("preview_tiles", [])
	var active_tool: String = str(state.get("tool", Constants.TOOLS.INSPECT))
	if not preview_tiles.is_empty():
		for pt in preview_tiles:
			var check := CityState.can_place_tool(city, pt.x, pt.y, active_tool)
			var px: float = float(pt.x) * BASE_TILE
			var py: float = float(pt.y) * BASE_TILE
			var fill_col := Color(16.0 / 255.0, 185.0 / 255.0, 129.0 / 255.0, 0.36) if bool(check.ok) else Color(239.0 / 255.0, 68.0 / 255.0, 68.0 / 255.0, 0.40)
			var stroke_col := Color("#059669") if bool(check.ok) else Color("#dc2626")
			canvas.draw_rect(Rect2(px + 1.0, py + 1.0, BASE_TILE - 2.0, BASE_TILE - 2.0), fill_col)
			canvas.draw_rect(Rect2(px + 1.0, py + 1.0, BASE_TILE - 2.0, BASE_TILE - 2.0), stroke_col, false, 2.0)
	else:
		var hover: Variant = state.get("hover_tile", null)
		if hover != null and hover is Vector2i and CityState.in_bounds(city, hover.x, hover.y):
			var px: float = float(hover.x) * BASE_TILE
			var py: float = float(hover.y) * BASE_TILE
			var check := CityState.can_place_tool(city, hover.x, hover.y, active_tool)
			var is_inspect := active_tool == Constants.TOOLS.INSPECT
			var stroke_col := Color("#2563eb") if is_inspect else (Color("#059669") if bool(check.ok) else Color("#dc2626"))
			canvas.draw_rect(Rect2(px + 1.5, py + 1.5, BASE_TILE - 3.0, BASE_TILE - 3.0), stroke_col, false, 2.2)

			var preview_r: float = -1.0
			var preview_stroke := Color.WHITE
			var preview_fill := Color.TRANSPARENT
			if active_tool == Constants.TOOLS.POWER:
				preview_r = float(Constants.TOOL_META[Constants.TOOLS.POWER].radius) + 0.3
				preview_stroke = Color(202.0 / 255.0, 138.0 / 255.0, 4.0 / 255.0, 0.9)
				preview_fill = Color(250.0 / 255.0, 204.0 / 255.0, 21.0 / 255.0, 0.14)
			elif active_tool == Constants.TOOLS.CLINIC:
				preview_r = float(Constants.TOOL_META[Constants.TOOLS.CLINIC].radius) + 0.3
				preview_stroke = Color(2.0 / 255.0, 132.0 / 255.0, 199.0 / 255.0, 0.9)
				preview_fill = Color(56.0 / 255.0, 189.0 / 255.0, 248.0 / 255.0, 0.14)
			elif active_tool == Constants.TOOLS.PARK:
				preview_r = 3.1
				preview_stroke = Color(236.0 / 255.0, 72.0 / 255.0, 153.0 / 255.0, 0.85)
				preview_fill = Color(244.0 / 255.0, 114.0 / 255.0, 182.0 / 255.0, 0.12)
			elif active_tool == Constants.TOOLS.INDUSTRIAL:
				preview_r = 3.1
				preview_stroke = Color(180.0 / 255.0, 83.0 / 255.0, 9.0 / 255.0, 0.8)
				preview_fill = Color(217.0 / 255.0, 119.0 / 255.0, 6.0 / 255.0, 0.12)

			if preview_r > 0.0:
				var center := Vector2((float(hover.x) + 0.5) * BASE_TILE, (float(hover.y) + 0.5) * BASE_TILE)
				canvas.draw_circle(center, preview_r * BASE_TILE, preview_fill)
				_draw_dashed_circle(canvas, center, preview_r * BASE_TILE, preview_stroke, 1.8, 5.0, 4.0)

	# 7. Selected tile highlight
	var selected: Variant = state.get("selected_tile", null)
	if selected != null and selected is Vector2i and CityState.in_bounds(city, selected.x, selected.y):
		var px: float = float(selected.x) * BASE_TILE
		var py: float = float(selected.y) * BASE_TILE
		canvas.draw_rect(Rect2(px + 2.0, py + 2.0, BASE_TILE - 4.0, BASE_TILE - 4.0), Color("#1e1b4b"), false, 2.6)
		canvas.draw_rect(Rect2(px + 4.0, py + 4.0, BASE_TILE - 8.0, BASE_TILE - 8.0), Color("#fef3c7"), false, 1.3)

	# Warm sunlit outer map border
	canvas.draw_rect(Rect2(-1.5, -1.5, world_w + 3.0, world_h + 3.0), Color(1.0, 244.0 / 255.0, 222.0 / 255.0, 0.76), false, 3.0)
	canvas.draw_rect(Rect2(0.0, 0.0, world_w, world_h), Color(66.0 / 255.0, 36.0 / 255.0, 52.0 / 255.0, 0.42), false, 1.5)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_grass_tile(canvas: CanvasItem, tile: Dictionary, px: float, py: float) -> void:
	var tx: int = int(tile.x)
	var ty: int = int(tile.y)
	var h: int = tile_hash(tx, ty, int(tile.variant))
	var wave: float = sin(float(tx) * 0.42 + float(ty) * 0.31) * 0.5 + cos(float(tx) * 0.23 - float(ty) * 0.47) * 0.5
	var base_idx: int = clampi(int(floor(((wave + 1.0) * 0.5) * 4.0)) + (h % 4), 0, GRASS_SHADES.size() - 1)
	canvas.draw_rect(Rect2(px, py, BASE_TILE + 0.6, BASE_TILE + 0.6), GRASS_SHADES[base_idx])

	if wave > 0.18:
		canvas.draw_rect(
			Rect2(px, py, BASE_TILE + 0.6, BASE_TILE + 0.6),
			Color(176.0 / 255.0, 240.0 / 255.0, 96.0 / 255.0, (wave - 0.18) * 0.22)
		)
	elif wave < -0.22:
		canvas.draw_rect(
			Rect2(px, py, BASE_TILE + 0.6, BASE_TILE + 0.6),
			Color(24.0 / 255.0, 108.0 / 255.0, 46.0 / 255.0, (-wave - 0.22) * 0.16)
		)

	if tile.type == Constants.TILE_TYPE.EMPTY and tile.terrain == Constants.TERRAIN.GRASS:
		var tuft_count: int = 2 + (h % 2)
		var blade_col := Color(26.0 / 255.0, 98.0 / 255.0, 38.0 / 255.0, 0.34)
		for i in range(tuft_count):
			var th: int = tile_hash(tx, ty, 10 + i)
			var gx: float = px + 6.0 + float(th % 32)
			var gy: float = py + 10.0 + float((th >> 6) % 28)
			canvas.draw_line(Vector2(gx, gy), Vector2(gx - 2.0, gy - 3.6), blade_col, 1.1)
			canvas.draw_line(Vector2(gx, gy), Vector2(gx + 1.9, gy - 3.3), blade_col, 1.1)

		if (h >> 9) % 3 == 0:
			var fc: Color = FLOWER_COLORS[(h >> 12) % FLOWER_COLORS.size()]
			var fx: float = px + 9.0 + float((h >> 14) % 26)
			var fy: float = py + 9.0 + float((h >> 19) % 26)
			canvas.draw_circle(Vector2(fx, fy), 1.55, fc)
			canvas.draw_circle(Vector2(fx + 4.4, fy + 2.4), 1.25, fc)


func _draw_water_tile(canvas: CanvasItem, city: Dictionary, tile: Dictionary, px: float, py: float, time_sec: float) -> void:
	var tx: int = int(tile.x)
	var ty: int = int(tile.y)
	var h: int = tile_hash(tx, ty, int(tile.variant))
	var nb_n: Variant = CityState.get_tile(city, tx, ty - 1)
	var nb_s: Variant = CityState.get_tile(city, tx, ty + 1)
	var nb_w: Variant = CityState.get_tile(city, tx - 1, ty)
	var nb_e: Variant = CityState.get_tile(city, tx + 1, ty)
	var n_land: bool = nb_n == null or nb_n.terrain != Constants.TERRAIN.WATER
	var s_land: bool = nb_s == null or nb_s.terrain != Constants.TERRAIN.WATER
	var w_land: bool = nb_w == null or nb_w.terrain != Constants.TERRAIN.WATER
	var e_land: bool = nb_e == null or nb_e.terrain != Constants.TERRAIN.WATER

	var is_shore := n_land or s_land or w_land or e_land
	canvas.draw_rect(
		Rect2(px, py, BASE_TILE + 0.8, BASE_TILE + 0.8),
		Color("#1ac8ca") if is_shore else WATER_SHADES[h % WATER_SHADES.size()]
	)

	var left_pad: float = 8.0 if w_land else 0.0
	var top_pad: float = 8.0 if n_land else 0.0
	var right_pad: float = 8.0 if e_land else 0.0
	var bot_pad: float = 8.0 if s_land else 0.0
	canvas.draw_rect(
		Rect2(px + left_pad, py + top_pad, BASE_TILE - left_pad - right_pad + 0.8, BASE_TILE - top_pad - bot_pad + 0.8),
		Color(10.0 / 255.0, 148.0 / 255.0, 178.0 / 255.0, 0.24)
	)

	var foam_pulse: float = 0.5 + 0.5 * sin(time_sec * 2.2 + float(tx) * 0.8 + float(ty) * 0.7)
	var sand_col := Color("#ebd09a")
	var shallow_col := Color(94.0 / 255.0, 245.0 / 255.0, 240.0 / 255.0, 0.34)
	var foam_col := Color(228.0 / 255.0, 1.0, 253.0 / 255.0, 0.42 + foam_pulse * 0.22)

	if n_land:
		canvas.draw_rect(Rect2(px, py, BASE_TILE + 0.8, 3.0), sand_col)
		canvas.draw_rect(Rect2(px, py + 3.0, BASE_TILE + 0.8, 2.0), foam_col)
		canvas.draw_rect(Rect2(px, py + 5.0, BASE_TILE + 0.8, 3.5), shallow_col)
	if s_land:
		canvas.draw_rect(Rect2(px, py + BASE_TILE - 3.0, BASE_TILE + 0.8, 3.0), sand_col)
		canvas.draw_rect(Rect2(px, py + BASE_TILE - 5.0, BASE_TILE + 0.8, 2.0), foam_col)
		canvas.draw_rect(Rect2(px, py + BASE_TILE - 8.5, BASE_TILE + 0.8, 3.5), shallow_col)
	if w_land:
		canvas.draw_rect(Rect2(px, py, 3.0, BASE_TILE + 0.8), sand_col)
		canvas.draw_rect(Rect2(px + 3.0, py, 2.0, BASE_TILE + 0.8), foam_col)
		canvas.draw_rect(Rect2(px + 5.0, py, 3.5, BASE_TILE + 0.8), shallow_col)
	if e_land:
		canvas.draw_rect(Rect2(px + BASE_TILE - 3.0, py, 3.0, BASE_TILE + 0.8), sand_col)
		canvas.draw_rect(Rect2(px + BASE_TILE - 5.0, py, 2.0, BASE_TILE + 0.8), foam_col)
		canvas.draw_rect(Rect2(px + BASE_TILE - 8.5, py, 3.5, BASE_TILE + 0.8), shallow_col)

	var wave1: float = sin(time_sec * 1.9 + float(tx) * 0.85 + float(ty) * 0.95) * 3.2
	var wave2: float = cos(time_sec * 1.5 + float(tx) * 1.1 - float(ty) * 0.7) * 2.8
	var wave_col := Color(198.0 / 255.0, 1.0, 252.0 / 255.0, 0.56)
	_draw_quad_bezier(
		canvas,
		Vector2(px + 8.0 + wave1, py + 13.5),
		Vector2(px + 15.0 + wave1, py + 11.4),
		Vector2(px + 22.0 + wave1, py + 13.5),
		wave_col,
		1.6
	)
	_draw_quad_bezier(
		canvas,
		Vector2(px + 17.0 - wave2, py + 30.5),
		Vector2(px + 25.0 - wave2, py + 28.6),
		Vector2(px + 33.0 - wave2, py + 30.5),
		wave_col,
		1.6
	)

	var glint: float = pow(0.5 + 0.5 * sin(time_sec * 2.7 + float(tx) * 1.9 + float(ty) * 1.3), 2.4)
	if glint > 0.2:
		var gx: float = px + 11.0 + float(h % 22)
		var gy: float = py + 11.0 + float((h >> 4) % 22)
		_draw_ellipse(
			canvas,
			Vector2(gx, gy),
			3.8 * glint + 1.2,
			1.3,
			0.0,
			Color(1.0, 238.0 / 255.0, 168.0 / 255.0, glint * 0.88)
		)
		canvas.draw_circle(Vector2(gx, gy), 1.2, Color(1.0, 1.0, 1.0, glint * 0.85))


func _draw_forest(canvas: CanvasItem, px: float, py: float, variant: int, x: int, y: int) -> void:
	var spots := [
		Vector3(12.0, 14.0, 7.6),
		Vector3(30.0, 13.0, 8.4),
		Vector3(21.0, 28.0, 9.0),
		Vector3(33.0, 31.0, 7.0),
	]
	for i in range(3):
		var s: Vector3 = spots[(i + variant) % spots.size()]
		var cx: float = px + s.x
		var cy: float = py + s.y
		var r: float = s.z

		_draw_ellipse(canvas, Vector2(cx + 3.6, cy + 4.2), r, r * 0.82, 0.35, SUNSET_SHADOW_DEEP)
		canvas.draw_rect(Rect2(cx - 1.3, cy + r * 0.45, 2.6, 3.6), Color("#6b4226"))
		canvas.draw_circle(Vector2(cx, cy), r, Color("#1c8444") if i % 2 == 0 else Color("#239149"))
		canvas.draw_circle(Vector2(cx - 1.2, cy - 1.4), r * 0.78, Color("#36bc57") if i % 2 == 0 else Color("#45c85e"))
		canvas.draw_circle(Vector2(cx - r * 0.3, cy - r * 0.32), r * 0.38, Color(190.0 / 255.0, 248.0 / 255.0, 118.0 / 255.0, 0.78))

	if tile_hash(x, y, 77) % 5 == 0:
		canvas.draw_circle(Vector2(px + 22.0, py + 25.0), 1.5, Color("#f9a8d4"))
		canvas.draw_circle(Vector2(px + 25.0, py + 27.0), 1.2, Color("#f9a8d4"))


func _draw_road(canvas: CanvasItem, city: Dictionary, tile: Dictionary) -> void:
	var tx: int = int(tile.x)
	var ty: int = int(tile.y)
	var px: float = float(tx) * BASE_TILE
	var py: float = float(ty) * BASE_TILE
	var cx: float = px + BASE_TILE * 0.5
	var cy: float = py + BASE_TILE * 0.5

	var n: bool = CityState.is_road_like(CityState.get_tile(city, tx, ty - 1))
	var e: bool = CityState.is_road_like(CityState.get_tile(city, tx + 1, ty))
	var s: bool = CityState.is_road_like(CityState.get_tile(city, tx, ty + 1))
	var w: bool = CityState.is_road_like(CityState.get_tile(city, tx - 1, ty))

	var is_bridge: bool = tile.type == Constants.TILE_TYPE.BRIDGE
	var road_w: float = 24.0
	var curb_w: float = 28.0
	var half: float = road_w * 0.5
	var curb_half: float = curb_w * 0.5

	if is_bridge:
		canvas.draw_rect(Rect2(px + 6.0, py + 8.0, BASE_TILE - 6.0, BASE_TILE - 6.0), Color(12.0 / 255.0, 46.0 / 255.0, 68.0 / 255.0, 0.36))
		canvas.draw_rect(Rect2(px + 2.0, py + 3.0, BASE_TILE - 4.0, BASE_TILE - 6.0), Color("#d6b489"))
		canvas.draw_rect(Rect2(px + 3.0, py + 4.0, BASE_TILE - 6.0, 3.0), Color("#f2dab8"))
	else:
		var curb_col := Color("#e7dbc6")
		canvas.draw_rect(Rect2(cx - curb_half, cy - curb_half, curb_w, curb_w), curb_col)
		if n:
			canvas.draw_rect(Rect2(cx - curb_half, py, curb_w, BASE_TILE * 0.5), curb_col)
		if s:
			canvas.draw_rect(Rect2(cx - curb_half, cy, curb_w, BASE_TILE * 0.5), curb_col)
		if w:
			canvas.draw_rect(Rect2(px, cy - curb_half, BASE_TILE * 0.5, curb_w), curb_col)
		if e:
			canvas.draw_rect(Rect2(cx, cy - curb_half, BASE_TILE * 0.5, curb_w), curb_col)

	var asphalt := Color("#4c5368") if is_bridge else Color("#3d4456")
	canvas.draw_rect(Rect2(cx - half, cy - half, road_w, road_w), asphalt)
	if n:
		canvas.draw_rect(Rect2(cx - half, py, road_w, BASE_TILE * 0.5), asphalt)
	if s:
		canvas.draw_rect(Rect2(cx - half, cy, road_w, BASE_TILE * 0.5), asphalt)
	if w:
		canvas.draw_rect(Rect2(px, cy - half, BASE_TILE * 0.5, road_w), asphalt)
	if e:
		canvas.draw_rect(Rect2(cx, cy - half, BASE_TILE * 0.5, road_w), asphalt)

	if is_bridge:
		var rail_col := Color("#fff5e2")
		if not n:
			canvas.draw_line(Vector2(px + 3.0, cy - half - 1.0), Vector2(px + BASE_TILE - 3.0, cy - half - 1.0), rail_col, 2.2)
		if not s:
			canvas.draw_line(Vector2(px + 3.0, cy + half + 1.0), Vector2(px + BASE_TILE - 3.0, cy + half + 1.0), rail_col, 2.2)
		if not w and (n or s):
			canvas.draw_line(Vector2(cx - half - 1.0, py + 3.0), Vector2(cx - half - 1.0, py + BASE_TILE - 3.0), rail_col, 2.2)
		if not e and (n or s):
			canvas.draw_line(Vector2(cx + half + 1.0, py + 3.0), Vector2(cx + half + 1.0, py + BASE_TILE - 3.0), rail_col, 2.2)

	var line_col := Color(254.0 / 255.0, 226.0 / 255.0, 126.0 / 255.0, 0.88)
	if n:
		_draw_dashed_line(canvas, Vector2(cx, py + 2.0), Vector2(cx, cy), line_col, 1.5, 4.0, 4.0)
	if s:
		_draw_dashed_line(canvas, Vector2(cx, cy), Vector2(cx, py + BASE_TILE - 2.0), line_col, 1.5, 4.0, 4.0)
	if w:
		_draw_dashed_line(canvas, Vector2(px + 2.0, cy), Vector2(cx, cy), line_col, 1.5, 4.0, 4.0)
	if e:
		_draw_dashed_line(canvas, Vector2(cx, cy), Vector2(px + BASE_TILE - 2.0, cy), line_col, 1.5, 4.0, 4.0)
	if not n and not s and not w and not e:
		_draw_dashed_line(canvas, Vector2(cx - 5.0, cy), Vector2(cx + 5.0, cy), line_col, 1.5, 4.0, 4.0)


func _draw_park(canvas: CanvasItem, px: float, py: float, time_sec: float, tile: Dictionary) -> void:
	canvas.draw_rect(Rect2(px + 2.5, py + 2.5, BASE_TILE - 5.0, BASE_TILE - 5.0), Color("#47c455"))
	canvas.draw_rect(Rect2(px + 3.0, py + 3.0, BASE_TILE - 6.0, BASE_TILE - 6.0), Color(1.0, 245.0 / 255.0, 200.0 / 255.0, 0.35), false, 1.0)

	# Sandstone cross paths
	var path_col := Color("#f3e5cc")
	canvas.draw_rect(Rect2(px + BASE_TILE * 0.5 - 2.6, py + 4.0, 5.2, BASE_TILE - 8.0), path_col)
	canvas.draw_rect(Rect2(px + 4.0, py + BASE_TILE * 0.5 - 2.6, BASE_TILE - 8.0, 5.2), path_col)

	var cx: float = px + BASE_TILE * 0.5
	var cy: float = py + BASE_TILE * 0.5
	canvas.draw_circle(Vector2(cx + 2.0, cy + 2.4), 8.2, SUNSET_SHADOW_SOFT)
	canvas.draw_circle(Vector2(cx, cy), 8.2, Color("#f6ebd7"))
	canvas.draw_arc(Vector2(cx, cy), 8.2, 0.0, TAU, 24, Color("#d6c3a5"), 1.0, true)

	_draw_radial_circle_3stop(
		canvas,
		Vector2(cx, cy),
		Vector2(cx - 1.5, cy - 1.5),
		5.8,
		Color("#67e8f9"),
		Color("#06b6d4"),
		Color("#0e7490")
	)

	var ripple: float = fmod(time_sec * 1.4 + float(int(tile.x) + int(tile.y)) * 0.3, 1.0)
	canvas.draw_arc(Vector2(cx, cy), 1.5 + ripple * 3.8, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, (1.0 - ripple) * 0.72), 1.1, true)
	canvas.draw_circle(Vector2(cx - 0.6, cy - 0.6), 1.6, Color.WHITE)

	# Four lush pink cherry-blossom / blooming trees in corners
	var corners := [
		Vector3(10.5, 10.5, 5.5),
		Vector3(33.5, 10.5, 5.7),
		Vector3(10.5, 33.5, 5.6),
		Vector3(33.5, 33.5, 5.4),
	]
	for i in range(corners.size()):
		var c: Vector3 = corners[i]
		var tx: float = px + c.x
		var ty: float = py + c.y
		var r: float = c.z
		_draw_ellipse(canvas, Vector2(tx + 2.8, ty + 3.2), r * 0.96, r * 0.82, 0.35, SUNSET_SHADOW_DEEP)
		canvas.draw_circle(Vector2(tx, ty), r, Color("#db2777") if i % 2 == 0 else Color("#ec4899"))
		canvas.draw_circle(Vector2(tx - 1.2, ty - 1.0), r * 0.76, Color("#f472b6"))
		canvas.draw_circle(Vector2(tx + 1.4, ty - 0.5), r * 0.62, Color("#f472b6"))
		canvas.draw_circle(Vector2(tx - 1.5, ty - 1.8), r * 0.46, Color("#fbcfe8"))
		canvas.draw_circle(Vector2(tx - 2.1, ty - 2.3), r * 0.22, Color(1.0, 245.0 / 255.0, 250.0 / 255.0, 0.88))

	# Gentle drifting sakura petals
	var drift: float = fmod(time_sec * 0.55 + float(tile.x) * 0.4 + float(tile.y) * 0.7, 1.0)
	var petal_col := Color(252.0 / 255.0, 207.0 / 255.0, 232.0 / 255.0, 0.88)
	_draw_ellipse(canvas, Vector2(px + 12.0 + drift * 18.0, py + 14.0 + sin(time_sec * 2.0 + float(tile.x)) * 3.0), 1.5, 0.9, drift * 4.0, petal_col)
	_draw_ellipse(canvas, Vector2(px + 30.0 - drift * 14.0, py + 29.0 + cos(time_sec * 1.8 + float(tile.y)) * 3.0), 1.4, 0.85, -drift * 3.0, petal_col)


func _draw_glowing_window(canvas: CanvasItem, x: float, y: float, w: float, h: float, powered: bool, pulse: float = 1.0) -> void:
	if powered:
		canvas.draw_rect(Rect2(x - 1.4, y - 1.4, w + 2.8, h + 2.8), Color(1.0, 184.0 / 255.0, 48.0 / 255.0, 0.45 * pulse))
		canvas.draw_rect(Rect2(x - 0.3, y - 0.3, w + 0.6, h + 0.6), Color("#f59e0b"))
		canvas.draw_rect(Rect2(x, y, w, h), Color("#fde047"))
		canvas.draw_rect(Rect2(x + 0.4, y + 0.4, maxf(1.0, w * 0.55), maxf(1.0, h * 0.55)), Color("#fffbeb"))
	else:
		canvas.draw_rect(Rect2(x, y, w, h), Color("#334155"))
		canvas.draw_rect(Rect2(x + 0.3, y + 0.3, maxf(1.0, w * 0.45), maxf(1.0, h * 0.45)), Color("#475569"))


func _draw_residential(canvas: CanvasItem, px: float, py: float, tile: Dictionary, time_sec: float) -> void:
	var level: int = int(tile.level)
	var tx: int = int(tile.x)
	var ty: int = int(tile.y)
	var powered: bool = bool(tile.powered)

	canvas.draw_rect(Rect2(px + 2.5, py + 2.5, BASE_TILE - 5.0, BASE_TILE - 5.0), Color("#56c754"))

	if level == 0:
		_draw_dashed_rect(canvas, Rect2(px + 6.0, py + 6.0, BASE_TILE - 12.0, BASE_TILE - 12.0), Color("#15803d"), 1.6, 3.0, 3.0)
		_draw_centered_text(canvas, Vector2(px + BASE_TILE * 0.5, py + BASE_TILE * 0.5 + 0.5), "R", 11, Color("#14532d"))
		return

	var pulse: float = 0.9 + 0.1 * sin(time_sec * 2.2 + float(tx) * 1.1 + float(ty) * 0.7)
	var h0: int = tile_hash(tx, ty, int(tile.variant))
	var roof1: Dictionary = ROOF_PALETTE[h0 % ROOF_PALETTE.size()]
	var roof2: Dictionary = ROOF_PALETTE[(h0 + 1 + (h0 % 2)) % ROOF_PALETTE.size()]
	var roof3: Dictionary = ROOF_PALETTE[(h0 + 2) % ROOF_PALETTE.size()]

	canvas.draw_rect(Rect2(px + 19.0, py + 31.0, 6.0, 8.0), Color(244.0 / 255.0, 232.0 / 255.0, 206.0 / 255.0, 0.78))
	canvas.draw_circle(Vector2(px + 8.5, py + 34.5), 3.3, Color("#269443"))

	if level == 1:
		_draw_house(canvas, px + 6.0, py + 7.0, 16.5, 16.0, roof1, powered, pulse)
		_draw_house(canvas, px + 21.5, py + 19.5, 16.5, 16.0, roof2, powered, pulse)
	elif level == 2:
		_draw_house(canvas, px + 5.0, py + 6.0, 16.5, 16.0, roof1, powered, pulse)
		_draw_house(canvas, px + 22.5, py + 6.0, 16.5, 16.0, roof2, powered, pulse)
		_draw_house(canvas, px + 9.5, py + 22.5, 25.0, 15.5, roof3, powered, pulse)
	else:
		# Lv 3 apartment residence with pitched hip roof, glowing windows & rooftop garden
		canvas.draw_rect(Rect2(px + 11.5, py + 12.5, 29.0, 28.0), SUNSET_SHADOW_SOFT)
		canvas.draw_rect(Rect2(px + 8.5, py + 9.5, 29.0, 28.0), SUNSET_SHADOW_DEEP)

		canvas.draw_rect(Rect2(px + 6.0, py + 11.0, 29.0, 25.0), Color("#fff6e6"))
		canvas.draw_rect(Rect2(px + 30.5, py + 11.0, 4.5, 25.0), Color("#e7d2b5"))

		canvas.draw_colored_polygon(
			PackedVector2Array([
				Vector2(px + 4.5, py + 16.0),
				Vector2(px + 10.0, py + 4.5),
				Vector2(px + 31.0, py + 4.5),
				Vector2(px + 36.5, py + 16.0),
			]),
			roof1.dark
		)

		canvas.draw_colored_polygon(
			PackedVector2Array([
				Vector2(px + 4.5, py + 16.0),
				Vector2(px + 10.0, py + 4.5),
				Vector2(px + 25.0, py + 4.5),
				Vector2(px + 23.0, py + 16.0),
			]),
			roof1.main
		)

		canvas.draw_rect(Rect2(px + 10.0, py + 4.5, 21.0, 1.8), roof1.ridge)
		canvas.draw_rect(Rect2(px + 6.5, py + 14.2, 28.0, 1.5), roof1.light)

		canvas.draw_rect(Rect2(px + 13.5, py + 7.5, 14.0, 5.2), Color("#4ade80"))
		canvas.draw_circle(Vector2(px + 17.0, py + 10.0), 2.0, Color("#f472b6"))
		canvas.draw_circle(Vector2(px + 24.0, py + 10.2), 1.8, Color("#f472b6"))

		for row in range(2):
			for col in range(4):
				_draw_glowing_window(canvas, px + 9.0 + float(col) * 5.6, py + 19.2 + float(row) * 7.2, 3.6, 3.8, powered, pulse)


func _draw_house(canvas: CanvasItem, x: float, y: float, w: float, h: float, roof: Dictionary, powered: bool, pulse: float) -> void:
	var roof_h: float = h * 0.52
	var wall_y: float = y + roof_h - 1.0
	var wall_h: float = h - roof_h + 1.0

	canvas.draw_rect(Rect2(x + 3.6, y + 4.2, w, h), SUNSET_SHADOW_SOFT)
	canvas.draw_rect(Rect2(x + 2.0, y + 2.4, w, h), SUNSET_SHADOW_DEEP)

	canvas.draw_rect(Rect2(x + 0.8, wall_y, w - 1.6, wall_h), Color("#fff7e8"))
	canvas.draw_rect(Rect2(x + w - 3.6, wall_y, 2.8, wall_h), Color("#e7d2b4"))

	var peak_inset: float = minf(4.2, w * 0.22)
	canvas.draw_colored_polygon(
		PackedVector2Array([
			Vector2(x - 1.2, wall_y + 0.8),
			Vector2(x + peak_inset, y),
			Vector2(x + w - peak_inset, y),
			Vector2(x + w + 1.2, wall_y + 0.8),
		]),
		roof.dark
	)

	canvas.draw_colored_polygon(
		PackedVector2Array([
			Vector2(x - 1.2, wall_y + 0.8),
			Vector2(x + peak_inset, y),
			Vector2(x + w * 0.64, y),
			Vector2(x + w * 0.56, wall_y + 0.8),
		]),
		roof.main
	)

	canvas.draw_rect(Rect2(x + peak_inset, y, w - peak_inset * 2.0, 1.5), roof.ridge)
	canvas.draw_rect(Rect2(x + 0.2, wall_y - 1.0, w - 0.4, 1.3), roof.light)

	# Chimney
	canvas.draw_rect(Rect2(x + w - peak_inset - 2.2, y - 0.6, 2.4, 3.4), Color("#7c2d12"))

	var win_y: float = wall_y + 2.1
	var win_h: float = maxf(3.2, wall_h * 0.48)
	if w >= 21.0:
		_draw_glowing_window(canvas, x + 3.2, win_y, 4.0, win_h, powered, pulse)
		_draw_glowing_window(canvas, x + 10.4, win_y, 4.0, win_h, powered, pulse)
		_draw_glowing_window(canvas, x + 17.6, win_y, 4.0, win_h, powered, pulse)
	else:
		_draw_glowing_window(canvas, x + 2.8, win_y, 3.8, win_h, powered, pulse)
		_draw_glowing_window(canvas, x + w - 7.8, win_y, 3.8, win_h, powered, pulse)


func _draw_commercial(canvas: CanvasItem, px: float, py: float, tile: Dictionary, time_sec: float) -> void:
	var level: int = int(tile.level)
	var tx: int = int(tile.x)
	var ty: int = int(tile.y)
	var powered: bool = bool(tile.powered)

	canvas.draw_rect(Rect2(px + 2.5, py + 2.5, BASE_TILE - 5.0, BASE_TILE - 5.0), Color("#d8e0e9"))

	if level == 0:
		_draw_dashed_rect(canvas, Rect2(px + 6.0, py + 6.0, BASE_TILE - 12.0, BASE_TILE - 12.0), Color("#0284c7"), 1.6, 3.0, 3.0)
		_draw_centered_text(canvas, Vector2(px + BASE_TILE * 0.5, py + BASE_TILE * 0.5 + 0.5), "C", 11, Color("#0369a1"))
		return

	var pulse: float = 0.92 + 0.08 * sin(time_sec * 2.0 + float(tx + ty))
	var awning: Color = AWNING_COLORS[tile_hash(tx, ty, 5) % AWNING_COLORS.size()]

	if level == 1:
		canvas.draw_rect(Rect2(px + 11.5, py + 12.5, 26.0, 24.0), SUNSET_SHADOW_SOFT)
		canvas.draw_rect(Rect2(px + 9.5, py + 10.5, 26.0, 24.0), SUNSET_SHADOW_DEEP)

		canvas.draw_rect(Rect2(px + 7.5, py + 8.0, 26.0, 25.0), Color("#fffbf2"))
		canvas.draw_rect(Rect2(px + 29.5, py + 8.0, 4.0, 25.0), Color("#dbe4ee"))

		canvas.draw_rect(Rect2(px + 7.5, py + 8.0, 26.0, 8.0), Color("#0284c7"))
		canvas.draw_rect(Rect2(px + 8.5, py + 9.0, 24.0, 2.5), Color("#38bdf8"))
		canvas.draw_rect(Rect2(px + 7.5, py + 16.0, 26.0, 4.2), awning)
		for i in range(4):
			canvas.draw_rect(Rect2(px + 9.5 + float(i) * 6.2, py + 16.0, 2.6, 4.2), Color(1.0, 1.0, 1.0, 0.68))

		_draw_glowing_window(canvas, px + 10.5, py + 23.0, 8.2, 6.8, powered, pulse)
		_draw_glowing_window(canvas, px + 21.5, py + 23.0, 8.2, 6.8, powered, pulse)
	elif level == 2:
		canvas.draw_rect(Rect2(px + 11.5, py + 11.5, 29.0, 28.0), SUNSET_SHADOW_SOFT)
		canvas.draw_rect(Rect2(px + 8.5, py + 9.0, 29.0, 28.0), SUNSET_SHADOW_DEEP)

		canvas.draw_rect(Rect2(px + 6.5, py + 6.5, 29.0, 29.0), Color("#0284c7"))
		canvas.draw_rect(Rect2(px + 8.5, py + 8.5, 25.0, 13.0), Color("#38bdf8"))
		canvas.draw_rect(Rect2(px + 9.5, py + 9.5, 11.0, 4.0), Color(1.0, 232.0 / 255.0, 166.0 / 255.0, 0.52))
		canvas.draw_rect(Rect2(px + 13.5, py + 12.0, 14.0, 7.0), Color("#0369a1"))

		for col in range(4):
			_draw_glowing_window(canvas, px + 9.5 + float(col) * 5.8, py + 23.5, 3.8, 3.4, powered, pulse)
			_draw_glowing_window(canvas, px + 9.5 + float(col) * 5.8, py + 29.2, 3.8, 3.4, powered, pulse)
	else:
		canvas.draw_rect(Rect2(px + 12.0, py + 12.0, 30.0, 30.0), SUNSET_SHADOW_SOFT)
		canvas.draw_rect(Rect2(px + 8.5, py + 8.5, 30.0, 30.0), SUNSET_SHADOW_DEEP)

		_draw_linear_gradient_rect(
			canvas,
			Rect2(px + 5.5, py + 5.5, 30.5, 31.0),
			Color("#38bdf8"),
			Color("#0284c7"),
			Color("#1e3a8a")
		)
		canvas.draw_rect(Rect2(px + 9.5, py + 8.5, 22.5, 11.0), Color("#bae6fd"))
		canvas.draw_rect(Rect2(px + 10.5, py + 9.5, 12.0, 4.0), Color(254.0 / 255.0, 240.0 / 255.0, 138.0 / 255.0, 0.6))
		canvas.draw_rect(Rect2(px + 14.5, py + 11.5, 12.5, 6.0), Color("#0369a1"))

		for row in range(2):
			for col in range(4):
				_draw_glowing_window(canvas, px + 9.0 + float(col) * 6.0, py + 22.5 + float(row) * 5.8, 4.0, 3.5, powered, pulse)


func _draw_industrial(canvas: CanvasItem, px: float, py: float, tile: Dictionary, time_sec: float) -> void:
	var level: int = int(tile.level)
	var tx: int = int(tile.x)
	var ty: int = int(tile.y)
	var powered: bool = bool(tile.powered)

	canvas.draw_rect(Rect2(px + 2.5, py + 2.5, BASE_TILE - 5.0, BASE_TILE - 5.0), Color("#b4ab9c"))

	if level == 0:
		_draw_dashed_rect(canvas, Rect2(px + 6.0, py + 6.0, BASE_TILE - 12.0, BASE_TILE - 12.0), Color("#c2410c"), 1.6, 3.0, 3.0)
		_draw_centered_text(canvas, Vector2(px + BASE_TILE * 0.5, py + BASE_TILE * 0.5 + 0.5), "I", 11, Color("#9a3412"))
		return

	var pulse: float = 0.9 + 0.1 * sin(time_sec * 2.5 + float(tx) * 0.9)

	canvas.draw_rect(Rect2(px + 11.0, py + 13.0, 28.0, 25.0), SUNSET_SHADOW_SOFT)
	canvas.draw_rect(Rect2(px + 8.5, py + 10.5, 28.0, 25.0), SUNSET_SHADOW_DEEP)

	canvas.draw_rect(Rect2(px + 6.5, py + 8.5, 28.5, 26.0), Color("#6b655e") if level >= 2 else Color("#8c857b"))

	canvas.draw_rect(Rect2(px + 8.0, py + 10.0, 11.5, 16.0), Color("#ea580c"))
	canvas.draw_rect(Rect2(px + 8.0, py + 10.0, 11.5, 3.5), Color("#fb923c"))

	if level >= 2:
		canvas.draw_rect(Rect2(px + 21.5, py + 10.0, 11.5, 16.0), Color("#c2410c"))
		canvas.draw_rect(Rect2(px + 21.5, py + 10.0, 11.5, 3.5), Color("#f97316"))
	else:
		canvas.draw_circle(Vector2(px + 27.5, py + 23.5), 4.5, Color("#cbd5e1"))
		canvas.draw_circle(Vector2(px + 26.5, py + 22.5), 2.0, Color("#f8fafc"))

	for col in range(3):
		_draw_glowing_window(canvas, px + 9.5 + float(col) * 7.5, py + 28.5, 4.8, 3.4, powered, pulse)

	var stack_x: float = px + 30.5
	var stack_y: float = py + 13.0
	canvas.draw_circle(Vector2(stack_x + 1.8, stack_y + 2.0), 4.2, SUNSET_SHADOW_DEEP)
	canvas.draw_circle(Vector2(stack_x, stack_y), 4.2, Color("#44403c"))
	canvas.draw_arc(Vector2(stack_x, stack_y), 4.2, 0.0, TAU, 16, Color("#ef4444"), 1.2, true)
	canvas.draw_circle(Vector2(stack_x, stack_y), 2.0, Color("#1c1917"))

	for i in range(2):
		var puff: float = fmod(time_sec * 0.65 + float(i) * 0.5 + float(tx + ty) * 0.13, 1.0)
		var alpha: float = (1.0 - puff) * (0.55 if level >= 3 else 0.44)
		var sx: float = stack_x + puff * 8.5
		var sy: float = stack_y - puff * 10.5
		var sr: float = 2.4 + puff * 4.2
		canvas.draw_circle(Vector2(sx, sy), sr, Color(148.0 / 255.0, 134.0 / 255.0, 126.0 / 255.0, alpha))
		canvas.draw_circle(Vector2(sx - sr * 0.25, sy - sr * 0.25), sr * 0.5, Color(1.0, 218.0 / 255.0, 178.0 / 255.0, alpha * 0.52))


func _draw_power(canvas: CanvasItem, px: float, py: float, time_sec: float, tile: Dictionary) -> void:
	var cx: float = px + BASE_TILE * 0.5
	var base_y: float = py + BASE_TILE - 7.0
	var hub_y: float = py + 14.0
	var speed: float = 2.0 if bool(tile.connected) else 0.25
	var a: float = time_sec * speed + float(int(tile.x) + int(tile.y)) * 0.7

	canvas.draw_rect(Rect2(px + 2.5, py + 2.5, BASE_TILE - 5.0, BASE_TILE - 5.0), Color("#5ad057"))

	canvas.draw_circle(Vector2(cx, base_y), 8.8, Color("#eef2f6"))
	canvas.draw_arc(Vector2(cx, base_y), 8.8, 0.0, TAU, 24, Color("#94a3b8"), 1.2, true)

	# Volumetric sunset shadow of tower & spinning rotor
	canvas.draw_line(Vector2(cx + 1.0, base_y + 1.0), Vector2(cx + 13.0, hub_y + 14.5), SUNSET_SHADOW_SOFT, 4.4)
	var shadow_rotor_col := Color(46.0 / 255.0, 20.0 / 255.0, 56.0 / 255.0, 0.14)
	for i in range(3):
		var ang: float = a + float(i) * TAU / 3.0
		canvas.draw_line(
			Vector2(cx + 13.0, hub_y + 14.5),
			Vector2(cx + 13.0 + cos(ang) * 10.0, hub_y + 14.5 + sin(ang) * 6.8),
			shadow_rotor_col,
			2.3
		)

	# Sleek tapered white wind turbine mast
	canvas.draw_colored_polygon(
		PackedVector2Array([
			Vector2(cx - 2.8, base_y),
			Vector2(cx + 2.8, base_y),
			Vector2(cx + 1.6, hub_y),
			Vector2(cx - 1.6, hub_y),
		]),
		Color("#cbd5e1")
	)
	canvas.draw_colored_polygon(
		PackedVector2Array([
			Vector2(cx - 2.8, base_y),
			Vector2(cx + 0.5, base_y),
			Vector2(cx + 0.3, hub_y),
			Vector2(cx - 1.6, hub_y),
		]),
		Color.WHITE
	)

	# 3-blade aerodynamic rotor
	var hub := Vector2(cx, hub_y)
	var blade_shadow_pts := [
		Vector2(0.0, -1.4),
		Vector2(4.0, -2.2),
		Vector2(9.0, -2.1),
		Vector2(16.4, -0.4),
		Vector2(16.4, 1.5),
		Vector2(8.0, 2.0),
		Vector2(0.0, 1.6),
	]
	var blade_pts := [
		Vector2(0.0, -1.7),
		Vector2(4.0, -2.4),
		Vector2(9.0, -2.1),
		Vector2(16.0, -0.5),
		Vector2(16.0, 0.8),
		Vector2(8.0, 1.5),
		Vector2(0.0, 1.3),
	]
	for i in range(3):
		var ang: float = a + float(i) * TAU / 3.0
		_draw_rotated_polygon(canvas, hub, ang, blade_shadow_pts, Color(30.0 / 255.0, 41.0 / 255.0, 59.0 / 255.0, 0.28))
		_draw_rotated_polygon(canvas, hub, ang, blade_pts, Color.WHITE)
		_draw_rotated_rect(canvas, hub, ang, Rect2(12.2, -0.9, 2.6, 1.6), Color("#38bdf8"))

	# Central rotor hub & status beacon
	canvas.draw_circle(hub, 4.1, Color("#e2e8f0"))
	canvas.draw_circle(hub, 2.7, Color("#ef4444") if bool(tile.service_overloaded) else Color("#facc15"))
	canvas.draw_circle(Vector2(cx - 0.8, hub_y - 0.8), 0.9, Color(1.0, 1.0, 1.0, 0.85))


func _draw_clinic(canvas: CanvasItem, px: float, py: float, tile: Dictionary) -> void:
	canvas.draw_rect(Rect2(px + 2.5, py + 2.5, BASE_TILE - 5.0, BASE_TILE - 5.0), Color("#ddf3ff"))
	canvas.draw_rect(Rect2(px + 3.0, py + 3.0, BASE_TILE - 6.0, BASE_TILE - 6.0), Color(14.0 / 255.0, 165.0 / 255.0, 233.0 / 255.0, 0.35), false, 1.0)

	canvas.draw_circle(Vector2(px + 7.5, py + 36.0), 2.8, Color("#34c759"))
	canvas.draw_circle(Vector2(px + 36.5, py + 36.0), 2.8, Color("#34c759"))

	canvas.draw_rect(Rect2(px + 11.0, py + 12.0, 29.0, 27.0), SUNSET_SHADOW_SOFT)
	canvas.draw_rect(Rect2(px + 8.5, py + 9.5, 29.0, 27.0), SUNSET_SHADOW_DEEP)

	canvas.draw_rect(Rect2(px + 6.5, py + 6.5, 29.0, 28.0), Color.WHITE)
	canvas.draw_rect(Rect2(px + 31.5, py + 6.5, 4.0, 28.0), Color("#dbeafe"))
	canvas.draw_rect(Rect2(px + 6.5, py + 27.5, 29.0, 7.0), Color("#f1f5f9"))

	canvas.draw_rect(Rect2(px + 6.5, py + 6.5, 29.0, 5.2), Color("#0284c7"))
	canvas.draw_rect(Rect2(px + 7.5, py + 7.3, 27.0, 2.2), Color("#38bdf8"))

	var lit: bool = bool(tile.connected)
	_draw_glowing_window(canvas, px + 9.5, py + 29.0, 4.4, 3.6, lit, 1.0)
	_draw_glowing_window(canvas, px + 28.0, py + 29.0, 4.4, 3.6, lit, 1.0)
	canvas.draw_rect(Rect2(px + 18.0, py + 29.2, 6.2, 5.3), Color("#38bdf8"))

	var cx: float = px + BASE_TILE * 0.5 - 1.0
	var cy: float = py + 19.5
	canvas.draw_circle(Vector2(cx + 0.8, cy + 1.0), 8.6, Color(15.0 / 255.0, 23.0 / 255.0, 42.0 / 255.0, 0.14))
	canvas.draw_circle(Vector2(cx, cy), 8.5, Color.WHITE)
	canvas.draw_arc(Vector2(cx, cy), 8.5, 0.0, TAU, 24, Color("#ef4444") if bool(tile.service_overloaded) else Color("#38bdf8"), 1.5, true)

	canvas.draw_rect(Rect2(cx - 2.3, cy - 5.4, 5.2, 11.4), Color("#b91c1c"))
	canvas.draw_rect(Rect2(cx - 5.4, cy - 2.3, 11.4, 5.2), Color("#b91c1c"))
	canvas.draw_rect(Rect2(cx - 2.6, cy - 5.8, 5.2, 11.2), Color("#ef4444"))
	canvas.draw_rect(Rect2(cx - 5.8, cy - 2.6, 11.2, 5.2), Color("#ef4444"))


func _draw_status_badge(canvas: CanvasItem, cx: float, cy: float, fill: Color, stroke: Color, text_fill: Color, symbol: String) -> void:
	canvas.draw_circle(Vector2(cx + 0.8, cy + 1.2), 7.2, Color(15.0 / 255.0, 23.0 / 255.0, 42.0 / 255.0, 0.38))
	canvas.draw_circle(Vector2(cx, cy), 6.8, fill)
	canvas.draw_arc(Vector2(cx, cy), 6.8, 0.0, TAU, 20, stroke, 1.6, true)
	_draw_centered_text(canvas, Vector2(cx, cy + 0.5), symbol, 10, text_fill)


# ---------------------------------------------------------------------------
# Low-level geometric & gradient helpers
# ---------------------------------------------------------------------------

func _draw_centered_text(canvas: CanvasItem, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var pos := Vector2(center.x - text_size.x * 0.5, center.y + (ascent - descent) * 0.5)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_ellipse(canvas: CanvasItem, center: Vector2, rx: float, ry: float, rot: float, color: Color, segments: int = 16) -> void:
	var pts := PackedVector2Array()
	for i in range(segments):
		var a: float = float(i) * TAU / float(segments)
		var lp := Vector2(cos(a) * rx, sin(a) * ry)
		pts.append(center + lp.rotated(rot))
	canvas.draw_colored_polygon(pts, color)


func _draw_rotated_rect(canvas: CanvasItem, origin: Vector2, angle: float, rect: Rect2, color: Color) -> void:
	var p0 := origin + rect.position.rotated(angle)
	var p1 := origin + Vector2(rect.position.x + rect.size.x, rect.position.y).rotated(angle)
	var p2 := origin + (rect.position + rect.size).rotated(angle)
	var p3 := origin + Vector2(rect.position.x, rect.position.y + rect.size.y).rotated(angle)
	canvas.draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), color)


func _draw_rotated_ellipse(canvas: CanvasItem, origin: Vector2, angle: float, local_center: Vector2, rx: float, ry: float, color: Color) -> void:
	_draw_ellipse(canvas, origin + local_center.rotated(angle), rx, ry, angle, color, 14)


func _draw_rotated_polygon(canvas: CanvasItem, origin: Vector2, angle: float, local_pts: Array, color: Color) -> void:
	var pts := PackedVector2Array()
	for lp in local_pts:
		pts.append(origin + (lp as Vector2).rotated(angle))
	canvas.draw_colored_polygon(pts, color)


func _draw_dashed_line(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	var delta: Vector2 = to - from
	var total: float = delta.length()
	if total <= 0.001:
		return
	var dir: Vector2 = delta / total
	var pos: float = 0.0
	while pos < total:
		var seg_end: float = minf(total, pos + dash_len)
		canvas.draw_line(from + dir * pos, from + dir * seg_end, color, width)
		pos += dash_len + gap_len


func _draw_dashed_rect(canvas: CanvasItem, rect: Rect2, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	var p0 := rect.position
	var p1 := Vector2(rect.position.x + rect.size.x, rect.position.y)
	var p2 := rect.position + rect.size
	var p3 := Vector2(rect.position.x, rect.position.y + rect.size.y)
	_draw_dashed_line(canvas, p0, p1, color, width, dash_len, gap_len)
	_draw_dashed_line(canvas, p1, p2, color, width, dash_len, gap_len)
	_draw_dashed_line(canvas, p2, p3, color, width, dash_len, gap_len)
	_draw_dashed_line(canvas, p3, p0, color, width, dash_len, gap_len)


func _draw_dashed_circle(canvas: CanvasItem, center: Vector2, radius: float, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	if radius <= 0.1:
		return
	var step_ang: float = (dash_len + gap_len) / radius
	var dash_ang: float = dash_len / radius
	var a: float = 0.0
	while a < TAU:
		var end_a: float = minf(TAU, a + dash_ang)
		canvas.draw_arc(center, radius, a, end_a, 4, color, width, true)
		a += step_ang


func _draw_quad_bezier(canvas: CanvasItem, p0: Vector2, p1: Vector2, p2: Vector2, color: Color, width: float, steps: int = 8) -> void:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var u: float = 1.0 - t
		pts.append(u * u * p0 + 2.0 * u * t * p1 + t * t * p2)
	canvas.draw_polyline(pts, color, width, true)


func _draw_linear_gradient_rect(canvas: CanvasItem, rect: Rect2, c_tl: Color, c_mid: Color, c_br: Color) -> void:
	var p0 := rect.position
	var p1 := Vector2(rect.position.x + rect.size.x, rect.position.y)
	var p2 := rect.position + rect.size
	var p3 := Vector2(rect.position.x, rect.position.y + rect.size.y)
	canvas.draw_polygon(
		PackedVector2Array([p0, p1, p2, p3]),
		PackedColorArray([c_tl, c_mid, c_br, c_mid])
	)


func _draw_radial_halo_3stop(
	canvas: CanvasItem,
	center: Vector2,
	r_inner: float,
	r_outer: float,
	mid_stop: float,
	c0: Color,
	c1: Color,
	c2: Color
) -> void:
	var r_mid: float = lerpf(r_inner, r_outer, mid_stop)
	var segs: int = 32
	canvas.draw_circle(center, r_inner, c0)
	for i in range(segs):
		var a0: float = float(i) * TAU / float(segs)
		var a1: float = float(i + 1) * TAU / float(segs)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		canvas.draw_polygon(
			PackedVector2Array([center + d0 * r_inner, center + d0 * r_mid, center + d1 * r_mid, center + d1 * r_inner]),
			PackedColorArray([c0, c1, c1, c0])
		)
		canvas.draw_polygon(
			PackedVector2Array([center + d0 * r_mid, center + d0 * r_outer, center + d1 * r_outer, center + d1 * r_mid]),
			PackedColorArray([c1, c2, c2, c1])
		)


func _draw_radial_halo_2stop(
	canvas: CanvasItem,
	center: Vector2,
	r_inner: float,
	r_outer: float,
	c0: Color,
	c1: Color,
	_clip_w: float,
	_clip_h: float
) -> void:
	var segs: int = 16
	for i in range(segs):
		var a0: float = float(i) * PI * 0.5 / float(segs)
		var a1: float = float(i + 1) * PI * 0.5 / float(segs)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var p_in0 := center + d0 * r_inner
		var p_in1 := center + d1 * r_inner
		var p_out0 := center + d0 * r_outer
		var p_out1 := center + d1 * r_outer
		canvas.draw_polygon(
			PackedVector2Array([center, p_in0, p_in1]),
			PackedColorArray([c0, c0, c0])
		)
		canvas.draw_polygon(
			PackedVector2Array([p_in0, p_out0, p_out1, p_in1]),
			PackedColorArray([c0, c1, c1, c0])
		)


func _draw_radial_circle_3stop(
	canvas: CanvasItem,
	center: Vector2,
	offset_center: Vector2,
	radius: float,
	c0: Color,
	c1: Color,
	c2: Color
) -> void:
	var segs: int = 20
	var r_mid: float = radius * 0.65
	for i in range(segs):
		var a0: float = float(i) * TAU / float(segs)
		var a1: float = float(i + 1) * TAU / float(segs)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var m0 := offset_center.lerp(center, 0.5) + d0 * r_mid
		var m1 := offset_center.lerp(center, 0.5) + d1 * r_mid
		var o0 := center + d0 * radius
		var o1 := center + d1 * radius
		canvas.draw_polygon(
			PackedVector2Array([offset_center, m0, m1]),
			PackedColorArray([c0, c1, c1])
		)
		canvas.draw_polygon(
			PackedVector2Array([m0, o0, o1, m1]),
			PackedColorArray([c1, c2, c2, c1])
		)
