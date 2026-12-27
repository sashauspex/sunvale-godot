extends RefCounted

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")

const ROAD_TIERS := {
	0: {"id": "street", "label": "Улица", "cost": 15, "bridge_cost": 60, "upkeep": 1, "bridge_upkeep": 3, "capacity": 42},
	1: {"id": "avenue", "label": "Авеню", "cost": 30, "bridge_cost": 90, "upkeep": 2, "bridge_upkeep": 5, "capacity": 80},
	2: {"id": "highway", "label": "Шоссе", "cost": 50, "bridge_cost": 130, "upkeep": 4, "bridge_upkeep": 8, "capacity": 130},
}

const STOP_META := {
	"bus": {
		"label": "Автобусная остановка",
		"unlock_milestone": "town",
		"unlock_title": "Городок (360 жит.)",
		"cost": 60,
		"upkeep": 6,
		"radius": 3,
		"traffic_reduction": 0.22,
		"pollution_reduction": 0.15,
		"happiness_bonus": 6.0,
		"land_value_bonus": 10.0,
		"ticket_per_rider": 1.2,
	},
	"tram": {
		"label": "Трамвайная остановка",
		"unlock_milestone": "city",
		"unlock_title": "Город (700 жит.)",
		"cost": 120,
		"upkeep": 12,
		"radius": 4,
		"traffic_reduction": 0.38,
		"pollution_reduction": 0.28,
		"happiness_bonus": 10.0,
		"land_value_bonus": 18.0,
		"ticket_per_rider": 1.8,
	},
}


static func get_road_tier(tile: Variant) -> int:
	if tile == null or not (tile is Dictionary):
		return 0
	return clampi(int((tile as Dictionary).get("road_tier", 0)), 0, 2)


static func get_road_capacity(tile: Dictionary) -> int:
	var tier: int = get_road_tier(tile)
	return int((ROAD_TIERS[tier] as Dictionary).capacity)


static func get_road_upkeep(tile: Dictionary) -> int:
	var tier: int = get_road_tier(tile)
	var meta: Dictionary = ROAD_TIERS[tier]
	return int(meta.bridge_upkeep) if tile.type == Constants.TILE_TYPE.BRIDGE else int(meta.upkeep)


static func get_road_build_cost(tile: Dictionary, tier: int) -> int:
	var t_clamped: int = clampi(tier, 0, 2)
	var meta: Dictionary = ROAD_TIERS[t_clamped]
	var full_cost: int = int(meta.bridge_cost) if tile.terrain == Constants.TERRAIN.WATER else int(meta.cost)
	if CityState.is_road_like(tile):
		var cur_tier: int = get_road_tier(tile)
		if t_clamped <= cur_tier:
			return 0
		var cur_meta: Dictionary = ROAD_TIERS[cur_tier]
		var cur_cost: int = int(cur_meta.bridge_cost) if tile.type == Constants.TILE_TYPE.BRIDGE else int(cur_meta.cost)
		return maxi(0, full_cost - cur_cost)
	return full_cost


static func is_stop_unlocked(city: Dictionary, kind: String) -> bool:
	if not STOP_META.has(kind):
		return false
	var req: String = str((STOP_META[kind] as Dictionary).unlock_milestone)
	var completed: Array = city.get("completed_milestones", [])
	return completed.has(req)


static func place_or_upgrade_road(city: Dictionary, x: int, y: int, tier: int) -> Dictionary:
	var tile_var: Variant = CityState.get_tile(city, x, y)
	if tile_var == null:
		return {"ok": false, "reason": "За пределами карты", "cost": 0}
	var tile: Dictionary = tile_var
	var t_clamped: int = clampi(tier, 0, 2)
	if CityState.is_road_like(tile):
		var cur_tier: int = get_road_tier(tile)
		if t_clamped <= cur_tier:
			return {"ok": false, "reason": "Здесь уже построена дорога такого же или более высокого класса", "cost": 0}
		var upg_cost: int = get_road_build_cost(tile, t_clamped)
		if int(city.funds) < upg_cost:
			return {"ok": false, "reason": "Не хватает денег в казне", "cost": upg_cost}
		city.funds = int(city.funds) - upg_cost
		tile["road_tier"] = t_clamped
		return {"ok": true, "action": "upgrade_road", "cost": upg_cost, "tile": tile}

	if tile.type != Constants.TILE_TYPE.EMPTY:
		return {"ok": false, "reason": "Сначала снесите здание", "cost": 0}
	var cost: int = get_road_build_cost(tile, t_clamped)
	if int(city.funds) < cost:
		return {"ok": false, "reason": "Не хватает денег в казне", "cost": cost}
	city.funds = int(city.funds) - cost
	if tile.terrain == Constants.TERRAIN.WATER:
		tile.type = Constants.TILE_TYPE.BRIDGE
	else:
		if tile.terrain == Constants.TERRAIN.FOREST:
			tile.terrain = Constants.TERRAIN.GRASS
		tile.type = Constants.TILE_TYPE.ROAD
	tile["road_tier"] = t_clamped
	tile.level = 0
	tile.growth = 0
	tile.population = 0
	tile.jobs = 0
	return {"ok": true, "action": "build", "cost": cost, "tile": tile}


