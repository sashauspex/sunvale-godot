extends SceneTree

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const CityRenderer3D = preload("res://src/city_renderer_3d.gd")

var _failed: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed = true
		printerr("FAIL: " + msg)
		quit(1)


func _init() -> void:
	# 1. Road-facing orientation prefers connected road and maps S/E/N/W accurately
	var city := Sim.create_city(2026, 24, 18, false)
	# Place connected road south of (5, 8)
	var rs: Dictionary = CityState.get_tile(city, 5, 9)
	rs.terrain = Constants.TERRAIN.GRASS
	rs.type = Constants.TILE_TYPE.ROAD
	rs.connected = true
	_assert(is_equal_approx(CityRenderer3D.get_road_facing_yaw(city, 5, 8), 0.0), "facing south road = 0")

	# Disconnected east road must not override connected south road
	var re: Dictionary = CityState.get_tile(city, 6, 8)
	re.terrain = Constants.TERRAIN.GRASS
	re.type = Constants.TILE_TYPE.ROAD
	re.connected = false
	_assert(is_equal_approx(CityRenderer3D.get_road_facing_yaw(city, 5, 8), 0.0), "prefers connected south over disconnected east")

	# Only connected east road
	rs.connected = false
	re.connected = true
	_assert(is_equal_approx(CityRenderer3D.get_road_facing_yaw(city, 5, 8), PI * 0.5), "facing east road = PI/2")

	# Only connected north road
	re.connected = false
	var rn: Dictionary = CityState.get_tile(city, 5, 7)
	rn.terrain = Constants.TERRAIN.GRASS
	rn.type = Constants.TILE_TYPE.ROAD
	rn.connected = true
	_assert(is_equal_approx(CityRenderer3D.get_road_facing_yaw(city, 5, 8), PI), "facing north road = PI")

	# Only connected west road
	rn.connected = false
	var rw: Dictionary = CityState.get_tile(city, 4, 8)
	rw.terrain = Constants.TERRAIN.GRASS
	rw.type = Constants.TILE_TYPE.ROAD
	rw.connected = true
	_assert(is_equal_approx(CityRenderer3D.get_road_facing_yaw(city, 5, 8), -PI * 0.5), "facing west road = -PI/2")

	# 2. Height-aware and color-coded 3D alert beacon specs
	var healthy := {
		"type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 2, "connected": true, "powered": true, "power_overload": false, "service_overloaded": false,
	}
	_assert(CityRenderer3D.get_alert_beacon_spec(healthy).is_empty(), "healthy zone has no beacon")

	var disc := {
		"type": Constants.TILE_TYPE.RESIDENTIAL,
		"level": 0, "connected": false, "powered": false, "power_overload": false, "service_overloaded": false,
	}
	var spec_d := CityRenderer3D.get_alert_beacon_spec(disc)
	_assert(str(spec_d.get("reason", "")) == "disconnected", "disconnected beacon reason")
	_assert(is_equal_approx(float(spec_d.get("y", 0.0)), 0.72), "lv0 beacon height 0.72")

	var brownout := {
		"type": Constants.TILE_TYPE.COMMERCIAL,
		"level": 3, "connected": true, "powered": false, "power_overload": true, "service_overloaded": false,
	}
	var spec_b := CityRenderer3D.get_alert_beacon_spec(brownout)
	_assert(str(spec_b.get("reason", "")) == "power_overload", "brownout beacon reason")
	_assert(float(spec_b.get("y", 0.0)) >= 2.4, "lv3 beacon clears tall commercial roof")

	var unpow := {
		"type": Constants.TILE_TYPE.INDUSTRIAL,
		"level": 1, "connected": true, "powered": false, "power_overload": false, "service_overloaded": false,
	}
	_assert(str(CityRenderer3D.get_alert_beacon_spec(unpow).get("reason", "")) == "unpowered", "unpowered beacon reason")

	var srv_over := {
		"type": Constants.TILE_TYPE.POWER,
		"level": 0, "connected": true, "powered": true, "power_overload": false, "service_overloaded": true,
	}
	var spec_s := CityRenderer3D.get_alert_beacon_spec(srv_over)
	_assert(str(spec_s.get("reason", "")) == "service_overloaded", "overloaded turbine beacon reason")
	_assert(float(spec_s.get("y", 0.0)) >= 2.5, "turbine beacon sits above nacelle")

	# 3. Tile signature changes on overload flags, conn_road_mask, and tram rails
	var rend := CityRenderer3D.new()
	var zt: Dictionary = CityState.get_tile(city, 5, 8)
	zt.type = Constants.TILE_TYPE.RESIDENTIAL
	zt.level = 1
	var sig0 := rend._compute_tile_sig(city, 5, 8)
	zt.power_overload = true
	var sig1 := rend._compute_tile_sig(city, 5, 8)
	_assert(sig1 != sig0, "sig changes on power_overload")
	zt.clinic_overload = true
	var sig2 := rend._compute_tile_sig(city, 5, 8)
	_assert(sig2 != sig1, "sig changes on clinic_overload")
	rw.connected = false
	var sig3 := rend._compute_tile_sig(city, 5, 8)
	_assert(sig3 != sig2, "sig changes on neighbor road connection change")
	rend._tram_rail_tiles["5,8"] = true
	var sig4 := rend._compute_tile_sig(city, 5, 8)
	_assert(sig4 != sig3, "sig changes on tram rail membership")

	# 4. Crosswalk & stop shelter clearances and tram lane alignment
	for t_lvl in [0, 1, 2]:
		var rw_half: float = (1.06 if t_lvl == 0 else (1.38 if t_lvl == 1 else 1.66)) * 0.5
		var cw: Dictionary = CityRenderer3D.get_crosswalk_layout(t_lvl)
		var cw_in: float = float(cw.offset) - float(cw.bar_len) * 0.5
		var cw_out: float = float(cw.offset) + float(cw.bar_len) * 0.5
		_assert(cw_in >= rw_half - 0.005, "crosswalk tier %d clears crossing asphalt" % t_lvl)
		_assert(cw_out <= 1.0, "crosswalk tier %d stays within tile bounds" % t_lvl)
		var sl: Dictionary = CityRenderer3D.get_stop_shelter_layout(t_lvl)
		var sh_in: float = float(sl.offset) - float(sl.depth) * 0.5
		var sh_out: float = float(sl.offset) + float(sl.depth) * 0.5
		_assert(sh_in >= rw_half - 0.005, "shelter tier %d clears road asphalt" % t_lvl)
		_assert(sh_out <= 1.0, "shelter tier %d stays within tile bounds" % t_lvl)
	_assert(is_equal_approx(CityRenderer3D.get_transit_lane_offset("tram"), 0.0), "tram centered on steel rails")
	_assert(CityRenderer3D.get_transit_lane_offset("bus") > 0.2, "bus uses right-hand lane")

	# 5. Extended river path, boat edge culling, and connected road cache
	var raw_rp: Array = [Vector3(24.0, -0.1, 1.0), Vector3(24.2, -0.1, 3.0), Vector3(24.0, -0.1, 35.0)]
	var ext_rp: Array = CityRenderer3D.extend_river_path(raw_rp, 3.6)
	_assert(ext_rp.size() == 5, "extend_river_path prepends and appends endpoints")
	_assert((ext_rp[0] as Vector3).z < -2.0, "north river extension exits north diorama edge")
	_assert((ext_rp[4] as Vector3).z > 38.0, "south river extension exits south diorama edge")
	_assert(not CityRenderer3D.is_river_boat_visible(-2.0, 36.0), "boat hidden north of diorama")
	_assert(CityRenderer3D.is_river_boat_visible(18.0, 36.0), "boat visible inside diorama")
	_assert(not CityRenderer3D.is_river_boat_visible(38.0, 36.0), "boat hidden south of diorama")

	var nav_city := Sim.create_city(2026, 24, 18, true)
	var iso: Dictionary = CityState.get_tile(nav_city, 20, 2)
	iso.terrain = Constants.TERRAIN.GRASS
	iso.type = Constants.TILE_TYPE.ROAD
	Sim.recompute_simulation_fields(nav_city)
	rend._refresh_nav_caches(nav_city)
	_assert(rend._cached_roads.size() > rend._cached_connected_roads.size(), "isolated road excluded from _cached_connected_roads")

	# 6. Story camp & pier landmarks auto-hide when built over
	var st_city := Sim.create_story_city(2026)
	var scy: int = int(st_city.outside_connection.y)
	_assert(not CityRenderer3D.should_hide_story_camp(st_city, scy), "story camp visible on empty tiles")
	CityState.get_tile(st_city, 1, scy - 1).type = Constants.TILE_TYPE.RESIDENTIAL
	_assert(CityRenderer3D.should_hide_story_camp(st_city, scy), "story camp hides when (1, cy-1) is built")
	var pier_pt := Vector2i(14, mini(17, scy + 1))
	CityState.get_tile(st_city, pier_pt.x, pier_pt.y).terrain = Constants.TERRAIN.WATER
	CityState.get_tile(st_city, pier_pt.x, pier_pt.y).type = Constants.TILE_TYPE.EMPTY
	_assert(not CityRenderer3D.should_hide_story_pier(st_city, pier_pt), "story pier visible over clear river")
	CityState.get_tile(st_city, pier_pt.x, pier_pt.y).type = Constants.TILE_TYPE.BRIDGE
	_assert(CityRenderer3D.should_hide_story_pier(st_city, pier_pt), "story pier hides when bridge placed on pier tile")

	# 7. MSAA cap on WebGL preserves smooth 2X while desktop retains 4X
	_assert(CityRenderer3D.get_target_msaa(0, false) == Viewport.MSAA_DISABLED, "low quality disables MSAA")
	_assert(CityRenderer3D.get_target_msaa(1, false) == Viewport.MSAA_2X, "medium quality uses 2X")
	_assert(CityRenderer3D.get_target_msaa(2, false) == Viewport.MSAA_4X, "high desktop quality uses 4X")
	_assert(CityRenderer3D.get_target_msaa(2, true) == Viewport.MSAA_2X, "high WebGL quality caps at 2X")

	# 8. Gateway gantry clearance & bridge pedestrian sidewalk inside railings
	var gw := CityRenderer3D.get_gateway_gantry_layout()
	var post_half: float = float(gw.post_offset_z)
	var board_half: float = float(gw.board_width_z) * 0.5
	_assert(post_half > 0.85 and post_half <= 1.12, "gateway gantry posts flank avenue cleanly")
	_assert(board_half <= post_half + 0.08, "gateway signboard stays inside gantry span without intruding on tent")
	_assert(float(gw.board_y) - float(gw.board_height) * 0.5 >= 1.2, "gateway gantry clears buses/trams")
	var bridge_st := {"type": Constants.TILE_TYPE.BRIDGE, "road_tier": 0}
	var street_st := {"type": Constants.TILE_TYPE.ROAD, "road_tier": 0}
	var hwy_st := {"type": Constants.TILE_TYPE.ROAD, "road_tier": 2}
	_assert(CityRenderer3D.get_sidewalk_offset(bridge_st) < 0.56, "bridge pedestrians stay inside railings")
	_assert(CityRenderer3D.get_sidewalk_offset(street_st) >= 0.58, "street pedestrians walk on curb")
	_assert(CityRenderer3D.get_sidewalk_offset(hwy_st) >= 0.85, "highway pedestrians walk on outer shoulder")

	# 9. Task 2: west-entry car teleport guard, dusk headlight beam alpha, transit vehicle count
	var stranded_car := {"x": 0, "y": 9, "tx": 0, "ty": 9, "progress": -6.0, "exiting": false}
	var seg_fix := CityRenderer3D.resolve_car_segment(stranded_car, 2.0)
	_assert((seg_fix.dir as Vector3).x > 1.5, "stranded entering car keeps eastbound direction vector")
	var pos_fix: Vector3 = (seg_fix.p0 as Vector3).lerp(seg_fix.p1 as Vector3, -6.0)
	_assert(pos_fix.x < -10.0, "stranded entering car approaches smoothly from west highway")
	_assert(is_equal_approx(CityRenderer3D.get_headlight_beam_alpha(0.0), 0.0), "headlight beams off in bright daylight")
	_assert(CityRenderer3D.get_headlight_beam_alpha(0.85) > 0.18, "headlight beams glow at dusk")
	_assert(CityRenderer3D.get_transit_vehicle_count(1) == 0, "short path (<2) spawns 0 vehicles")
	_assert(CityRenderer3D.get_transit_vehicle_count(4) == 1, "medium path spawns 1 vehicle")
	_assert(CityRenderer3D.get_transit_vehicle_count(8) == 2, "long path (>=8) spawns 2 spaced vehicles")

	# 10. Task 5: cumulative drag preview marks unaffordable tail red
	var drag_city := Sim.create_city(2026, 24, 18, false)
	drag_city.funds = 40
	for dx in [2, 3, 4]:
		CityState.get_tile(drag_city, dx, 5).terrain = Constants.TERRAIN.GRASS
	var prev_res := CityRenderer3D.evaluate_drag_previews(drag_city, [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5)], Constants.TOOLS.ROAD)
	_assert(prev_res.size() == 3, "evaluate_drag_previews returns entry per valid tile")
	_assert(bool(prev_res[0].ok) and bool(prev_res[1].ok), "first two roads ($30 <= $40) preview green")
	_assert(not bool(prev_res[2].ok), "third road ($45 > $40) previews red")

	# 11. Run 7 Task 1: plinth below riverbed, bitmap gateway sign texture, residential lot clearance
	var pb := CityRenderer3D.get_diorama_plinth_bounds()
	_assert(float(pb.top_y) <= -0.50, "diorama plinth top clears riverbed bottom (-0.49)")
	_assert(float(pb.bottom_y) <= -2.02, "diorama plinth bottom seats into valley floor (-2.02)")
	var sign_tex := CityRenderer3D.build_gateway_sign_texture()
	_assert(sign_tex != null and sign_tex.get_width() >= 256 and sign_tex.get_height() >= 48, "bitmap gateway sign texture generated")
	for lvl in [1, 2]:
		var hs_list := CityRenderer3D.get_residential_layout(lvl, 0)
		var rects: Array = []
		for h_it in hs_list:
			var hp: Vector3 = h_it.pos
			var fp: Vector2 = h_it.fp
			var rot_h: float = float(h_it.rot)
			var is_rot90: bool = absf(absf(rot_h) - PI * 0.5) < 0.05
			var rw_x: float = (fp.y + 0.16) * 0.5 if is_rot90 else (fp.x + 0.16) * 0.5
			var rw_z: float = (fp.x + 0.16) * 0.5 if is_rot90 else (fp.y + 0.16) * 0.5
			var min_x: float = hp.x - rw_x
			var max_x: float = hp.x + rw_x
			var min_z: float = hp.z - rw_z
			var max_z: float = hp.z + rw_z
			_assert(min_x >= -0.85 and max_x <= 0.85 and min_z >= -0.85 and max_z <= 0.85, "lv%d house roof stays inside fence" % lvl)
			rects.append(Rect2(min_x, min_z, max_x - min_x, max_z - min_z))
		for ai in range(rects.size()):
			for bi in range(ai + 1, rects.size()):
				_assert(not (rects[ai] as Rect2).intersects(rects[bi] as Rect2), "lv%d houses %d and %d roofs do not overlap" % [lvl, ai, bi])

	# 12. Run 7 Task 2: tram-neighbor sig invalidation & bridge/water surface heights
	var sig_tram_a := rend._compute_tile_sig(city, 5, 8)
	rend._tram_rail_tiles["5,7"] = true
	var sig_tram_b := rend._compute_tile_sig(city, 5, 8)
	_assert(sig_tram_a != sig_tram_b, "sig changes when neighbor tram rail toggles")
	rend._tram_rail_tiles.erase("5,7")
	_assert(is_equal_approx(CityRenderer3D.get_tile_surface_y({"type": Constants.TILE_TYPE.BRIDGE, "terrain": Constants.TERRAIN.WATER}), 0.22), "bridge surface height = 0.22")
	_assert(is_equal_approx(CityRenderer3D.get_tile_surface_y({"type": Constants.TILE_TYPE.EMPTY, "terrain": Constants.TERRAIN.WATER}), -0.11), "water surface height = -0.11")
	_assert(is_equal_approx(CityRenderer3D.get_tile_surface_y({"type": Constants.TILE_TYPE.EMPTY, "terrain": Constants.TERRAIN.GRASS}), 0.04), "grass surface height = 0.04")

	# 13. Run 7 Task 3: midnight sun fade & river boat arc-length parameterization
	_assert(is_equal_approx(CityRenderer3D.get_midnight_sun_scale(0.0), 0.0), "midnight sun energy faded at t=0.0")
	_assert(CityRenderer3D.get_midnight_sun_scale(0.99) < 0.25, "midnight sun energy fading at t=0.99")
	_assert(is_equal_approx(CityRenderer3D.get_midnight_sun_scale(0.5), 1.0), "daylight sun energy full at t=0.5")
	_assert(is_equal_approx(CityRenderer3D.get_midnight_sun_scale(0.72), 1.0), "sunset sun energy full at t=0.72")
	var arc_d := CityRenderer3D.compute_river_arc_lengths([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 3.0), Vector3(4.0, 0.0, 3.0)])
	_assert(is_equal_approx(float(arc_d.total), 7.0), "river arc length sums segments accurately")
	_assert((arc_d.cum as Array).size() == 3 and is_equal_approx(float(arc_d.cum[1]), 3.0), "cumulative arc table matches waypoint distances")

	rend.free()

	if _failed:
		quit(1)
		return
	print("ALL RENDERER LOGIC TESTS PASSED")
	quit(0)
