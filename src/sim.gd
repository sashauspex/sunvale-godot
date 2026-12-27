extends RefCounted

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Story = preload("res://src/story.gd")
const Transit = preload("res://src/transit.gd")

const DIRS := CityState.DIRS
const MONTH_NAMES := ["Янв", "Фев", "Мар", "Апр", "Май", "Июн", "Июл", "Авг", "Сен", "Окт", "Ноя", "Дек"]
const VALID_TRANSIT_STOPS := ["", "bus", "tram"]

static var last_load_was_corrupt: bool = false


static func _safe_int(val: Variant, fallback: int) -> int:
	if val == null:
		return fallback
	if val is int or val is float or val is bool:
		return int(val)
	if val is String:
		var s: String = (val as String).strip_edges()
		if s.is_valid_int():
			return s.to_int()
		if s.is_valid_float():
			return int(s.to_float())
	return fallback


static func _safe_str(val: Variant, fallback: String) -> String:
	if val == null:
		return fallback
	return str(val)

const CITY_EVENTS := [
	{
		"id": "festival",
		"title": "Городской фестиваль",
		"text": "Жители просят устроить летний фестиваль на главной улице. Это дорого, но город оживёт.",
		"choices": [
			{"label": "Провести фестиваль (−$150)", "funds": -150, "happiness": 8, "months": 6, "result": "Фестиваль удался: +8 к счастью на 6 месяцев."},
			{"label": "Отклонить, экономим", "funds": 0, "happiness": -3, "months": 3, "result": "Жители разочарованы: −3 к счастью на 3 месяца."},
		],
	},
	{
		"id": "investor",
		"title": "Инвестор с заводом",
		"text": "Инвестор предлагает субсидию на развитие промышленности, но предупреждает о шуме и выбросах рядом с жильём.",
		"choices": [
			{"label": "Принять субсидию (+$400)", "funds": 400, "happiness": -5, "months": 6, "result": "Деньги в казне, но жители жалуются: −5 к счастью на 6 месяцев."},
			{"label": "Отказать ради экологии", "funds": 0, "happiness": 4, "months": 4, "result": "Чистый воздух оценён: +4 к счастью на 4 месяца."},
		],
	},
	{
		"id": "storm",
		"title": "Шторм над рекой",
		"text": "Шторм повредил дороги и крыши. Ремонт сейчас стоит денег, откладывание — нервов жителей.",
		"choices": [
			{"label": "Ремонтировать сразу (−$200)", "funds": -200, "happiness": 2, "months": 2, "result": "Город быстро восстановился: +2 к счастью."},
			{"label": "Отложить ремонт", "funds": 0, "happiness": -7, "months": 4, "result": "Ямы и протечки раздражают: −7 к счастью на 4 месяца."},
		],
	},
	{
		"id": "flu",
		"title": "Вспышка гриппа",
		"text": "Врачи предупреждают о вспышке гриппа. Профилактика и выездные бригады стоят денег.",
		"choices": [
			{"label": "Финансировать профилактику (−$120)", "funds": -120, "happiness": 3, "months": 3, "result": "Вспышка сдержана: +3 к счастью."},
			{"label": "Надеяться на лучшее", "funds": 0, "happiness": -8, "months": 3, "result": "Болеет полгорода: −8 к счастью на 3 месяца."},
		],
	},
	{
		"id": "grant",
		"title": "Грант на благоустройство",
		"text": "Штат предлагает грант на парки и клиники, но требует софинансирования из городского бюджета.",
		"choices": [
			{"label": "Софинансировать (−$100, грант +$350)", "funds": 250, "happiness": 4, "months": 4, "result": "Грант получен: казна +$250, +4 к счастью."},
			{"label": "Пропустить программу", "funds": 0, "happiness": 0, "months": 0, "result": "Грант ушёл соседнему городу."},
		],
	},
	{
		"id": "market",
		"title": "Ярмарка и туристы",
		"text": "Региональная ярмарка может пройти в Sunvale. Подготовка стоит денег, но принесёт выручку и известность.",
		"choices": [
			{"label": "Принять ярмарку (−$100)", "funds": 180, "happiness": 5, "months": 3, "result": "Ярмарка окупилась: казна +$180, +5 к счастью."},
			{"label": "Отказаться от суеты", "funds": 0, "happiness": -2, "months": 2, "result": "Тихо, но скучно: −2 к счастью."},
		],
	},
]


static func _js_round(v: float) -> int:
	# Match JS Math.round (half toward +infinity) for parity with sunvale-city-builder
	return int(floor(v + 0.5))


static func _zone_key(tile: Dictionary) -> String:
	return "%d,%d" % [int(tile.x), int(tile.y)]


static func create_city(
	seed_val: int = 2026,
	width: int = Constants.GRID_WIDTH,
	height: int = Constants.GRID_HEIGHT,
	starter: bool = true,
	city_name: String = "Sunvale"
) -> Dictionary:
	var city: Dictionary = CityState.create_city(seed_val, width, height, starter, city_name)
	recompute_simulation_fields(city)
	return city


static func create_story_city(
	seed_val: int = 2026,
	width: int = Constants.GRID_WIDTH,
	height: int = Constants.GRID_HEIGHT,
	city_name: String = "Sunvale"
) -> Dictionary:
	var city: Dictionary = CityState.create_city(seed_val, width, height, false, city_name)
	CityState.seed_story_landing(city)
	# Compensate absence of prebuilt starter hamlet (~$475 assets -> +$500 founding grant)
	city.funds = Constants.INITIAL_FUNDS + Story.FOUNDING_GRANT
	city["story"] = Story.init_story_state()
	city.event_log = [{
		"tick": 0,
		"text": "Мандат мэра получен: грант основания +$%d (всего $%d). Проложите дорогу от въезда!" % [Story.FOUNDING_GRANT, int(city.funds)],
	}]
	recompute_simulation_fields(city)
	return city


static func apply_tool(city: Dictionary, x: int, y: int, tool: String, recompute: bool = true) -> Dictionary:
	var res: Dictionary
	if tool == "avenue":
		res = Transit.place_or_upgrade_road(city, x, y, 1)
	elif tool == "highway":
		res = Transit.place_or_upgrade_road(city, x, y, 2)
	elif tool == "bus_stop":
		res = Transit.place_transit_stop(city, x, y, "bus")
	elif tool == "tram_stop":
		res = Transit.place_transit_stop(city, x, y, "tram")
	else:
		res = CityState.apply_tool(city, x, y, tool, recompute)
	if recompute and bool(res.get("ok", false)) and str(res.get("action", "")) != "inspect":
		recompute_simulation_fields(city)
	return res