static func place_transit_stop(city: Dictionary, x: int, y: int, kind: String) -> Dictionary:
	if not STOP_META.has(kind):
		return {"ok": false, "reason": "Неизвестный тип остановки", "cost": 0}
	var meta: Dictionary = STOP_META[kind]
	if not is_stop_unlocked(city, kind):
		return {"ok": false, "reason": "Откроется на статусе %s" % str(meta.unlock_title), "cost": 0}
	var tile_var: Variant = CityState.get_tile(city, x, y)
	if tile_var == null:
		return {"ok": false, "reason": "За пределами карты", "cost": 0}
	var tile: Dictionary = tile_var
	if not CityState.is_road_like(tile):
		return {"ok": false, "reason": "Остановку можно ставить только на дорогу", "cost": 0}
	if not bool(tile.connected):
		return {"ok": false, "reason": "Дорога должна быть подключена к внешнему миру", "cost": 0}
	var existing_stop: String = str(tile.get("transit_stop", ""))
	if existing_stop == kind:
		return {"ok": false, "reason": "Здесь уже есть такая остановка", "cost": 0}
	if not existing_stop.is_empty():
		return {"ok": false, "reason": "Сначала снесите текущую остановку", "cost": 0}
	var cost: int = int(meta.cost)
	if int(city.funds) < cost:
		return {"ok": false, "reason": "Не хватает денег в казне", "cost": cost}
	city.funds = int(city.funds) - cost
	tile["transit_stop"] = kind
	return {"ok": true, "action": "build_stop", "cost": cost, "tile": tile}


static func _order_stops_nearest(stops: Array) -> Array:
	if stops.size() <= 2:
		return stops.duplicate()
	var remaining: Array = stops.duplicate()
	var ordered: Array = [remaining.pop_front()]
	while not remaining.is_empty():
		var last: Dictionary = ordered[ordered.size() - 1]
		var lx: int = int(last.x)
		var ly: int = int(last.y)
		var best_idx: int = 0
		var best_dist: int = 1000000
		for i in range(remaining.size()):
			var cand: Dictionary = remaining[i]
			var dist: int = absi(int(cand.x) - lx) + absi(int(cand.y) - ly)
			if dist < best_dist:
				best_dist = dist
				best_idx = i
		ordered.append(remaining.pop_at(best_idx))
	return ordered