static func compute_drag_cost(city: Dictionary, coords: Array, tool: String) -> Dictionary:
	var valid_count: int = 0
	var total_cost: int = 0
	var affordable_count: int = 0
	var affordable_cost: int = 0
	var avail_funds: int = int(city.funds)
	var last_reason: String = ""
	for pt in coords:
		if not (pt is Vector2i):
			continue
		var p: Vector2i = pt
		var tile_var: Variant = CityState.get_tile(city, p.x, p.y)
		if tile_var == null:
			continue
		var tile: Dictionary = tile_var
		var step_cost: int = -1
		if tool == "avenue" or tool == "highway":
			var req_t: int = 1 if tool == "avenue" else 2
			if tile.type == Constants.TILE_TYPE.EMPTY or (CityState.is_road_like(tile) and Transit.get_road_tier(tile) < req_t):
				step_cost = Transit.get_road_build_cost(tile, req_t)
		elif tool == "bus_stop" or tool == "tram_stop":
			var sk: String = "bus" if tool == "bus_stop" else "tram"
			var cur_stop: String = str(tile.get("transit_stop", ""))
			if not Transit.is_stop_unlocked(city, sk):
				last_reason = "Откроется на статусе %s" % str((Transit.STOP_META[sk] as Dictionary).unlock_title)
			elif not cur_stop.is_empty() and cur_stop != sk:
				last_reason = "Сначала снесите текущую остановку"
			elif CityState.is_road_like(tile) and bool(tile.connected) and cur_stop.is_empty():
				step_cost = int((Transit.STOP_META[sk] as Dictionary).cost)
		elif tool == Constants.TOOLS.BULLDOZE:
			var has_stop := not str(tile.get("transit_stop", "")).is_empty()
			if bool(tile.get("outside_connection", false)) and not has_stop:
				last_reason = "Внешнее соединение снести нельзя"
			elif tile.type != Constants.TILE_TYPE.EMPTY or tile.terrain == Constants.TERRAIN.FOREST:
				step_cost = int(Constants.TOOL_META[Constants.TOOLS.BULLDOZE].cost)
		elif tool != Constants.TOOLS.INSPECT:
			var c_val: int = CityState.get_tool_cost(tile, tool)
			var ok_geom := false
			if tool == Constants.TOOLS.ROAD:
				ok_geom = (not CityState.is_road_like(tile) and tile.type == Constants.TILE_TYPE.EMPTY)
			else:
				ok_geom = (tile.terrain != Constants.TERRAIN.WATER and tile.type == Constants.TILE_TYPE.EMPTY)
			if ok_geom:
				step_cost = c_val
		if step_cost >= 0:
			valid_count += 1
			total_cost += step_cost
			if avail_funds >= affordable_cost + step_cost:
				affordable_count += 1
				affordable_cost += step_cost
	return {
		"valid_count": valid_count,
		"cost": total_cost,
		"affordable": avail_funds >= total_cost,
		"affordable_count": affordable_count,
		"affordable_cost": affordable_cost,
		"reason": last_reason,
	}


static func set_tax_rate(city: Dictionary, rate: float) -> void:
	city.tax_rate = clampi(_js_round(rate), 3, 18)
	recompute_simulation_fields(city)


static func _find_commute_path(city: Dictionary, start_tile: Dictionary) -> Dictionary:
	var start_roads: Array = []
	for d in DIRS:
		var nb: Variant = CityState.get_tile(city, int(start_tile.x) + d.x, int(start_tile.y) + d.y)
		if CityState.is_road_like(nb) and bool(nb.connected):
			start_roads.append(nb)
	if start_roads.is_empty():
		return {"found": false, "path": []}

	var w: int = int(city.width)
	var h: int = int(city.height)
	var total: int = w * h
	var visited := PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var parent := PackedInt32Array()
	parent.resize(total)
	parent.fill(-1)
	var dist := PackedInt32Array()
	dist.resize(total)
	dist.fill(0)

	var queue: Array = []
	for r in start_roads:
		var idx: int = int(r.y) * w + int(r.x)
		visited[idx] = 1
		queue.append(idx)

	var head: int = 0
	while head < queue.size():
		var curr_idx: int = int(queue[head])
		head += 1
		var cx: int = curr_idx % w
		var cy: int = int(curr_idx / w)

		for d in DIRS:
			var nb: Variant = CityState.get_tile(city, cx + d.x, cy + d.y)
			if nb == null:
				continue
			if nb.type == Constants.TILE_TYPE.COMMERCIAL or nb.type == Constants.TILE_TYPE.INDUSTRIAL:
				var path: Array = []
				var p: int = curr_idx
				while p != -1:
					var px: int = p % w
					var py: int = int(p / w)
					path.append(city.grid[py][px])
					p = parent[p]
				return {"found": true, "path": path}

		if dist[curr_idx] >= Constants.MAX_COMMUTE_STEPS:
			continue

		for d in DIRS:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			var nb2: Variant = CityState.get_tile(city, nx, ny)
			if not CityState.is_road_like(nb2) or not bool(nb2.connected):
				continue
			var n_idx: int = ny * w + nx
			if visited[n_idx] != 0:
				continue
			visited[n_idx] = 1
			parent[n_idx] = curr_idx
			dist[n_idx] = dist[curr_idx] + 1
			queue.append(n_idx)

	return {"found": false, "path": []}


static func _sort_service_candidates(a: Dictionary, b: Dictionary) -> bool:
	var ta: Dictionary = a.tile
	var tb: Dictionary = b.tile
	if bool(ta.connected) != bool(tb.connected):
		return bool(ta.connected)
	var da: float = float(a.min_dist)
	var db: float = float(b.min_dist)
	if absf(da - db) > 0.000001:
		return da < db
	if int(ta.level) != int(tb.level):
		return int(ta.level) > int(tb.level)
	if int(ta.y) != int(tb.y):
		return int(ta.y) < int(tb.y)
	return int(ta.x) < int(tb.x)


static func _sort_by_dist(a: Dictionary, b: Dictionary) -> bool:
	return float(a.dist) < float(b.dist)


static func _get_max_adj_congestion(city: Dictionary, x: int, y: int) -> float:
	var max_cong: float = 0.0
	for d in DIRS:
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if CityState.is_road_like(nb):
			max_cong = maxf(max_cong, float(nb.traffic) / float(Transit.get_road_capacity(nb)))
	return max_cong


static func recompute_simulation_fields(city: Dictionary) -> void:
	var w: int = int(city.width)
	var h: int = int(city.height)
	var grid: Array = city.grid

	var parks: Array = []
	var industries: Array = []
	var residentials: Array = []
	var commercials: Array = []
	var power_plants: Array = []
	var clinics: Array = []

	var road_count: int = 0
	var bridge_count: int = 0
	var park_count: int = 0

	# Pass 1: reset transient fields & collect entities
	for y in range(h):
		for x in range(w):
			var tile: Dictionary = grid[y][x]
			tile.traffic = 0
			tile.pollution = 0.0
			tile.park_bonus = 0.0
			tile.powered = false
			tile.power_overload = false
			tile.clinic_covered = false
			tile.clinic_overload = false
			tile.service_load = 0
			tile.service_capacity = 0
			tile.service_overloaded = false
			tile.connected = false

			if tile.type == Constants.TILE_TYPE.ROAD:
				road_count += 1
			elif tile.type == Constants.TILE_TYPE.BRIDGE:
				bridge_count += 1
			elif tile.type == Constants.TILE_TYPE.PARK:
				park_count += 1
				parks.append(tile)
			elif tile.type == Constants.TILE_TYPE.POWER:
				power_plants.append(tile)
			elif tile.type == Constants.TILE_TYPE.CLINIC:
				clinics.append(tile)
			elif tile.type == Constants.TILE_TYPE.INDUSTRIAL:
				CityState.update_tile_capacity(tile)
				industries.append(tile)
			elif tile.type == Constants.TILE_TYPE.RESIDENTIAL:
				CityState.update_tile_capacity(tile)
				residentials.append(tile)
			elif tile.type == Constants.TILE_TYPE.COMMERCIAL:
				CityState.update_tile_capacity(tile)
				commercials.append(tile)

	# Pass 1b: Outside connection BFS rule (owner decision 2026-12-24).
	# A road network counts as connected ONLY if it reaches the map edge
	# outside connection; zones/services gain access only via connected roads.
	var oc: Variant = city.get("outside_connection", null)
	if oc is Dictionary:
		var ox: int = int(oc.get("x", -1))
		var oy: int = int(oc.get("y", -1))
		if CityState.in_bounds(city, ox, oy):
			var seen := PackedByteArray()
			seen.resize(w * h)
			seen.fill(0)
			var q: Array[Vector2i] = [Vector2i(ox, oy)]
			seen[oy * w + ox] = 1
			var head: int = 0
			while head < q.size():
				var cur: Vector2i = q[head]
				head += 1
				var ct: Dictionary = grid[cur.y][cur.x]
				if not CityState.is_road_like(ct):
					continue
				ct.connected = true
				for d in DIRS:
					var nx: int = cur.x + d.x
					var ny: int = cur.y + d.y
					if nx >= 0 and nx < w and ny >= 0 and ny < h:
						var nidx: int = ny * w + nx
						if seen[nidx] == 0:
							seen[nidx] = 1
							q.append(Vector2i(nx, ny))

	for y in range(h):
		for x in range(w):
			var zt: Dictionary = grid[y][x]
			if zt.type != Constants.TILE_TYPE.EMPTY and not CityState.is_road_like(zt):
				var access := false
				for d in DIRS:
					var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
					if CityState.is_road_like(nb) and bool(nb.connected):
						access = true
						break
				zt.connected = access

	# Pass 2: Pollution from Industrial & Park Bonus from Parks (radius 3)
	for ind in industries:
		var strength: float = 10.0 + float(int(ind.level)) * 8.0
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var dist: float = sqrt(float(dx * dx + dy * dy))
				if dist > 3.2:
					continue
				var t: Variant = CityState.get_tile(city, int(ind.x) + dx, int(ind.y) + dy)
				if t != null:
					t.pollution = float(t.pollution) + strength * (1.0 - dist / 3.6)

	for park in parks:
		var p_strength: float = 15.0
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var dist: float = sqrt(float(dx * dx + dy * dy))
				if dist > 3.2:
					continue
				var t: Variant = CityState.get_tile(city, int(park.x) + dx, int(park.y) + dy)
				if t != null:
					var falloff: float = 1.0 - dist / 3.6
					t.park_bonus = float(t.park_bonus) + p_strength * falloff
					t.pollution = maxf(0.0, float(t.pollution) - 5.0 * falloff)

	# Pass 2b: Civic services coverage with real capacity enforcement
	var zones: Array = []
	zones.append_array(residentials)
	zones.append_array(commercials)
	zones.append_array(industries)

	var power_meta: Dictionary = Constants.TOOL_META[Constants.TOOLS.POWER]
	var power_radius: int = int(power_meta.radius)
	var power_cap: int = int(power_meta.capacity)
	var active_plants: Array = []
	var power_capacity: int = 0

	for plant in power_plants:
		if not bool(plant.connected):
			continue
		plant.service_capacity = power_cap
		power_capacity += power_cap
		active_plants.append({"tile": plant, "remaining": power_cap})
		for dy in range(-power_radius, power_radius + 1):
			for dx in range(-power_radius, power_radius + 1):
				if sqrt(float(dx * dx + dy * dy)) > float(power_radius) + 0.4:
					continue
				var t: Variant = CityState.get_tile(city, int(plant.x) + dx, int(plant.y) + dy)
				if (
					t != null
					and t.type != Constants.TILE_TYPE.RESIDENTIAL
					and t.type != Constants.TILE_TYPE.COMMERCIAL
					and t.type != Constants.TILE_TYPE.INDUSTRIAL
				):
					t.powered = true

	var power_candidates: Array = []
	for z in zones:
		var covering: Array = []
		for p in active_plants:
			var pt: Dictionary = p.tile
			var d: float = sqrt(float((int(z.x) - int(pt.x)) * (int(z.x) - int(pt.x)) + (int(z.y) - int(pt.y)) * (int(z.y) - int(pt.y))))
			if d <= float(power_radius) + 0.4:
				covering.append({"plant": p, "dist": d})
		if not covering.is_empty():
			covering.sort_custom(_sort_by_dist)
			power_candidates.append({"tile": z, "covering": covering, "min_dist": float(covering[0].dist)})

	power_candidates.sort_custom(_sort_service_candidates)

	var power_overloaded_zones: int = 0
	for item in power_candidates:
		var z: Dictionary = item.tile
		var need: int = int(z.population) + int(z.jobs)
		var avail: int = 0
		for entry in item.covering:
			avail += int(entry.plant.remaining)
		if avail >= need:
			z.powered = true
			z.power_overload = false
			var left: int = need
			for entry in item.covering:
				if left <= 0:
					break
				var plant_entry: Dictionary = entry.plant
				var take: int = mini(int(plant_entry.remaining), left)
				plant_entry.remaining = int(plant_entry.remaining) - take
				var p_tile: Dictionary = plant_entry.tile
				p_tile.service_load = int(p_tile.service_load) + take
				left -= take
		else:
			z.powered = false
			z.power_overload = true
			power_overloaded_zones += 1
			for entry in item.covering:
				var p_tile2: Dictionary = entry.plant.tile
				p_tile2.service_overloaded = true

	var clinic_meta: Dictionary = Constants.TOOL_META[Constants.TOOLS.CLINIC]
	var clinic_radius: int = int(clinic_meta.radius)
	var clinic_cap: int = int(clinic_meta.capacity)
	var active_clinics: Array = []

	for clinic in clinics:
		if not bool(clinic.connected):
			continue
		clinic.service_capacity = clinic_cap
		active_clinics.append({"tile": clinic, "remaining": clinic_cap})
		for dy in range(-clinic_radius, clinic_radius + 1):
			for dx in range(-clinic_radius, clinic_radius + 1):
				if sqrt(float(dx * dx + dy * dy)) > float(clinic_radius) + 0.4:
					continue
				var t: Variant = CityState.get_tile(city, int(clinic.x) + dx, int(clinic.y) + dy)
				if t != null and t.type != Constants.TILE_TYPE.RESIDENTIAL:
					t.clinic_covered = true

	var clinic_candidates: Array = []
	for res in residentials:
		var covering_c: Array = []
		for c in active_clinics:
			var ct: Dictionary = c.tile
			var d: float = sqrt(float((int(res.x) - int(ct.x)) * (int(res.x) - int(ct.x)) + (int(res.y) - int(ct.y)) * (int(res.y) - int(ct.y))))
			if d <= float(clinic_radius) + 0.4:
				covering_c.append({"clinic": c, "dist": d})
		if not covering_c.is_empty():
			covering_c.sort_custom(_sort_by_dist)
			clinic_candidates.append({"tile": res, "covering": covering_c, "min_dist": float(covering_c[0].dist)})

	clinic_candidates.sort_custom(_sort_service_candidates)

	var clinic_overloaded_zones: int = 0
	for item in clinic_candidates:
		var res: Dictionary = item.tile
		var need: int = int(res.population)
		var avail: int = 0
		for entry in item.covering:
			avail += int(entry.clinic.remaining)
		if avail >= need:
			res.clinic_covered = true
			res.clinic_overload = false
			var left: int = need
			for entry in item.covering:
				if left <= 0:
					break
				var c_entry: Dictionary = entry.clinic
				var take: int = mini(int(c_entry.remaining), left)
				c_entry.remaining = int(c_entry.remaining) - take
				var c_tile: Dictionary = c_entry.tile
				c_tile.service_load = int(c_tile.service_load) + take
				left -= take
		else:
			res.clinic_covered = false
			res.clinic_overload = true
			clinic_overloaded_zones += 1
			for entry in item.covering:
				var c_tile2: Dictionary = entry.clinic.tile
				c_tile2.service_overloaded = true

	var modifier_happiness: float = 0.0
	var modifiers: Array = city.get("modifiers", [])
	for m in modifiers:
		modifier_happiness += float(m.get("happiness", 0))
	var debt_penalty: float = -12.0 if int(city.funds) < 0 else 0.0

	# Pass 3: Traffic Simulation (BFS commuters from connected R to nearest C/I)
	var res_job_access := {}
	for res in residentials:
		var rkey := _zone_key(res)
		if not bool(res.connected):
			res_job_access[rkey] = false
			continue
		var commute := _find_commute_path(city, res)
		res_job_access[rkey] = bool(commute.found)
		var path: Array = commute.path
		if bool(commute.found) and not path.is_empty():
			var load: int = maxi(2, _js_round(float(int(res.population)) * 0.65))
			for road_tile in path:
				road_tile.traffic = int(road_tile.traffic) + load
		else:
			for d in DIRS:
				var nb: Variant = CityState.get_tile(city, int(res.x) + d.x, int(res.y) + d.y)
				if CityState.is_road_like(nb) and bool(nb.connected):
					nb.traffic = int(nb.traffic) + maxi(1, _js_round(float(int(res.population)) * 0.2))

	# Commercial delivery/shopper traffic
	for com in commercials:
		if not bool(com.connected):
			continue
		for d in DIRS:
			var nb: Variant = CityState.get_tile(city, int(com.x) + d.x, int(com.y) + d.y)
			if CityState.is_road_like(nb) and bool(nb.connected):
				nb.traffic = int(nb.traffic) + maxi(1, _js_round(float(int(com.jobs)) * 0.25))

	# Pass 3b: Public transit stops & routes (traffic/pollution reduction, happiness, fares)
	var transit_stats: Dictionary = Transit.recompute_transit(city)

	# Pass 4: Happiness & aggregates
	var population: int = 0
	var commercial_jobs: int = 0
	var industrial_jobs: int = 0
	var weighted_happiness_sum: float = 0.0
	var unconnected_zones: int = 0

	var tax_rate: int = int(city.tax_rate)
	var tax_effect: float = float(Constants.DEFAULT_TAX_RATE - tax_rate) * 2.5

	for res in residentials:
		CityState.update_tile_capacity(res)
		var rpop: int = int(res.population)
		population += rpop
		if not bool(res.connected):
			unconnected_zones += 1

		var max_adj_cong: float = _get_max_adj_congestion(city, int(res.x), int(res.y))
		var has_job: bool = bool(res_job_access.get(_zone_key(res), false))

		var road_penalty: float = 0.0 if bool(res.connected) else -28.0
		var job_effect: float = 0.0 if not bool(res.connected) else (7.0 if has_job else -14.0)
		var power_effect: float = 4.0 if bool(res.powered) else -11.0
		var clinic_effect: float = 8.0 if bool(res.clinic_covered) else 0.0
		var traffic_penalty: float = -minf(25.0, maxf(0.0, (max_adj_cong - 0.55) * 32.0))
		var pollution_penalty: float = -minf(34.0, float(res.pollution) * 1.45)
		var park_effect: float = minf(22.0, float(res.park_bonus) * 1.3)
		var transit_effect: float = float(res.get("transit_bonus", 0.0))

		var raw_happy: float = (
			64.0 + tax_effect + road_penalty + job_effect + power_effect + clinic_effect
			+ modifier_happiness + debt_penalty + traffic_penalty + pollution_penalty + park_effect + transit_effect
		)
		res.happiness = clampi(_js_round(raw_happy), 5, 100)
		weighted_happiness_sum += float(int(res.happiness) * rpop)

	for com in commercials:
		CityState.update_tile_capacity(com)
		commercial_jobs += int(com.jobs)
		if not bool(com.connected):
			unconnected_zones += 1
		var max_adj_cong_c: float = _get_max_adj_congestion(city, int(com.x), int(com.y))
		var raw_c: float = (
			66.0 + tax_effect
			+ (5.0 if bool(com.connected) else -25.0)
			+ (0.0 if bool(com.powered) else -10.0)
			+ float(com.get("transit_bonus", 0.0)) * 0.5
			- minf(20.0, maxf(0.0, (max_adj_cong_c - 0.7) * 28.0))
		)
		com.happiness = clampi(_js_round(raw_c), 10, 100)

	for ind in industries:
		CityState.update_tile_capacity(ind)
		industrial_jobs += int(ind.jobs)
		if not bool(ind.connected):
			unconnected_zones += 1
		var raw_i: float = (
			68.0 + tax_effect
			+ (5.0 if bool(ind.connected) else -25.0)
			+ (0.0 if bool(ind.powered) else -10.0)
		)
		ind.happiness = clampi(_js_round(raw_i), 10, 100)

	var total_traffic_ratio: float = 0.0
	var congested_roads: int = 0
	var total_roads: int = road_count + bridge_count
	var tiered_road_upkeep: int = 0
	for y in range(h):
		for x in range(w):
			var t: Dictionary = grid[y][x]
			if CityState.is_road_like(t):
				tiered_road_upkeep += Transit.get_road_upkeep(t)
				var ratio: float = float(t.traffic) / float(Transit.get_road_capacity(t))
				total_traffic_ratio += ratio
				if ratio >= 0.85:
					congested_roads += 1

	var total_jobs: int = commercial_jobs + industrial_jobs
	var powered_pop: int = 0
	var clinic_pop: int = 0
	for res in residentials:
		if bool(res.powered):
			powered_pop += int(res.population)
		if bool(res.clinic_covered):
			clinic_pop += int(res.population)

	var power_coverage: int = _js_round((float(powered_pop) / float(population)) * 100.0) if population > 0 else 100
	var clinic_coverage: int = _js_round((float(clinic_pop) / float(population)) * 100.0) if population > 0 else 0
	var power_demand: int = population + total_jobs
	var workforce: int = _js_round(float(population) * 0.62)
	var unemployment: int = (
		_js_round(clampf((float(workforce - total_jobs) / float(workforce)) * 100.0, 0.0, 100.0))
		if workforce > 0
		else 0
	)
	var avg_happiness: int = _js_round(weighted_happiness_sum / float(population)) if population > 0 else 70
	var avg_traffic_pct: int = _js_round((total_traffic_ratio / float(total_roads)) * 100.0) if total_roads > 0 else 0

	# Pass 5: RCI Demand (-100 .. +100)
	var tax_demand_shift: float = float(Constants.DEFAULT_TAX_RATE - tax_rate) * 4.0
	var service_shift: float = float(power_coverage - 70) * 0.25 + float(clinic_coverage - 40) * 0.12
	var unemployment_shift: float = -float(unemployment - 18) * 0.9 if unemployment > 18 else 0.0
	var happiness_shift: float = float(avg_happiness - 60) * 0.6
	var job_balance: float = float(total_jobs) - float(population) * 0.62

	var res_demand: int = clampi(
		_js_round(35.0 + job_balance * 1.4 + happiness_shift + tax_demand_shift + service_shift + unemployment_shift),
		-100,
		100
	)
	var com_demand: int = clampi(
		_js_round(18.0 + (float(population) * 0.36 - float(commercial_jobs)) * 2.1 - float(avg_traffic_pct) * 0.15 + tax_demand_shift),
		-100,
		100
	)
	var ind_demand: int = clampi(
		_js_round(22.0 + (float(population) * 0.32 + float(commercial_jobs) * 0.25 - float(industrial_jobs)) * 1.9 + tax_demand_shift),
		-100,
		100
	)

	# Pass 6: Budget
	var tax_factor: float = float(tax_rate) / float(Constants.DEFAULT_TAX_RATE)
	var powered_jobs: int = 0
	for com in commercials:
		if bool(com.powered):
			powered_jobs += int(com.jobs)
	for ind in industries:
		if bool(ind.powered):
			powered_jobs += int(ind.jobs)

	var power_tax_factor: float = (
		0.55 + 0.45 * (float(powered_pop + powered_jobs) / float(maxi(1, power_demand)))
		if power_demand > 0
		else 1.0
	)
	var residential_tax: int = _js_round(float(population) * 1.6 * tax_factor * power_tax_factor)
	var commercial_tax: int = _js_round(float(commercial_jobs) * 2.2 * tax_factor * power_tax_factor)
	var industrial_tax: int = _js_round(float(industrial_jobs) * 2.4 * tax_factor * power_tax_factor)
	var transit_rev: int = int(transit_stats.revenue)
	var transit_upk: int = int(transit_stats.upkeep)
	var total_revenue: int = residential_tax + commercial_tax + industrial_tax + transit_rev

	var park_meta: Dictionary = Constants.TOOL_META[Constants.TOOLS.PARK]
	var road_upkeep: int = tiered_road_upkeep
	var park_upkeep: int = park_count * int(park_meta.upkeep)
	var service_upkeep: int = power_plants.size() * int(power_meta.upkeep) + clinics.size() * int(clinic_meta.upkeep)
	var debt_interest: int = int(ceil(absf(float(int(city.funds))) * 0.02)) if int(city.funds) < 0 else 0
	var total_upkeep: int = road_upkeep + park_upkeep + service_upkeep + transit_upk + debt_interest
	var net_income: int = total_revenue - total_upkeep

	city.demand = {
		"residential": res_demand,
		"commercial": com_demand,
		"industrial": ind_demand,
	}

	city.metrics = {
		"population": population,
		"commercial_jobs": commercial_jobs,
		"industrial_jobs": industrial_jobs,
		"total_jobs": total_jobs,
		"happiness": avg_happiness,
		"traffic_load": avg_traffic_pct,
		"congested_roads": congested_roads,
		"road_count": road_count,
		"bridge_count": bridge_count,
		"park_count": park_count,
		"unconnected_zones": unconnected_zones,
		"power_coverage": power_coverage,
		"clinic_coverage": clinic_coverage,
		"power_capacity": power_capacity,
		"power_demand": power_demand,
		"power_overloaded_zones": power_overloaded_zones,
		"clinic_overloaded_zones": clinic_overloaded_zones,
		"unemployment": unemployment,
		"bus_stops": int(transit_stats.bus_stops),
		"tram_stops": int(transit_stats.tram_stops),
		"transit_routes": int(transit_stats.routes),
		"transit_riders": int(transit_stats.riders),
	}

	city.budget = {
		"residential_tax": residential_tax,
		"commercial_tax": commercial_tax,
		"industrial_tax": industrial_tax,
		"transit_revenue": transit_rev,
		"total_revenue": total_revenue,
		"road_upkeep": road_upkeep,
		"park_upkeep": park_upkeep,
		"service_upkeep": service_upkeep,
		"transit_upkeep": transit_upk,
		"debt_interest": debt_interest,
		"total_upkeep": total_upkeep,
		"net_income": net_income,
	}