static func _bfs_road_path(city: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	var w: int = int(city.width)
	var h: int = int(city.height)
	var total: int = w * h
	var visited := PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var parent := PackedInt32Array()
	parent.resize(total)
	parent.fill(-1)

	var start_idx: int = a.y * w + a.x
	var target_idx: int = b.y * w + b.x
	visited[start_idx] = 1
	var q: Array = [start_idx]
	var head: int = 0
	while head < q.size():
		var cur: int = int(q[head])
		head += 1
		if cur == target_idx:
			var out: Array = []
			var p: int = cur
			while p != -1:
				out.push_front(Vector2i(p % w, int(p / w)))
				p = parent[p]
			return out
		var cx: int = cur % w
		var cy: int = int(cur / w)
		for d in CityState.DIRS:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			var nb: Variant = CityState.get_tile(city, nx, ny)
			if not CityState.is_road_like(nb) or not bool(nb.connected):
				continue
			var nidx: int = ny * w + nx
			if visited[nidx] != 0:
				continue
			visited[nidx] = 1
			parent[nidx] = cur
			q.append(nidx)
	return []


static func recompute_transit(city: Dictionary) -> Dictionary:
	var w: int = int(city.width)
	var h: int = int(city.height)
	var bus_stops: Array = []
	var tram_stops: Array = []

	for y in range(h):
		for x in range(w):
			var t: Dictionary = city.grid[y][x]
			t["transit_covered"] = false
			t["transit_bonus"] = 0.0
			t["land_value_bonus"] = 0.0
			var stop_k: String = str(t.get("transit_stop", ""))
			if stop_k == "bus" and CityState.is_road_like(t) and bool(t.connected):
				bus_stops.append(t)
			elif stop_k == "tram" and CityState.is_road_like(t) and bool(t.connected):
				tram_stops.append(t)

	var all_routes: Array = []
	var upkeep: int = 0
	var riders_f: float = 0.0
	var ticket_rev_f: float = 0.0
	var best_traffic_red := {}
	var best_pol_red := {}
	var traffic_targets := {}
	var pol_targets := {}
	var best_fare_by_tile := {}

	for spec in [{"kind": "bus", "stops": bus_stops}, {"kind": "tram", "stops": tram_stops}]:
		var kind: String = str(spec.kind)
		var stops: Array = spec.stops
		if stops.is_empty():
			continue
		var meta: Dictionary = STOP_META[kind]
		var rad: int = int(meta.radius)
		var traff_red: float = float(meta.traffic_reduction)
		var pol_red: float = float(meta.pollution_reduction)
		var hap_b: float = float(meta.happiness_bonus)
		var lv_b: float = float(meta.land_value_bonus)
		var fare: float = float(meta.ticket_per_rider)
		upkeep += stops.size() * int(meta.upkeep)

		# Connect stops sequentially (nearest-neighbor loop) along connected roads
		var route_active: bool = false
		if stops.size() >= 2:
			var ordered_stops := _order_stops_nearest(stops)
			var route_path: Array = []
			for i in range(ordered_stops.size()):
				var s_a: Dictionary = ordered_stops[i]
				var s_b: Dictionary = ordered_stops[(i + 1) % ordered_stops.size()]
				var seg := _bfs_road_path(city, Vector2i(int(s_a.x), int(s_a.y)), Vector2i(int(s_b.x), int(s_b.y)))
				for pt in seg:
					if route_path.is_empty() or route_path[route_path.size() - 1] != pt:
						route_path.append(pt)
			# Avoid stalling for a full segment when closing loop back onto start stop
			if route_path.size() >= 2 and route_path[route_path.size() - 1] == route_path[0]:
				route_path.pop_back()
			if route_path.size() >= 2:
				route_active = true
				all_routes.append({"kind": kind, "path": route_path})

		for s_tile in stops:
			var sx: int = int(s_tile.x)
			var sy: int = int(s_tile.y)
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					var dist: float = sqrt(float(dx * dx + dy * dy))
					if dist > float(rad) + 0.25:
						continue
					var nt: Variant = CityState.get_tile(city, sx + dx, sy + dy)
					if nt == null:
						continue
					nt["transit_covered"] = true
					nt["transit_bonus"] = maxf(float(nt.get("transit_bonus", 0.0)), hap_b)
					nt["land_value_bonus"] = maxf(float(nt.get("land_value_bonus", 0.0)), lv_b)
					var tkey := "%d,%d" % [int(nt.x), int(nt.y)]
					if CityState.is_road_like(nt):
						best_traffic_red[tkey] = maxf(float(best_traffic_red.get(tkey, 0.0)), traff_red)
						traffic_targets[tkey] = nt
					else:
						best_pol_red[tkey] = maxf(float(best_pol_red.get(tkey, 0.0)), pol_red)
						pol_targets[tkey] = nt
					# Ticket fares require an active route (>=2 connected stops) and road-connected housing
					if route_active and nt.type == Constants.TILE_TYPE.RESIDENTIAL and bool(nt.connected):
						var rp: int = int(nt.population)
						var prev: Dictionary = best_fare_by_tile.get(tkey, {"pop": 0, "fare": 0.0})
						best_fare_by_tile[tkey] = {
							"pop": rp,
							"fare": maxf(float(prev.fare), fare),
						}

	# Count each covered connected residential tile once (55% commuter ridership share)
	for fk in best_fare_by_tile.keys():
		var entry: Dictionary = best_fare_by_tile[fk]
		var est_riders: float = float(int(entry.pop)) * 0.55
		riders_f += est_riders
		ticket_rev_f += est_riders * float(entry.fare)

	# Apply strongest stop reduction once per covered tile (no multiplicative stacking)
	for tk in best_traffic_red.keys():
		var rt: Dictionary = traffic_targets[tk]
		rt.traffic = int(floor(float(int(rt.traffic)) * (1.0 - float(best_traffic_red[tk]))))
	for pk in best_pol_red.keys():
		var pt_tile: Dictionary = pol_targets[pk]
		pt_tile.pollution = maxf(0.0, float(pt_tile.pollution) * (1.0 - float(best_pol_red[pk])))

	city["transit_routes"] = all_routes
	return {
		"bus_stops": bus_stops.size(),
		"tram_stops": tram_stops.size(),
		"routes": all_routes.size(),
		"riders": int(roundf(riders_f)),
		"revenue": int(floor(ticket_rev_f + 0.5)),
		"upkeep": upkeep,
	}