static func step_simulation(city: Dictionary, rng_fn: Callable = Callable()) -> Dictionary:
	city.tick = int(city.tick) + 1
	recompute_simulation_fields(city)

	var w: int = int(city.width)
	var h: int = int(city.height)
	var grid: Array = city.grid
	var demand: Dictionary = city.demand

	for y in range(h):
		for x in range(w):
			var tile: Dictionary = grid[y][x]
			if (
				tile.type != Constants.TILE_TYPE.RESIDENTIAL
				and tile.type != Constants.TILE_TYPE.COMMERCIAL
				and tile.type != Constants.TILE_TYPE.INDUSTRIAL
			):
				continue

			var local_demand: int = int(demand.industrial)
			if tile.type == Constants.TILE_TYPE.RESIDENTIAL:
				local_demand = int(demand.residential)
			elif tile.type == Constants.TILE_TYPE.COMMERCIAL:
				local_demand = int(demand.commercial)

			if not bool(tile.connected):
				tile.growth = maxi(0, int(tile.growth) - 12)
				var r_disc: float = float(rng_fn.call()) if rng_fn.is_valid() else randf()
				if int(tile.level) > 0 and int(tile.growth) == 0 and r_disc < 0.25:
					tile.level = maxi(0, int(tile.level) - 1)
					CityState.update_tile_capacity(tile)
				continue

			var max_adj_cong: float = _get_max_adj_congestion(city, x, y)
			var happiness: int = int(tile.happiness)

			if happiness < 28 or local_demand < -45:
				tile.growth = maxi(0, int(tile.growth) - 18)
				var r_dec: float = float(rng_fn.call()) if rng_fn.is_valid() else randf()
				if int(tile.level) > 0 and int(tile.growth) == 0 and r_dec < 0.3:
					tile.level = int(tile.level) - 1
					CityState.update_tile_capacity(tile)
			elif (
				local_demand > -10
				and happiness >= 38
				and max_adj_cong < 1.85
				and int(city.funds) >= 0
				and (bool(tile.powered) or int(tile.level) < 1)
			):
				var speed_bonus: float = float(happiness - 35) * 0.45 + float(maxi(0, local_demand)) * 0.28
				var congestion_drag: float = maxf(0.0, (max_adj_cong - 0.8) * 18.0)
				var r_grow: float = float(rng_fn.call()) if rng_fn.is_valid() else randf()
				var delta: int = maxi(4, _js_round((14.0 + speed_bonus - congestion_drag) * (0.75 + r_grow * 0.5)))
				tile.growth = int(tile.growth) + delta

				if int(tile.growth) >= 100 and int(tile.level) < 3:
					tile.level = int(tile.level) + 1
					tile.growth = 0
					CityState.update_tile_capacity(tile)
				elif int(tile.level) >= 3:
					tile.growth = 100

	# Apply monthly budget
	city.funds = int(city.funds) + int(city.budget.net_income)

	# Tick down temporary modifiers
	var next_mods: Array = []
	for m in city.get("modifiers", []):
		if not (m is Dictionary):
			continue
		var left: int = int(m.get("months_left", m.get("monthsLeft", 0))) - 1
		if left > 0:
			m["months_left"] = left
			m.erase("monthsLeft")
			next_mods.append(m)
	city.modifiers = next_mods

	# Milestones: population thresholds pay a state grant once
	recompute_simulation_fields(city)
	var prev_in_debt: bool = int(city.funds) < 0
	var completed: Array = city.get("completed_milestones", [])
	var event_log: Array = city.get("event_log", [])
	for ms in Constants.MILESTONES:
		var ms_id: String = str(ms.id)
		if not completed.has(ms_id) and int(city.metrics.population) >= int(ms.population):
			completed.append(ms_id)
			city.funds = int(city.funds) + int(ms.grant)
			event_log.append({
				"tick": int(city.tick),
				"text": "Статус «%s»: население %d, грант штата +$%d." % [str(ms.title), int(city.metrics.population), int(ms.grant)],
			})
			if event_log.size() > 12:
				event_log.pop_front()
	city.completed_milestones = completed
	city.event_log = event_log
	Story.advance_story_on_tick(city)

	# City events: a choice with consequences every ~6 months
	if (
		city.get("pending_event", null) == null
		and int(city.tick) >= int(city.get("next_event_tick", 6))
		and int(city.metrics.population) >= 30
	):
		city.pending_event = pick_event(city)

	# Recompute only if milestone grant changed debt sign (otherwise metrics/budget are already fresh)
	if prev_in_debt != (int(city.funds) < 0):
		recompute_simulation_fields(city)

	var history: Array = city.get("history", [])
	history.append({
		"tick": int(city.tick),
		"population": int(city.metrics.population),
		"funds": int(city.funds),
		"happiness": int(city.metrics.happiness),
	})
	if history.size() > 36:
		history.pop_front()
	city.history = history

	return city


static func format_calendar(tick: int) -> String:
	var start_year: int = 2026
	var month_idx: int = posmod(tick, 12)
	var year: int = start_year + int(floor(float(tick) / 12.0))
	return "%s %d" % [MONTH_NAMES[month_idx], year]


static func pick_event(city: Dictionary) -> Dictionary:
	var idx: int = absi(int(city.seed) + int(city.get("event_count", 0)) * 5 + int(city.tick)) % CITY_EVENTS.size()
	var ev: Dictionary = CITY_EVENTS[idx]
	return {"id": str(ev.id), "tick": int(city.tick)}


static func get_pending_event(city: Dictionary) -> Variant:
	var pending: Variant = city.get("pending_event", null)
	if pending == null or not (pending is Dictionary):
		return null
	var target_id: String = str(pending.get("id", ""))
	for ev in CITY_EVENTS:
		if str(ev.id) == target_id:
			return ev
	return null


static func resolve_event(city: Dictionary, choice_index: int) -> Dictionary:
	var ev_var: Variant = get_pending_event(city)
	if ev_var == null:
		return {"ok": false, "reason": "Нет активного события"}
	var ev: Dictionary = ev_var
	var choices: Array = ev.choices
	var idx: int = clampi(choice_index, 0, choices.size() - 1)
	var choice: Dictionary = choices[idx]
	city.funds = int(city.funds) + int(choice.funds)
	var happy_delta: int = int(choice.happiness)
	var months: int = int(choice.months)
	if happy_delta != 0 and months > 0:
		var mods: Array = city.get("modifiers", [])
		mods.append({
			"label": str(ev.title),
			"happiness": happy_delta,
			"months_left": months,
		})
		city.modifiers = mods
	var log_arr: Array = city.get("event_log", [])
	log_arr.append({
		"tick": int(city.tick),
		"text": "%s: %s" % [str(ev.title), str(choice.result)],
	})
	if log_arr.size() > 12:
		log_arr.pop_front()
	city.event_log = log_arr
	city.pending_event = null
	city.event_count = int(city.get("event_count", 0)) + 1
	city.next_event_tick = int(city.tick) + 6
	recompute_simulation_fields(city)
	return {"ok": true, "event": ev, "choice": choice}


static func get_goal_progress(city: Dictionary) -> Dictionary:
	var completed: Array = city.get("completed_milestones", [])
	var next_ms: Variant = null
	for ms in Constants.MILESTONES:
		if not completed.has(str(ms.id)):
			next_ms = ms
			break
	var current_title: String = "Хутор"
	for i in range(Constants.MILESTONES.size() - 1, -1, -1):
		var ms2: Dictionary = Constants.MILESTONES[i]
		if completed.has(str(ms2.id)):
			current_title = str(ms2.title)
			break
	var pop: int = int(city.metrics.population)
	var progress: float = 1.0
	if next_ms != null:
		progress = clampf(float(pop) / float(int(next_ms.population)), 0.0, 1.0)
	return {
		"current_title": current_title,
		"next": next_ms,
		"population": pop,
		"progress": progress,
	}


static func serialize_city(city: Dictionary) -> String:
	var compact_grid: Array = []
	for y in range(int(city.height)):
		var row: Array = []
		for x in range(int(city.width)):
			var t: Dictionary = city.grid[y][x]
			row.append({
				"x": int(t.x),
				"y": int(t.y),
				"terrain": str(t.terrain),
				"variant": int(t.variant),
				"type": str(t.type),
				"level": int(t.level),
				"growth": int(t.growth),
				"outside_connection": bool(t.get("outside_connection", false)),
				"road_tier": int(t.get("road_tier", 0)),
				"transit_stop": str(t.get("transit_stop", "")),
			})
		compact_grid.append(row)

	var event_log: Array = city.get("event_log", [])
	var log_tail: Array = []
	var start_idx: int = maxi(0, event_log.size() - 12)
	for i in range(start_idx, event_log.size()):
		log_tail.append(event_log[i])

	var payload := {
		"version": int(city.get("version", 1)),
		"name": str(city.get("name", "Sunvale")),
		"seed": int(city.get("seed", 2026)),
		"width": int(city.width),
		"height": int(city.height),
		"tick": int(city.tick),
		"funds": int(city.funds),
		"tax_rate": int(city.tax_rate),
		"outside_connection": city.get("outside_connection", null),
		"grid": compact_grid,
		"history": city.get("history", []),
		"completed_milestones": city.get("completed_milestones", []),
		"pending_event": city.get("pending_event", null),
		"next_event_tick": int(city.get("next_event_tick", 6)),
		"event_count": int(city.get("event_count", 0)),
		"modifiers": city.get("modifiers", []),
		"event_log": log_tail,
		"story": city.get("story", null),
	}
	return JSON.stringify(payload)


static func _pick_raw_key(raw: Dictionary, snake_key: String, camel_key: String) -> Variant:
	var v: Variant = raw.get(snake_key, null)
	if v == null and not camel_key.is_empty():
		v = raw.get(camel_key, null)
	return v


static func deserialize_city(json_str: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(json_str)
	if parsed == null or not (parsed is Dictionary):
		return {}
	var raw: Dictionary = parsed
	if not raw.has("grid") or not (raw.grid is Array):
		return {}
	var w: int = _safe_int(raw.get("width", 0), 0)
	var h: int = _safe_int(raw.get("height", 0), 0)
	if w < 4 or w > 128 or h < 4 or h > 128:
		return {}

	var valid_terrains: Array = Constants.TERRAIN.values()
	var valid_types: Array = Constants.TILE_TYPE.values()

	var city: Dictionary = CityState.create_city(
		_safe_int(raw.get("seed", 2026), 2026),
		w,
		h,
		false,
		_safe_str(raw.get("name", "Sunvale"), "Sunvale")
	)
	city.tick = maxi(0, _safe_int(raw.get("tick", 0), 0))
	city.funds = _safe_int(raw.get("funds", Constants.INITIAL_FUNDS), Constants.INITIAL_FUNDS)
	var tax_raw: Variant = _pick_raw_key(raw, "tax_rate", "taxRate")
	city.tax_rate = clampi(_safe_int(tax_raw, int(Constants.DEFAULT_TAX_RATE)), 3, 18)

	var hist_out: Array = []
	var hist_raw: Variant = raw.get("history", [])
	if hist_raw is Array:
		for item in (hist_raw as Array):
			if item is Dictionary:
				hist_out.append(item)
	city.history = hist_out.slice(maxi(0, hist_out.size() - 36))

	var ms_out: Array = []
	var ms_raw: Variant = _pick_raw_key(raw, "completed_milestones", "completedMilestones")
	if ms_raw is Array:
		for ms_item in (ms_raw as Array):
			if ms_item is String and not (ms_item as String).is_empty():
				ms_out.append(ms_item)
	city.completed_milestones = ms_out

	var pe_raw: Variant = _pick_raw_key(raw, "pending_event", "pendingEvent")
	city.pending_event = pe_raw if (pe_raw is Dictionary and (pe_raw as Dictionary).has("id")) else null
	city.next_event_tick = maxi(0, _safe_int(_pick_raw_key(raw, "next_event_tick", "nextEventTick"), 6))
	city.event_count = maxi(0, _safe_int(_pick_raw_key(raw, "event_count", "eventCount"), 0))

	var mod_out: Array = []
	var mod_raw: Variant = raw.get("modifiers", [])
	if mod_raw is Array:
		for m_item in (mod_raw as Array):
			if m_item is Dictionary:
				mod_out.append(m_item)
	city.modifiers = mod_out

	var log_out: Array = []
	var log_raw: Variant = _pick_raw_key(raw, "event_log", "eventLog")
	if log_raw is Array:
		for l_item in (log_raw as Array):
			if l_item is Dictionary:
				log_out.append(l_item)
	city.event_log = log_out.slice(maxi(0, log_out.size() - 12))

	var story_raw: Variant = raw.get("story", null)
	if story_raw is Dictionary:
		var sd: Dictionary = story_raw
		var steps_done: Array = []
		if sd.get("steps_done", null) is Array:
			for st_it in (sd.steps_done as Array):
				if st_it is String:
					steps_done.append(st_it)
		var st_active: Variant = sd.get("active", false)
		var st_intro: Variant = sd.get("intro_seen", false)
		city["story"] = {
			"active": bool(st_active) if (st_active is bool or st_active is int or st_active is float) else false,
			"intro_seen": bool(st_intro) if (st_intro is bool or st_intro is int or st_intro is float) else false,
			"steps_done": steps_done,
			"families_arrived": maxi(0, _safe_int(sd.get("families_arrived", 0), 0)),
		}

	var oc_candidate: Variant = null
	var oc_raw: Variant = _pick_raw_key(raw, "outside_connection", "outsideConnection")
	if oc_raw is Dictionary:
		var ocd: Dictionary = oc_raw
		oc_candidate = {
			"x": _safe_int(ocd.get("x", 0), 0),
			"y": _safe_int(ocd.get("y", int(floor(float(h) * 0.5))), int(floor(float(h) * 0.5))),
			"dir": _safe_str(ocd.get("dir", "west"), "west"),
		}
	city.outside_connection = null

	var raw_grid: Array = raw.grid
	for y in range(h):
		if y >= raw_grid.size() or not (raw_grid[y] is Array):
			continue
		var raw_row: Array = raw_grid[y]
		for x in range(w):
			if x >= raw_row.size() or not (raw_row[x] is Dictionary):
				continue
			var src: Dictionary = raw_row[x]
			var dst: Dictionary = city.grid[y][x]
			var terr_s: String = _safe_str(src.get("terrain", Constants.TERRAIN.GRASS), Constants.TERRAIN.GRASS)
			dst.terrain = terr_s if valid_terrains.has(terr_s) else Constants.TERRAIN.GRASS
			dst.variant = _safe_int(src.get("variant", 0), 0)
			var type_s: String = _safe_str(src.get("type", Constants.TILE_TYPE.EMPTY), Constants.TILE_TYPE.EMPTY)
			dst.type = type_s if valid_types.has(type_s) else Constants.TILE_TYPE.EMPTY
			dst.level = clampi(_safe_int(src.get("level", 0), 0), 0, 3)
			dst.growth = clampi(_safe_int(src.get("growth", 0), 0), 0, 100)
			var flagged_raw: Variant = _pick_raw_key(src, "outside_connection", "outsideConnection")
			var flagged_oc: bool = bool(flagged_raw) if (flagged_raw is bool or flagged_raw is int or flagged_raw is float) else false
			dst.outside_connection = false
			dst["road_tier"] = clampi(_safe_int(_pick_raw_key(src, "road_tier", "roadTier"), 0), 0, 2)
			var ts_s: String = _safe_str(_pick_raw_key(src, "transit_stop", "transitStop"), "")
			dst["transit_stop"] = ts_s if VALID_TRANSIT_STOPS.has(ts_s) else ""
			if flagged_oc and CityState.is_road_like(dst) and oc_candidate == null:
				oc_candidate = {"x": x, "y": y, "dir": "west"}
			CityState.update_tile_capacity(dst)

	# Stamp outside_connection only onto an in-bounds road-like tile
	if oc_candidate is Dictionary:
		var cx: int = int((oc_candidate as Dictionary).x)
		var cy: int = int((oc_candidate as Dictionary).y)
		var edge_t: Variant = CityState.get_tile(city, cx, cy)
		if CityState.is_road_like(edge_t):
			city.outside_connection = oc_candidate
			(edge_t as Dictionary).outside_connection = true

	# Real sunvale-city-builder JS saves omit outsideConnection: synthesize a west regional link
	if city.outside_connection == null:
		var pref_y: int = clampi(int(floor(float(h) * 0.5)), 0, h - 1)
		var best_x: int = w + 1
		var best_y: int = -1
		for x in range(w):
			if CityState.is_road_like(city.grid[pref_y][x]):
				best_x = x
				best_y = pref_y
				break
		if best_y < 0:
			var best_dist: int = h + 1
			for y in range(h):
				for x in range(w):
					if CityState.is_road_like(city.grid[y][x]):
						var d_y: int = absi(y - pref_y)
						if x < best_x or (x == best_x and d_y < best_dist):
							best_x = x
							best_y = y
							best_dist = d_y
		if best_y >= 0:
			for px in range(0, best_x):
				var lt: Dictionary = city.grid[best_y][px]
				lt.type = Constants.TILE_TYPE.BRIDGE if lt.terrain == Constants.TERRAIN.WATER else Constants.TILE_TYPE.ROAD
				lt["road_tier"] = 0
				CityState.update_tile_capacity(lt)
			var west_t: Dictionary = city.grid[best_y][0]
			west_t.outside_connection = true
			city.outside_connection = {"x": 0, "y": best_y, "dir": "west"}

	recompute_simulation_fields(city)
	return city


static func save_city_to_file(city: Dictionary, path: String = "user://sunvale_save.json") -> bool:
	var tmp_path: String = path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	var payload: String = serialize_city(city)
	f.store_string(payload)
	f.flush()
	f.close()
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(tmp_path):
		return false
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_dst)
	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		err = DirAccess.copy_absolute(abs_tmp, abs_dst)
		DirAccess.remove_absolute(abs_tmp)
	return err == OK


static func load_city_from_file(path: String = "user://sunvale_save.json") -> Variant:
	last_load_was_corrupt = false
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var content: String = f.get_as_text()
	f.close()
	var loaded: Dictionary = deserialize_city(content)
	if loaded.is_empty():
		last_load_was_corrupt = true
		var abs_src: String = ProjectSettings.globalize_path(path)
		var abs_bak: String = ProjectSettings.globalize_path(path + ".corrupt")
		DirAccess.copy_absolute(abs_src, abs_bak)
		return null
	return loaded
