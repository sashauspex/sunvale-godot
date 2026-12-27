extends Node3D

const Constants = preload("res://src/constants.gd")
const MapGen = preload("res://src/map_gen.gd")
const CityState = preload("res://src/city_state.gd")
const Transit = preload("res://src/transit.gd")

const TILE_SIZE: float = 2.0

const GRASS_SHADES := [
	Color("#597c4a"),
	Color("#557748"),
	Color("#5d804d"),
	Color("#537446"),
	Color("#608350"),
	Color("#577a49"),
]

const ROOF_COLORS := [
	Color("#b5654a"), # red
	Color("#5d6d7e"), # blue
	Color("#7a5c4f"), # purple
	Color("#6b7f6e"), # turquoise
]

const AWNING_COLORS := [
	Color("#7d94a6"),
	Color("#6b7f6e"),
	Color("#b0766a"),
	Color("#8a7f6a"),
]

const CAR_PALETTE := [
	Color("#e8e6e1"),
	Color("#b5654a"),
	Color("#c9a86a"),
	Color("#7d94a6"),
	Color("#b0764a"),
	Color("#6e6259"),
	Color("#7a8b7f"),
]

const FLOWER_COLORS := [
	Color("#e6d9a8"),
	Color("#d9b8b0"),
	Color("#efe9dc"),
	Color("#d9a7b4"),
]

const GREEN_FOLIAGE := [
	Color("#4a7a45"),
	Color("#578a4e"),
	Color("#67975a"),
]

const PINK_FOLIAGE := [
	Color("#c99aa6"),
	Color("#d4aab4"),
	Color("#ddbcc2"),
	Color("#ecd9dc"),
]

const PEDESTRIAN_COATS := [
	Color("#4a5d6e"),
	Color("#7d5c4e"),
	Color("#5c6e58"),
	Color("#9e8b70"),
	Color("#6e5e6e"),
	Color("#a36b54"),
	Color("#d4ccb8"),
]

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var camera: Camera3D

var diorama_root: Node3D
var tiles_root: Node3D
var overlay_root: Node3D
var cars_root: Node3D
var transit_root: Node3D
var people_root: Node3D
var boats_root: Node3D
var birds_root: Node3D
var scaffolds_root: Node3D
var fx_root: Node3D
var cursor_root: Node3D

# Orbit / Pan / Zoom camera rig state
var camera_target: Vector3 = Vector3(16.0, 0.0, 18.5)
var cam_yaw: float = deg_to_rad(-28.0)
var cam_pitch: float = deg_to_rad(36.0)
var cam_distance: float = 14.5

var _tile_nodes: Array = []
var _tile_sigs: Array = []
var _tile_levels: Array = []
var _initial_sync_done: bool = false

var _turbine_rotors: Array = []
var _smoke_puffs: Array = []
var _fountain_jets: Array = []
var _alert_beacons: Array = []
var _river_path: Array = []
var _river_boats: Array = []
var _birds: Array = []
var _active_scaffolds: Array = []
var _firework_bursts: Array = []
var _cloud_shadow_mesh: MeshInstance3D

var cars: Array = []
var _car_nodes: Array = []
var _transit_nodes: Array = []
var _transit_states: Array = []
var people: Array = []
var _people_nodes: Array = []
var _cached_roads: Array = []
var _cached_connected_roads: Array = []
var _cached_walkways: Array = []
var _world_h_cache: float = float(Constants.GRID_HEIGHT) * TILE_SIZE
var _campfire_flames: Array = []
var _campfire_smoke: Array = []
var _camp_flags: Array = []
var _last_growth_count: int = 0
var _rng := RandomNumberGenerator.new()

# Cached materials
var _mat_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _nrm_cache: Dictionary = {}
var _box_mesh_cache: Dictionary = {}
var _cyl_mesh_cache: Dictionary = {}
var _sphere_mesh_cache: Dictionary = {}
var _prism_mesh_cache: Dictionary = {}
var _foliage_shader: Shader
var _water_mat: ShaderMaterial
var _win_lit_mat: StandardMaterial3D
var _win_unlit_mat: StandardMaterial3D
var _win_lit_mats: Array = []
var _win_slot_counter: int = 0
var _headlight_mat: StandardMaterial3D
var _headlight_beam_mat: StandardMaterial3D
var _taillight_mat: StandardMaterial3D
var _lamp_bulb_mat: StandardMaterial3D
var _lamp_pool_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _house_smoke_mat: StandardMaterial3D
var _smoke_stage_mats: Array = []
var _house_smoke_stage_mats: Array = []
var _tram_rail_tiles: Dictionary = {}
var _cursor_mat: StandardMaterial3D
var _preview_ok_mat: StandardMaterial3D
var _preview_bad_mat: StandardMaterial3D
var _radius_mat: StandardMaterial3D
var _sky_mat: ShaderMaterial
var _ambient_particles: CPUParticles3D
var _ambient_particles_mat: StandardMaterial3D
var _story_boat: Node3D
var _story_camp_group: Node3D
var _story_camp_cy: int = -1
var _story_pier_group: Node3D
var _story_pier_tile: Vector2i = Vector2i(-1, -1)
var _boat_base_y: float = -0.06
var _quality_level: int = 2
var _max_people_cap: int = 72
var _max_cars_cap: int = 55
var _river_cum_len: Array = []
var _river_total_len: float = 0.0
var _fountain_sprays: Array = []

# Day/sunset cycle & seasonal state (Issue #2 owner checklist)
var day_cycle_enabled: bool = true
var _time_of_day: float = 0.72 # starts at approved muted golden sunset
var _day_cycle_speed: float = 1.0 / 96.0
var _evening_factor: float = 0.72
var _current_season: int = 1 # 0=spring, 1=summer, 2=autumn, 3=winter
var _house_smoke_puffs: Array = []
var _season_garlands: Array = []
var _foliage_base_colors: Dictionary = {}
var _grass_base_colors: Dictionary = {}
var _roof_base_colors: Dictionary = {}


func _init() -> void:
	_rng.randomize()


func _ready() -> void:
	_generate_procedural_textures()
	_init_shared_materials()
	_setup_environment_and_lights()
	_setup_camera()

	diorama_root = Node3D.new()
	diorama_root.name = "DioramaRoot"
	add_child(diorama_root)

	tiles_root = Node3D.new()
	tiles_root.name = "TilesRoot"
	add_child(tiles_root)

	overlay_root = Node3D.new()
	overlay_root.name = "OverlayRoot"
	add_child(overlay_root)

	cars_root = Node3D.new()
	cars_root.name = "CarsRoot"
	add_child(cars_root)

	transit_root = Node3D.new()
	transit_root.name = "TransitRoot"
	add_child(transit_root)

	people_root = Node3D.new()
	people_root.name = "PeopleRoot"
	add_child(people_root)

	boats_root = Node3D.new()
	boats_root.name = "BoatsRoot"
	add_child(boats_root)

	birds_root = Node3D.new()
	birds_root.name = "BirdsRoot"
	add_child(birds_root)

	scaffolds_root = Node3D.new()
	scaffolds_root.name = "ScaffoldsRoot"
	add_child(scaffolds_root)

	fx_root = Node3D.new()
	fx_root.name = "FxRoot"
	add_child(fx_root)

	cursor_root = Node3D.new()
	cursor_root.name = "CursorRoot"
	add_child(cursor_root)

	_setup_ambient_particles()
	_setup_cloud_shadows()
	_setup_birds()
	_apply_camera_transform()


static func tile_hash(x: int, y: int, salt: int = 0) -> int:
	var h: int = MapGen.Mulberry32._s32((x + 11) * 374761393 + (y + 17) * 668265263 + (salt + 1) * 2147483647)
	h = MapGen.Mulberry32._imul(h ^ (MapGen.Mulberry32._u32(h) >> 13), 1274126177)
	return MapGen.Mulberry32._u32(h ^ (MapGen.Mulberry32._u32(h) >> 16))


func _make_noise_pair(tex_key: String, size_px: int, seed_val: int, freq: float, contrast: float, bump_strength: float, pattern: String = "noise") -> void:
	var img_h := Image.create_empty(size_px, size_px, false, Image.FORMAT_RGBA8)
	var img_a := Image.create_empty(size_px, size_px, false, Image.FORMAT_RGBA8)
	var fnl := FastNoiseLite.new()
	fnl.seed = seed_val
	fnl.frequency = freq
	for py in range(size_px):
		for px in range(size_px):
			var n: float = fnl.get_noise_2d(float(px), float(py)) * 0.5 + 0.5
			var h_val: float = n
			if pattern == "shingles":
				var row_idx: int = int(floor(float(py) / 16.0))
				var row_y: float = float(py % 16) / 16.0
				var shift: int = 8 if (row_idx % 2) == 1 else 0
				var col_x: float = float((px + shift) % 16) / 16.0
				var seam: float = 0.22 if (row_y < 0.14 or col_x < 0.10) else 1.0
				h_val = clampf((0.68 + row_y * 0.22 + (n - 0.5) * 0.16) * seam, 0.0, 1.0)
			elif pattern == "brick":
				var brow: int = int(floor(float(py) / 12.0))
				var by: float = float(py % 12) / 12.0
				var bshift: int = 12 if (brow % 2) == 1 else 0
				var bx: float = float((px + bshift) % 24) / 24.0
				var bseam: float = 0.35 if (by < 0.15 or bx < 0.08) else 1.0
				h_val = clampf((0.76 + (n - 0.5) * 0.22) * bseam, 0.0, 1.0)
			elif pattern == "stucco":
				h_val = clampf(0.84 + (n - 0.5) * 0.14, 0.0, 1.0)
			elif pattern == "stone":
				var srow: int = int(floor(float(py) / 16.0))
				var sy: float = float(py % 16) / 16.0
				var sshift: int = 10 if (srow % 2) == 1 else 0
				var sx: float = float((px + sshift) % 21) / 21.0
				var sseam: float = 0.28 if (sy < 0.13 or sx < 0.09) else 1.0
				h_val = clampf((0.72 + (n - 0.5) * 0.28) * sseam, 0.0, 1.0)
			elif pattern == "wood":
				var plank_y: float = float(py % 16) / 16.0
				var grain: float = sin(float(py) * 1.15 + n * 4.2) * 0.14 + (n - 0.5) * 0.12
				var pseam: float = 0.38 if plank_y < 0.09 else 1.0
				h_val = clampf((0.72 + grain) * pseam, 0.0, 1.0)
			elif pattern == "awning":
				var stripe_on: bool = ((px / 8) % 2) == 0
				var woven: float = 0.94 + (n - 0.5) * 0.08
				var col_s: Color = Color(0.72, 0.36, 0.28, 1.0) * woven if stripe_on else Color(0.92, 0.87, 0.78, 1.0) * woven
				col_s.a = 1.0
				img_a.set_pixel(px, py, col_s)
				img_h.set_pixel(px, py, Color(0.72 if stripe_on else 0.62, 0.72 if stripe_on else 0.62, 0.72 if stripe_on else 0.62, 1.0))
				continue
			elif pattern == "awning_slate":
				var stripe_b: bool = ((px / 8) % 2) == 0
				var woven_b: float = 0.94 + (n - 0.5) * 0.08
				var col_b: Color = Color(0.36, 0.45, 0.52, 1.0) * woven_b if stripe_b else Color(0.90, 0.86, 0.78, 1.0) * woven_b
				col_b.a = 1.0
				img_a.set_pixel(px, py, col_b)
				img_h.set_pixel(px, py, Color(0.72 if stripe_b else 0.62, 0.72 if stripe_b else 0.62, 0.72 if stripe_b else 0.62, 1.0))
				continue
			var tone: float = clampf(1.0 - contrast * 0.5 + h_val * contrast, 0.45, 1.0)
			img_a.set_pixel(px, py, Color(tone, tone, tone, 1.0))
			img_h.set_pixel(px, py, Color(h_val, h_val, h_val, 1.0))

	_tex_cache[tex_key] = ImageTexture.create_from_image(img_a)
	img_h.bump_map_to_normal_map(bump_strength)
	_nrm_cache[tex_key] = ImageTexture.create_from_image(img_h)


func _generate_procedural_textures() -> void:
	# Lightweight deterministic PBR micro-textures (swappable for assets/ later)
	_make_noise_pair("grass", 64, 101, 0.20, 0.24, 1.3, "noise")
	_make_noise_pair("asphalt", 64, 202, 0.45, 0.20, 1.8, "noise")
	_make_noise_pair("roof", 64, 303, 0.18, 0.34, 2.6, "shingles")
	_make_noise_pair("wall", 64, 404, 0.24, 0.14, 1.0, "stucco")
	_make_noise_pair("brick", 64, 505, 0.18, 0.28, 2.1, "brick")
	_make_noise_pair("stone", 64, 606, 0.22, 0.28, 2.0, "stone")
	_make_noise_pair("wood", 64, 707, 0.16, 0.26, 1.4, "wood")
	_make_noise_pair("awning_terracotta", 64, 808, 0.30, 0.10, 0.6, "awning")
	_make_noise_pair("awning_slate", 64, 909, 0.30, 0.10, 0.6, "awning_slate")


func _get_mat(key: String, color: Color, roughness: float = 0.78, metallic: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_mat_cache[key] = mat
	return mat


func _get_textured_mat(key: String, color: Color, tex_key: String, roughness: float = 0.78, metallic: float = 0.0, uv_scale: float = 1.5, normal_scale: float = 0.45) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if _tex_cache.has(tex_key):
		mat.albedo_texture = _tex_cache[tex_key]
	if _nrm_cache.has(tex_key):
		mat.normal_enabled = true
		mat.normal_texture = _nrm_cache[tex_key]
		mat.normal_scale = normal_scale
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	_mat_cache[key] = mat
	if key.begins_with("grass_pbr_") or key == "park_lawn_pbr" or key == "valley_floor":
		_grass_base_colors[key] = color
	elif key.begins_with("roof_pbr_"):
		_roof_base_colors[key] = color
	return mat


func _init_shared_materials() -> void:
	_win_lit_mat = StandardMaterial3D.new()
	_win_lit_mat.albedo_color = Color("#f2d492")
	_win_lit_mat.roughness = 0.25
	_win_lit_mat.emission_enabled = true
	_win_lit_mat.emission = Color("#e0aa5e")
	_win_lit_mat.emission_energy_multiplier = 1.65

	# 4 staggered window groups so lights switch on one by one at sunset/dusk
	_win_lit_mats.clear()
	for wi in range(4):
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color("#f2d492").lerp(Color("#e8c882"), float(wi) * 0.12)
		wm.roughness = 0.25
		wm.emission_enabled = true
		wm.emission = Color("#e0aa5e").lerp(Color("#d9984e"), float(wi) * 0.12)
		wm.emission_energy_multiplier = 1.65
		_win_lit_mats.append(wm)

	_win_unlit_mat = StandardMaterial3D.new()
	_win_unlit_mat.albedo_color = Color("#334155")
	_win_unlit_mat.roughness = 0.55

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color("#f2e4bc")
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color("#e8d9ae")
	_headlight_mat.emission_energy_multiplier = 1.8

	_taillight_mat = StandardMaterial3D.new()
	_taillight_mat.albedo_color = Color("#b84b42")
	_taillight_mat.emission_enabled = true
	_taillight_mat.emission = Color("#c75248")
	_taillight_mat.emission_energy_multiplier = 1.35

	_lamp_bulb_mat = StandardMaterial3D.new()
	_lamp_bulb_mat.albedo_color = Color("#f5ddb0")
	_lamp_bulb_mat.emission_enabled = true
	_lamp_bulb_mat.emission = Color("#e8b86a")
	_lamp_bulb_mat.emission_energy_multiplier = 2.0

	var glow_img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for gy in range(64):
		for gx in range(64):
			var dx: float = (float(gx) + 0.5) / 32.0 - 1.0
			var dy: float = (float(gy) + 0.5) / 32.0 - 1.0
			var d: float = clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var falloff: float = pow(1.0 - d, 2.2)
			glow_img.set_pixel(gx, gy, Color(1.0, 0.84, 0.56, falloff))
	_lamp_pool_mat = StandardMaterial3D.new()
	_lamp_pool_mat.albedo_texture = ImageTexture.create_from_image(glow_img)
	_lamp_pool_mat.albedo_color = Color(0.95, 0.78, 0.48, 0.22)
	_lamp_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lamp_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lamp_pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_lamp_pool_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lamp_pool_mat.render_priority = 1

	var beam_img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for by in range(32):
		var v: float = float(by) / 31.0 # 0 = far tip (-Z in PlaneMesh default), 1 = lamp base
		var fwd_fade: float = pow(v, 1.35)
		var half_w: float = lerpf(0.95, 0.22, v)
		for bx in range(32):
			var ux: float = absf((float(bx) + 0.5) / 16.0 - 1.0)
			var side_fade: float = clampf(1.0 - ux / maxf(0.05, half_w), 0.0, 1.0)
			beam_img.set_pixel(bx, by, Color(1.0, 0.90, 0.68, fwd_fade * side_fade * side_fade))
	_headlight_beam_mat = StandardMaterial3D.new()
	_headlight_beam_mat.albedo_texture = ImageTexture.create_from_image(beam_img)
	_headlight_beam_mat.albedo_color = Color(1.0, 0.90, 0.68, 0.0)
	_headlight_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headlight_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_headlight_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_headlight_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_headlight_beam_mat.render_priority = 2

	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.albedo_color = Color(0.95, 0.84, 0.78, 0.58)
	_smoke_mat.roughness = 1.0
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_stage_mats.clear()
	for sa in [0.58, 0.44, 0.30, 0.18, 0.08]:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.95, 0.86, 0.80, float(sa))
		sm.roughness = 1.0
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_stage_mats.append(sm)

	_house_smoke_mat = StandardMaterial3D.new()
	_house_smoke_mat.albedo_color = Color(0.92, 0.88, 0.84, 0.42)
	_house_smoke_mat.roughness = 1.0
	_house_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_house_smoke_stage_mats.clear()
	for ha in [0.42, 0.32, 0.22, 0.13, 0.05]:
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.92, 0.88, 0.84, float(ha))
		hm.roughness = 1.0
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_house_smoke_stage_mats.append(hm)

	_cursor_mat = StandardMaterial3D.new()
	_cursor_mat.albedo_color = Color(1.0, 0.97, 0.82, 0.85)
	_cursor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_preview_ok_mat = StandardMaterial3D.new()
	_preview_ok_mat.albedo_color = Color(0.29, 0.87, 0.50, 0.42)
	_preview_ok_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_ok_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_preview_bad_mat = StandardMaterial3D.new()
	_preview_bad_mat.albedo_color = Color(0.97, 0.32, 0.32, 0.45)
	_preview_bad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_bad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_radius_mat = StandardMaterial3D.new()
	_radius_mat.albedo_color = Color(0.38, 0.88, 0.98, 0.65)
	_radius_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_radius_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_foliage_shader = Shader.new()
	_foliage_shader.code = """
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo_color : source_color = vec4(0.34, 0.54, 0.30, 1.0);
uniform float sway_strength = 0.030;
uniform float sway_speed = 1.45;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = wpos.x * 0.65 + wpos.z * 0.55;
	float gust = sin(TIME * sway_speed + phase) + 0.35 * cos(TIME * sway_speed * 1.7 + phase * 1.3);
	// Pin base of local foliage primitives so crowns/reeds nod gently instead of sliding off trunks
	float h_mask = smoothstep(-0.18, 0.24, VERTEX.y);
	VERTEX.x += gust * sway_strength * h_mask;
	VERTEX.z += cos(TIME * (sway_speed * 0.85) + phase * 0.9) * sway_strength * 0.65 * h_mask;
}

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
}
"""

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 sky_refl_zenith : source_color = vec3(0.45, 0.54, 0.66);
uniform vec3 sky_refl_horizon : source_color = vec3(0.90, 0.72, 0.54);
uniform vec3 sun_glint_col : source_color = vec3(0.95, 0.84, 0.66);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// River current flows steadily along +Z with layered gentle ripples & analytical normals
	vec2 p = v_world_pos.xz;
	float flow = TIME * 1.15;
	float a1 = p.x * 2.8 + (p.y - flow * 1.2) * 1.85;
	float a2 = (p.y - flow * 1.65) * 3.1 - p.x * 1.9;
	float w1 = sin(a1);
	float w2 = cos(a2);
	float streak = sin(p.x * 6.2 + sin(p.y * 0.6 - flow * 0.6) * 2.2) * 0.5 + 0.5;
	float wave = clamp(0.5 + 0.32 * w1 + 0.22 * w2 + (streak - 0.5) * 0.16, 0.0, 1.0);

	// Analytical height derivative perturbs surface normal for shimmering sunset glints
	float dhdx = cos(a1) * 0.055 + sin(a2) * 0.032;
	float dhdz = cos(a1) * 0.038 - sin(a2) * 0.052;
	vec3 w_norm = normalize(vec3(-dhdx, 1.0, -dhdz));
	NORMAL = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);

	vec3 deep_col = vec3(0.09, 0.28, 0.34);
	vec3 mid_col = vec3(0.18, 0.42, 0.47);
	vec3 bright_col = vec3(0.30, 0.54, 0.56);
	vec3 col = mix(deep_col, mid_col, smoothstep(0.15, 0.65, wave));
	col = mix(col, bright_col, smoothstep(0.60, 0.95, wave) * 0.68);

	// Fresnel reflection of current dynamic sky (WebGL2 pow guard)
	float ndv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(max(1.0 - ndv, 0.0001), 3.0);
	vec3 sky_refl = mix(sky_refl_zenith, sky_refl_horizon, smoothstep(0.0, 1.0, fresnel));
	col = mix(col, sky_refl, fresnel * 0.58);

	// Subtle shoreline foam shimmer & sun glints riding the current
	float glint = smoothstep(0.86, 0.99, wave);
	float current_foam = smoothstep(0.91, 0.995, streak * (0.5 + 0.5 * w2));
	col = mix(col, vec3(0.88, 0.89, 0.86), current_foam * 0.22);
	col = mix(col, sun_glint_col, glint * 0.44);

	ALBEDO = col;
	ALPHA = 0.90;
	ROUGHNESS = 0.10 + (1.0 - wave) * 0.05;
	SPECULAR = 0.85;
}
"""
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = shader
	_water_mat.render_priority = -2


func _get_win_mat(powered: bool, slot_hint: int = -1) -> StandardMaterial3D:
	if not powered:
		return _win_unlit_mat
	if _win_lit_mats.is_empty():
		return _win_lit_mat
	var idx: int
	if slot_hint >= 0:
		idx = slot_hint % _win_lit_mats.size()
	else:
		idx = _win_slot_counter % _win_lit_mats.size()
		_win_slot_counter += 1
	return _win_lit_mats[idx]


func _get_foliage_mat(key: String, color: Color) -> ShaderMaterial:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var smat := ShaderMaterial.new()
	smat.shader = _foliage_shader
	smat.set_shader_parameter("albedo_color", color)
	_mat_cache[key] = smat
	_foliage_base_colors[key] = color
	return smat


func _setup_environment_and_lights() -> void:
	var sky_shader := Shader.new()
	sky_shader.code = """
shader_type sky;

uniform vec3 zenith_col : source_color = vec3(0.36, 0.44, 0.56);
uniform vec3 horizon_col : source_color = vec3(0.89, 0.70, 0.52);
uniform vec3 ground_tint : source_color = vec3(0.30, 0.29, 0.32);
uniform vec3 cloud_low_col : source_color = vec3(0.92, 0.78, 0.64);
uniform vec3 cloud_high_col : source_color = vec3(0.84, 0.79, 0.77);
uniform vec3 sun_halo_col : source_color = vec3(0.96, 0.78, 0.52);

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_col, zenith_col, pow(max(h, 0.0001), 0.45));
	if (dir.y < 0.0) {
		col = mix(horizon_col * 0.88, ground_tint, clamp(-dir.y * 4.0, 0.0, 1.0));
	}

	// Soft drifting high clouds in the muted sky
	if (dir.y > 0.02) {
		vec2 uv = dir.xz / (dir.y + 0.18);
		float drift = TIME * 0.012;
		float c1 = sin(uv.x * 1.4 + drift) * cos(uv.y * 1.1 - drift * 0.6);
		float c2 = sin(uv.x * 2.9 - uv.y * 1.7 + drift * 1.3);
		float cloud = smoothstep(0.22, 0.78, c1 * 0.6 + c2 * 0.4) * smoothstep(0.02, 0.20, dir.y);
		vec3 cloud_col = mix(cloud_low_col, cloud_high_col, h);
		col = mix(col, cloud_col, cloud * 0.38);
	}

	// Soft sun halo
	if (LIGHT0_ENABLED) {
		float sun_dot = max(dot(dir, LIGHT0_DIRECTION), 0.0001);
		col += sun_halo_col * pow(sun_dot, 12.0) * 0.28;
		col += vec3(1.0, 0.90, 0.72) * smoothstep(0.9965, 0.9992, sun_dot) * 0.9;
	}

	COLOR = col;
}
"""
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = sky_shader

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("#e8dcc8")
	env.ambient_light_sky_contribution = 0.66
	env.ambient_light_energy = 0.50
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.38
	env.glow_strength = 0.88
	env.glow_hdr_threshold = 1.18
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.90
	env.tonemap_exposure = 0.88
	env.adjustment_contrast = 1.03
	env.fog_enabled = true
	env.fog_light_color = Color("#d8c0a4")
	env.fog_density = 0.0036
	env.fog_sky_affect = 0.22

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Warm golden sunset sun shining from upper-left (-X, +Y, -Z) toward (+X, -Y, +Z)
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunsetSun"
	sun_light.light_color = Color("#f2c894")
	sun_light.light_energy = 1.45
	sun_light.shadow_opacity = 0.66
	sun_light.shadow_blur = 1.4
	sun_light.light_angular_distance = 1.2
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 0.04
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 82.0
	sun_light.transform.basis = Basis.looking_at(Vector3(0.66, -0.46, 0.59).normalized(), Vector3.UP)
	add_child(sun_light)

	# Soft twilight cool fill light from opposite side
	fill_light = DirectionalLight3D.new()
	fill_light.name = "TwilightFill"
	fill_light.light_color = Color("#a8b4c8")
	fill_light.light_energy = 0.28
	fill_light.shadow_enabled = false
	fill_light.transform.basis = Basis.looking_at(Vector3(-0.6, -0.7, -0.4).normalized(), Vector3.UP)
	add_child(fill_light)
	_apply_day_cycle_visuals()


func set_day_cycle_enabled(enabled: bool) -> void:
	day_cycle_enabled = enabled
	if not day_cycle_enabled:
		_time_of_day = 0.72 # snap to signature muted golden sunset
	_apply_day_cycle_visuals()


func get_time_of_day() -> float:
	return _time_of_day


func get_evening_factor() -> float:
	return _evening_factor


func get_season_index() -> int:
	return _current_season


static func get_midnight_sun_scale(t: float) -> float:
	var u: float = fposmod(t, 1.0)
	if u < 0.05:
		return smoothstep(0.0, 0.05, u)
	if u > 0.95:
		return 1.0 - smoothstep(0.95, 1.0, u)
	return 1.0


func _apply_day_cycle_visuals() -> void:
	# 4 muted realistic keyframes:
	# 0.00/1.00 = twilight dusk, 0.26 = soft misty dawn, 0.50 = natural day, 0.72 = signature golden sunset
	var t: float = fposmod(_time_of_day, 1.0)
	var zenith: Color
	var horizon: Color
	var sun_col: Color
	var sun_eng: float
	var amb_col: Color
	var amb_eng: float
	var fog_col: Color
	var expo: float
	var shadow_op: float
	var evening: float
	var sun_dir: Vector3

	if t < 0.26:
		var k: float = smoothstep(0.0, 0.26, t)
		zenith = Color(0.18, 0.23, 0.34).lerp(Color(0.38, 0.48, 0.60), k)
		horizon = Color(0.46, 0.42, 0.46).lerp(Color(0.86, 0.74, 0.62), k)
		sun_col = Color("#8fa2be").lerp(Color("#f0d1a8"), k)
		sun_eng = lerpf(0.38, 1.25, k)
		amb_col = Color("#9aa6bc").lerp(Color("#e8dfd0"), k)
		amb_eng = lerpf(0.36, 0.56, k)
		fog_col = Color("#5d6272").lerp(Color("#d4c5b2"), k)
		expo = lerpf(0.82, 0.90, k)
		shadow_op = lerpf(0.45, 0.62, k)
		evening = lerpf(1.0, 0.35, k)
		sun_dir = Vector3(-0.78, -0.22 - k * 0.28, 0.42).normalized()
	elif t < 0.50:
		var k2: float = smoothstep(0.26, 0.50, t)
		zenith = Color(0.38, 0.48, 0.60).lerp(Color(0.42, 0.54, 0.68), k2)
		horizon = Color(0.86, 0.74, 0.62).lerp(Color(0.82, 0.84, 0.86), k2)
		sun_col = Color("#f0d1a8").lerp(Color("#f5eee0"), k2)
		sun_eng = lerpf(1.25, 1.52, k2)
		amb_col = Color("#e8dfd0").lerp(Color("#e4e6e2"), k2)
		amb_eng = lerpf(0.56, 0.62, k2)
		fog_col = Color("#d4c5b2").lerp(Color("#cbd1d4"), k2)
		expo = lerpf(0.90, 0.91, k2)
		shadow_op = lerpf(0.62, 0.58, k2)
		evening = lerpf(0.35, 0.0, k2)
		sun_dir = Vector3(lerpf(-0.78, 0.12, k2), lerpf(-0.50, -0.82, k2), 0.52).normalized()
	elif t < 0.72:
		var k3: float = smoothstep(0.50, 0.72, t)
		zenith = Color(0.42, 0.54, 0.68).lerp(Color(0.36, 0.44, 0.56), k3)
		horizon = Color(0.82, 0.84, 0.86).lerp(Color(0.89, 0.70, 0.52), k3)
		sun_col = Color("#f5eee0").lerp(Color("#f2c894"), k3)
		sun_eng = lerpf(1.52, 1.45, k3)
		amb_col = Color("#e4e6e2").lerp(Color("#e8dcc8"), k3)
		amb_eng = lerpf(0.62, 0.50, k3)
		fog_col = Color("#cbd1d4").lerp(Color("#d8c0a4"), k3)
		expo = lerpf(0.91, 0.88, k3)
		shadow_op = lerpf(0.58, 0.66, k3)
		evening = lerpf(0.0, 0.72, k3)
		sun_dir = Vector3(lerpf(0.12, 0.66, k3), lerpf(-0.82, -0.46, k3), lerpf(0.52, 0.59, k3)).normalized()
	else:
		var k4: float = smoothstep(0.72, 1.0, t)
		zenith = Color(0.36, 0.44, 0.56).lerp(Color(0.18, 0.23, 0.34), k4)
		horizon = Color(0.89, 0.70, 0.52).lerp(Color(0.46, 0.42, 0.46), k4)
		sun_col = Color("#f2c894").lerp(Color("#8fa2be"), k4)
		sun_eng = lerpf(1.45, 0.38, k4)
		amb_col = Color("#e8dcc8").lerp(Color("#9aa6bc"), k4)
		amb_eng = lerpf(0.50, 0.36, k4)
		fog_col = Color("#d8c0a4").lerp(Color("#5d6272"), k4)
		expo = lerpf(0.88, 0.82, k4)
		shadow_op = lerpf(0.66, 0.45, k4)
		evening = lerpf(0.72, 1.0, k4)
		sun_dir = Vector3(lerpf(0.66, 0.82, k4), lerpf(-0.46, -0.18, k4), 0.50).normalized()

	_evening_factor = evening
	var midnight_scale: float = get_midnight_sun_scale(t)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("zenith_col", zenith)
		_sky_mat.set_shader_parameter("horizon_col", horizon)
		_sky_mat.set_shader_parameter("ground_tint", horizon.darkened(0.55))
		_sky_mat.set_shader_parameter("cloud_low_col", horizon.lerp(Color(0.95, 0.88, 0.80), 0.35))
		_sky_mat.set_shader_parameter("cloud_high_col", zenith.lerp(Color(0.88, 0.85, 0.84), 0.55))
		_sky_mat.set_shader_parameter("sun_halo_col", sun_col)

	if _water_mat != null:
		_water_mat.set_shader_parameter("sky_refl_zenith", zenith.lerp(Color(0.45, 0.54, 0.66), 0.25))
		_water_mat.set_shader_parameter("sky_refl_horizon", horizon)
		_water_mat.set_shader_parameter("sun_glint_col", sun_col.lightened(0.18))

	if sun_light != null:
		sun_light.light_color = sun_col
		sun_light.light_energy = sun_eng * midnight_scale
		sun_light.shadow_opacity = shadow_op * midnight_scale
		sun_light.transform.basis = Basis.looking_at(sun_dir, Vector3.UP)

	if fill_light != null:
		fill_light.light_energy = lerpf(0.32, 0.14, evening)

	if _cloud_shadow_mesh != null and _cloud_shadow_mesh.material_override is ShaderMaterial:
		(_cloud_shadow_mesh.material_override as ShaderMaterial).set_shader_parameter("cloud_strength", lerpf(0.11, 0.03, evening))

	if world_env != null and world_env.environment != null:
		var e: Environment = world_env.environment
		e.ambient_light_color = amb_col
		e.ambient_light_energy = amb_eng
		e.fog_light_color = fog_col
		e.tonemap_exposure = expo

	# Staggered evening windows switch on group by group (0 -> 3)
	var thresholds := [0.18, 0.34, 0.50, 0.66]
	for wi in range(_win_lit_mats.size()):
		var wm: StandardMaterial3D = _win_lit_mats[wi]
		var ramp: float = smoothstep(thresholds[wi] - 0.10, thresholds[wi] + 0.12, evening)
		wm.emission_enabled = ramp > 0.04
		wm.emission_energy_multiplier = lerpf(0.0, 1.95, ramp)
		wm.albedo_color = Color("#465668").lerp(Color("#f2d492"), ramp)

	# Streetlamps warm up gently into dusk
	if _lamp_bulb_mat != null:
		var l_ramp: float = smoothstep(0.12, 0.58, evening)
		_lamp_bulb_mat.emission_enabled = l_ramp > 0.05
		_lamp_bulb_mat.emission_energy_multiplier = lerpf(0.1, 2.45, l_ramp)
	if _lamp_pool_mat != null:
		var p_ramp: float = smoothstep(0.22, 0.85, evening)
		_lamp_pool_mat.albedo_color = Color(0.95, 0.78, 0.48, 0.30 * p_ramp)
	if _headlight_mat != null:
		var h_ramp: float = smoothstep(0.15, 0.72, evening)
		_headlight_mat.emission_energy_multiplier = lerpf(0.18, 2.25, h_ramp)
	if _headlight_beam_mat != null:
		_headlight_beam_mat.albedo_color = Color(1.0, 0.90, 0.68, get_headlight_beam_alpha(evening))
	if _taillight_mat != null:
		var t_ramp: float = smoothstep(0.15, 0.72, evening)
		_taillight_mat.emission_energy_multiplier = lerpf(0.25, 1.65, t_ramp)
	if _mat_cache.has("campfire_flame"):
		var f_ramp: float = smoothstep(0.15, 0.80, evening)
		var fm: StandardMaterial3D = _mat_cache["campfire_flame"]
		fm.emission_energy_multiplier = lerpf(0.85, 2.45, f_ramp)


func sync_season(city: Dictionary) -> void:
	var tick: int = int(city.get("tick", 0))
	# Keep baseline lush green meadow on initial untouched frame (tick < 2),
	# then reflect calendar months naturally in muted realistic tones.
	var next_season: int = 1
	if tick >= 2:
		var m: int = tick % 12
		if m >= 2 and m <= 4:
			next_season = 0 # spring
		elif m >= 5 and m <= 7:
			next_season = 1 # summer
		elif m >= 8 and m <= 10:
			next_season = 2 # autumn
		else:
			next_season = 3 # winter
	_current_season = next_season
	_apply_season_colors()


func _apply_season_colors() -> void:
	# Foliage tints (pines stay evergreen; deciduous trees shift muted ochre/amber in autumn or frost-olive in winter)
	for key in _foliage_base_colors.keys():
		var base_c: Color = _foliage_base_colors[key]
		var target_c: Color = base_c
		if str(key).begins_with("fol_sway_g") or str(key) == "fol_sway_hi_g":
			if _current_season == 0:
				target_c = base_c.lerp(Color("#6b9459"), 0.20) # fresh spring
			elif _current_season == 2:
				var autumn_col := Color("#9e7242") if (hash(key) % 2 == 0) else Color("#a8864c")
				target_c = base_c.lerp(autumn_col, 0.52) # muted autumn amber
			elif _current_season == 3:
				target_c = base_c.lerp(Color("#8c968d"), 0.42) # frosted winter olive
		elif str(key).begins_with("fol_sway_p"):
			if _current_season == 0:
				target_c = base_c.lightened(0.08) # spring bloom
			elif _current_season == 2:
				target_c = base_c.lerp(Color("#9e7a56"), 0.42)
			elif _current_season == 3:
				target_c = base_c.lerp(Color("#c6cbd0"), 0.45)
		elif str(key).begins_with("pine_sway_"):
			if _current_season == 3:
				target_c = base_c.lerp(Color("#bcc7cc"), 0.24) # light pine frost
		elif str(key) == "fol_sway_reed":
			if _current_season == 2:
				target_c = base_c.lerp(Color("#8d794a"), 0.55) # dry autumn reed
			elif _current_season == 3:
				target_c = base_c.lerp(Color("#8d876f"), 0.62) # pale winter reed
		if _mat_cache.has(key):
			var smat := _mat_cache[key] as ShaderMaterial
			if smat != null:
				smat.set_shader_parameter("albedo_color", target_c)

	# Meadow grass tints (subtle realistic shifts)
	for gkey in _grass_base_colors.keys():
		var gb: Color = _grass_base_colors[gkey]
		var gt: Color = gb
		if _current_season == 0:
			gt = gb.lerp(Color("#658c55"), 0.16)
		elif _current_season == 2:
			gt = gb.lerp(Color("#787c52"), 0.28)
		elif _current_season == 3:
			gt = gb.lerp(Color("#909a90"), 0.34)
		if _mat_cache.has(gkey):
			var gm := _mat_cache[gkey] as StandardMaterial3D
			if gm != null:
				gm.albedo_color = gt

	# Gentle frost dust on roofs during winter
	for rkey in _roof_base_colors.keys():
		var rb: Color = _roof_base_colors[rkey]
		var rt: Color = rb.lerp(Color("#cfd5d9"), 0.32) if _current_season == 3 else rb
		if _mat_cache.has(rkey):
			var rm := _mat_cache[rkey] as StandardMaterial3D
			if rm != null:
				rm.albedo_color = rt

	# Seasonal tint for shrubs/planters/flower boxes (fol_g_1, fol_p_2)
	if _mat_cache.has("fol_g_1"):
		var bg_m := _mat_cache["fol_g_1"] as StandardMaterial3D
		if bg_m != null:
			var gb_base: Color = GREEN_FOLIAGE[1]
			if _current_season == 0:
				bg_m.albedo_color = gb_base.lerp(Color("#6b9459"), 0.20)
			elif _current_season == 2:
				bg_m.albedo_color = gb_base.lerp(Color("#9e7242"), 0.48)
			elif _current_season == 3:
				bg_m.albedo_color = gb_base.lerp(Color("#8c968d"), 0.42)
			else:
				bg_m.albedo_color = gb_base
	if _mat_cache.has("fol_p_2"):
		var bp_m := _mat_cache["fol_p_2"] as StandardMaterial3D
		if bp_m != null:
			var pb_base: Color = PINK_FOLIAGE[2]
			if _current_season == 0:
				bp_m.albedo_color = pb_base.lightened(0.08)
			elif _current_season == 2:
				bp_m.albedo_color = pb_base.lerp(Color("#9e7a56"), 0.42)
			elif _current_season == 3:
				bp_m.albedo_color = pb_base.lerp(Color("#c6cbd0"), 0.45)
			else:
				bp_m.albedo_color = pb_base

	# Harmonize surrounding valley floor, foothills, and slate mountains with the season
	var valley_defs := {
		"valley_floor": [Color("#617c54"), Color("#5c6e54"), Color("#6b6e52"), Color("#86908b")],
		"distant_hill": [Color("#546d4f"), Color("#4e634b"), Color("#63664b"), Color("#7c8784")],
		"distant_mtn": [Color("#646c78"), Color("#646c78"), Color("#696b75"), Color("#9aa2ab")],
		"distant_mtn_far": [Color("#7b818c"), Color("#7b818c"), Color("#7e7f88"), Color("#aeb6bf")],
	}
	for vk in valley_defs.keys():
		if _mat_cache.has(vk):
			var vm := _mat_cache[vk] as StandardMaterial3D
			if vm != null:
				vm.albedo_color = (valley_defs[vk] as Array)[clampi(_current_season, 0, 3)]

	# Subtle winter garlands on park plazas
	for gnode in _season_garlands:
		if is_instance_valid(gnode):
			(gnode as Node3D).visible = (_current_season == 3)

	# Seasonal drifting air particles: spring blossoms / summer pollen / autumn leaves / winter snow
	if _ambient_particles != null and _ambient_particles_mat != null:
		if _current_season == 0:
			_ambient_particles_mat.albedo_color = Color(0.92, 0.80, 0.80, 0.56)
			_ambient_particles.gravity = Vector3(0.0, -0.04, 0.0)
			_ambient_particles.initial_velocity_max = 0.80
		elif _current_season == 2:
			_ambient_particles_mat.albedo_color = Color(0.76, 0.55, 0.36, 0.62)
			_ambient_particles.gravity = Vector3(0.0, -0.14, 0.0)
			_ambient_particles.initial_velocity_max = 0.95
		elif _current_season == 3:
			_ambient_particles_mat.albedo_color = Color(0.88, 0.91, 0.94, 0.68)
			_ambient_particles.gravity = Vector3(0.0, -0.32, 0.0)
			_ambient_particles.initial_velocity_max = 0.55
		else:
			_ambient_particles_mat.albedo_color = Color(0.95, 0.87, 0.74, 0.52)
			_ambient_particles.gravity = Vector3(0.0, -0.03, 0.0)
			_ambient_particles.initial_velocity_max = 0.75


func _setup_ambient_particles() -> void:
	_ambient_particles = CPUParticles3D.new()
	_ambient_particles.name = "PollenParticles"
	_ambient_particles.amount = 48
	_ambient_particles.lifetime = 8.0
	_ambient_particles.preprocess = 4.0
	_ambient_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ambient_particles.emission_box_extents = Vector3(26.0, 4.0, 20.0)
	_ambient_particles.position = Vector3(24.0, 4.2, 18.0)
	_ambient_particles.direction = Vector3(1.0, -0.08, 0.35).normalized()
	_ambient_particles.spread = 22.0
	_ambient_particles.gravity = Vector3(0.0, -0.03, 0.0)
	_ambient_particles.initial_velocity_min = 0.35
	_ambient_particles.initial_velocity_max = 0.75
	_ambient_particles.scale_amount_min = 0.65
	_ambient_particles.scale_amount_max = 1.25
	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.045
	p_mesh.height = 0.09
	p_mesh.radial_segments = 4
	p_mesh.rings = 3
	_ambient_particles_mat = StandardMaterial3D.new()
	_ambient_particles_mat.albedo_color = Color(0.95, 0.87, 0.74, 0.52)
	_ambient_particles_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ambient_particles_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mesh.material = _ambient_particles_mat
	_ambient_particles.mesh = p_mesh
	_ambient_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ambient_particles)


func _setup_cloud_shadows() -> void:
	# Soft moving cloud shadow patches drifting smoothly across the valley ground
	var shadow_shader := Shader.new()
	shadow_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_back;

uniform float cloud_strength = 0.11;
varying vec2 v_xz;

void vertex() {
	v_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float t = TIME * 0.08;
	vec2 p = v_xz * 0.055 + vec2(t, t * 0.42);
	float n1 = sin(p.x * 2.1 + cos(p.y * 1.7)) * cos(p.y * 1.8 - p.x * 0.9);
	float n2 = sin(p.x * 3.8 - p.y * 2.5 + t * 0.6);
	float mask = smoothstep(0.28, 0.78, n1 * 0.65 + n2 * 0.35);
	ALBEDO = vec3(0.14, 0.16, 0.22);
	ALPHA = mask * cloud_strength;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = shadow_shader
	smat.render_priority = 0
	_cloud_shadow_mesh = MeshInstance3D.new()
	_cloud_shadow_mesh.name = "CloudShadowPlane"
	var pm := PlaneMesh.new()
	pm.size = Vector2(float(Constants.GRID_WIDTH) * TILE_SIZE, float(Constants.GRID_HEIGHT) * TILE_SIZE)
	_cloud_shadow_mesh.mesh = pm
	_cloud_shadow_mesh.material_override = smat
	_cloud_shadow_mesh.position = Vector3(float(Constants.GRID_WIDTH) * TILE_SIZE * 0.5, 0.014, float(Constants.GRID_HEIGHT) * TILE_SIZE * 0.5)
	_cloud_shadow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cloud_shadow_mesh)


func _setup_birds() -> void:
	if birds_root == null:
		return
	for c in birds_root.get_children():
		c.queue_free()
	_birds.clear()
	var bird_mat := _get_mat("bird_body", Color("#e5dfd3"), 0.7)
	var wing_mat := _get_mat("bird_wing", Color("#5c5a57"), 0.8)
	var center := Vector3(float(Constants.GRID_WIDTH) * TILE_SIZE * 0.5, 0.0, float(Constants.GRID_HEIGHT) * TILE_SIZE * 0.5)
	for i in range(8):
		var bird := Node3D.new()
		_add_box(bird, Vector3(0.08, 0.05, 0.22), Vector3.ZERO, bird_mat)
		var lw := Node3D.new()
		lw.position = Vector3(-0.04, 0.01, 0.0)
		_add_box(lw, Vector3(0.28, 0.022, 0.10), Vector3(-0.14, 0.0, 0.0), wing_mat)
		bird.add_child(lw)
		var rw := Node3D.new()
		rw.position = Vector3(0.04, 0.01, 0.0)
		_add_box(rw, Vector3(0.28, 0.022, 0.10), Vector3(0.14, 0.0, 0.0), wing_mat)
		bird.add_child(rw)
		birds_root.add_child(bird)
		_birds.append({
			"node": bird,
			"lw": lw,
			"rw": rw,
			"center": center + Vector3(float((i * 7) % 10 - 5) * 1.4, 0.0, float((i * 5) % 8 - 4) * 1.2),
			"radius": 9.0 + float((i * 3) % 7) * 2.1,
			"alt": 7.5 + float(i % 4) * 1.6,
			"speed": 0.16 + float(i % 3) * 0.045,
			"phase": float(i) * TAU / 8.0,
			"flap_speed": 5.5 + float(i % 3) * 1.2,
		})


static func extend_river_path(raw_path: Array, pad_z: float = 3.6) -> Array:
	if raw_path.size() < 2:
		return raw_path.duplicate()
	var out: Array = []
	var p0: Vector3 = raw_path[0]
	var p1: Vector3 = raw_path[1]
	var d_start: Vector3 = p0 - p1
	var start_scale: float = pad_z / maxf(0.1, absf(d_start.z))
	out.append(p0 + d_start * start_scale)
	for pt in raw_path:
		out.append(pt)
	var pn: Vector3 = raw_path[raw_path.size() - 1]
	var pp: Vector3 = raw_path[raw_path.size() - 2]
	var d_end: Vector3 = pn - pp
	var end_scale: float = pad_z / maxf(0.1, absf(d_end.z))
	out.append(pn + d_end * end_scale)
	return out


static func is_river_boat_visible(z: float, world_h: float) -> bool:
	return z >= -0.6 and z <= world_h + 0.6


static func compute_river_arc_lengths(path: Array) -> Dictionary:
	var cum: Array = []
	var total: float = 0.0
	if path.is_empty():
		return {"cum": cum, "total": 0.0}
	cum.append(0.0)
	for i in range(1, path.size()):
		var p0: Vector3 = path[i - 1]
		var p1: Vector3 = path[i]
		total += p0.distance_to(p1)
		cum.append(total)
	return {"cum": cum, "total": total}


func _build_river_boats(city: Dictionary) -> void:
	if boats_root == null:
		return
	for c in boats_root.get_children():
		c.queue_free()
	_river_boats.clear()
	_river_path.clear()
	_river_cum_len.clear()
	_river_total_len = 0.0

	var w: int = int(city.width)
	var h: int = int(city.height)
	var raw_path: Array = []
	for y in range(h):
		var sum_x: float = 0.0
		var cnt: int = 0
		for x in range(w):
			var t: Dictionary = city.grid[y][x]
			if t.terrain == Constants.TERRAIN.WATER:
				sum_x += float(x)
				cnt += 1
		if cnt > 0:
			var avg_x: float = sum_x / float(cnt)
			raw_path.append(Vector3((avg_x + 0.5) * TILE_SIZE, -0.10, (float(y) + 0.5) * TILE_SIZE))

	if raw_path.size() < 3:
		return
	_river_path = extend_river_path(raw_path, 3.6)
	var arc_info := compute_river_arc_lengths(_river_path)
	_river_cum_len = arc_info.cum
	_river_total_len = float(arc_info.total)

	var hull_colors := [Color("#6e4933"), Color("#5c4435"), Color("#755842")]
	var cargo_mat := _get_mat("boat_cargo", Color("#c2b090"), 0.88)
	var wake_mat := _get_mat("boat_wake", Color(0.90, 0.92, 0.90, 0.36), 0.4)
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.render_priority = -1

	# Low-profile wooden river skiffs/barges so they glide cleanly underneath arched bridges
	for bi in range(3):
		var boat := Node3D.new()
		var hull_mat := _get_mat("boat_hull_%d" % bi, hull_colors[bi % hull_colors.size()], 0.80)
		_add_box(boat, Vector3(0.42, 0.11, 0.92), Vector3(0.0, 0.02, 0.0), hull_mat)
		_add_box(boat, Vector3(0.28, 0.10, 0.34), Vector3(0.0, 0.10, -0.10), cargo_mat)
		_add_sphere(boat, 0.06, Vector3(0.0, 0.13, 0.24), _get_mat("boat_person", Color("#5d6d7e"), 0.85))
		_no_shadow(_add_sphere(boat, 0.032, Vector3(0.0, 0.15, -0.38), _lamp_bulb_mat))
		for w_side in [-1.0, 1.0]:
			var wk := _add_box(boat, Vector3(0.075, 0.012, 0.78), Vector3(w_side * 0.24, -0.006, -0.78), wake_mat, w_side * deg_to_rad(-18.0))
			_no_shadow(wk)
		boats_root.add_child(boat)
		_river_boats.append({
			"node": boat,
			"t": float(bi) / 3.0,
			"speed": 0.042 + float(bi % 2) * 0.012,
			"phase": float(bi) * 2.1,
		})


func _spawn_construction_scaffold(x: int, y: int, new_level: int) -> void:
	if scaffolds_root == null:
		return
	var sc := Node3D.new()
	sc.position = Vector3((float(x) + 0.5) * TILE_SIZE, 0.0, (float(y) + 0.5) * TILE_SIZE)
	var wood_mat := _get_mat("scaf_wood", Color("#9a7e56"), 0.88)
	var steel_mat := _get_mat("scaf_steel", Color("#c29b50"), 0.55, 0.30)
	var h_sc: float = 0.85 + float(new_level) * 0.42
	var half: float = 0.86
	for sx in [-half, half]:
		for sz in [-half, half]:
			_add_cyl(sc, 0.025, 0.028, h_sc, Vector3(sx, h_sc * 0.5, sz), wood_mat, 6)
	for lvl_y in [0.35, h_sc * 0.72]:
		_add_box(sc, Vector3(half * 2.0, 0.04, 0.06), Vector3(0.0, lvl_y, half), wood_mat)
		_add_box(sc, Vector3(half * 2.0, 0.04, 0.06), Vector3(0.0, lvl_y, -half), wood_mat)
		_add_box(sc, Vector3(0.06, 0.04, half * 2.0), Vector3(half, lvl_y, 0.0), wood_mat)
		_add_box(sc, Vector3(0.06, 0.04, half * 2.0), Vector3(-half, lvl_y, 0.0), wood_mat)

	var jib: Node3D = null
	if new_level >= 2:
		var crane_h: float = h_sc + 0.95
		_add_box(sc, Vector3(0.10, crane_h, 0.10), Vector3(0.74, crane_h * 0.5, -0.74), steel_mat)
		jib = Node3D.new()
		jib.position = Vector3(0.74, crane_h, -0.74)
		_add_box(jib, Vector3(1.55, 0.08, 0.08), Vector3(-0.35, 0.0, 0.0), steel_mat)
		_add_box(jib, Vector3(0.20, 0.18, 0.16), Vector3(0.32, 0.0, 0.0), _get_mat("crane_wt", Color("#5c5e62"), 0.8))
		sc.add_child(jib)

	scaffolds_root.add_child(sc)
	_active_scaffolds.append({
		"node": sc,
		"jib": jib,
		"x": x,
		"y": y,
		"time_left": 10.0,
		"total": 10.0,
		"phase": float(x + y) * 0.7,
	})


func trigger_milestone_fireworks(city: Dictionary) -> void:
	if fx_root == null:
		return
	var sum := Vector2.ZERO
	var count := 0
	for y in range(int(city.height)):
		for x in range(int(city.width)):
			var t: Dictionary = city.grid[y][x]
			if t.type != Constants.TILE_TYPE.EMPTY:
				sum += Vector2(float(x), float(y))
				count += 1
	var center := Vector2(float(city.width) * 0.35, float(city.height) * 0.5)
	if count > 0:
		center = sum / float(count)
	var base_pos := Vector3((center.x + 0.5) * TILE_SIZE, 5.2, (center.y + 0.5) * TILE_SIZE)
	var burst_colors := [Color("#e8c47a"), Color("#d49a9e"), Color("#e6aa6e")]
	var offsets := [Vector3(0.0, 0.4, 0.0), Vector3(-2.6, 1.1, 1.4), Vector3(2.4, 0.8, -1.5)]
	for bi in range(3):
		var cp := CPUParticles3D.new()
		cp.one_shot = true
		cp.explosiveness = 0.92
		cp.amount = 36
		cp.lifetime = 1.8
		cp.position = base_pos + offsets[bi]
		cp.direction = Vector3(0.0, 1.0, 0.0)
		cp.spread = 180.0
		cp.gravity = Vector3(0.0, -2.4, 0.0)
		cp.initial_velocity_min = 2.2
		cp.initial_velocity_max = 4.6
		var sp_mesh := SphereMesh.new()
		sp_mesh.radius = 0.09
		sp_mesh.height = 0.18
		sp_mesh.radial_segments = 4
		sp_mesh.rings = 3
		var sp_mat := StandardMaterial3D.new()
		sp_mat.albedo_color = burst_colors[bi]
		sp_mat.emission_enabled = true
		sp_mat.emission = burst_colors[bi]
		sp_mat.emission_energy_multiplier = 2.6
		sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_mesh.material = sp_mat
		cp.mesh = sp_mesh
		cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cp.emitting = false
		fx_root.add_child(cp)
		_firework_bursts.append({
			"node": cp,
			"delay": float(bi) * 0.55,
			"started": false,
			"time_left": 3.2 + float(bi) * 0.55,
		})


func spawn_build_puff(x: int, y: int, is_bulldoze: bool = false) -> void:
	if fx_root == null or _quality_level == 0:
		return
	var cp := CPUParticles3D.new()
	cp.one_shot = true
	cp.explosiveness = 0.88
	cp.amount = 14
	cp.lifetime = 0.65
	cp.position = Vector3((float(x) + 0.5) * TILE_SIZE, 0.22, (float(y) + 0.5) * TILE_SIZE)
	cp.direction = Vector3(0.0, 1.0, 0.0)
	cp.spread = 72.0
	cp.gravity = Vector3(0.0, -1.2, 0.0)
	cp.initial_velocity_min = 0.65
	cp.initial_velocity_max = 1.65
	var pm := SphereMesh.new()
	pm.radius = 0.11 if is_bulldoze else 0.08
	pm.height = pm.radius * 2.0
	pm.radial_segments = 5
	pm.rings = 3
	var pmat := _get_mat("puff_doze" if is_bulldoze else "puff_build", Color(0.66, 0.58, 0.50, 0.58) if is_bulldoze else Color(0.84, 0.78, 0.68, 0.52), 0.95)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.material = pmat
	cp.mesh = pm
	cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cp.emitting = false
	fx_root.add_child(cp)
	_firework_bursts.append({
		"node": cp,
		"delay": 0.0,
		"started": false,
		"time_left": 1.15,
	})


static func get_target_msaa(level: int, is_web: bool) -> int:
	var clamped: int = clampi(level, 0, 2)
	if clamped == 0:
		return Viewport.MSAA_DISABLED
	if clamped == 1 or is_web:
		return Viewport.MSAA_2X
	return Viewport.MSAA_4X


func set_quality_level(level: int) -> void:
	_quality_level = clampi(level, 0, 2)
	if sun_light != null:
		sun_light.shadow_enabled = (_quality_level >= 1)
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if _quality_level >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	if world_env != null and world_env.environment != null:
		var e: Environment = world_env.environment
		e.glow_enabled = (_quality_level >= 1)
		e.fog_enabled = (_quality_level >= 1)
	if _ambient_particles != null:
		_ambient_particles.emitting = (_quality_level >= 2)
		_ambient_particles.visible = (_quality_level >= 2)
	if _cloud_shadow_mesh != null:
		_cloud_shadow_mesh.visible = (_quality_level >= 1)
	_max_people_cap = 24 if _quality_level == 0 else (48 if _quality_level == 1 else 72)
	_max_cars_cap = 24 if _quality_level == 0 else (40 if _quality_level == 1 else 55)
	for sp in _fountain_sprays:
		var sp_node: CPUParticles3D = sp as CPUParticles3D
		if sp_node != null and is_instance_valid(sp_node):
			sp_node.emitting = (_quality_level >= 1)
			sp_node.visible = (_quality_level >= 1)
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = get_target_msaa(_quality_level, OS.has_feature("web")) as Viewport.MSAA


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.name = "CityCamera"
	camera.fov = 42.0
	camera.near = 0.25
	camera.far = 360.0
	camera.current = true
	add_child(camera)


func _apply_camera_transform() -> void:
	if camera == null:
		return
	var cos_p: float = cos(cam_pitch)
	var sin_p: float = sin(cam_pitch)
	var offset := Vector3(
		sin(cam_yaw) * cos_p * cam_distance,
		sin_p * cam_distance,
		cos(cam_yaw) * cos_p * cam_distance
	)
	camera.position = camera_target + offset
	camera.transform.basis = Basis.looking_at((camera_target - camera.position).normalized(), Vector3.UP)


func focus_starter_city(city: Dictionary) -> void:
	# If in untouched story start, frame west regional entry + meadow + river landing
	if city.get("story", null) != null and int(city.metrics.population) == 0:
		var cy: float = floor(float(city.height) * 0.5)
		camera_target = Vector3(14.0, 0.0, (cy + 0.5) * TILE_SIZE)
		cam_yaw = deg_to_rad(-28.0)
		cam_pitch = deg_to_rad(36.0)
		cam_distance = 22.0
		_apply_camera_transform()
		return
	# Center on the actual built-up starter town so it fills the screen.
	var sum := Vector2.ZERO
	var count := 0
	for y in range(int(city.height)):
		for x in range(int(city.width)):
			var t: Dictionary = city.grid[y][x]
			if t.type != Constants.TILE_TYPE.EMPTY:
				sum += Vector2(float(x), float(y))
				count += 1
	var center := Vector2(float(city.width) * 0.3, float(city.height) * 0.5)
	if count > 0:
		center = sum / float(count)
	camera_target = Vector3((center.x + 0.5) * TILE_SIZE, 0.0, (center.y + 0.5) * TILE_SIZE)
	cam_yaw = deg_to_rad(-30.0)
	cam_pitch = deg_to_rad(40.0)
	cam_distance = 14.5
	_apply_camera_transform()


func fit_to_city(city: Dictionary) -> void:
	var world_w: float = float(city.width) * TILE_SIZE
	var world_h: float = float(city.height) * TILE_SIZE
	camera_target = Vector3(world_w * 0.5, 0.0, world_h * 0.5)
	cam_yaw = deg_to_rad(-18.0)
	cam_pitch = deg_to_rad(48.0)
	cam_distance = 48.0
	_apply_camera_transform()


func orbit_by(delta_px: Vector2) -> void:
	cam_yaw -= delta_px.x * 0.0065
	cam_pitch = clampf(cam_pitch + delta_px.y * 0.0055, deg_to_rad(18.0), deg_to_rad(78.0))
	_apply_camera_transform()


func pan_by(delta_px: Vector2, city: Dictionary) -> void:
	var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)).normalized()
	var speed: float = cam_distance * 0.0018
	camera_target -= right * delta_px.x * speed
	camera_target += forward * delta_px.y * speed
	_clamp_camera_target(city)
	_apply_camera_transform()


func pan_world(move_input: Vector2, dt: float, city: Dictionary) -> void:
	if move_input.length_squared() <= 0.0001:
		return
	var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)).normalized()
	var speed: float = cam_distance * 0.72
	camera_target += (right * move_input.x + forward * move_input.y) * speed * dt
	_clamp_camera_target(city)
	_apply_camera_transform()


func _clamp_camera_target(city: Dictionary) -> void:
	var max_x: float = float(city.width) * TILE_SIZE + 4.0
	var max_z: float = float(city.height) * TILE_SIZE + 4.0
	camera_target.x = clampf(camera_target.x, -4.0, max_x)
	camera_target.z = clampf(camera_target.z, -4.0, max_z)
	camera_target.y = 0.0


func zoom_by(factor: float) -> void:
	cam_distance = clampf(cam_distance * factor, 9.5, 76.0)
	_apply_camera_transform()


func screen_to_tile(screen_pos: Vector2) -> Vector2i:
	if camera == null:
		return Vector2i(-1, -1)
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_dir)
	if hit == null or not (hit is Vector3):
		return Vector2i(-1, -1)
	var hp: Vector3 = hit
	return Vector2i(int(floor(hp.x / TILE_SIZE)), int(floor(hp.z / TILE_SIZE)))


func rebuild_city(city: Dictionary) -> void:
	for c in diorama_root.get_children():
		c.queue_free()
	for c in tiles_root.get_children():
		c.queue_free()
	if overlay_root != null:
		for c in overlay_root.get_children():
			c.queue_free()
	if cursor_root != null:
		for c in cursor_root.get_children():
			c.queue_free()
	for c in cars_root.get_children():
		c.queue_free()
	cars.clear()
	_car_nodes.clear()

	if transit_root != null:
		for c in transit_root.get_children():
			c.queue_free()
	_transit_nodes.clear()
	_transit_states.clear()

	if people_root != null:
		for c in people_root.get_children():
			c.queue_free()
	people.clear()
	_people_nodes.clear()
	_cached_roads.clear()
	_cached_connected_roads.clear()
	_cached_walkways.clear()
	_world_h_cache = float(city.height) * TILE_SIZE

	if scaffolds_root != null:
		for c in scaffolds_root.get_children():
			c.queue_free()
	_active_scaffolds.clear()

	if fx_root != null:
		for c in fx_root.get_children():
			c.queue_free()
	_firework_bursts.clear()

	_turbine_rotors.clear()
	_smoke_puffs.clear()
	_fountain_jets.clear()
	_fountain_sprays.clear()
	_alert_beacons.clear()
	_house_smoke_puffs.clear()
	_campfire_flames.clear()
	_campfire_smoke.clear()
	_camp_flags.clear()
	_season_garlands.clear()
	_river_cum_len.clear()
	_river_total_len = 0.0
	_story_boat = null
	_story_camp_group = null
	_story_camp_cy = -1
	_story_pier_group = null
	_story_pier_tile = Vector2i(-1, -1)

	var map_center := Vector3(float(city.width) * TILE_SIZE * 0.5, 0.0, float(city.height) * TILE_SIZE * 0.5)
	if _ambient_particles != null:
		_ambient_particles.position = Vector3(map_center.x, 4.2, map_center.z)
		_ambient_particles.emission_box_extents = Vector3(map_center.x + 2.0, 4.0, map_center.z + 2.0)
	for bi in range(_birds.size()):
		var bd: Dictionary = _birds[bi]
		bd["center"] = map_center + Vector3(float((bi * 7) % 10 - 5) * 1.4, 0.0, float((bi * 5) % 8 - 4) * 1.2)

	_build_diorama_base(city)
	_build_river_boats(city)

	var w: int = int(city.width)
	var h: int = int(city.height)
	_tile_nodes.clear()
	_tile_sigs.clear()
	_tile_levels.clear()
	_initial_sync_done = false
	for y in range(h):
		var row_nodes: Array = []
		var row_sigs: Array = []
		var row_lvls: Array = []
		for x in range(w):
			row_nodes.append(null)
			row_sigs.append("")
			row_lvls.append(-1)
		_tile_nodes.append(row_nodes)
		_tile_sigs.append(row_sigs)
		_tile_levels.append(row_lvls)

	sync_city_tiles(city)
	_initial_sync_done = true


static func get_diorama_plinth_bounds() -> Dictionary:
	# Riverbed sits at y in [-0.49, -0.35]; plinth top stays below -0.50 and bottom seats into valley_floor (-2.02)
	return {"top_y": -0.52, "bottom_y": -2.10, "center_y": -1.31, "height": 1.58}


static func build_gateway_sign_texture(bg_col: Color = Color("#2f5646"), fg_col: Color = Color("#f2ecdc")) -> ImageTexture:
	# Built-in 5x7 pixel font for "← ВНЕШНИЙ МИР" — avoids TextServerAdvanced/Label3D null FontData errors on WebGL2
	var glyphs := {
		"←": ["00100", "01000", "11111", "01000", "00100", "00000", "00000"],
		" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
		"В": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
		"Е": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
		"И": ["10001", "10001", "10011", "10101", "11001", "10001", "10001"],
		"Й": ["01110", "10001", "10011", "10101", "11001", "10001", "10001"],
		"М": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
		"Н": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
		"Р": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
		"Ш": ["10101", "10101", "10101", "10101", "10101", "10101", "11111"],
	}
	var label_str := "← ВНЕШНИЙ МИР"
	var px_scale := 3
	var w := 288
	var h := 54
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(bg_col)
	# Crisp cream highway sign border
	for bx in range(w):
		for bt in [2, 3, h - 4, h - 3]:
			img.set_pixel(bx, bt, fg_col)
	for by in range(2, h - 2):
		for bt in [2, 3, w - 4, w - 3]:
			img.set_pixel(bt, by, fg_col)
	var chars_count := label_str.length()
	var step_x := 6 * px_scale
	var total_w := chars_count * step_x - px_scale
	var start_x := int((w - total_w) * 0.5)
	var start_y := int((h - 7 * px_scale) * 0.5)
	for ci in range(chars_count):
		var ch := label_str.substr(ci, 1)
		if not glyphs.has(ch):
			continue
		var rows: Array = glyphs[ch]
		for ry in range(rows.size()):
			var row_s: String = rows[ry]
			for rx in range(row_s.length()):
				if row_s.substr(rx, 1) == "1":
					for sy in range(px_scale):
						for sx in range(px_scale):
							var px: int = start_x + ci * step_x + rx * px_scale + sx
							var py: int = start_y + ry * px_scale + sy
							if px >= 0 and px < w and py >= 0 and py < h:
								img.set_pixel(px, py, fg_col)
	return ImageTexture.create_from_image(img)


func _no_shadow(mi: MeshInstance3D) -> MeshInstance3D:
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_diorama_base(city: Dictionary) -> void:
	var world_w: float = float(city.width) * TILE_SIZE
	var world_h: float = float(city.height) * TILE_SIZE

	# Warm earth diorama plinth seated below riverbed (y <= -0.52) and into valley_floor (-2.02)
	var pb := get_diorama_plinth_bounds()
	var plinth := MeshInstance3D.new()
	var plinth_mesh := BoxMesh.new()
	plinth_mesh.size = Vector3(world_w + 0.8, float(pb.height), world_h + 0.8)
	plinth.mesh = plinth_mesh
	plinth.material_override = _get_mat("plinth_earth", Color("#6e5648"), 0.88)
	plinth.position = Vector3(world_w * 0.5, float(pb.center_y), world_h * 0.5)
	diorama_root.add_child(plinth)

	# Perimeter sandstone collar strips outside the map bounds (leaving north/south river mouths open!)
	var collar_mat := _get_mat("plinth_collar", Color("#c2b096"), 0.78)
	var earth_skirt_mat := _get_mat("plinth_earth", Color("#6e5648"), 0.88)
	var c_thick := 0.48
	var c_h := 0.36
	var c_y := -0.36
	# West & East full-height frame bars
	_add_box(diorama_root, Vector3(c_thick, c_h, world_h + c_thick * 2.0), Vector3(-c_thick * 0.5, c_y, world_h * 0.5), collar_mat)
	_add_box(diorama_root, Vector3(c_thick, c_h, world_h + c_thick * 2.0), Vector3(world_w + c_thick * 0.5, c_y, world_h * 0.5), collar_mat)
	# North & South segmented collar bars (open at river mouths so water visually flows off the diorama)
	for edge_row in [0, int(city.height) - 1]:
		var cz: float = -c_thick * 0.5 if edge_row == 0 else (world_h + c_thick * 0.5)
		var run_start: int = -1
		for gx in range(int(city.width) + 1):
			var is_land: bool = false
			if gx < int(city.width):
				is_land = (str((city.grid[edge_row][gx] as Dictionary).terrain) != Constants.TERRAIN.WATER)
			if is_land and run_start < 0:
				run_start = gx
			elif not is_land and run_start >= 0:
				var span_w: float = float(gx - run_start) * TILE_SIZE
				var mid_x: float = (float(run_start) + float(gx)) * 0.5 * TILE_SIZE
				_add_box(diorama_root, Vector3(span_w, c_h, c_thick), Vector3(mid_x, c_y, cz), collar_mat)
				run_start = -1
	# Earth skirt under non-water perimeter grass edges (y in [-0.52, -0.20])
	for gx in range(int(city.width)):
		for gy in [0, int(city.height) - 1]:
			if str((city.grid[gy][gx] as Dictionary).terrain) != Constants.TERRAIN.WATER:
				var sz_edge: float = float(gy) * TILE_SIZE + (0.04 if gy == 0 else TILE_SIZE - 0.04)
				_add_box(diorama_root, Vector3(TILE_SIZE, 0.32, 0.08), Vector3((float(gx) + 0.5) * TILE_SIZE, -0.36, sz_edge), earth_skirt_mat)

	# Distant valley floor & soft rolling hills around the diorama
	var sea_plane := MeshInstance3D.new()
	var sea_mesh := PlaneMesh.new()
	sea_mesh.size = Vector2(440.0, 440.0)
	sea_plane.mesh = sea_mesh
	sea_plane.material_override = _get_textured_mat("valley_floor", Color("#5c6e54"), "grass", 0.96, 0.0, 32.0, 0.25)
	sea_plane.position = Vector3(world_w * 0.5, -2.02, world_h * 0.5)
	sea_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	diorama_root.add_child(sea_plane)

	# Low green foothills and distant dusty-slate mountain ridges framing the valley
	var hill_mat := _get_mat("distant_hill", Color("#4e634b"), 0.94)
	var mtn_mat := _get_mat("distant_mtn", Color("#646c78"), 0.96)
	var mtn_far_mat := _get_mat("distant_mtn_far", Color("#7b818c"), 0.97)
	var oc_y_world: float = -999.0
	var oc_chk: Variant = city.get("outside_connection", null)
	if oc_chk != null:
		oc_y_world = (float(oc_chk.y) + 0.5) * TILE_SIZE
	for hi in range(28):
		var ang: float = float(hi) * TAU / 28.0
		var r_hill: float = 42.0 + float((hi * 17) % 14)
		var hx: float = world_w * 0.5 + cos(ang) * (r_hill + world_w * 0.22)
		var hz: float = world_h * 0.5 + sin(ang) * (r_hill + world_h * 0.22)
		# Keep western road corridor open so the highway visually exits the valley
		if hx < 2.0 and absf(hz - oc_y_world) < 6.0:
			continue
		var hsx: float = 16.0 + float((hi * 13) % 10)
		var hsy: float = 3.2 + float((hi * 7) % 5) * 0.9
		var hsz: float = 14.0 + float((hi * 19) % 11)
		_no_shadow(_add_sphere(diorama_root, 1.0, Vector3(hx, -2.2 + hsy * 0.35, hz), hill_mat, Vector3(hsx, hsy, hsz)))

	for mi in range(22):
		var mang: float = float(mi) * TAU / 22.0 + 0.14
		var r_mtn: float = 82.0 + float((mi * 23) % 24)
		var mx: float = world_w * 0.5 + cos(mang) * (r_mtn + world_w * 0.25)
		var mz: float = world_h * 0.5 + sin(mang) * (r_mtn + world_h * 0.25)
		var msx: float = 28.0 + float((mi * 11) % 14)
		var msy: float = 11.0 + float((mi * 7) % 11) * 1.4
		var mat_m: StandardMaterial3D = mtn_far_mat if (mi % 2 == 0) else mtn_mat
		_no_shadow(_add_cyl(diorama_root, 2.2, msx, msy, Vector3(mx, -2.0 + msy * 0.45, mz), mat_m, 7))

	# Regional road continues beyond the west edge on a grounded earthen embankment to distant hills
	var oc: Variant = city.get("outside_connection", null)
	if oc != null:
		var road_z: float = (float(oc.y) + 0.5) * TILE_SIZE
		var oc_tile: Variant = CityState.get_tile(city, int(oc.x), int(oc.y))
		var hw_tier: int = int((oc_tile as Dictionary).get("road_tier", 1)) if oc_tile is Dictionary else 1
		var hw_road_w: float = 1.06 if hw_tier == 0 else (1.38 if hw_tier == 1 else 1.66)
		var hw_curb_w: float = hw_road_w + 0.20
		var rail_z_off: float = hw_curb_w * 0.5 + 0.08
		var asphalt := _get_textured_mat("outside_asphalt", Color("#42464d"), "asphalt", 0.86, 0.0, 4.0, 0.42)
		var curb_sh := _get_textured_mat("outside_curb_pbr", Color("#c2baa8"), "stone", 0.84, 0.0, 3.0, 0.35)
		var stripe := _get_mat("outside_stripe", Color("#e8d9ae"), 0.6)
		var rail_mat := _get_mat("outside_guardrail", Color("#b8b3a6"), 0.55, 0.25)
		var berm_mat := _get_textured_mat("highway_berm", Color("#56684f"), "grass", 0.94, 0.0, 8.0, 0.28)
		# Sloped earthen embankment & side tree shoulders seating the highway down into valley_floor (-2.02)
		_no_shadow(_add_box(diorama_root, Vector3(48.8, 0.60, 8.2), Vector3(-24.4, -0.32, road_z), berm_mat))
		_no_shadow(_add_box(diorama_root, Vector3(50.2, 0.82, 11.4), Vector3(-25.1, -1.03, road_z), earth_skirt_mat))
		_no_shadow(_add_box(diorama_root, Vector3(52.0, 0.72, 14.8), Vector3(-26.0, -1.78, road_z), earth_skirt_mat))
		# Soft distant ridge masking the far end of the western highway corridor (x = -54)
		_no_shadow(_add_sphere(diorama_root, 1.0, Vector3(-56.0, 1.4, road_z), hill_mat, Vector3(11.0, 5.2, 15.0)))
		# Trim cleanly to x=0.0 (no coplanar overlap into tile (0, cy)) and match (0, cy) road tier width
		_add_box(diorama_root, Vector3(48.0, 0.04, hw_curb_w), Vector3(-24.0, 0.02, road_z), curb_sh)
		_add_box(diorama_root, Vector3(48.0, 0.06, hw_road_w), Vector3(-24.0, 0.03, road_z), asphalt)
		for i in range(21):
			_no_shadow(_add_box(diorama_root, Vector3(1.1, 0.012, 0.10), Vector3(-1.2 - float(i) * 2.2, 0.066, road_z), stripe))
		# Guardrails with vertical posts framing regional highway neatly along the curb shoulder
		_add_box(diorama_root, Vector3(46.0, 0.12, 0.08), Vector3(-23.0, 0.18, road_z - rail_z_off), rail_mat)
		_add_box(diorama_root, Vector3(46.0, 0.12, 0.08), Vector3(-23.0, 0.18, road_z + rail_z_off), rail_mat)
		for gpi in range(12):
			var gpx: float = -2.0 - float(gpi) * 4.0
			_add_box(diorama_root, Vector3(0.08, 0.24, 0.08), Vector3(gpx, 0.10, road_z - rail_z_off), rail_mat)
			_add_box(diorama_root, Vector3(0.08, 0.24, 0.08), Vector3(gpx, 0.10, road_z + rail_z_off), rail_mat)
		# Low stone mileposts seated on the embankment shoulder
		var mile_mat := _get_textured_mat("milepost_stone", Color("#aba395"), "stone", 0.88, 0.0, 1.0, 0.35)
		for mx in [-3.2, -16.0, -30.0]:
			_add_box(diorama_root, Vector3(0.18, 0.44, 0.18), Vector3(mx, 0.20, road_z + rail_z_off + 0.46), mile_mat)
		# Distant roadside pines grounded on the highway embankment (y = -0.02)
		for pi in range(6):
			var px: float = -6.0 - float(pi) * 6.8
			_build_pine_tree(diorama_root, Vector3(px, -0.02, road_z - 2.4 - float(pi % 2) * 0.8), 1.32, pi)
			_build_pine_tree(diorama_root, Vector3(px - 2.8, -0.02, road_z + 2.4 + float((pi + 1) % 2) * 0.7), 1.24, pi + 2)
		# Twin-post stone-timber gateway portal with crisp bitmap signboard on both faces (no Label3D WebGL warning)
		var gw := get_gateway_gantry_layout()
		var post_mat := _get_mat("sign_post", Color("#6e6259"), 0.72)
		var base_mat := _get_textured_mat("gateway_base_stone", Color("#9a8f80"), "stone", 0.86, 0.0, 1.2, 0.38)
		var board_mat := _get_mat("sign_board", Color("#2f5646"), 0.55)
		var cap_mat := _get_mat("sign_cap", Color("#c2a878"), 0.6)
		var gx: float = float(gw.x)
		var gz_off: float = float(gw.post_offset_z)
		var by: float = float(gw.board_y)
		var bh: float = float(gw.board_height)
		var bw: float = float(gw.board_width_z)
		for side in [-1.0, 1.0]:
			var pz: float = road_z + side * gz_off
			_add_box(diorama_root, Vector3(0.24, 0.24, 0.24), Vector3(gx, 0.12, pz), base_mat)
			_add_cyl(diorama_root, 0.048, 0.058, 1.88, Vector3(gx, 1.08, pz), post_mat, 8)
		_add_box(diorama_root, Vector3(0.11, 0.08, gz_off * 2.0 + 0.18), Vector3(gx, by + bh * 0.5 + 0.06, road_z), cap_mat)
		_add_box(diorama_root, Vector3(0.08, bh, bw), Vector3(gx, by, road_z), board_mat)
		_add_box(diorama_root, Vector3(0.10, 0.05, bw + 0.10), Vector3(gx, by - bh * 0.5 - 0.02, road_z), cap_mat)
		var sign_mat := StandardMaterial3D.new()
		sign_mat.albedo_texture = build_gateway_sign_texture()
		sign_mat.roughness = 0.48
		sign_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		for face_dir in [-1.0, 1.0]:
			var face_mi := MeshInstance3D.new()
			var face_pm := QuadMesh.new()
			face_pm.size = Vector2(bw - 0.04, bh - 0.04)
			face_mi.mesh = face_pm
			face_mi.material_override = sign_mat
			face_mi.position = Vector3(gx + face_dir * 0.044, by, road_z)
			face_mi.rotation.y = (PI * 0.5) if face_dir > 0.0 else (-PI * 0.5)
			face_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			diorama_root.add_child(face_mi)
		# Gateway streetlamp seated cleanly on a stone plinth on the berm shoulder
		var gw_pole_mat := _get_mat("lamp_pole", Color("#3a3d42"), 0.55, 0.45)
		var gl_z: float = road_z + rail_z_off + 0.12
		_add_box(diorama_root, Vector3(0.18, 0.12, 0.18), Vector3(-0.45, 0.04, gl_z), base_mat)
		_add_cyl(diorama_root, 0.025, 0.035, 1.08, Vector3(-0.45, 0.62, gl_z), gw_pole_mat, 6)
		_no_shadow(_add_sphere(diorama_root, 0.072, Vector3(-0.45, 1.18, gl_z), _lamp_bulb_mat))
		_add_lamp_pool(diorama_root, Vector3(-0.45, 0.074, gl_z), 1.45)

	# Story start landmarks (Issue #5): caravan camp tent by west road + wooden river pier & settler boat
	if city.get("story", null) != null:
		var wood_mat := _get_mat("story_wood", Color("#7d5b42"), 0.88)
		var canvas_mat := _get_mat("story_canvas", Color("#dfd5bf"), 0.82)
		var hull_mat := _get_mat("story_hull", Color("#6e4933"), 0.78)
		var sail_mat := _get_mat("story_sail", Color("#e8dfd0"), 0.8)

		# Small settler supply tent near the road entry (tile cleared in seed_story_landing)
		var cy: int = int(floor(float(city.height) * 0.5))
		var tent_z: float = (float(cy) - 0.5) * TILE_SIZE + 0.3
		var camp_grp := Node3D.new()
		camp_grp.name = "StoryCampGroup"
		diorama_root.add_child(camp_grp)
		_story_camp_group = camp_grp
		_story_camp_cy = cy
		_add_prism_roof(camp_grp, Vector3(0.85, 0.52, 1.05), Vector3(1.5, 0.26, tent_z), canvas_mat, deg_to_rad(18.0))
		_add_box(camp_grp, Vector3(0.32, 0.20, 0.24), Vector3(2.3, 0.10, tent_z + 0.25), wood_mat)
		# Gently swaying settler pennant flag by the caravan tent
		_add_cyl(camp_grp, 0.018, 0.022, 1.15, Vector3(1.02, 0.575, tent_z - 0.52), wood_mat, 6)
		var flag_pivot := Node3D.new()
		flag_pivot.position = Vector3(1.02, 1.02, tent_z - 0.52)
		camp_grp.add_child(flag_pivot)
		var flag_mat := _get_mat("camp_pennant", Color("#b86b52"), 0.80)
		var flag_cloth := _add_box(flag_pivot, Vector3(0.42, 0.18, 0.022), Vector3(0.21, 0.0, 0.0), flag_mat)
		flag_cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_camp_flags.append({"node": flag_pivot, "phase": 0.4})

		# Cozy campfire ring + flickering amber flame + gentle smoke wisps
		var fire_pos := Vector3(2.05, 0.0, tent_z - 0.55)
		var stone_f_mat := _get_textured_mat("camp_stone", Color("#7c7870"), "stone", 0.90, 0.0, 1.0, 0.4)
		for fi in range(6):
			var fa: float = float(fi) * TAU / 6.0
			_add_sphere(camp_grp, 0.055, fire_pos + Vector3(cos(fa) * 0.16, 0.03, sin(fa) * 0.16), stone_f_mat, Vector3(1.1, 0.7, 1.0))
		var log_a := _add_box(camp_grp, Vector3(0.28, 0.045, 0.045), fire_pos + Vector3(0.0, 0.035, 0.0), wood_mat, deg_to_rad(28.0))
		log_a.rotation.z = deg_to_rad(6.0)
		_add_box(camp_grp, Vector3(0.28, 0.045, 0.045), fire_pos + Vector3(0.0, 0.035, 0.0), wood_mat, deg_to_rad(-34.0))
		var flame_mat: StandardMaterial3D
		if _mat_cache.has("campfire_flame"):
			flame_mat = _mat_cache["campfire_flame"]
		else:
			flame_mat = StandardMaterial3D.new()
			flame_mat.albedo_color = Color("#e09848")
			flame_mat.emission_enabled = true
			flame_mat.emission = Color("#df8e3a")
			flame_mat.emission_energy_multiplier = 2.0
			flame_mat.roughness = 0.5
			_mat_cache["campfire_flame"] = flame_mat
		var flame := _add_cyl(camp_grp, 0.015, 0.085, 0.22, fire_pos + Vector3(0.0, 0.12, 0.0), flame_mat, 6)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_campfire_flames.append({"node": flame, "base_y": 0.12, "phase": 0.0})
		_add_lamp_pool(camp_grp, fire_pos + Vector3(0.0, 0.025, 0.0), 1.35)
		for ci in range(2):
			var cpuff := _add_sphere(camp_grp, 0.055, fire_pos + Vector3(0.0, 0.30, 0.0), _house_smoke_mat)
			cpuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_campfire_smoke.append({"node": cpuff, "origin": fire_pos + Vector3(0.0, 0.30, 0.0), "phase": float(ci) * 0.5})

		# Place wooden pier + bobbing settler boat one tile south of main road row cy
		# so players can extend a bridge east along cy without clipping the pier.
		var pier_row: int = mini(int(city.height) - 1, cy + 1)
		for x in range(int(city.width)):
			var rt: Dictionary = city.grid[pier_row][x]
			if rt.terrain == Constants.TERRAIN.WATER:
				var pier_grp := Node3D.new()
				pier_grp.name = "StoryPierGroup"
				diorama_root.add_child(pier_grp)
				_story_pier_group = pier_grp
				_story_pier_tile = Vector2i(x, pier_row)
				var bx: float = (float(x) + 0.5) * TILE_SIZE
				var bz: float = (float(pier_row) + 0.5) * TILE_SIZE
				# Wooden pier extending from west bank into water
				_add_box(pier_grp, Vector3(1.2, 0.08, 0.65), Vector3(bx - 0.7, 0.06, bz), wood_mat)
				_add_cyl(pier_grp, 0.05, 0.05, 0.42, Vector3(bx - 1.1, -0.10, bz - 0.25), wood_mat, 6)
				_add_cyl(pier_grp, 0.05, 0.05, 0.42, Vector3(bx - 1.1, -0.10, bz + 0.25), wood_mat, 6)
				_add_cyl(pier_grp, 0.05, 0.05, 0.42, Vector3(bx - 0.2, -0.10, bz - 0.25), wood_mat, 6)
				_add_cyl(pier_grp, 0.05, 0.05, 0.42, Vector3(bx - 0.2, -0.10, bz + 0.25), wood_mat, 6)
				# Mooring lantern post on the end of the pier
				var p_pole_mat := _get_mat("lamp_pole", Color("#3a3d42"), 0.55, 0.45)
				_add_cyl(pier_grp, 0.022, 0.028, 0.58, Vector3(bx - 0.20, 0.37, bz + 0.25), p_pole_mat, 6)
				_no_shadow(_add_sphere(pier_grp, 0.055, Vector3(bx - 0.20, 0.68, bz + 0.25), _lamp_bulb_mat))
				_add_lamp_pool(pier_grp, Vector3(bx - 0.55, 0.105, bz), 0.95)
				# Settler boat bobbing next to the pier
				var boat := Node3D.new()
				boat.position = Vector3(bx + 0.35, -0.06, bz)
				pier_grp.add_child(boat)
				_add_box(boat, Vector3(0.46, 0.14, 1.02), Vector3(0.0, 0.0, 0.0), hull_mat)
				_add_cyl(boat, 0.02, 0.025, 0.72, Vector3(0.0, 0.38, 0.0), wood_mat, 6)
				_add_box(boat, Vector3(0.03, 0.44, 0.38), Vector3(0.06, 0.46, -0.06), sail_mat, deg_to_rad(15.0))
				_no_shadow(_add_sphere(boat, 0.042, Vector3(0.0, 0.14, 0.44), _lamp_bulb_mat))
				_story_boat = boat
				_boat_base_y = boat.position.y
				break


func _rebuild_tram_rail_lookup(city: Dictionary) -> void:
	_tram_rail_tiles.clear()
	var routes: Array = city.get("transit_routes", [])
	for rt in routes:
		if str((rt as Dictionary).get("kind", "")) != "tram":
			continue
		for pt in ((rt as Dictionary).get("path", []) as Array):
			if pt is Vector2i:
				_tram_rail_tiles["%d,%d" % [pt.x, pt.y]] = true


func _compute_tile_sig(city: Dictionary, x: int, y: int) -> String:
	var tile: Dictionary = city.grid[y][x]
	var road_mask: int = 0
	var conn_road_mask: int = 0
	var water_mask: int = 0
	var tram_nb_mask: int = 0
	for i in range(4):
		var d: Vector2i = CityState.DIRS[i]
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if CityState.is_road_like(nb):
			road_mask |= (1 << i)
			if bool(nb.connected):
				conn_road_mask |= (1 << i)
		if nb != null and nb.terrain == Constants.TERRAIN.WATER:
			water_mask |= (1 << i)
		if _tram_rail_tiles.has("%d,%d" % [x + d.x, y + d.y]):
			tram_nb_mask |= (1 << i)
	var has_tram_rail := _tram_rail_tiles.has("%d,%d" % [x, y])
	return "%s|%s|%d|%d|%s|%s|%s|%s|%s|%s|%d|%d|%d|%d|%d|%s" % [
		str(tile.terrain),
		str(tile.type),
		int(tile.level),
		int(tile.variant),
		"1" if bool(tile.powered) else "0",
		"1" if bool(tile.connected) else "0",
		"1" if bool(tile.service_overloaded) else "0",
		"1" if bool(tile.power_overload) else "0",
		"1" if bool(tile.clinic_overload) else "0",
		"1" if has_tram_rail else "0",
		tram_nb_mask,
		road_mask,
		conn_road_mask,
		water_mask,
		int(tile.get("road_tier", 0)),
		str(tile.get("transit_stop", "")),
	]


func _refresh_nav_caches(city: Dictionary) -> void:
	_cached_roads.clear()
	_cached_connected_roads.clear()
	_cached_walkways.clear()
	var w: int = int(city.width)
	var h: int = int(city.height)
	for y in range(h):
		for x in range(w):
			var t: Dictionary = city.grid[y][x]
			if CityState.is_road_like(t):
				_cached_roads.append(t)
				if bool(t.connected):
					_cached_connected_roads.append(t)
					_cached_walkways.append(t)
			elif t.type == Constants.TILE_TYPE.PARK:
				_cached_walkways.append(t)


func get_last_growth_count() -> int:
	return _last_growth_count


func sync_city_tiles(city: Dictionary) -> void:
	_rebuild_tram_rail_lookup(city)
	var w: int = int(city.width)
	var h: int = int(city.height)
	var rebuilt_any := false
	_last_growth_count = 0

	for y in range(h):
		for x in range(w):
			var sig := _compute_tile_sig(city, x, y)
			if sig != str(_tile_sigs[y][x]):
				var td: Dictionary = city.grid[y][x]
				var new_lvl: int = int(td.level)
				var prev_lvl: int = int(_tile_levels[y][x])
				var is_zone: bool = td.type in [Constants.TILE_TYPE.RESIDENTIAL, Constants.TILE_TYPE.COMMERCIAL, Constants.TILE_TYPE.INDUSTRIAL]
				if _initial_sync_done and is_zone and new_lvl >= 1 and prev_lvl >= 0 and new_lvl > prev_lvl:
					_spawn_construction_scaffold(x, y, new_lvl)
					_last_growth_count += 1
				_tile_levels[y][x] = new_lvl if is_zone else -1
				_tile_sigs[y][x] = sig
				if _tile_nodes[y][x] != null:
					(_tile_nodes[y][x] as Node3D).queue_free()
				var node := _build_tile_node(city, x, y)
				tiles_root.add_child(node)
				_tile_nodes[y][x] = node
				rebuilt_any = true

	if rebuilt_any or not _initial_sync_done:
		if _story_camp_group != null and is_instance_valid(_story_camp_group):
			_story_camp_group.visible = not should_hide_story_camp(city, _story_camp_cy)
		if _story_pier_group != null and is_instance_valid(_story_pier_group):
			_story_pier_group.visible = not should_hide_story_pier(city, _story_pier_tile)
		if rebuilt_any:
			_refresh_nav_caches(city)
			for si in range(_active_scaffolds.size() - 1, -1, -1):
				var sc: Dictionary = _active_scaffolds[si]
				var sx: int = int(sc.get("x", -1))
				var sy: int = int(sc.get("y", -1))
				var st: Variant = CityState.get_tile(city, sx, sy)
				var still_zone: bool = st != null and st.type in [Constants.TILE_TYPE.RESIDENTIAL, Constants.TILE_TYPE.COMMERCIAL, Constants.TILE_TYPE.INDUSTRIAL] and int(st.level) >= 1
				if not still_zone:
					var snode: Node3D = sc.node
					if is_instance_valid(snode):
						snode.queue_free()
					_active_scaffolds.remove_at(si)
			_refresh_animated_refs()


static func should_hide_story_camp(city: Dictionary, cy: int) -> bool:
	if cy <= 0:
		return false
	for cx in [0, 1]:
		var t: Variant = CityState.get_tile(city, cx, cy - 1)
		if t != null and str(t.type) != Constants.TILE_TYPE.EMPTY:
			return true
	return false


static func should_hide_story_pier(city: Dictionary, pier_tile: Vector2i) -> bool:
	if pier_tile.x < 0 or pier_tile.y < 0:
		return false
	for dx in [0, 1]:
		var t: Variant = CityState.get_tile(city, pier_tile.x + dx, pier_tile.y)
		if CityState.is_road_like(t):
			return true
	return false


func _refresh_animated_refs() -> void:
	_turbine_rotors.clear()
	_smoke_puffs.clear()
	_fountain_jets.clear()
	_fountain_sprays.clear()
	_alert_beacons.clear()
	_house_smoke_puffs.clear()
	_season_garlands.clear()
	for row in _tile_nodes:
		for node in row:
			if node == null or not is_instance_valid(node):
				continue
			_collect_animated_from_node(node)
	_apply_season_colors()


func _collect_animated_from_node(node: Node) -> void:
	if node.has_meta("anim_kind"):
		var kind: String = str(node.get_meta("anim_kind"))
		if kind == "rotor":
			_turbine_rotors.append({
				"node": node,
				"speed": float(node.get_meta("rotor_speed", 2.0)),
				"phase": float(node.get_meta("rotor_phase", 0.0)),
			})
		elif kind == "smoke":
			_smoke_puffs.append({
				"node": node,
				"origin": node.position,
				"phase": float(node.get_meta("smoke_phase", 0.0)),
			})
		elif kind == "house_smoke":
			_house_smoke_puffs.append({
				"node": node,
				"origin": node.position,
				"phase": float(node.get_meta("smoke_phase", 0.0)),
			})
		elif kind == "season_garland":
			_season_garlands.append(node)
		elif kind == "fountain":
			_fountain_jets.append({
				"node": node,
				"base_y": node.position.y,
				"phase": float(node.get_meta("jet_phase", 0.0)),
			})
		elif kind == "fountain_spray":
			var sp := node as CPUParticles3D
			if sp != null:
				sp.emitting = (_quality_level >= 1)
				sp.visible = (_quality_level >= 1)
				_fountain_sprays.append(sp)
		elif kind == "alert":
			_alert_beacons.append({
				"node": node,
				"base_y": node.position.y,
				"phase": float(node.get_meta("alert_phase", 0.0)),
			})
	for child in node.get_children():
		_collect_animated_from_node(child)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	var mesh: BoxMesh
	if _box_mesh_cache.has(key):
		mesh = _box_mesh_cache[key]
	else:
		mesh = BoxMesh.new()
		mesh.size = size
		_box_mesh_cache[key] = mesh
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if absf(rot_y) > 0.0001:
		mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "%.3f,%.3f,%.3f,%d" % [top_r, bot_r, h, segs]
	var mesh: CylinderMesh
	if _cyl_mesh_cache.has(key):
		mesh = _cyl_mesh_cache[key]
	else:
		mesh = CylinderMesh.new()
		mesh.top_radius = top_r
		mesh.bottom_radius = bot_r
		mesh.height = h
		mesh.radial_segments = segs
		_cyl_mesh_cache[key] = mesh
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, r: float, pos: Vector3, mat: Material, scale_vec: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "%.3f" % r
	var mesh: SphereMesh
	if _sphere_mesh_cache.has(key):
		mesh = _sphere_mesh_cache[key]
	else:
		mesh = SphereMesh.new()
		mesh.radius = r
		mesh.height = r * 2.0
		mesh.radial_segments = 12
		mesh.rings = 8
		_sphere_mesh_cache[key] = mesh
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_vec
	parent.add_child(mi)
	return mi


func _add_prism_roof(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	var mesh: PrismMesh
	if _prism_mesh_cache.has(key):
		mesh = _prism_mesh_cache[key]
	else:
		mesh = PrismMesh.new()
		mesh.left_to_right = 0.5
		mesh.size = size
		_prism_mesh_cache[key] = mesh
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if absf(rot_y) > 0.0001:
		mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi


func _add_lamp_pool(parent: Node3D, pos: Vector3, diameter: float = 1.15) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(diameter, diameter)
	mi.mesh = pm
	mi.material_override = _lamp_pool_mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func get_crosswalk_layout(tier: int) -> Dictionary:
	var road_w: float = 1.06 if tier == 0 else (1.38 if tier == 1 else 1.66)
	var bar_len: float = 0.22 if tier == 0 else (0.20 if tier == 1 else 0.16)
	var offset: float = 0.65 if tier == 0 else (0.81 if tier == 1 else 0.91)
	return {"offset": offset, "bar_len": bar_len, "bar_span": road_w * 0.76}


static func get_stop_shelter_layout(tier: int) -> Dictionary:
	var road_w: float = 1.06 if tier == 0 else (1.38 if tier == 1 else 1.66)
	var depth: float = 0.15 if tier >= 2 else 0.24
	var offset: float = 0.91 if tier >= 2 else minf(0.84, road_w * 0.5 + 0.12)
	return {"offset": offset, "depth": depth}


static func get_transit_lane_offset(kind: String) -> float:
	# Trams run centered directly over the inlaid center steel rails (±0.16); buses use right lane
	return 0.0 if kind == "tram" else 0.28


static func get_gateway_gantry_layout() -> Dictionary:
	return {
		"x": 0.45,
		"post_offset_z": 1.04,
		"board_width_z": 1.96,
		"board_height": 0.50,
		"board_y": 1.66,
	}


static func get_sidewalk_offset(tile: Variant) -> float:
	if not CityState.is_road_like(tile):
		return 0.14
	var p_tier: int = Transit.get_road_tier(tile)
	var rw_p: float = 1.06 if p_tier == 0 else (1.38 if p_tier == 1 else 1.66)
	if tile.type == Constants.TILE_TYPE.BRIDGE:
		# Keep pedestrians comfortably inside bridge balustrades (rail center = rw_p * 0.5 + 0.10)
		return maxf(0.42, rw_p * 0.5 - 0.04)
	return minf(0.90, rw_p * 0.5 + 0.07)


static func get_headlight_beam_alpha(evening: float) -> float:
	return 0.22 * smoothstep(0.20, 0.80, evening)


static func get_transit_vehicle_count(path_len: int) -> int:
	if path_len < 2:
		return 0
	return 2 if path_len >= 8 else 1


static func resolve_car_segment(car: Dictionary, tile_size: float) -> Dictionary:
	var p0 := Vector3((float(car.x) + 0.5) * tile_size, 0.0, (float(car.y) + 0.5) * tile_size)
	var p1 := Vector3((float(car.tx) + 0.5) * tile_size, 0.0, (float(car.ty) + 0.5) * tile_size)
	var dir := p1 - p0
	var is_entering_west: bool = (not bool(car.get("exiting", false)) and float(car.get("progress", 0.0)) < 0.0)
	if is_entering_west and dir.length_squared() < 0.001:
		dir = Vector3(tile_size, 0.0, 0.0)
		p1 = p0 + dir
	return {"p0": p0, "p1": p1, "dir": dir}


func _add_headlight_beam(parent: Node3D, z_front: float, width_f: float, len_f: float) -> void:
	if _headlight_beam_mat == null:
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width_f, len_f)
	mi.mesh = pm
	mi.material_override = _headlight_beam_mat
	mi.rotation.y = PI
	mi.position = Vector3(0.0, 0.026, z_front + len_f * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func get_road_facing_yaw(city: Dictionary, x: int, y: int) -> float:
	# Local +Z is the front facade. S=0, E=+PI/2, N=PI, W=-PI/2.
	# Prefer an adjacent connected road, falling back to any adjacent road.
	var candidates := [
		{"dx": 0, "dy": 1, "yaw": 0.0},
		{"dx": 1, "dy": 0, "yaw": PI * 0.5},
		{"dx": 0, "dy": -1, "yaw": PI},
		{"dx": -1, "dy": 0, "yaw": -PI * 0.5},
	]
	var fallback_yaw: float = 0.0
	var has_fallback := false
	for c in candidates:
		var nb: Variant = CityState.get_tile(city, x + int(c.dx), y + int(c.dy))
		if CityState.is_road_like(nb):
			if bool(nb.connected):
				return float(c.yaw)
			if not has_fallback:
				fallback_yaw = float(c.yaw)
				has_fallback = true
	return fallback_yaw


static func get_alert_beacon_spec(tile: Dictionary) -> Dictionary:
	var t_type: String = str(tile.get("type", Constants.TILE_TYPE.EMPTY))
	var lvl: int = int(tile.get("level", 0))
	var is_zone: bool = (
		t_type == Constants.TILE_TYPE.RESIDENTIAL
		or t_type == Constants.TILE_TYPE.COMMERCIAL
		or t_type == Constants.TILE_TYPE.INDUSTRIAL
	)
	var is_service: bool = (t_type == Constants.TILE_TYPE.POWER or t_type == Constants.TILE_TYPE.CLINIC)
	if not is_zone and not is_service:
		return {}

	var y_pos: float = 1.55
	if is_zone:
		y_pos = 0.72 if lvl <= 0 else (1.55 if lvl == 1 else (1.92 if lvl == 2 else 2.42))
	elif t_type == Constants.TILE_TYPE.POWER:
		y_pos = 2.58
	else:
		y_pos = 1.82

	if not bool(tile.get("connected", false)):
		return {"key": "alert_disconnected", "color": Color("#c95c50"), "y": y_pos, "reason": "disconnected"}
	if is_service and bool(tile.get("service_overloaded", false)):
		return {"key": "alert_service_over", "color": Color("#c94c44"), "y": y_pos, "reason": "service_overloaded"}
	if is_zone and lvl >= 1 and bool(tile.get("power_overload", false)):
		return {"key": "alert_brownout", "color": Color("#cf4e42"), "y": y_pos, "reason": "power_overload"}
	if is_zone and lvl >= 1 and not bool(tile.get("powered", false)):
		return {"key": "alert_unpowered", "color": Color("#c9a86a"), "y": y_pos, "reason": "unpowered"}
	return {}


func _build_tile_node(city: Dictionary, x: int, y: int) -> Node3D:
	var tile: Dictionary = city.grid[y][x]
	var root := Node3D.new()
	root.position = Vector3((float(x) + 0.5) * TILE_SIZE, 0.0, (float(y) + 0.5) * TILE_SIZE)

	# 1. Ground or Water base
	if tile.terrain == Constants.TERRAIN.WATER:
		_build_water_tile(city, root, x, y)
	else:
		_build_grass_tile(city, root, tile, x, y)

	# 2. Structures / Forest
	if tile.type == Constants.TILE_TYPE.ROAD or tile.type == Constants.TILE_TYPE.BRIDGE:
		_build_road_or_bridge(city, root, tile, x, y)
	elif tile.type == Constants.TILE_TYPE.RESIDENTIAL or tile.type == Constants.TILE_TYPE.COMMERCIAL or tile.type == Constants.TILE_TYPE.INDUSTRIAL or tile.type == Constants.TILE_TYPE.CLINIC:
		var b_root := Node3D.new()
		b_root.rotation.y = get_road_facing_yaw(city, x, y)
		root.add_child(b_root)
		if tile.type == Constants.TILE_TYPE.RESIDENTIAL:
			_build_residential(b_root, tile)
		elif tile.type == Constants.TILE_TYPE.COMMERCIAL:
			_build_commercial(b_root, tile)
		elif tile.type == Constants.TILE_TYPE.INDUSTRIAL:
			_build_industrial(b_root, tile)
		else:
			_build_clinic(b_root, tile)
	elif tile.type == Constants.TILE_TYPE.PARK:
		_build_park(root, tile)
	elif tile.type == Constants.TILE_TYPE.POWER:
		_build_power(root, tile)
	elif tile.terrain == Constants.TERRAIN.FOREST:
		_build_forest(root, x, y, int(tile.variant))

	# 3. Height-aware indicator beacon for disconnected / brownout / unpowered / overloaded tiles
	var beacon := get_alert_beacon_spec(tile)
	if not beacon.is_empty():
		var alert_mat := _get_mat(str(beacon.key), beacon.color as Color, 0.3)
		var alert := _no_shadow(_add_box(root, Vector3(0.16, 0.16, 0.16), Vector3(0.0, float(beacon.y), 0.0), alert_mat, deg_to_rad(45.0)))
		alert.rotation.x = deg_to_rad(35.0)
		alert.set_meta("anim_kind", "alert")
		alert.set_meta("alert_phase", float(x * 3 + y * 5) * 0.4)

	return root


func _build_grass_tile(city: Dictionary, root: Node3D, tile: Dictionary, x: int, y: int) -> void:
	var idx: int = tile_hash(x, y, 2) % GRASS_SHADES.size()
	var grass_mat := _get_textured_mat("grass_pbr_%d" % idx, GRASS_SHADES[idx], "grass", 0.90, 0.0, 1.0, 0.35)
	_add_box(root, Vector3(TILE_SIZE, 0.20, TILE_SIZE), Vector3(0.0, -0.10, 0.0), grass_mat)

	# Sandy bank trim along edges bordering water
	var sand_mat := _get_mat("sand_bank", Color("#d6c49c"), 0.85)
	var edge_offsets := [
		Vector3(0.0, 0.012, -TILE_SIZE * 0.5 + 0.12), # N
		Vector3(TILE_SIZE * 0.5 - 0.12, 0.012, 0.0),  # E
		Vector3(0.0, 0.012, TILE_SIZE * 0.5 - 0.12),  # S
		Vector3(-TILE_SIZE * 0.5 + 0.12, 0.012, 0.0), # W
	]
	var edge_sizes := [
		Vector3(TILE_SIZE, 0.024, 0.24),
		Vector3(0.24, 0.024, TILE_SIZE),
		Vector3(TILE_SIZE, 0.024, 0.24),
		Vector3(0.24, 0.024, TILE_SIZE),
	]
	for i in range(4):
		var d: Vector2i = CityState.DIRS[i]
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if nb != null and nb.terrain == Constants.TERRAIN.WATER:
			_no_shadow(_add_box(root, edge_sizes[i], edge_offsets[i], sand_mat))

	# Subtle wildflowers & grass tufts on empty grass tiles
	if tile.type == Constants.TILE_TYPE.EMPTY and tile.terrain == Constants.TERRAIN.GRASS:
		var h0: int = tile_hash(x, y, 9)
		if h0 % 3 != 0:
			var count: int = 2 + (h0 % 3)
			for i in range(count):
				var hi: int = tile_hash(x, y, 20 + i)
				var fx: float = (float(hi % 100) / 100.0 - 0.5) * 1.4
				var fz: float = (float((hi >> 8) % 100) / 100.0 - 0.5) * 1.4
				var fcol: Color = FLOWER_COLORS[hi % FLOWER_COLORS.size()]
				var fmat := _get_mat("flower_%d" % (hi % FLOWER_COLORS.size()), fcol, 0.7)
				_no_shadow(_add_sphere(root, 0.055, Vector3(fx, 0.04, fz), fmat, Vector3(1.0, 0.75, 1.0)))


func _build_water_tile(city: Dictionary, root: Node3D, x: int, y: int) -> void:
	# Riverbed
	var bed_mat := _get_mat("riverbed", Color("#264f54"), 0.92)
	_add_box(root, Vector3(TILE_SIZE, 0.14, TILE_SIZE), Vector3(0.0, -0.42, 0.0), bed_mat)

	# Animated water surface with Fresnel sunset reflection (must not cast dark shadow onto riverbed)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(TILE_SIZE, TILE_SIZE)
	water.mesh = plane
	water.material_override = _water_mat
	water.position = Vector3(0.0, -0.14, 0.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water)

	# Wet sand shelves & subtle shoreline foam along land borders
	var wet_sand_mat := _get_mat("wet_sand", Color("#c9b184"), 0.78)
	var foam_mat := _get_mat("shore_foam", Color(0.87, 0.89, 0.87, 0.52), 0.45)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.render_priority = -1
	var bank_offsets := [
		Vector3(0.0, -0.09, -TILE_SIZE * 0.5 + 0.11),
		Vector3(TILE_SIZE * 0.5 - 0.11, -0.09, 0.0),
		Vector3(0.0, -0.09, TILE_SIZE * 0.5 - 0.11),
		Vector3(-TILE_SIZE * 0.5 + 0.11, -0.09, 0.0),
	]
	var bank_sizes := [
		Vector3(TILE_SIZE, 0.16, 0.22),
		Vector3(0.22, 0.16, TILE_SIZE),
		Vector3(TILE_SIZE, 0.16, 0.22),
		Vector3(0.22, 0.16, TILE_SIZE),
	]
	var foam_offsets := [
		Vector3(0.0, -0.125, -TILE_SIZE * 0.5 + 0.27),
		Vector3(TILE_SIZE * 0.5 - 0.27, -0.125, 0.0),
		Vector3(0.0, -0.125, TILE_SIZE * 0.5 - 0.27),
		Vector3(-TILE_SIZE * 0.5 + 0.27, -0.125, 0.0),
	]
	var foam_sizes := [
		Vector3(TILE_SIZE, 0.015, 0.09),
		Vector3(0.09, 0.015, TILE_SIZE),
		Vector3(TILE_SIZE, 0.015, 0.09),
		Vector3(0.09, 0.015, TILE_SIZE),
	]
	for i in range(4):
		var d: Vector2i = CityState.DIRS[i]
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if nb != null and nb.terrain != Constants.TERRAIN.WATER:
			var b_pos: Vector3 = bank_offsets[i]
			var f_pos: Vector3 = foam_offsets[i]
			if i == 1 or i == 3:
				b_pos.y -= 0.002
				f_pos.y += 0.001
			_add_box(root, bank_sizes[i], b_pos, wet_sand_mat)
			_no_shadow(_add_box(root, foam_sizes[i], f_pos, foam_mat))
			# Rounded riverbank boulders on select edges (sprite sheet reference)
			var h_rock: int = tile_hash(x, y, 70 + i)
			if h_rock % 3 == 0:
				var rock_mat := _get_textured_mat("river_boulder", Color("#767972"), "stone", 0.90, 0.0, 1.2, 0.5)
				var side_shift: float = (float(h_rock % 10) / 10.0 - 0.5) * 1.1
				var rpos: Vector3
				if i == 0:
					rpos = Vector3(side_shift, -0.04, -TILE_SIZE * 0.5 + 0.18)
				elif i == 1:
					rpos = Vector3(TILE_SIZE * 0.5 - 0.18, -0.04, side_shift)
				elif i == 2:
					rpos = Vector3(side_shift, -0.04, TILE_SIZE * 0.5 - 0.18)
				else:
					rpos = Vector3(-TILE_SIZE * 0.5 + 0.18, -0.04, side_shift)
				var rsc: float = 0.12 + float((h_rock >> 4) % 10) * 0.012
				_add_sphere(root, rsc, rpos, rock_mat, Vector3(1.25, 0.72, 1.05))
				if h_rock % 2 == 0:
					_add_sphere(root, rsc * 0.65, rpos + Vector3(0.16, -0.02, 0.10), rock_mat, Vector3(1.1, 0.68, 1.15))
			# Sparse muted reeds & cattails along non-bridge calm banks (cattail parented to stalk)
			var wtile: Dictionary = city.grid[y][x]
			if wtile.type != Constants.TILE_TYPE.BRIDGE and ((h_rock >> 2) % 3 == 0):
				var reed_mat := _get_foliage_mat("fol_sway_reed", Color("#586e49"))
				var cattail_mat := _get_foliage_mat("fol_sway_cattail", Color("#6a4e37"))
				var r_shift: float = (float((h_rock >> 6) % 10) / 10.0 - 0.5) * 1.15
				var reed_base: Vector3
				if i == 0:
					reed_base = Vector3(r_shift, -0.10, -TILE_SIZE * 0.5 + 0.24)
				elif i == 1:
					reed_base = Vector3(TILE_SIZE * 0.5 - 0.24, -0.10, r_shift)
				elif i == 2:
					reed_base = Vector3(r_shift, -0.10, TILE_SIZE * 0.5 - 0.24)
				else:
					reed_base = Vector3(-TILE_SIZE * 0.5 + 0.24, -0.10, r_shift)
				for ri in range(3):
					var off_x: float = (float(ri) - 1.0) * 0.08
					var rh: float = 0.24 + float((h_rock + ri * 7) % 10) * 0.015
					var stalk := _add_cyl(root, 0.010, 0.015, rh, reed_base + Vector3(off_x, rh * 0.5, float(ri % 2) * 0.05), reed_mat, 5)
					stalk.rotation.z = (float(ri) - 1.0) * 0.14
					if ri == 1:
						_add_cyl(stalk, 0.022, 0.022, 0.075, Vector3(0.0, rh * 0.36, 0.0), cattail_mat, 6)


func _build_pine_tree(root: Node3D, pos: Vector3, scale_f: float, shade_idx: int) -> void:
	# Tiered conifer/pine matching owner sprite sheet silhouette in natural muted greens
	var trunk_mat := _get_textured_mat("tree_trunk_pbr", Color("#614330"), "wood", 0.92, 0.0, 1.2, 0.4)
	_add_cyl(root, 0.05 * scale_f, 0.095 * scale_f, 0.34 * scale_f, pos + Vector3(0.0, 0.17 * scale_f, 0.0), trunk_mat, 8)
	var pine_shades := [Color("#3b5c3c"), Color("#436741"), Color("#4d7248"), Color("#567a4e")]
	var base_i: int = shade_idx % 2
	var tiers := [
		{"r_bot": 0.40, "r_top": 0.08, "h": 0.36, "y": 0.38, "c": pine_shades[base_i]},
		{"r_bot": 0.33, "r_top": 0.06, "h": 0.34, "y": 0.58, "c": pine_shades[base_i + 1]},
		{"r_bot": 0.25, "r_top": 0.05, "h": 0.32, "y": 0.76, "c": pine_shades[mini(3, base_i + 2)]},
		{"r_bot": 0.16, "r_top": 0.015, "h": 0.28, "y": 0.92, "c": pine_shades[3]},
	]
	for ti in range(tiers.size()):
		var td: Dictionary = tiers[ti]
		var fmat := _get_foliage_mat("pine_sway_%d_%d" % [base_i, ti], td.c)
		_add_cyl(root, float(td.r_top) * scale_f, float(td.r_bot) * scale_f, float(td.h) * scale_f, pos + Vector3(0.0, float(td.y) * scale_f, 0.0), fmat, 9)


func _build_tree(root: Node3D, pos: Vector3, scale_f: float, pink: bool, shade_idx: int) -> void:
	var trunk_mat := _get_textured_mat("tree_trunk_pbr", Color("#614330"), "wood", 0.92, 0.0, 1.2, 0.4)
	# Flared root trunk + angled main branches (owner sprite sheet reference)
	_add_cyl(root, 0.055 * scale_f, 0.115 * scale_f, 0.46 * scale_f, pos + Vector3(0.0, 0.23 * scale_f, 0.0), trunk_mat, 8)
	_add_cyl(root, 0.025 * scale_f, 0.045 * scale_f, 0.24 * scale_f, pos + Vector3(-0.08 * scale_f, 0.38 * scale_f, 0.03 * scale_f), trunk_mat, 6).rotation.z = deg_to_rad(28.0)
	_add_cyl(root, 0.025 * scale_f, 0.045 * scale_f, 0.22 * scale_f, pos + Vector3(0.08 * scale_f, 0.39 * scale_f, -0.02 * scale_f), trunk_mat, 6).rotation.z = deg_to_rad(-25.0)

	var c_main: Color
	var c_hi: Color
	if pink:
		c_main = PINK_FOLIAGE[shade_idx % 3]
		c_hi = PINK_FOLIAGE[3]
	else:
		c_main = GREEN_FOLIAGE[shade_idx % GREEN_FOLIAGE.size()]
		c_hi = GREEN_FOLIAGE[2]

	var mat_main := _get_foliage_mat("fol_sway_%s_%d" % ["p" if pink else "g", shade_idx % 3], c_main)
	var mat_hi := _get_foliage_mat("fol_sway_hi_%s" % ["p" if pink else "g"], c_hi)

	_add_sphere(root, 0.31 * scale_f, pos + Vector3(0.0, 0.58 * scale_f, 0.0), mat_main, Vector3(1.10, 0.88, 1.08))
	_add_sphere(root, 0.22 * scale_f, pos + Vector3(-0.18 * scale_f, 0.52 * scale_f, 0.11 * scale_f), mat_main)
	_add_sphere(root, 0.21 * scale_f, pos + Vector3(0.17 * scale_f, 0.53 * scale_f, -0.10 * scale_f), mat_hi)
	_add_sphere(root, 0.18 * scale_f, pos + Vector3(-0.04 * scale_f, 0.75 * scale_f, -0.03 * scale_f), mat_hi)
	_add_sphere(root, 0.16 * scale_f, pos + Vector3(0.10 * scale_f, 0.68 * scale_f, 0.14 * scale_f), mat_main)


func _build_forest(root: Node3D, x: int, y: int, variant: int) -> void:
	var h0: int = tile_hash(x, y, variant + 17)
	var count: int = 2 + (h0 % 2)
	var slots := [
		Vector3(-0.46, 0.0, -0.42),
		Vector3(0.42, 0.0, -0.25),
		Vector3(-0.08, 0.0, 0.44),
	]
	for i in range(count):
		var hi: int = tile_hash(x, y, 40 + i)
		var pos: Vector3 = slots[i] + Vector3(
			(float(hi % 20) / 20.0 - 0.5) * 0.22,
			0.0,
			(float((hi >> 5) % 20) / 20.0 - 0.5) * 0.22
		)
		var sc: float = 1.10 + float(hi % 30) * 0.012
		var roll: int = hi % 20
		if roll < 2:
			_build_tree(root, pos, sc, true, hi) # ~10% pale blossom accent
		elif roll < 13:
			_build_pine_tree(root, pos, sc * 1.05, hi) # ~55% layered pine
		else:
			_build_tree(root, pos, sc, false, hi) # ~35% deciduous green


func _build_road_or_bridge(city: Dictionary, root: Node3D, tile: Dictionary, x: int, y: int) -> void:
	var n: bool = CityState.is_road_like(CityState.get_tile(city, x, y - 1))
	var e: bool = CityState.is_road_like(CityState.get_tile(city, x + 1, y))
	var s: bool = CityState.is_road_like(CityState.get_tile(city, x, y + 1))
	var w: bool = CityState.is_road_like(CityState.get_tile(city, x - 1, y))
	if bool(tile.get("outside_connection", false)):
		if x == 0:
			w = true
		elif x == int(city.width) - 1:
			e = true
		if y == 0:
			n = true
		elif y == int(city.height) - 1:
			s = true

	var is_bridge: bool = tile.type == Constants.TILE_TYPE.BRIDGE
	var base_y: float = 0.16 if is_bridge else 0.0
	var tier: int = Transit.get_road_tier(tile)
	var road_w: float = 1.06 if tier == 0 else (1.38 if tier == 1 else 1.66)
	var curb_w: float = road_w + 0.20

	var curb_mat := _get_textured_mat("bridge_deck_pbr" if is_bridge else "road_curb_pbr", Color("#a98b6d") if is_bridge else Color("#c9c2b2"), "wood" if is_bridge else "stone", 0.84, 0.0, 2.0, 0.35)
	var asphalt_col: Color = Color("#4a4d52") if tier == 0 else (Color("#42464d") if tier == 1 else Color("#3a3e45"))
	if is_bridge:
		asphalt_col = asphalt_col.lightened(0.06)
	var asphalt_mat := _get_textured_mat("asphalt_pbr_t%d_%s" % [tier, "b" if is_bridge else "r"], asphalt_col, "asphalt", 0.84, 0.0, 2.0, 0.40)
	var stripe_mat := _get_mat("road_stripe", Color("#e8d9ae"), 0.6)
	var median_mat := _get_mat("road_median", Color("#b5afa2"), 0.80)

	if is_bridge:
		# Stone masonry piers/abutments & subtle arched timber-stone deck sized to road tier
		var pier_mat := _get_textured_mat("bridge_pier_pbr", Color("#9a8b78"), "stone", 0.86, 0.0, 1.5, 0.50)
		var timber_mat := _get_textured_mat("bridge_timber_pbr", Color("#8a6244"), "wood", 0.82, 0.0, 2.0, 0.42)
		var ew_cnt: int = (1 if e else 0) + (1 if w else 0)
		var ns_cnt: int = (1 if n else 0) + (1 if s else 0)
		var ew_bridge: bool = ew_cnt >= ns_cnt and ew_cnt > 0
		var deck_cross_w: float = minf(TILE_SIZE, road_w + 0.40)
		if ew_bridge:
			_add_box(root, Vector3(0.32, 0.58, road_w + 0.34), Vector3(-0.84, -0.14, 0.0), pier_mat)
			_add_box(root, Vector3(0.32, 0.58, road_w + 0.34), Vector3(0.84, -0.14, 0.0), pier_mat)
			for sz in [-road_w * 0.5 - 0.14, road_w * 0.5 + 0.14]:
				_add_box(root, Vector3(0.55, 0.24, 0.14), Vector3(-0.52, 0.01, sz), pier_mat)
				_add_box(root, Vector3(0.55, 0.24, 0.14), Vector3(0.52, 0.01, sz), pier_mat)
				_add_box(root, Vector3(0.82, 0.12, 0.16), Vector3(0.0, 0.11, sz), pier_mat)
			_add_box(root, Vector3(TILE_SIZE, 0.10, deck_cross_w), Vector3(0.0, base_y - 0.02, 0.0), timber_mat)
		else:
			_add_box(root, Vector3(road_w + 0.34, 0.58, 0.32), Vector3(0.0, -0.14, -0.84), pier_mat)
			_add_box(root, Vector3(road_w + 0.34, 0.58, 0.32), Vector3(0.0, -0.14, 0.84), pier_mat)
			for sx in [-road_w * 0.5 - 0.14, road_w * 0.5 + 0.14]:
				_add_box(root, Vector3(0.14, 0.24, 0.55), Vector3(sx, 0.01, -0.52), pier_mat)
				_add_box(root, Vector3(0.14, 0.24, 0.55), Vector3(sx, 0.01, 0.52), pier_mat)
				_add_box(root, Vector3(0.16, 0.12, 0.82), Vector3(sx, 0.11, 0.0), pier_mat)
			_add_box(root, Vector3(deck_cross_w, 0.10, TILE_SIZE), Vector3(0.0, base_y - 0.02, 0.0), timber_mat)
		if ns_cnt > 0 and ew_cnt > 0:
			_add_box(root, Vector3(TILE_SIZE, 0.098, TILE_SIZE), Vector3(0.0, base_y - 0.022, 0.0), timber_mat)
	else:
		# Offset center curb slightly (-0.001) to avoid coplanar z-fighting with road arms
		_add_box(root, Vector3(curb_w, 0.04, curb_w), Vector3(0.0, 0.019, 0.0), curb_mat)
		if n:
			_add_box(root, Vector3(curb_w, 0.04, 1.0 - curb_w * 0.5), Vector3(0.0, 0.020, -0.5 - curb_w * 0.25), curb_mat)
		if s:
			_add_box(root, Vector3(curb_w, 0.04, 1.0 - curb_w * 0.5), Vector3(0.0, 0.020, 0.5 + curb_w * 0.25), curb_mat)
		if w:
			_add_box(root, Vector3(1.0 - curb_w * 0.5, 0.04, curb_w), Vector3(-0.5 - curb_w * 0.25, 0.021, 0.0), curb_mat)
		if e:
			_add_box(root, Vector3(1.0 - curb_w * 0.5, 0.04, curb_w), Vector3(0.5 + curb_w * 0.25, 0.021, 0.0), curb_mat)

	# Asphalt surface (non-overlapping arm spans prevent coplanar z-fighting at junctions)
	var deg: int = (1 if n else 0) + (1 if e else 0) + (1 if s else 0) + (1 if w else 0)
	_add_box(root, Vector3(road_w, 0.06, road_w), Vector3(0.0, base_y + 0.029, 0.0), asphalt_mat)
	var center_mat: StandardMaterial3D = median_mat if tier == 2 else stripe_mat
	var center_w: float = 0.16 if tier == 2 else (0.12 if tier == 1 else 0.08)
	var draw_stripes: bool = is_bridge or deg < 3
	var arm_len: float = maxf(0.05, 1.0 - road_w * 0.5)
	var arm_off: float = road_w * 0.5 + arm_len * 0.5
	var st_len: float = 0.42 if tier >= 1 else 0.36
	var st_h: float = 0.025 if tier == 2 else 0.014
	if n:
		_add_box(root, Vector3(road_w, 0.06, arm_len), Vector3(0.0, base_y + 0.030, -arm_off), asphalt_mat)
		if draw_stripes:
			_no_shadow(_add_box(root, Vector3(center_w, st_h, st_len), Vector3(0.0, base_y + 0.066, -0.65), center_mat))
	if s:
		_add_box(root, Vector3(road_w, 0.06, arm_len), Vector3(0.0, base_y + 0.030, arm_off), asphalt_mat)
		if draw_stripes:
			_no_shadow(_add_box(root, Vector3(center_w, st_h, st_len), Vector3(0.0, base_y + 0.066, 0.65), center_mat))
	if w:
		_add_box(root, Vector3(arm_len, 0.06, road_w), Vector3(-arm_off, base_y + 0.031, 0.0), asphalt_mat)
		if draw_stripes:
			_no_shadow(_add_box(root, Vector3(st_len, st_h, center_w), Vector3(-0.65, base_y + 0.066, 0.0), center_mat))
	if e:
		_add_box(root, Vector3(arm_len, 0.06, road_w), Vector3(arm_off, base_y + 0.031, 0.0), asphalt_mat)
		if draw_stripes:
			_no_shadow(_add_box(root, Vector3(st_len, st_h, center_w), Vector3(0.65, base_y + 0.066, 0.0), center_mat))
	if deg == 0:
		_no_shadow(_add_box(root, Vector3(0.32, 0.014, 0.08), Vector3(0.0, base_y + 0.066, 0.0), stripe_mat))

	# Muted zebra crosswalks at 3-way and 4-way intersections (non-bridge)
	if not is_bridge and deg >= 3:
		var xwalk_mat := _get_mat("road_crosswalk", Color("#dfd7c3"), 0.72)
		var cw := get_crosswalk_layout(tier)
		var bar_span: float = float(cw.bar_span)
		var bar_step: float = bar_span / 3.0
		var cw_off: float = float(cw.offset)
		var bar_len: float = float(cw.bar_len)
		for ci in range(4):
			var off_c: float = -bar_span * 0.5 + float(ci) * bar_step
			if n:
				_no_shadow(_add_box(root, Vector3(0.09, 0.012, bar_len), Vector3(off_c, base_y + 0.067, -cw_off), xwalk_mat))
			if s:
				_no_shadow(_add_box(root, Vector3(0.09, 0.012, bar_len), Vector3(off_c, base_y + 0.067, cw_off), xwalk_mat))
			if w:
				_no_shadow(_add_box(root, Vector3(bar_len, 0.012, 0.09), Vector3(-cw_off, base_y + 0.067, off_c), xwalk_mat))
			if e:
				_no_shadow(_add_box(root, Vector3(bar_len, 0.012, 0.09), Vector3(cw_off, base_y + 0.067, off_c), xwalk_mat))

	# Subtle inlaid steel tram rail tracks along active tram routes (offset E-W slightly to prevent z-fighting)
	if _tram_rail_tiles.has("%d,%d" % [x, y]):
		var rail_steel := _get_mat("tram_rail_steel", Color("#6c737c"), 0.45, 0.65)
		var rail_g: float = 0.16
		var tn: bool = _tram_rail_tiles.has("%d,%d" % [x, y - 1])
		var ts: bool = _tram_rail_tiles.has("%d,%d" % [x, y + 1])
		var tw: bool = _tram_rail_tiles.has("%d,%d" % [x - 1, y])
		var te: bool = _tram_rail_tiles.has("%d,%d" % [x + 1, y])
		if tn or ts:
			var r_start: float = -1.0 if tn else -0.175
			var r_end: float = 1.0 if ts else 0.175
			var r_len: float = r_end - r_start
			var r_mid: float = (r_start + r_end) * 0.5
			_no_shadow(_add_box(root, Vector3(0.036, 0.014, r_len), Vector3(-rail_g, base_y + 0.069, r_mid), rail_steel))
			_no_shadow(_add_box(root, Vector3(0.036, 0.014, r_len), Vector3(rail_g, base_y + 0.069, r_mid), rail_steel))
		if tw or te:
			var r_start_x: float = -1.0 if tw else -0.175
			var r_end_x: float = 1.0 if te else 0.175
			var r_len_x: float = r_end_x - r_start_x
			var r_mid_x: float = (r_start_x + r_end_x) * 0.5
			_no_shadow(_add_box(root, Vector3(r_len_x, 0.014, 0.036), Vector3(r_mid_x, base_y + 0.0705, -rail_g), rail_steel))
			_no_shadow(_add_box(root, Vector3(r_len_x, 0.014, 0.036), Vector3(r_mid_x, base_y + 0.0705, rail_g), rail_steel))

	# Transit stop shelter (bus or tram), placed on non-road side or diagonal corner at 4-way junctions
	var stop_kind: String = str(tile.get("transit_stop", ""))
	if not stop_kind.is_empty():
		var stop_roof_col: Color = Color("#4d7a64") if stop_kind == "bus" else Color("#526d8a")
		var stop_roof_mat := _get_mat("stop_roof_%s" % stop_kind, stop_roof_col, 0.55)
		var stop_pole_mat := _get_mat("lamp_pole", Color("#3a3d42"), 0.55, 0.45)
		var sl := get_stop_shelter_layout(tier)
		var s_off: float = float(sl.offset)
		var s_depth: float = float(sl.depth)
		var shelter := Node3D.new()
		if not n:
			shelter.position = Vector3(0.0, base_y, -s_off)
		elif not s:
			shelter.position = Vector3(0.0, base_y, s_off)
			shelter.rotation.y = PI
		elif not e:
			shelter.position = Vector3(s_off, base_y, 0.0)
			shelter.rotation.y = -PI * 0.5
		elif not w:
			shelter.position = Vector3(-s_off, base_y, 0.0)
			shelter.rotation.y = PI * 0.5
		else:
			# 4-way junction: tuck compactly onto NW diagonal corner clear of traffic lanes
			var c_off: float = minf(0.90, maxf(0.68, road_w * 0.5 + 0.14))
			shelter.position = Vector3(-c_off, base_y, -c_off)
			shelter.rotation.y = PI * 0.25
		root.add_child(shelter)
		_add_cyl(shelter, 0.024, 0.024, 0.54, Vector3(-0.26, 0.27, 0.0), stop_pole_mat, 6)
		_add_cyl(shelter, 0.024, 0.024, 0.54, Vector3(0.26, 0.27, 0.0), stop_pole_mat, 6)
		_add_box(shelter, Vector3(0.62, 0.06, s_depth), Vector3(0.0, 0.54, 0.0), stop_roof_mat)
		_add_box(shelter, Vector3(0.08, 0.03, 0.03), Vector3(0.32, 0.56, 0.0), stop_pole_mat)
		_add_box(shelter, Vector3(0.08, 0.14, 0.04), Vector3(0.36, 0.62, 0.0), stop_roof_mat)

	# Warm sunset streetlamps on alternating road edges (pool y=0.072 stays below headlight beam y=0.086)
	if not is_bridge and ((x + y) % 2 == 0):
		var pole_mat := _get_mat("lamp_pole", Color("#3a3d42"), 0.55, 0.45)
		var off_l: float = minf(0.88, road_w * 0.5 + 0.10)
		var lz: float = -off_l if (x % 2 == 0) else off_l
		var lx: float = off_l if (y % 2 == 0) else -off_l
		_add_cyl(root, 0.022, 0.03, 0.68, Vector3(lx, base_y + 0.34, lz), pole_mat, 6)
		_no_shadow(_add_sphere(root, 0.055, Vector3(lx, base_y + 0.70, lz), _lamp_bulb_mat))
		_add_lamp_pool(root, Vector3(lx, base_y + 0.072, lz), 1.15)

	# Bridge wooden post-and-rail balustrades
	if is_bridge:
		var rail_mat := _get_textured_mat("bridge_rail_wood", Color("#7c583c"), "wood", 0.80, 0.0, 1.5, 0.35)
		var post_mat := _get_textured_mat("bridge_post_stone", Color("#b2a38d"), "stone", 0.82, 0.0, 1.0, 0.40)
		if not n:
			_add_box(root, Vector3(TILE_SIZE - 0.12, 0.09, 0.08), Vector3(0.0, base_y + 0.22, -road_w * 0.5 - 0.10), rail_mat)
			_add_box(root, Vector3(TILE_SIZE - 0.12, 0.06, 0.06), Vector3(0.0, base_y + 0.12, -road_w * 0.5 - 0.10), rail_mat)
			for px in [-0.82, 0.0, 0.82]:
				_add_box(root, Vector3(0.11, 0.30, 0.11), Vector3(px, base_y + 0.15, -road_w * 0.5 - 0.10), post_mat)
		if not s:
			_add_box(root, Vector3(TILE_SIZE - 0.12, 0.09, 0.08), Vector3(0.0, base_y + 0.22, road_w * 0.5 + 0.10), rail_mat)
			_add_box(root, Vector3(TILE_SIZE - 0.12, 0.06, 0.06), Vector3(0.0, base_y + 0.12, road_w * 0.5 + 0.10), rail_mat)
			for px in [-0.82, 0.0, 0.82]:
				_add_box(root, Vector3(0.11, 0.30, 0.11), Vector3(px, base_y + 0.15, road_w * 0.5 + 0.10), post_mat)
		if not w and (n or s):
			_add_box(root, Vector3(0.08, 0.09, TILE_SIZE - 0.12), Vector3(-road_w * 0.5 - 0.10, base_y + 0.22, 0.0), rail_mat)
			_add_box(root, Vector3(0.06, 0.06, TILE_SIZE - 0.12), Vector3(-road_w * 0.5 - 0.10, base_y + 0.12, 0.0), rail_mat)
			for pz in [-0.82, 0.0, 0.82]:
				_add_box(root, Vector3(0.11, 0.30, 0.11), Vector3(-road_w * 0.5 - 0.10, base_y + 0.15, pz), post_mat)
		if not e and (n or s):
			_add_box(root, Vector3(0.08, 0.09, TILE_SIZE - 0.12), Vector3(road_w * 0.5 + 0.10, base_y + 0.22, 0.0), rail_mat)
			_add_box(root, Vector3(0.06, 0.06, TILE_SIZE - 0.12), Vector3(road_w * 0.5 + 0.10, base_y + 0.12, 0.0), rail_mat)
			for pz in [-0.82, 0.0, 0.82]:
				_add_box(root, Vector3(0.11, 0.30, 0.11), Vector3(road_w * 0.5 + 0.10, base_y + 0.15, pz), post_mat)
		# Warm bridge lantern posts on alternating spans (corner fallback for 4-way bridges)
		if (x + y) % 2 == 0:
			var bpole_mat := _get_mat("lamp_pole", Color("#3a3d42"), 0.55, 0.45)
			var b_off: float = road_w * 0.5 + 0.10
			var bl_pos := Vector3(-b_off, base_y + 0.30, -b_off)
			if not n:
				bl_pos = Vector3(0.0, base_y + 0.30, -b_off)
			elif not s:
				bl_pos = Vector3(0.0, base_y + 0.30, b_off)
			elif not e:
				bl_pos = Vector3(b_off, base_y + 0.30, 0.0)
			elif not w:
				bl_pos = Vector3(-b_off, base_y + 0.30, 0.0)
			_add_cyl(root, 0.020, 0.026, 0.48, bl_pos + Vector3(0.0, 0.24, 0.0), bpole_mat, 6)
			_no_shadow(_add_sphere(root, 0.052, bl_pos + Vector3(0.0, 0.50, 0.0), _lamp_bulb_mat))
			_add_lamp_pool(root, Vector3(bl_pos.x, base_y + 0.072, bl_pos.z), 0.95)


func _build_zone_plot_frame(root: Node3D, color: Color, key: String) -> void:
	var frame_mat := _get_mat("zone_frame_" + key, color, 0.6)
	var half: float = 0.78
	var bar_len: float = 1.62
	_add_box(root, Vector3(bar_len, 0.04, 0.06), Vector3(0.0, 0.02, -half), frame_mat)
	_add_box(root, Vector3(bar_len, 0.04, 0.06), Vector3(0.0, 0.02, half), frame_mat)
	_add_box(root, Vector3(0.06, 0.04, bar_len), Vector3(-half, 0.02, 0.0), frame_mat)
	_add_box(root, Vector3(0.06, 0.04, bar_len), Vector3(half, 0.02, 0.0), frame_mat)
	for sx in [-half, half]:
		for sz in [-half, half]:
			_add_box(root, Vector3(0.09, 0.16, 0.09), Vector3(sx, 0.08, sz), frame_mat)


func _build_house(root: Node3D, pos: Vector3, footprint: Vector2, wall_h: float, roof_h: float, roof_idx: int, powered: bool, rot_y: float = 0.0, add_dormer: bool = false, add_porch: bool = false) -> void:
	var house := Node3D.new()
	house.position = pos
	house.rotation.y = rot_y
	house.scale = Vector3(1.0, 1.30, 1.0)
	root.add_child(house)

	var wall_shades := [Color("#e6dcc9"), Color("#dbd0ba"), Color("#d2c3aa")]
	var w_idx: int = roof_idx % wall_shades.size()
	var wall_mat := _get_textured_mat("house_wall_pbr_%d" % w_idx, wall_shades[w_idx], "wall", 0.84, 0.0, 1.2, 0.28)
	var roof_mat := _get_textured_mat("roof_pbr_%d" % roof_idx, ROOF_COLORS[roof_idx % ROOF_COLORS.size()], "roof", 0.68, 0.0, 1.8, 0.62)
	var stone_mat := _get_textured_mat("house_stone_pbr", Color("#a89f90"), "stone", 0.88, 0.0, 1.6, 0.45)
	var timber_mat := _get_textured_mat("house_timber_pbr", Color("#6b4c37"), "wood", 0.86, 0.0, 1.4, 0.35)
	var door_mat := _get_textured_mat("house_door_pbr", Color("#7c5338"), "wood", 0.78, 0.0, 1.0, 0.30)
	var chimney_mat := _get_textured_mat("chimney_pbr", Color("#8a5846"), "brick", 0.88, 0.0, 1.5, 0.45)
	var bush_mat := _get_mat("fol_g_1", GREEN_FOLIAGE[1], 0.82)
	var win_mat := _get_win_mat(powered)

	# Stone foundation plinth
	var plinth_h: float = 0.075
	_add_box(house, Vector3(footprint.x + 0.05, plinth_h, footprint.y + 0.05), Vector3(0.0, plinth_h * 0.5, 0.0), stone_mat)

	# Walls above stone plinth
	var wall_base: float = plinth_h
	_add_box(house, Vector3(footprint.x, wall_h, footprint.y), Vector3(0.0, wall_base + wall_h * 0.5, 0.0), wall_mat)

	# Timber corner framing posts (half-timbered cottage reference)
	var hx: float = footprint.x * 0.5
	var hz: float = footprint.y * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(house, Vector3(0.045, wall_h + 0.01, 0.045), Vector3(sx * hx, wall_base + wall_h * 0.5, sz * hz), timber_mat)

	# Pitched gable roof + ridge beam overhang
	var roof_y: float = wall_base + wall_h + roof_h * 0.5 - 0.02
	_add_prism_roof(
		house,
		Vector3(footprint.x + 0.16, roof_h, footprint.y + 0.16),
		Vector3(0.0, roof_y, 0.0),
		roof_mat
	)
	_add_box(house, Vector3(0.05, 0.045, footprint.y + 0.18), Vector3(0.0, wall_base + wall_h + roof_h - 0.02, 0.0), timber_mat)

	# Optional dormer window on sloped +X roof face (perpendicular to Z ridge)
	if add_dormer:
		var d_x: float = (footprint.x + 0.16) * 0.5 * 0.46
		var dormer := Node3D.new()
		dormer.position = Vector3(d_x, wall_base + wall_h + roof_h * 0.40, 0.0)
		dormer.rotation.y = PI * 0.5
		house.add_child(dormer)
		_add_box(dormer, Vector3(0.20, 0.18, 0.24), Vector3.ZERO, wall_mat)
		_add_prism_roof(dormer, Vector3(0.24, 0.11, 0.28), Vector3(0.0, 0.14, 0.0), roof_mat)
		_add_box(dormer, Vector3(0.10, 0.10, 0.03), Vector3(0.0, 0.01, 0.125), _get_win_mat(powered))

	# Brick chimney placed on opposite roof slope when dormer is present (prevents clipping)
	var ch_x: float = -footprint.x * 0.26 if add_dormer else footprint.x * 0.28
	var ch_pos := Vector3(ch_x, wall_base + wall_h + roof_h * 0.50, -footprint.y * 0.20)
	_add_box(house, Vector3(0.11, roof_h * 0.90, 0.11), ch_pos, chimney_mat)
	_add_box(house, Vector3(0.145, 0.035, 0.145), Vector3(ch_pos.x, wall_base + wall_h + roof_h * 0.95, ch_pos.z), stone_mat)
	if roof_idx % 2 == 0:
		for si in range(2):
			var hpuff := _add_sphere(house, 0.065, Vector3(ch_pos.x, wall_base + wall_h + roof_h * 1.05, ch_pos.z), _house_smoke_mat)
			hpuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hpuff.set_meta("anim_kind", "house_smoke")
			hpuff.set_meta("smoke_phase", float(si) * 0.5 + float(roof_idx) * 0.23 + pos.x * 0.31)

	# Wooden front door + doorstep + warm wall lantern
	_add_box(house, Vector3(0.14, 0.23, 0.04), Vector3(0.0, wall_base + 0.115, hz + 0.015), door_mat)
	_add_box(house, Vector3(0.20, 0.045, 0.10), Vector3(0.0, 0.022, hz + 0.055), stone_mat)
	if powered:
		_no_shadow(_add_sphere(house, 0.025, Vector3(0.10, wall_base + 0.20, hz + 0.042), _lamp_bulb_mat))

	# Optional wooden covered porch sized compactly around the doorway (clears side windows)
	if add_porch:
		_add_box(house, Vector3(0.28, 0.04, 0.18), Vector3(0.0, plinth_h - 0.01, hz + 0.10), timber_mat)
		_add_box(house, Vector3(0.30, 0.035, 0.20), Vector3(0.0, wall_base + 0.27, hz + 0.11), roof_mat)
		_add_cyl(house, 0.016, 0.018, 0.27, Vector3(-0.12, wall_base + 0.135, hz + 0.17), timber_mat, 6)
		_add_cyl(house, 0.016, 0.018, 0.27, Vector3(0.12, wall_base + 0.135, hz + 0.17), timber_mat, 6)

	# Glowing windows on front (+Z), back (-Z) and sides with flower boxes spaced clear of the door/porch
	var win_w: float = 0.115
	var win_h: float = minf(0.15, wall_h * 0.42)
	var win_y: float = wall_base + wall_h * 0.56
	var cols: int = 2 if footprint.x < 0.95 else 3
	for c in range(cols):
		var wx: float = (-0.34 if c == 0 else 0.34) * footprint.x if cols == 2 else ((float(c) + 0.5) / float(cols) - 0.5) * (footprint.x * 0.72)
		if absf(wx) < 0.12 and cols == 3:
			_add_box(house, Vector3(win_w, win_h, 0.03), Vector3(wx, win_y + 0.05, hz + 0.012), win_mat)
		else:
			_add_box(house, Vector3(win_w, win_h, 0.03), Vector3(wx, win_y, hz + 0.012), win_mat)
			_add_box(house, Vector3(win_w + 0.025, 0.032, 0.05), Vector3(wx, win_y - win_h * 0.58, hz + 0.028), timber_mat)
			_add_sphere(house, 0.025, Vector3(wx, win_y - win_h * 0.58 + 0.028, hz + 0.032), bush_mat, Vector3(1.6, 0.72, 0.85))
		_add_box(house, Vector3(win_w, win_h, 0.03), Vector3(wx, win_y, -hz - 0.012), win_mat)
	# Side windows & gable attic window
	_add_box(house, Vector3(0.03, win_h, win_w), Vector3(hx + 0.012, win_y, 0.0), win_mat)
	_add_box(house, Vector3(0.03, win_h, win_w), Vector3(-hx - 0.012, win_y, 0.0), win_mat)
	_add_box(house, Vector3(0.085, 0.085, 0.03), Vector3(0.0, wall_base + wall_h + roof_h * 0.34, hz + 0.088), win_mat)
	_add_box(house, Vector3(0.085, 0.085, 0.03), Vector3(0.0, wall_base + wall_h + roof_h * 0.34, -hz - 0.088), win_mat)


static func get_residential_layout(level: int, variant_hash: int = 0) -> Array:
	# All Lv 1-2 footprints (including +0.16 roof overhang and +0.21 porch) stay strictly inside fence inner edge +-0.84
	if level == 1:
		return [
			{"pos": Vector3(-0.42, 0.0, -0.38), "fp": Vector2(0.66, 0.58), "wh": 0.38, "rh": 0.34, "rot": 0.0, "dormer": false, "porch": (variant_hash % 2 == 0)},
			{"pos": Vector3(0.40, 0.0, 0.34), "fp": Vector2(0.64, 0.56), "wh": 0.40, "rh": 0.34, "rot": -PI * 0.5, "dormer": false, "porch": (variant_hash % 2 == 1)},
		]
	if level == 2:
		return [
			{"pos": Vector3(-0.42, 0.0, -0.44), "fp": Vector2(0.64, 0.52), "wh": 0.46, "rh": 0.36, "rot": 0.0, "dormer": true, "porch": false},
			{"pos": Vector3(0.42, 0.0, -0.44), "fp": Vector2(0.64, 0.52), "wh": 0.48, "rh": 0.36, "rot": 0.0, "dormer": false, "porch": true},
			{"pos": Vector3(0.0, 0.0, 0.42), "fp": Vector2(1.10, 0.56), "wh": 0.54, "rh": 0.40, "rot": 0.0, "dormer": true, "porch": false},
		]
	return []


func _build_residential(root: Node3D, tile: Dictionary) -> void:
	var level: int = int(tile.level)
	if level == 0:
		_build_zone_plot_frame(root, Color("#578a4e"), "r")
		return

	var powered: bool = bool(tile.powered)
	var h0: int = tile_hash(int(tile.x), int(tile.y), int(tile.variant))
	var r1: int = h0 % ROOF_COLORS.size()
	var r2: int = (h0 + 1 + (h0 % 2)) % ROOF_COLORS.size()
	var r3: int = (h0 + 2) % ROOF_COLORS.size()
	var roof_ids := [r1, r2, r3]

	# Warm stone front path, garden bush (Lv 1-2 only so Lv 3 townhouse doesn't bury it), and wooden yard fence
	var path_mat := _get_textured_mat("sand_path_pbr", Color("#d4c5a6"), "stone", 0.86, 0.0, 1.5, 0.32)
	if level <= 2:
		_add_box(root, Vector3(0.24, 0.025, 0.45), Vector3(0.0, 0.012, 0.68), path_mat)
		var bush_mat := _get_mat("fol_g_1", GREEN_FOLIAGE[1], 0.82)
		_add_sphere(root, 0.11, Vector3(-0.60, 0.10, 0.62), bush_mat)
		var fence_mat := _get_textured_mat("wood_fence_pbr", Color("#7c624a"), "wood", 0.88, 0.0, 2.0, 0.35)
		_add_box(root, Vector3(0.55, 0.12, 0.04), Vector3(-0.56, 0.06, 0.86), fence_mat)
		_add_box(root, Vector3(0.55, 0.12, 0.04), Vector3(0.56, 0.06, 0.86), fence_mat)
		_add_box(root, Vector3(0.04, 0.12, 1.72), Vector3(-0.86, 0.06, 0.0), fence_mat)
		_add_box(root, Vector3(0.04, 0.12, 1.72), Vector3(0.86, 0.06, 0.0), fence_mat)
		var houses := get_residential_layout(level, h0)
		for hi in range(houses.size()):
			var hs: Dictionary = houses[hi]
			_build_house(root, hs.pos as Vector3, hs.fp as Vector2, float(hs.wh), float(hs.rh), roof_ids[hi % roof_ids.size()], powered, float(hs.rot), bool(hs.dormer), bool(hs.porch))
	else:
		# Lv 3 townhouse residence with clean exterior front walkway
		_add_box(root, Vector3(0.28, 0.025, 0.24), Vector3(0.0, 0.012, 0.82), path_mat)
		# Lv 3 townhouse residence with stone plinth, timber trim, balconies, front dormers & entrance flower beds
		var wall_mat := _get_textured_mat("house_wall_pbr_0", Color("#e6dcc9"), "wall", 0.82, 0.0, 1.6, 0.28)
		var stone_mat := _get_textured_mat("house_stone_pbr", Color("#a89f90"), "stone", 0.88, 0.0, 1.8, 0.42)
		var roof_mat := _get_textured_mat("roof_pbr_%d" % r1, ROOF_COLORS[r1], "roof", 0.66, 0.0, 2.0, 0.60)
		var timber_mat := _get_textured_mat("house_timber_pbr", Color("#6b4c37"), "wood", 0.84, 0.0, 1.5, 0.32)
		var balc_mat := _get_mat("apt_balcony", Color("#b8ad99"), 0.72)
		var win_mat := _get_win_mat(powered, 0)
		var win_mat_b := _get_win_mat(powered, 2)
		var chimney_mat := _get_textured_mat("chimney_pbr", Color("#8a5846"), "brick", 0.88, 0.0, 1.5, 0.45)

		_add_box(root, Vector3(1.56, 0.14, 1.44), Vector3(0.0, 0.07, 0.0), stone_mat)
		_add_box(root, Vector3(1.48, 1.28, 1.36), Vector3(0.0, 0.78, 0.0), wall_mat)
		_add_box(root, Vector3(1.54, 0.06, 1.42), Vector3(0.0, 0.70, 0.0), timber_mat)
		# Corner rain downpipes
		for sx_p in [-0.74, 0.74]:
			_add_cyl(root, 0.02, 0.02, 1.28, Vector3(sx_p, 0.78, -0.68), timber_mat, 6)
		# Rotate gable roof so ridge runs east-west and pitched slope faces front (+Z)
		_add_prism_roof(root, Vector3(1.50, 0.58, 1.62), Vector3(0.0, 1.42 + 0.27, 0.0), roof_mat, PI * 0.5)
		_add_box(root, Vector3(1.64, 0.05, 0.055), Vector3(0.0, 1.42 + 0.56, 0.0), timber_mat)
		# Brick chimney on rear-left slope
		_add_box(root, Vector3(0.18, 0.42, 0.18), Vector3(-0.46, 1.88, -0.34), chimney_mat)
		_add_box(root, Vector3(0.22, 0.04, 0.22), Vector3(-0.46, 2.10, -0.34), stone_mat)
		# Exposed pitched front dormers on the +Z roof slope
		for dx in [-0.36, 0.36]:
			_add_box(root, Vector3(0.28, 0.26, 0.30), Vector3(dx, 1.60, 0.48), wall_mat)
			_add_prism_roof(root, Vector3(0.32, 0.13, 0.34), Vector3(dx, 1.79, 0.48), roof_mat)
			_add_box(root, Vector3(0.16, 0.14, 0.03), Vector3(dx, 1.60, 0.64), win_mat if dx < 0.0 else win_mat_b)
		# Front and rear entrance doors + canopies
		_add_box(root, Vector3(0.28, 0.34, 0.05), Vector3(0.0, 0.24, 0.69), timber_mat)
		_add_box(root, Vector3(0.42, 0.06, 0.18), Vector3(0.0, 0.44, 0.76), roof_mat)
		_add_box(root, Vector3(0.26, 0.32, 0.05), Vector3(0.0, 0.23, -0.69), timber_mat)
		_add_box(root, Vector3(0.38, 0.05, 0.16), Vector3(0.0, 0.42, -0.75), roof_mat)
		# Balconies on second floor
		_add_box(root, Vector3(0.38, 0.08, 0.18), Vector3(-0.38, 0.84, 0.74), balc_mat)
		_add_box(root, Vector3(0.38, 0.08, 0.18), Vector3(0.38, 0.84, 0.74), balc_mat)
		_add_box(root, Vector3(0.38, 0.12, 0.03), Vector3(-0.38, 0.92, 0.82), timber_mat)
		_add_box(root, Vector3(0.38, 0.12, 0.03), Vector3(0.38, 0.92, 0.82), timber_mat)
		# Flanking entrance planter beds with pale blossom shrubs (no roof clipping)
		var planter_mat := _get_mat("rooftop_green", Color("#597d4b"), 0.8)
		var pink_mat := _get_mat("fol_p_2", PINK_FOLIAGE[2], 0.8)
		for px in [-0.52, 0.52]:
			_add_box(root, Vector3(0.34, 0.10, 0.20), Vector3(px, 0.05, 0.80), planter_mat)
			_add_sphere(root, 0.095, Vector3(px, 0.15, 0.80), pink_mat)

		for row in range(2):
			var wy: float = 0.44 + float(row) * 0.56
			for col in range(3):
				var wx: float = -0.38 + float(col) * 0.38
				if row == 0 and col == 1:
					continue
				var wm_f: StandardMaterial3D = _get_win_mat(powered, (row + col) % 4)
				var wm_b: StandardMaterial3D = _get_win_mat(powered, (row + col + 2) % 4)
				_add_box(root, Vector3(0.18, 0.20, 0.03), Vector3(wx, wy, 0.69), wm_f)
				_add_box(root, Vector3(0.18, 0.20, 0.03), Vector3(wx, wy, -0.69), wm_b)
			for col_s in range(2):
				var wz: float = -0.26 + float(col_s) * 0.52
				var wm_s: StandardMaterial3D = _get_win_mat(powered, (row + col_s + 1) % 4)
				_add_box(root, Vector3(0.03, 0.20, 0.18), Vector3(0.75, wy, wz), wm_s)
				_add_box(root, Vector3(0.03, 0.20, 0.18), Vector3(-0.75, wy, wz), wm_s)


func _build_commercial(root: Node3D, tile: Dictionary) -> void:
	var pad_mat := _get_textured_mat("comm_pad_pbr", Color("#bfb9ac"), "stone", 0.85, 0.0, 2.0, 0.32)
	_add_box(root, Vector3(1.82, 0.03, 1.82), Vector3(0.0, 0.015, 0.0), pad_mat)

	var level: int = int(tile.level)
	if level == 0:
		_build_zone_plot_frame(root, Color("#5d7d94"), "c")
		return

	var powered: bool = bool(tile.powered)
	var win_mat := _get_win_mat(powered, 0)
	var h0: int = tile_hash(int(tile.x), int(tile.y), 5)
	var use_slate_awning: bool = (h0 % 2) == 1
	var awning_tex: String = "awning_slate" if use_slate_awning else "awning_terracotta"
	var awning_mat := _get_textured_mat("shop_awning_%s" % awning_tex, Color.WHITE, awning_tex, 0.72, 0.0, 1.0, 0.25)
	var timber_mat := _get_textured_mat("house_timber_pbr", Color("#6b4c37"), "wood", 0.82, 0.0, 1.5, 0.35)
	var blue_mat := _get_textured_mat("comm_blue_pbr", Color("#5d7d94"), "wall", 0.58, 0.05, 1.5, 0.22)
	var sky_mat := _get_mat("comm_sky", Color("#7d94a6"), 0.4)
	var white_mat := _get_textured_mat("comm_wall_pbr", Color("#e5d9c3"), "wall", 0.80, 0.0, 1.4, 0.24)
	var trim_mat := _get_mat("comm_trim", Color("#b89566"), 0.52, 0.25)
	var bush_mat := _get_mat("fol_g_1", GREEN_FOLIAGE[1], 0.82)

	if level == 1:
		# Corner bakery/shopfront matching sprite sheet Row 2 col 1 in muted palette
		_add_box(root, Vector3(1.42, 0.88, 1.28), Vector3(0.0, 0.44, 0.0), white_mat)
		_add_box(root, Vector3(1.52, 0.14, 1.38), Vector3(0.0, 0.94, 0.0), trim_mat)
		_add_box(root, Vector3(1.30, 0.06, 1.16), Vector3(0.0, 1.03, 0.0), pad_mat)
		# Roof chimney / vent hatch
		_add_box(root, Vector3(0.24, 0.18, 0.22), Vector3(0.32, 1.12, -0.22), timber_mat)
		# Corner wood pilasters on all 4 corners
		for sx in [-0.71, 0.71]:
			for sz_p in [-0.64, 0.64]:
				_add_box(root, Vector3(0.06, 0.88, 0.06), Vector3(sx, 0.44, sz_p), timber_mat)
		# Sloped striped awning over front (+Z)
		var awn := _add_box(root, Vector3(1.42, 0.06, 0.36), Vector3(0.0, 0.60, 0.78), awning_mat)
		awn.rotation.x = deg_to_rad(22.0)
		# Wooden shopfront door + framed glowing display windows + rear service door/vent
		_add_box(root, Vector3(0.28, 0.42, 0.04), Vector3(0.0, 0.21, 0.65), timber_mat)
		_add_box(root, Vector3(0.26, 0.025, 0.16), Vector3(0.0, 0.032, 0.76), trim_mat)
		_add_box(root, Vector3(0.42, 0.32, 0.03), Vector3(-0.42, 0.34, 0.65), win_mat)
		_add_box(root, Vector3(0.42, 0.32, 0.03), Vector3(0.42, 0.34, 0.65), _get_win_mat(powered, 2))
		_add_box(root, Vector3(0.26, 0.38, 0.04), Vector3(-0.34, 0.19, -0.65), timber_mat)
		_add_box(root, Vector3(0.42, 0.26, 0.03), Vector3(0.22, 0.46, -0.65), _get_win_mat(powered, 1))
		# Side display windows for complete 360° facades
		for sx_w in [-0.715, 0.715]:
			_add_box(root, Vector3(0.03, 0.28, 0.36), Vector3(sx_w, 0.38, -0.18), _get_win_mat(powered, 3))
			_add_box(root, Vector3(0.03, 0.28, 0.28), Vector3(sx_w, 0.38, 0.28), win_mat)
		# Sidewalk planter boxes & chalkboard A-frame sign
		_add_box(root, Vector3(0.34, 0.12, 0.18), Vector3(0.46, 0.08, 0.78), timber_mat)
		_add_sphere(root, 0.085, Vector3(0.38, 0.17, 0.78), bush_mat)
		_add_sphere(root, 0.08, Vector3(0.54, 0.17, 0.78), bush_mat)
		var board_mat := _get_mat("shop_chalk", Color("#34393e"), 0.85)
		var sign := _add_box(root, Vector3(0.18, 0.28, 0.04), Vector3(-0.66, 0.16, 0.78), board_mat, deg_to_rad(18.0))
		sign.rotation.x = deg_to_rad(-10.0)
	elif level == 2:
		_add_box(root, Vector3(1.38, 0.12, 1.26), Vector3(0.0, 0.06, 0.0), pad_mat)
		_add_box(root, Vector3(1.34, 1.12, 1.22), Vector3(0.0, 0.62, 0.0), blue_mat)
		_add_box(root, Vector3(1.36, 0.16, 1.24), Vector3(0.0, 0.98, 0.0), sky_mat)
		# Parapet trim & rooftop HVAC unit
		_add_box(root, Vector3(1.42, 0.08, 1.30), Vector3(0.0, 1.20, 0.0), trim_mat)
		_add_box(root, Vector3(0.34, 0.16, 0.28), Vector3(-0.26, 1.30, -0.18), pad_mat)
		var awn2 := _add_box(root, Vector3(1.28, 0.07, 0.30), Vector3(0.0, 0.46, 0.72), awning_mat)
		awn2.rotation.x = deg_to_rad(20.0)
		_add_box(root, Vector3(0.84, 0.12, 0.05), Vector3(0.0, 1.12, 0.64), trim_mat)
		# Front entrance + rear service door
		_add_box(root, Vector3(0.28, 0.38, 0.04), Vector3(0.0, 0.25, 0.62), timber_mat)
		_add_box(root, Vector3(0.32, 0.04, 0.14), Vector3(0.0, 0.08, 0.68), pad_mat)
		_add_box(root, Vector3(0.24, 0.34, 0.04), Vector3(0.0, 0.23, -0.62), timber_mat)
		for row in range(2):
			var wy2: float = 0.32 + float(row) * 0.42
			for col in range(3):
				if row == 0 and col == 1:
					continue
				_add_box(root, Vector3(0.22, 0.18, 0.03), Vector3(-0.36 + float(col) * 0.36, wy2, 0.62), _get_win_mat(powered, (row + col) % 4))
				_add_box(root, Vector3(0.22, 0.18, 0.03), Vector3(-0.36 + float(col) * 0.36, wy2, -0.62), _get_win_mat(powered, (row + col + 2) % 4))
			for col_s2 in range(2):
				var wz2: float = -0.26 + float(col_s2) * 0.52
				_add_box(root, Vector3(0.03, 0.18, 0.20), Vector3(0.68, wy2, wz2), _get_win_mat(powered, (row + col_s2 + 1) % 4))
				_add_box(root, Vector3(0.03, 0.18, 0.20), Vector3(-0.68, wy2, wz2), _get_win_mat(powered, (row + col_s2 + 3) % 4))
	else:
		var navy_mat := _get_textured_mat("comm_navy_pbr", Color("#44566b"), "wall", 0.52, 0.12, 2.0, 0.20)
		var glass_mat := _get_mat("comm_glass", Color("#a8bcc4"), 0.24, 0.35)
		_add_box(root, Vector3(1.42, 1.10, 1.32), Vector3(0.0, 0.55, 0.0), navy_mat)
		_add_box(root, Vector3(1.48, 0.07, 1.38), Vector3(0.0, 1.10, 0.0), trim_mat)
		_add_box(root, Vector3(1.22, 0.55, 1.12), Vector3(0.0, 1.38, 0.0), blue_mat)
		# Upper tier 360° ribbon windows
		for side_z in [-0.57, 0.57]:
			_add_box(root, Vector3(0.96, 0.16, 0.03), Vector3(0.0, 1.40, side_z), _get_win_mat(powered, 1 if side_z > 0.0 else 3))
		for side_x in [-0.62, 0.62]:
			_add_box(root, Vector3(0.03, 0.16, 0.86), Vector3(side_x, 1.40, 0.0), _get_win_mat(powered, 2 if side_x > 0.0 else 0))
		_add_box(root, Vector3(1.26, 0.06, 1.16), Vector3(0.0, 1.66, 0.0), trim_mat)
		_add_box(root, Vector3(0.92, 0.18, 0.82), Vector3(0.0, 1.76, 0.0), glass_mat)
		# Penthouse corner mullions
		for mx in [-0.46, 0.46]:
			for mz in [-0.41, 0.41]:
				_add_box(root, Vector3(0.05, 0.20, 0.05), Vector3(mx, 1.76, mz), navy_mat)
		_add_box(root, Vector3(0.18, 0.36, 0.18), Vector3(0.0, 2.02, 0.0), trim_mat)
		# Lobby entrance door + brass canopy
		_add_box(root, Vector3(0.32, 0.36, 0.04), Vector3(0.0, 0.19, 0.67), glass_mat)
		_add_box(root, Vector3(0.54, 0.06, 0.22), Vector3(0.0, 0.42, 0.76), trim_mat)
		for row in range(3):
			var wy: float = 0.28 + float(row) * 0.34
			for col in range(3):
				if row == 0 and col == 1:
					_add_box(root, Vector3(0.22, 0.18, 0.03), Vector3(0.0, wy, -0.67), _get_win_mat(powered, 2))
					continue
				_add_box(root, Vector3(0.22, 0.18, 0.03), Vector3(-0.38 + float(col) * 0.38, wy, 0.67), _get_win_mat(powered, (row + col) % 4))
				_add_box(root, Vector3(0.22, 0.18, 0.03), Vector3(-0.38 + float(col) * 0.38, wy, -0.67), _get_win_mat(powered, (row + col + 2) % 4))
			for col_s3 in range(2):
				var wz3: float = -0.28 + float(col_s3) * 0.56
				_add_box(root, Vector3(0.03, 0.18, 0.20), Vector3(0.72, wy, wz3), _get_win_mat(powered, (row + col_s3 + 1) % 4))
				_add_box(root, Vector3(0.03, 0.18, 0.20), Vector3(-0.72, wy, wz3), _get_win_mat(powered, (row + col_s3 + 3) % 4))


func _build_industrial(root: Node3D, tile: Dictionary) -> void:
	var pad_mat := _get_textured_mat("ind_pad_pbr", Color("#a39a8c"), "stone", 0.88, 0.0, 2.0, 0.35)
	_add_box(root, Vector3(1.82, 0.03, 1.82), Vector3(0.0, 0.015, 0.0), pad_mat)

	var level: int = int(tile.level)
	if level == 0:
		_build_zone_plot_frame(root, Color("#a86a4a"), "i")
		return

	var powered: bool = bool(tile.powered)
	var win_mat := _get_win_mat(powered, 0)
	var win_mat_b := _get_win_mat(powered, 3)
	var wall_col: Color = Color("#7c4f41") if level >= 2 else Color("#93604e")
	var wall_mat := _get_textured_mat("ind_brick_pbr_%d" % mini(2, level), wall_col, "brick", 0.86, 0.0, 2.2, 0.55)
	var roof_mat := _get_textured_mat("ind_roof_pbr", Color("#64696e"), "roof", 0.72, 0.15, 1.8, 0.45)
	var skylight_mat := _get_mat("ind_skylight", Color("#b8c8cc"), 0.25, 0.30)
	var stack_mat := _get_textured_mat("ind_stack_pbr", Color("#8a5442"), "brick", 0.84, 0.0, 1.8, 0.48)
	var iron_mat := _get_mat("ind_iron", Color("#4e5257"), 0.58, 0.45)
	var door_mat := _get_mat("ind_garage", Color("#696f75"), 0.62, 0.38)
	var pipe_mat := _get_mat("ind_pipe", Color("#85888a"), 0.52, 0.42)

	# Factory main brick hall (slightly narrower on Lv 1 so exterior silo sits cleanly on pad)
	var hall_w: float = 1.36 if level == 1 else 1.48
	var hall_x: float = -0.14 if level == 1 else -0.08
	_add_box(root, Vector3(hall_w, 0.88, 1.36), Vector3(hall_x, 0.44, 0.06), wall_mat)

	# Sawtooth roof bays with bright skylight strips
	_add_prism_roof(root, Vector3(0.56, 0.36, 1.30), Vector3(-0.46, 1.04, 0.06), roof_mat)
	_add_box(root, Vector3(0.06, 0.18, 1.18), Vector3(-0.25, 1.01, 0.06), skylight_mat)
	if level >= 2:
		_add_prism_roof(root, Vector3(0.48, 0.36, 1.30), Vector3(0.12, 1.04, 0.06), roof_mat)
		_add_box(root, Vector3(0.06, 0.18, 1.18), Vector3(0.30, 1.01, 0.06), skylight_mat)
	else:
		_add_cyl(root, 0.17, 0.17, 0.72, Vector3(0.72, 0.36, 0.34), pipe_mat, 14)
		_add_cyl(root, 0.18, 0.18, 0.05, Vector3(0.72, 0.73, 0.34), iron_mat, 14)
	# Lv 3 distinct industrial silhouette: elevated roof monitor & steel water tower
	if level >= 3:
		_add_box(root, Vector3(0.62, 0.22, 0.48), Vector3(-0.26, 1.24, -0.12), wall_mat)
		_add_box(root, Vector3(0.68, 0.06, 0.54), Vector3(-0.26, 1.37, -0.12), roof_mat)
		_add_box(root, Vector3(0.42, 0.10, 0.03), Vector3(-0.26, 1.25, 0.13), win_mat_b)
		for lx in [-0.72, -0.52]:
			for lz in [0.34, 0.54]:
				_add_cyl(root, 0.018, 0.022, 0.46, Vector3(lx, 1.11, lz), iron_mat, 6)
		_add_cyl(root, 0.18, 0.18, 0.28, Vector3(-0.62, 1.46, 0.44), pipe_mat, 12)
		_add_cyl(root, 0.02, 0.21, 0.14, Vector3(-0.62, 1.67, 0.44), iron_mat, 12)

	# Front recessed roll-up garage door + rear loading bay door
	var door_x: float = 0.20 if level == 1 else 0.28
	_add_box(root, Vector3(0.52, 0.48, 0.05), Vector3(door_x, 0.25, 0.74), door_mat)
	_add_box(root, Vector3(0.58, 0.06, 0.08), Vector3(door_x, 0.51, 0.75), iron_mat)
	_add_box(root, Vector3(0.40, 0.42, 0.05), Vector3(0.18, 0.22, -0.63), door_mat)
	_add_box(root, Vector3(0.46, 0.05, 0.07), Vector3(0.18, 0.45, -0.64), iron_mat)

	# External bent steel pipes along lower left side wall (strictly below upper clerestory windows)
	_add_cyl(root, 0.045, 0.045, 0.42, Vector3(-0.85, 0.23, 0.32), pipe_mat, 8)
	_add_cyl(root, 0.045, 0.045, 0.42, Vector3(-0.85, 0.23, 0.14), pipe_mat, 8)
	_add_box(root, Vector3(0.10, 0.08, 0.34), Vector3(-0.82, 0.43, 0.23), pipe_mat)

	# Glowing factory windows (front, rear, and upper side clerestory clear of pipes & smokestack)
	for col in range(2):
		_add_box(root, Vector3(0.24, 0.18, 0.03), Vector3(-0.56 + float(col) * 0.36, 0.48, 0.75), win_mat if col == 0 else win_mat_b)
		_add_box(root, Vector3(0.24, 0.18, 0.03), Vector3(-0.56 + float(col) * 0.36, 0.48, -0.635), win_mat_b if col == 0 else win_mat)
	for sw in range(2):
		var sz_l: float = -0.26 + float(sw) * 0.52
		var sz_r: float = -0.06 + float(sw) * 0.48
		if level >= 2:
			_add_box(root, Vector3(0.03, 0.18, 0.22), Vector3(0.675, 0.58, sz_r), win_mat if sw == 0 else win_mat_b)
		elif sw == 0:
			_add_box(root, Vector3(0.03, 0.18, 0.22), Vector3(0.555, 0.58, -0.10), win_mat)
		_add_box(root, Vector3(0.03, 0.16, 0.22), Vector3(-0.835, 0.69, sz_l), win_mat_b if sw == 0 else win_mat)

	# Tapered brick smokestack + iron collar bands + animated smoke puffs (clear of sawtooth bays)
	var stack_h: float = 1.72 if level >= 3 else (1.54 if level >= 2 else 1.32)
	var stack_pos := Vector3(0.62, stack_h * 0.5, -0.46)
	_add_box(root, Vector3(0.42, 0.26, 0.42), Vector3(stack_pos.x, 0.13, stack_pos.z), wall_mat)
	_add_cyl(root, 0.11, 0.19, stack_h, stack_pos, stack_mat, 14)
	_add_cyl(root, 0.135, 0.135, 0.07, Vector3(stack_pos.x, stack_h - 0.18, stack_pos.z), iron_mat, 14)
	_add_cyl(root, 0.14, 0.12, 0.08, Vector3(stack_pos.x, stack_h, stack_pos.z), iron_mat, 14)

	for i in range(3):
		var puff := _no_shadow(_add_sphere(root, 0.14, Vector3(stack_pos.x, stack_h + 0.14, stack_pos.z), _smoke_mat))
		puff.set_meta("anim_kind", "smoke")
		puff.set_meta("smoke_phase", float(i) / 3.0 + float(int(tile.x) + int(tile.y)) * 0.13)


func _build_park(root: Node3D, tile: Dictionary) -> void:
	var lawn_mat := _get_textured_mat("park_lawn_pbr", Color("#547547"), "grass", 0.88, 0.0, 1.4, 0.30)
	_add_box(root, Vector3(1.86, 0.03, 1.86), Vector3(0.0, 0.015, 0.0), lawn_mat)

	# Sandstone cross footpaths + octagonal fountain plaza (sprite sheet Row 3 col 3)
	var stone_mat := _get_textured_mat("fountain_stone_pbr", Color("#cfc4ad"), "stone", 0.78, 0.0, 1.6, 0.38)
	var path_mat := _get_textured_mat("sand_path_pbr", Color("#d4c5a6"), "stone", 0.85, 0.0, 1.5, 0.30)
	_add_box(root, Vector3(0.28, 0.04, 1.76), Vector3(0.0, 0.020, 0.0), path_mat)
	_add_box(root, Vector3(1.76, 0.04, 0.28), Vector3(0.0, 0.022, 0.0), path_mat)
	_add_cyl(root, 0.62, 0.64, 0.045, Vector3(0.0, 0.026, 0.0), stone_mat, 8)

	# Two-tiered carved stone fountain + water spray droplets
	var fwater_mat := _get_mat("fountain_water", Color("#4a7d84"), 0.15)
	var jet_mat := _get_mat("fountain_jet", Color("#b8ccd0"), 0.2)
	_add_cyl(root, 0.42, 0.44, 0.14, Vector3(0.0, 0.08, 0.0), stone_mat, 16)
	_no_shadow(_add_cyl(root, 0.34, 0.34, 0.08, Vector3(0.0, 0.13, 0.0), fwater_mat, 16))
	_add_cyl(root, 0.08, 0.11, 0.24, Vector3(0.0, 0.24, 0.0), stone_mat, 10)
	_add_cyl(root, 0.21, 0.15, 0.07, Vector3(0.0, 0.36, 0.0), stone_mat, 12)
	_no_shadow(_add_cyl(root, 0.17, 0.17, 0.03, Vector3(0.0, 0.39, 0.0), fwater_mat, 12))
	_add_cyl(root, 0.045, 0.06, 0.14, Vector3(0.0, 0.46, 0.0), stone_mat, 8)
	var jet := _no_shadow(_add_sphere(root, 0.085, Vector3(0.0, 0.56, 0.0), jet_mat, Vector3(0.85, 1.45, 0.85)))
	jet.set_meta("anim_kind", "fountain")
	jet.set_meta("jet_phase", float(int(tile.x) + int(tile.y)) * 0.6)

	var spray := CPUParticles3D.new()
	spray.amount = 10
	spray.lifetime = 0.9
	spray.position = Vector3(0.0, 0.58, 0.0)
	spray.direction = Vector3(0.0, 1.0, 0.0)
	spray.spread = 38.0
	spray.gravity = Vector3(0.0, -2.2, 0.0)
	spray.initial_velocity_min = 0.65
	spray.initial_velocity_max = 1.05
	var sm := SphereMesh.new()
	sm.radius = 0.024
	sm.height = 0.048
	sm.radial_segments = 4
	sm.rings = 3
	sm.material = jet_mat
	spray.mesh = sm
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.set_meta("anim_kind", "fountain_spray")
	spray.emitting = (_quality_level >= 1)
	spray.visible = (_quality_level >= 1)
	root.add_child(spray)

	# 4 corner raised stone flower planters tucked clear of outer trees (+-0.68)
	var bush_mat := _get_mat("fol_g_1", GREEN_FOLIAGE[1], 0.82)
	for px in [-0.40, 0.40]:
		for pz in [-0.40, 0.40]:
			_add_box(root, Vector3(0.18, 0.10, 0.18), Vector3(px, 0.06, pz), stone_mat)
			_add_sphere(root, 0.065, Vector3(px, 0.13, pz), bush_mat, Vector3(1.15, 0.75, 1.15))
			var f_idx: int = absi(int(roundf((px - pz) * 10.0))) % FLOWER_COLORS.size()
			var fmat := _get_mat("flower_%d" % f_idx, FLOWER_COLORS[f_idx], 0.7)
			_no_shadow(_add_sphere(root, 0.034, Vector3(px + 0.02, 0.17, pz - 0.02), fmat))

	# Wooden benches flanking (not blocking) the N-S footpath + warm park lantern
	var bench_mat := _get_textured_mat("park_bench_pbr", Color("#7a5a42"), "wood", 0.84, 0.0, 1.2, 0.32)
	_add_box(root, Vector3(0.28, 0.07, 0.10), Vector3(0.32, 0.07, -0.72), bench_mat)
	_add_box(root, Vector3(0.28, 0.08, 0.03), Vector3(0.32, 0.13, -0.76), bench_mat)
	_add_box(root, Vector3(0.28, 0.07, 0.10), Vector3(-0.32, 0.07, 0.72), bench_mat)
	_add_box(root, Vector3(0.28, 0.08, 0.03), Vector3(-0.32, 0.13, 0.76), bench_mat)
	var pole_mat := _get_mat("lamp_pole", Color("#3a3d42"), 0.55, 0.45)
	_add_cyl(root, 0.02, 0.028, 0.58, Vector3(0.38, 0.29, -0.26), pole_mat, 6)
	_no_shadow(_add_sphere(root, 0.05, Vector3(0.38, 0.60, -0.26), _lamp_bulb_mat))
	_add_lamp_pool(root, Vector3(0.38, 0.055, -0.26), 1.05)

	# Two layered pines & two blossoming accent trees framing the plaza outside planters
	_build_tree(root, Vector3(-0.68, 0.0, -0.68), 1.04, true, 0)
	_build_pine_tree(root, Vector3(0.68, 0.0, -0.68), 1.02, 1)
	_build_pine_tree(root, Vector3(-0.68, 0.0, 0.68), 1.00, 0)
	_build_tree(root, Vector3(0.68, 0.0, 0.68), 1.04, true, 2)

	# Subtle muted-gold winter garlands (visible only during winter season months)
	var garland := Node3D.new()
	garland.set_meta("anim_kind", "season_garland")
	garland.visible = (_current_season == 3)
	root.add_child(garland)
	for gi in range(8):
		var ga: float = float(gi) * TAU / 8.0
		_no_shadow(_add_sphere(garland, 0.032, Vector3(cos(ga) * 0.48, 0.34 + sin(ga * 2.0) * 0.05, sin(ga) * 0.48), _lamp_bulb_mat))


func _build_power(root: Node3D, tile: Dictionary) -> void:
	# Concrete/stone ring foundation pad with boulders (sprite sheet Row 2 col 4)
	var pad_mat := _get_textured_mat("turbine_pad_pbr", Color("#cfc9bc"), "stone", 0.80, 0.0, 1.5, 0.35)
	var tower_mat := _get_mat("turbine_white", Color("#ebe8e0"), 0.42)
	var tip_mat := _get_mat("turbine_tip", Color("#6d8294"), 0.45)
	var over := bool(tile.service_overloaded)
	var beacon_key := "beacon_over" if over else "beacon_ok"
	var beacon_mat: StandardMaterial3D
	if _mat_cache.has(beacon_key):
		beacon_mat = _mat_cache[beacon_key]
	else:
		var beacon_col := Color("#b5654a") if over else Color("#c9a86a")
		beacon_mat = StandardMaterial3D.new()
		beacon_mat.albedo_color = beacon_col
		beacon_mat.emission_enabled = true
		beacon_mat.emission = beacon_col
		beacon_mat.emission_energy_multiplier = 1.6
		_mat_cache[beacon_key] = beacon_mat

	_add_cyl(root, 0.42, 0.48, 0.10, Vector3(0.0, 0.05, 0.0), pad_mat, 16)
	_add_sphere(root, 0.11, Vector3(-0.56, 0.05, 0.42), pad_mat, Vector3(1.2, 0.7, 1.0))
	_add_sphere(root, 0.08, Vector3(0.52, 0.04, -0.36), pad_mat, Vector3(1.1, 0.7, 1.2))
	# Sleek conical tapered mast + cylindrical nacelle + nose cone spinner
	_add_cyl(root, 0.048, 0.135, 1.98, Vector3(0.0, 1.04, 0.0), tower_mat, 14)
	var nac := _add_cyl(root, 0.09, 0.11, 0.42, Vector3(0.0, 2.04, 0.02), tower_mat, 12)
	nac.rotation.x = PI * 0.5
	_no_shadow(_add_sphere(root, 0.055, Vector3(0.0, 2.16, -0.06), beacon_mat))

	# Rotating 3-blade rotor with tapered airfoil blades
	var rotor := Node3D.new()
	rotor.position = Vector3(0.0, 2.04, 0.25)
	rotor.set_meta("anim_kind", "rotor")
	rotor.set_meta("rotor_speed", 2.2 if bool(tile.connected) else 0.35)
	rotor.set_meta("rotor_phase", float(int(tile.x) + int(tile.y)) * 0.7)
	root.add_child(rotor)

	var spinner := _add_cyl(rotor, 0.015, 0.085, 0.18, Vector3(0.0, 0.0, 0.06), tower_mat, 12)
	spinner.rotation.x = PI * 0.5
	for i in range(3):
		var blade_arm := Node3D.new()
		blade_arm.rotation.z = float(i) * TAU / 3.0
		rotor.add_child(blade_arm)
		var b_root := _add_box(blade_arm, Vector3(0.10, 0.44, 0.028), Vector3(0.0, 0.24, 0.0), tower_mat)
		b_root.rotation.y = deg_to_rad(14.0)
		var b_mid := _add_box(blade_arm, Vector3(0.072, 0.34, 0.022), Vector3(0.0, 0.58, 0.0), tower_mat)
		b_mid.rotation.y = deg_to_rad(10.0)
		var b_tip := _add_box(blade_arm, Vector3(0.048, 0.18, 0.018), Vector3(0.0, 0.82, 0.0), tip_mat)
		b_tip.rotation.y = deg_to_rad(7.0)


func _build_clinic(root: Node3D, tile: Dictionary) -> void:
	var pad_mat := _get_textured_mat("clinic_pad_pbr", Color("#cfd6d2"), "stone", 0.82, 0.0, 2.0, 0.30)
	_add_box(root, Vector3(1.84, 0.03, 1.84), Vector3(0.0, 0.015, 0.0), pad_mat)

	var stone_mat := _get_textured_mat("clinic_stone_pbr", Color("#b2a898"), "stone", 0.84, 0.0, 1.6, 0.38)
	var white_mat := _get_textured_mat("clinic_wall_pbr", Color("#e2d8c5"), "wall", 0.72, 0.0, 1.4, 0.24)
	var trim_mat := _get_mat("clinic_trim", Color("#5d7d94"), 0.55)
	var sky_mat := _get_mat("comm_sky", Color("#7d94a6"), 0.4)
	var cross_mat := _get_mat("clinic_cross", Color("#b04f42"), 0.52)
	var bush_mat := _get_mat("fol_g_1", GREEN_FOLIAGE[1], 0.82)
	var win_mat := _get_win_mat(bool(tile.connected), 0)
	var win_mat_b := _get_win_mat(bool(tile.connected), 2)

	# Stone base plinth + limestone main building + flat parapet roof (sprite sheet Row 2 col 3)
	_add_box(root, Vector3(1.56, 0.14, 1.44), Vector3(0.0, 0.07, 0.0), stone_mat)
	_add_box(root, Vector3(1.48, 1.02, 1.36), Vector3(0.0, 0.65, 0.0), white_mat)
	_add_box(root, Vector3(1.58, 0.14, 1.46), Vector3(0.0, 1.20, 0.0), stone_mat)
	_add_box(root, Vector3(1.36, 0.05, 1.24), Vector3(0.0, 1.235, 0.0), white_mat)
	# HVAC unit on flat roof
	_add_box(root, Vector3(0.32, 0.14, 0.26), Vector3(0.42, 1.33, -0.32), trim_mat)

	# Columned entrance portico + stone steps
	_add_box(root, Vector3(0.56, 0.06, 0.24), Vector3(0.0, 0.05, 0.78), stone_mat)
	_add_box(root, Vector3(0.48, 0.05, 0.18), Vector3(0.0, 0.10, 0.76), stone_mat)
	_add_cyl(root, 0.04, 0.045, 0.52, Vector3(-0.22, 0.36, 0.80), white_mat, 10)
	_add_cyl(root, 0.04, 0.045, 0.52, Vector3(0.22, 0.36, 0.80), white_mat, 10)
	_add_box(root, Vector3(0.62, 0.09, 0.28), Vector3(0.0, 0.65, 0.78), stone_mat)
	# Front recessed doorway + rear staff entrance + facade red cross emblem (offset to prevent z-fighting)
	_add_box(root, Vector3(0.28, 0.38, 0.04), Vector3(0.0, 0.28, 0.69), sky_mat)
	_add_box(root, Vector3(0.26, 0.34, 0.04), Vector3(0.0, 0.27, -0.69), sky_mat)
	_add_box(root, Vector3(0.38, 0.05, 0.16), Vector3(0.0, 0.48, -0.76), trim_mat)
	_add_box(root, Vector3(0.11, 0.30, 0.048), Vector3(0.0, 0.94, 0.70), cross_mat)
	_add_box(root, Vector3(0.30, 0.11, 0.048), Vector3(0.0, 0.94, 0.704), cross_mat)

	# Side & rear windows (staggered slots so dusk lights switch naturally)
	_add_box(root, Vector3(0.22, 0.22, 0.03), Vector3(-0.46, 0.50, 0.69), win_mat)
	_add_box(root, Vector3(0.22, 0.22, 0.03), Vector3(0.46, 0.50, 0.69), win_mat_b)
	_add_box(root, Vector3(0.22, 0.22, 0.03), Vector3(-0.44, 0.50, -0.69), win_mat_b)
	_add_box(root, Vector3(0.22, 0.22, 0.03), Vector3(0.44, 0.50, -0.69), win_mat)
	for cz_s in [-0.30, 0.30]:
		_add_box(root, Vector3(0.03, 0.22, 0.22), Vector3(0.75, 0.52, cz_s), win_mat if cz_s < 0.0 else win_mat_b)
		_add_box(root, Vector3(0.03, 0.22, 0.22), Vector3(-0.75, 0.52, cz_s), win_mat_b if cz_s < 0.0 else win_mat)

	# Corner bushes clear of plinth (+-0.78)
	_add_sphere(root, 0.095, Vector3(-0.84, 0.095, 0.68), bush_mat)
	_add_sphere(root, 0.095, Vector3(0.84, 0.095, 0.68), bush_mat)

	# Rooftop circular medallion + bold 3D muted-red cross (offset bar avoids z-fighting)
	var badge_ring := Color("#b04f42") if bool(tile.service_overloaded) else Color("#7d94a6")
	var ring_mat := _get_mat("clinic_ring_%s" % ("red" if bool(tile.service_overloaded) else "blue"), badge_ring, 0.5)
	_add_cyl(root, 0.42, 0.42, 0.04, Vector3(-0.12, 1.29, 0.06), ring_mat, 20)
	_add_cyl(root, 0.36, 0.36, 0.05, Vector3(-0.12, 1.30, 0.06), white_mat, 20)
	_add_box(root, Vector3(0.16, 0.055, 0.50), Vector3(-0.12, 1.345, 0.06), cross_mat)
	_add_box(root, Vector3(0.50, 0.055, 0.16), Vector3(-0.12, 1.350, 0.06), cross_mat)


func _get_road_neighbors(city: Dictionary, x: int, y: int) -> Array:
	var out: Array = []
	for d in CityState.DIRS:
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if CityState.is_road_like(nb):
			out.append(nb)
	return out


func _create_car_node(col: Color) -> Node3D:
	var car := Node3D.new()
	var body_mat := _get_mat("car_body_%s" % col.to_html(false), col, 0.38, 0.15)
	var glass_mat := _get_mat("car_cabin", Color("#1e293b"), 0.25, 0.3)
	var tire_mat := _get_mat("veh_tire", Color("#26282c"), 0.88)
	for wx in [-0.115, 0.115]:
		for wz in [-0.13, 0.13]:
			var wh := _add_cyl(car, 0.042, 0.042, 0.036, Vector3(wx, 0.042, wz), tire_mat, 8)
			wh.rotation.z = PI * 0.5
			wh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_box(car, Vector3(0.24, 0.11, 0.42), Vector3(0.0, 0.095, 0.0), body_mat)
	_add_box(car, Vector3(0.18, 0.09, 0.22), Vector3(0.0, 0.185, -0.02), glass_mat)
	_no_shadow(_add_box(car, Vector3(0.06, 0.045, 0.03), Vector3(-0.07, 0.10, 0.22), _headlight_mat))
	_no_shadow(_add_box(car, Vector3(0.06, 0.045, 0.03), Vector3(0.07, 0.10, 0.22), _headlight_mat))
	_no_shadow(_add_box(car, Vector3(0.06, 0.04, 0.025), Vector3(-0.07, 0.10, -0.215), _taillight_mat))
	_no_shadow(_add_box(car, Vector3(0.06, 0.04, 0.025), Vector3(0.07, 0.10, -0.215), _taillight_mat))
	_add_headlight_beam(car, 0.22, 0.38, 0.72)
	return car


func sync_cars(city: Dictionary, dt: float, paused: bool) -> void:
	if _cached_roads.is_empty():
		_refresh_nav_caches(city)
	var roads: Array = _cached_connected_roads if not _cached_connected_roads.is_empty() else _cached_roads

	if roads.is_empty():
		cars.clear()
		for cn in _car_nodes:
			(cn as Node3D).queue_free()
		_car_nodes.clear()
		return

	var pop: int = int(city.metrics.population)
	var desired_cars: int = mini(_max_cars_cap, maxi(2, int(round(float(pop) / 7.0)) + int(floor(float(roads.size()) / 4.0))))

	var oc2: Variant = city.get("outside_connection", null)
	while cars.size() < desired_cars:
		var col: Color = CAR_PALETTE[_rng.randi_range(0, CAR_PALETTE.size() - 1)]
		if oc2 != null and cars.size() % 2 == 0:
			# Through traffic: enters from beyond the distant western hill ridge
			cars.append({
				"x": int(oc2.x), "y": int(oc2.y),
				"tx": int(oc2.x) + 1, "ty": int(oc2.y),
				"progress": -6.0 - _rng.randf() * 17.0,
				"speed": 0.9 + _rng.randf() * 0.6,
				"through": true,
				"exiting": false,
				"yaw": PI * 0.5,
				"lane": Vector3(0.0, 0.0, -0.22),
			})
		else:
			var road: Dictionary = roads[_rng.randi_range(0, roads.size() - 1)]
			var neighbors := _get_road_neighbors(city, int(road.x), int(road.y))
			var target: Dictionary = neighbors[_rng.randi_range(0, neighbors.size() - 1)] if not neighbors.is_empty() else road
			cars.append({
				"x": int(road.x),
				"y": int(road.y),
				"tx": int(target.x),
				"ty": int(target.y),
				"progress": _rng.randf(),
				"speed": 0.9 + _rng.randf() * 0.6,
				"through": false,
				"exiting": false,
				"yaw": 0.0,
				"lane": Vector3.ZERO,
			})
		var cnode := _create_car_node(col)
		cars_root.add_child(cnode)
		_car_nodes.append(cnode)

	while cars.size() > desired_cars:
		cars.pop_back()
		var rem: Node3D = _car_nodes.pop_back()
		if rem != null:
			rem.queue_free()

	for i in range(cars.size()):
		var car: Dictionary = cars[i]
		var tile: Variant = CityState.get_tile(city, int(car.x), int(car.y))
		var is_exiting: bool = bool(car.get("exiting", false))
		var is_entering_west: bool = (not is_exiting and float(car.progress) < 0.0)
		var tgt_check: Variant = CityState.get_tile(city, int(car.tx), int(car.ty))
		if not CityState.is_road_like(tile):
			var r: Dictionary = roads[_rng.randi_range(0, roads.size() - 1)]
			car.x = int(r.x)
			car.y = int(r.y)
			car.tx = int(r.x)
			car.ty = int(r.y)
			car.progress = 0.0
			car["exiting"] = false
			car["lane"] = Vector3.ZERO
			tile = r
			is_exiting = false
			is_entering_west = false
			tgt_check = r
		if is_entering_west and oc2 != null and not CityState.is_road_like(tgt_check):
			# Keep heading toward the gateway tile if (oc2.x + 1, oc2.y) was bulldozed mid-entry
			car.tx = int(oc2.x)
			car.ty = int(oc2.y)
		elif not is_exiting and not is_entering_west and not CityState.is_road_like(tgt_check):
			var nbs_fix := _get_road_neighbors(city, int(car.x), int(car.y))
			var nxt_fix: Dictionary = nbs_fix[_rng.randi_range(0, nbs_fix.size() - 1)] if not nbs_fix.is_empty() else tile
			car.tx = int(nxt_fix.x)
			car.ty = int(nxt_fix.y)
			car.progress = 0.0
		if not paused:
			var ratio: float = float(tile.traffic) / float(Transit.get_road_capacity(tile))
			var slowdown: float = 0.35 if ratio > 0.9 else (0.65 if ratio > 0.55 else 1.0)
			car.progress = float(car.progress) + dt * float(car.speed) * slowdown * 1.35

			if is_exiting:
				if oc2 == null or float(car.progress) >= 24.5:
					car["exiting"] = false
					if oc2 != null:
						car.x = int(oc2.x)
						car.y = int(oc2.y)
						car.tx = int(oc2.x) + 1
						car.ty = int(oc2.y)
						car.progress = -23.5 - _rng.randf() * 2.0
						car.yaw = PI * 0.5
						car["lane"] = Vector3(0.0, 0.0, -0.22)
					else:
						car.progress = 0.0
			elif float(car.progress) >= 1.0:
				var prev_x: int = int(car.x)
				var prev_y: int = int(car.y)
				car.x = int(car.tx)
				car.y = int(car.ty)
				car.progress = fmod(float(car.progress), 1.0)
				tile = CityState.get_tile(city, int(car.x), int(car.y))
				# Reached the edge heading west: drive smoothly out along regional highway
				if oc2 != null and int(car.x) == int(oc2.x) and int(car.y) == int(oc2.y) and prev_x > int(car.x):
					car.tx = int(oc2.x) - 1
					car.ty = int(oc2.y)
					car.progress = 0.0
					car["exiting"] = true
					is_exiting = true
				else:
					var neighbors := _get_road_neighbors(city, int(car.x), int(car.y))
					if neighbors.is_empty():
						if oc2 != null and int(car.x) == int(oc2.x) and int(car.y) == int(oc2.y):
							car.tx = int(oc2.x) - 1
							car.ty = int(oc2.y)
							car["exiting"] = true
							is_exiting = true
						else:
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

		var cnode: Node3D = _car_nodes[i]
		is_exiting = bool(car.get("exiting", false))
		cnode.visible = (float(car.progress) <= 24.0) if is_exiting else (float(car.progress) >= -24.0)
		var seg_info := resolve_car_segment(car, TILE_SIZE)
		var p0: Vector3 = seg_info.p0
		var p1: Vector3 = seg_info.p1
		var pos := p0.lerp(p1, float(car.progress))
		var target_tile: Variant = CityState.get_tile(city, int(car.tx), int(car.ty))
		var y_from: float = 0.22 if (tile != null and tile.type == Constants.TILE_TYPE.BRIDGE) else 0.06
		var y_to: float = 0.22 if (target_tile != null and target_tile.type == Constants.TILE_TYPE.BRIDGE) else 0.06
		pos.y = lerpf(y_from, y_to, clampf(float(car.progress), 0.0, 1.0))

		var dir: Vector3 = seg_info.dir
		if dir.length_squared() > 0.001:
			var target_angle: float = atan2(dir.x, dir.z)
			var cur_yaw: float = float(car.get("yaw", target_angle))
			cur_yaw = lerp_angle(cur_yaw, target_angle, clampf(dt * 9.0, 0.0, 1.0)) if not paused else target_angle
			car.yaw = cur_yaw
			cnode.rotation.y = cur_yaw
			# Right-hand traffic lane smoothly interpolated around corners (distinct from bus lane 0.28)
			var target_lane := Vector3(-dir.z, 0.0, dir.x).normalized() * 0.22
			var cur_lane: Vector3 = car.get("lane", target_lane) as Vector3
			if cur_lane.length_squared() < 0.0001 or paused:
				cur_lane = target_lane
			else:
				cur_lane = cur_lane.lerp(target_lane, clampf(dt * 7.5, 0.0, 1.0))
			car["lane"] = cur_lane
			pos += cur_lane
		cnode.position = pos


func _get_walk_neighbors(city: Dictionary, x: int, y: int) -> Array:
	var out: Array = []
	for d in CityState.DIRS:
		var nb: Variant = CityState.get_tile(city, x + d.x, y + d.y)
		if nb != null and (CityState.is_road_like(nb) and bool(nb.connected) or nb.type == Constants.TILE_TYPE.PARK):
			out.append(nb)
	return out


func _create_person_node(coat_col: Color) -> Node3D:
	var person := Node3D.new()
	var coat_mat := _get_mat("ped_coat_%s" % coat_col.to_html(false), coat_col, 0.85)
	var leg_mat := _get_mat("ped_legs", Color("#33363b"), 0.9)
	var head_mat := _get_mat("ped_head", Color("#d9b99b"), 0.72)
	_add_cyl(person, 0.032, 0.036, 0.09, Vector3(0.0, 0.045, 0.0), leg_mat, 6)
	_add_cyl(person, 0.042, 0.038, 0.11, Vector3(0.0, 0.135, 0.0), coat_mat, 6)
	_add_sphere(person, 0.036, Vector3(0.0, 0.22, 0.0), head_mat)
	return person


func sync_people(city: Dictionary, dt: float, paused: bool, time_sec: float) -> void:
	if people_root == null:
		return
	var walkways: Array = _cached_walkways
	if walkways.is_empty():
		_refresh_nav_caches(city)
		walkways = _cached_walkways

	var pop: int = int(city.metrics.population)
	if walkways.is_empty() or pop <= 0:
		people.clear()
		for pn in _people_nodes:
			(pn as Node3D).queue_free()
		_people_nodes.clear()
		return

	var desired_people: int = mini(_max_people_cap, maxi(4, int(roundf(float(pop) * 0.55))))
	while people.size() < desired_people:
		var start_t: Dictionary = walkways[_rng.randi_range(0, walkways.size() - 1)]
		var nbs := _get_walk_neighbors(city, int(start_t.x), int(start_t.y))
		var target_t: Dictionary = nbs[_rng.randi_range(0, nbs.size() - 1)] if not nbs.is_empty() else start_t
		var side: float = -1.0 if _rng.randi_range(0, 1) == 0 else 1.0
		var col: Color = PEDESTRIAN_COATS[_rng.randi_range(0, PEDESTRIAN_COATS.size() - 1)]
		people.append({
			"x": int(start_t.x),
			"y": int(start_t.y),
			"tx": int(target_t.x),
			"ty": int(target_t.y),
			"progress": _rng.randf(),
			"speed": 0.28 + _rng.randf() * 0.22,
			"side": side,
			"bob_phase": _rng.randf() * TAU,
		})
		var pnode := _create_person_node(col)
		people_root.add_child(pnode)
		_people_nodes.append(pnode)

	while people.size() > desired_people:
		people.pop_back()
		var prem: Node3D = _people_nodes.pop_back()
		if prem != null:
			prem.queue_free()

	for i in range(people.size()):
		var p: Dictionary = people[i]
		var tile: Variant = CityState.get_tile(city, int(p.x), int(p.y))
		if tile == null or (not (CityState.is_road_like(tile) and bool(tile.connected)) and tile.type != Constants.TILE_TYPE.PARK):
			var st: Dictionary = walkways[_rng.randi_range(0, walkways.size() - 1)]
			p.x = int(st.x)
			p.y = int(st.y)
			p.tx = int(st.x)
			p.ty = int(st.y)
			p.progress = 0.0
			tile = st
		var tgt_w: Variant = CityState.get_tile(city, int(p.tx), int(p.ty))
		if tgt_w == null or (not (CityState.is_road_like(tgt_w) and bool(tgt_w.connected)) and tgt_w.type != Constants.TILE_TYPE.PARK):
			var nbs_w := _get_walk_neighbors(city, int(p.x), int(p.y))
			var nxt_w: Dictionary = nbs_w[_rng.randi_range(0, nbs_w.size() - 1)] if not nbs_w.is_empty() else tile
			p.tx = int(nxt_w.x)
			p.ty = int(nxt_w.y)
			p.progress = 0.0

		if not paused:
			p.progress = float(p.progress) + dt * float(p.speed)
			if float(p.progress) >= 1.0:
				var px: int = int(p.x)
				var py: int = int(p.y)
				p.x = int(p.tx)
				p.y = int(p.ty)
				p.progress = fmod(float(p.progress), 1.0)
				tile = CityState.get_tile(city, int(p.x), int(p.y))
				var nbs := _get_walk_neighbors(city, int(p.x), int(p.y))
				if nbs.is_empty():
					p.tx = int(p.x)
					p.ty = int(p.y)
				else:
					var fwd: Array = []
					for nb in nbs:
						if int(nb.x) != px or int(nb.y) != py:
							fwd.append(nb)
					var pool: Array = fwd if not fwd.is_empty() else nbs
					var nxt: Dictionary = pool[_rng.randi_range(0, pool.size() - 1)]
					p.tx = int(nxt.x)
					p.ty = int(nxt.y)

		var pnode: Node3D = _people_nodes[i]
		var p0 := Vector3((float(p.x) + 0.5) * TILE_SIZE, 0.0, (float(p.y) + 0.5) * TILE_SIZE)
		var p1 := Vector3((float(p.tx) + 0.5) * TILE_SIZE, 0.0, (float(p.ty) + 0.5) * TILE_SIZE)
		var pos := p0.lerp(p1, float(p.progress))
		var target_tile: Variant = CityState.get_tile(city, int(p.tx), int(p.ty))
		var y_from: float = 0.22 if (tile != null and tile.type == Constants.TILE_TYPE.BRIDGE) else 0.04
		var y_to: float = 0.22 if (target_tile != null and target_tile.type == Constants.TILE_TYPE.BRIDGE) else 0.04
		var step_bob: float = absf(sin(time_sec * (7.5 + float(p.speed) * 6.0) + float(p.bob_phase))) * 0.025
		pos.y = lerpf(y_from, y_to, float(p.progress)) + step_bob

		var dir := p1 - p0
		if dir.length_squared() > 0.001:
			var t_yaw: float = atan2(dir.x, dir.z)
			var c_yaw: float = float(p.get("yaw", t_yaw))
			p["yaw"] = lerp_angle(c_yaw, t_yaw, clampf(dt * 10.0, 0.0, 1.0)) if not paused else t_yaw
			pnode.rotation.y = float(p["yaw"])
			var off_from: float = get_sidewalk_offset(tile) if tile != null else 0.60
			var off_to: float = get_sidewalk_offset(target_tile) if target_tile != null else off_from
			var sidewalk_off: float = lerpf(off_from, off_to, float(p.progress))
			# Keep park pedestrians skirting wide of central stone fountain (r=0.44)
			if (tile != null and tile.type == Constants.TILE_TYPE.PARK) or (target_tile != null and target_tile.type == Constants.TILE_TYPE.PARK):
				sidewalk_off = maxf(sidewalk_off, 0.64)
			var target_perp := Vector3(-dir.z, 0.0, dir.x).normalized() * sidewalk_off * float(p.side)
			var cur_perp: Vector3 = p.get("perp", target_perp) as Vector3
			if cur_perp.length_squared() < 0.0001 or paused:
				cur_perp = target_perp
			else:
				cur_perp = cur_perp.lerp(target_perp, clampf(dt * 6.5, 0.0, 1.0))
			p["perp"] = cur_perp
			pos += cur_perp
		pnode.position = pos


func update_animations(dt: float, paused: bool, time_sec: float) -> void:
	if not paused:
		if day_cycle_enabled:
			_time_of_day = fposmod(_time_of_day + dt * _day_cycle_speed, 1.0)
			_apply_day_cycle_visuals()
		for r in _turbine_rotors:
			var node: Node3D = r.node
			if is_instance_valid(node):
				node.rotation.z = -(time_sec * float(r.speed) + float(r.phase))

	for s in _smoke_puffs:
		var node: MeshInstance3D = s.node as MeshInstance3D
		if node != null and is_instance_valid(node):
			var puff: float = fmod(time_sec * 0.55 + float(s.phase), 1.0)
			var origin: Vector3 = s.origin
			node.position = origin + Vector3(puff * 0.55, puff * 0.95, -puff * 0.25)
			var fade_t: float = 1.0 - maxf(0.0, (puff - 0.58) / 0.42) * 0.68
			var sc: float = (0.68 + puff * 1.38) * fade_t
			node.scale = Vector3.ONE * maxf(0.08, sc)
			if not _smoke_stage_mats.is_empty():
				var st_idx: int = clampi(int(puff * float(_smoke_stage_mats.size())), 0, _smoke_stage_mats.size() - 1)
				node.material_override = _smoke_stage_mats[st_idx]

	var hs_strength: float = 1.0 if _current_season >= 2 else smoothstep(0.28, 0.72, _evening_factor)
	var show_house_smoke: bool = hs_strength > 0.05
	for hs in _house_smoke_puffs:
		var hnode: MeshInstance3D = hs.node as MeshInstance3D
		if hnode != null and is_instance_valid(hnode):
			hnode.visible = show_house_smoke
			if show_house_smoke:
				var hp: float = fmod(time_sec * 0.38 + float(hs.phase), 1.0)
				var horig: Vector3 = hs.origin
				hnode.position = horig + Vector3(hp * 0.32, hp * 0.62, -hp * 0.14)
				var hfade: float = 1.0 - maxf(0.0, (hp - 0.58) / 0.42) * 0.68
				var hsc: float = (0.50 + hp * 1.10) * hfade * lerpf(0.45, 1.0, hs_strength)
				hnode.scale = Vector3.ONE * maxf(0.06, hsc)
				if not _house_smoke_stage_mats.is_empty():
					var h_idx: int = clampi(int(hp * float(_house_smoke_stage_mats.size())), 0, _house_smoke_stage_mats.size() - 1)
					hnode.material_override = _house_smoke_stage_mats[h_idx]

	# Gentle pulse on wind turbine aviation warning beacons
	var b_pulse: float = 0.65 + 0.35 * sin(time_sec * 2.6)
	if _mat_cache.has("beacon_ok"):
		(_mat_cache["beacon_ok"] as StandardMaterial3D).emission_energy_multiplier = (0.9 + 1.1 * b_pulse) * lerpf(0.5, 1.2, _evening_factor)
	if _mat_cache.has("beacon_over"):
		var ov_pulse: float = 0.4 + 0.6 * (0.5 + 0.5 * sin(time_sec * 5.4))
		(_mat_cache["beacon_over"] as StandardMaterial3D).emission_energy_multiplier = 1.4 + 1.8 * ov_pulse

	for j in _fountain_jets:
		var node: Node3D = j.node
		if is_instance_valid(node):
			var bob: float = sin(time_sec * 4.5 + float(j.phase)) * 0.045
			node.position.y = float(j.base_y) + bob

	for a in _alert_beacons:
		var node: Node3D = a.node
		if is_instance_valid(node):
			node.position.y = float(a.base_y) + sin(time_sec * 3.2 + float(a.phase)) * 0.08
			node.rotation.y = time_sec * 1.8

	if _story_boat != null and is_instance_valid(_story_boat):
		_story_boat.position.y = _boat_base_y + sin(time_sec * 1.6) * 0.035
		_story_boat.rotation.z = sin(time_sec * 1.1) * 0.06
	for fl in _camp_flags:
		var fln: Node3D = fl.node
		if is_instance_valid(fln):
			fln.rotation.y = sin(time_sec * 3.1 + float(fl.phase)) * 0.24
			fln.scale.x = 0.92 + sin(time_sec * 5.2 + float(fl.phase)) * 0.08

	# Cozy story campfire flame flicker (honoring phase) & rising smoke wisps
	for cf in _campfire_flames:
		var fn: Node3D = cf.node
		if is_instance_valid(fn):
			var cph: float = float(cf.phase)
			var flk: float = 0.88 + sin(time_sec * 11.5 + cph) * 0.14 + cos(time_sec * 17.3 + cph * 1.7) * 0.08
			fn.scale = Vector3(1.0 + (flk - 1.0) * 0.35, flk, 1.0 + (flk - 1.0) * 0.35)
			fn.position.y = float(cf.base_y) + (flk - 1.0) * 0.04
	for cs in _campfire_smoke:
		var csn: MeshInstance3D = cs.node as MeshInstance3D
		if csn != null and is_instance_valid(csn):
			var cp: float = fmod(time_sec * 0.34 + float(cs.phase), 1.0)
			var corig: Vector3 = cs.origin
			csn.position = corig + Vector3(cp * 0.28, cp * 0.65, -cp * 0.16)
			var cfade: float = 1.0 - maxf(0.0, (cp - 0.58) / 0.42) * 0.68
			csn.scale = Vector3.ONE * maxf(0.06, (0.48 + cp * 1.05) * cfade)
			if not _house_smoke_stage_mats.is_empty():
				var c_idx: int = clampi(int(cp * float(_house_smoke_stage_mats.size())), 0, _house_smoke_stage_mats.size() - 1)
				csn.material_override = _house_smoke_stage_mats[c_idx]

	# Sailing river boats gliding at constant arc-length speed along extended river centerline
	if _river_path.size() >= 3:
		var has_cum: bool = _river_cum_len.size() == _river_path.size() and _river_total_len > 0.001
		var seg_count: int = _river_path.size() - 1
		var pier_visible: bool = (_story_pier_group != null and is_instance_valid(_story_pier_group) and _story_pier_group.visible)
		var pier_z: float = (float(_story_pier_tile.y) + 0.5) * TILE_SIZE
		for rb in _river_boats:
			var bnode: Node3D = rb.node
			if not is_instance_valid(bnode):
				continue
			if not paused:
				rb.t = fposmod(float(rb.t) + dt * float(rb.speed), 1.0)
			var i0: int = 0
			var frac: float = 0.0
			if has_cum:
				var target_d: float = float(rb.t) * _river_total_len
				while i0 < seg_count - 1 and float(_river_cum_len[i0 + 1]) < target_d:
					i0 += 1
				var d0: float = float(_river_cum_len[i0])
				var d1: float = float(_river_cum_len[i0 + 1])
				frac = clampf((target_d - d0) / maxf(0.001, d1 - d0), 0.0, 1.0)
			else:
				var f_idx: float = float(rb.t) * float(seg_count)
				i0 = clampi(int(floor(f_idx)), 0, seg_count - 1)
				frac = f_idx - float(i0)
			var p0: Vector3 = _river_path[i0]
			var p1: Vector3 = _river_path[i0 + 1]
			var bpos := p0.lerp(p1, frac)
			# Gently nudge channel position east when passing the settler pier/boat
			if pier_visible and absf(bpos.z - pier_z) < 2.2:
				var dodge: float = smoothstep(2.2, 0.6, absf(bpos.z - pier_z))
				bpos.x += dodge * 0.42
			bnode.visible = is_river_boat_visible(bpos.z, _world_h_cache)
			bpos.y += sin(time_sec * 2.2 + float(rb.phase)) * 0.012
			bnode.position = bpos
			bnode.rotation.y = atan2(p1.x - p0.x, p1.z - p0.z)
			bnode.rotation.z = sin(time_sec * 1.7 + float(rb.phase)) * 0.04
			bnode.rotation.x = cos(time_sec * 1.3 + float(rb.phase)) * 0.02

	# Flocking soaring birds with wing flapping
	for bd in _birds:
		var bird: Node3D = bd.node
		if not is_instance_valid(bird):
			continue
		var ang: float = time_sec * float(bd.speed) + float(bd.phase)
		var rad: float = float(bd.radius)
		var ctr: Vector3 = bd.center
		var bx: float = ctr.x + cos(ang) * rad
		var bz: float = ctr.z + sin(ang) * rad * 0.78
		var by: float = float(bd.alt) + sin(ang * 2.0) * 0.55
		bird.position = Vector3(bx, by, bz)
		var vx: float = -sin(ang) * rad
		var vz: float = cos(ang) * rad * 0.78
		bird.rotation.y = atan2(vx, vz)
		bird.rotation.z = 0.22
		var flap: float = sin(time_sec * float(bd.flap_speed) + float(bd.phase)) * 0.52
		var lw: Node3D = bd.lw
		var rw: Node3D = bd.rw
		if is_instance_valid(lw) and is_instance_valid(rw):
			lw.rotation.z = flap
			rw.rotation.z = -flap

	# Temporary construction scaffolds & rotating jib cranes during zone growth
	for si in range(_active_scaffolds.size() - 1, -1, -1):
		var sc: Dictionary = _active_scaffolds[si]
		var snode: Node3D = sc.node
		if not is_instance_valid(snode):
			_active_scaffolds.remove_at(si)
			continue
		if not paused:
			sc.time_left = float(sc.time_left) - dt
		var left: float = float(sc.time_left)
		var jib_var: Variant = sc.jib
		if jib_var != null and is_instance_valid(jib_var):
			(jib_var as Node3D).rotation.y = sin(time_sec * 0.8 + float(sc.phase)) * 1.15
		if left < 1.5:
			var shrink: float = maxf(0.05, left / 1.5)
			snode.scale = Vector3(1.0, shrink, 1.0)
		if left <= 0.0:
			snode.queue_free()
			_active_scaffolds.remove_at(si)

	# Milestone fireworks particle bursts
	for fi in range(_firework_bursts.size() - 1, -1, -1):
		var fw: Dictionary = _firework_bursts[fi]
		var fnode: CPUParticles3D = fw.node
		if not is_instance_valid(fnode):
			_firework_bursts.remove_at(fi)
			continue
		fw.delay = float(fw.delay) - dt
		fw.time_left = float(fw.time_left) - dt
		if not bool(fw.started) and float(fw.delay) <= 0.0:
			fw.started = true
			fnode.emitting = true
		if float(fw.time_left) <= 0.0:
			fnode.queue_free()
			_firework_bursts.remove_at(fi)


static func evaluate_drag_previews(city: Dictionary, preview_tiles: Array, tool_id: String) -> Array:
	var out: Array = []
	var spent: int = 0
	var funds: int = int(city.funds)
	for pt in preview_tiles:
		if not (pt is Vector2i):
			continue
		var p: Vector2i = pt
		if not CityState.in_bounds(city, p.x, p.y):
			continue
		var td: Dictionary = city.grid[p.y][p.x]
		var ok_geom := false
		var cost_t: int = 0
		if tool_id == "avenue" or tool_id == "highway":
			var req_t: int = 1 if tool_id == "avenue" else 2
			if td.type == Constants.TILE_TYPE.EMPTY or (CityState.is_road_like(td) and Transit.get_road_tier(td) < req_t):
				ok_geom = true
				cost_t = Transit.get_road_build_cost(td, req_t)
		elif tool_id == "bus_stop" or tool_id == "tram_stop":
			var sk: String = "bus" if tool_id == "bus_stop" else "tram"
			if Transit.is_stop_unlocked(city, sk) and CityState.is_road_like(td) and bool(td.connected) and str(td.get("transit_stop", "")).is_empty():
				ok_geom = true
				cost_t = int((Transit.STOP_META[sk] as Dictionary).cost)
		else:
			var check := CityState.can_place_tool(city, p.x, p.y, tool_id)
			ok_geom = bool(check.ok)
			cost_t = int(check.cost)
		var can_afford: bool = ok_geom and (funds >= spent + cost_t)
		if can_afford:
			spent += cost_t
		out.append({"pos": p, "ok": can_afford, "cost": cost_t})
	return out


func _disable_subtree_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_disable_subtree_shadows(ch)


static func get_tile_surface_y(tile: Variant) -> float:
	if tile == null or not (tile is Dictionary):
		return 0.04
	var td: Dictionary = tile
	if str(td.get("type", "")) == Constants.TILE_TYPE.BRIDGE:
		return 0.22
	if str(td.get("terrain", "")) == Constants.TERRAIN.WATER:
		return -0.11
	return 0.04


func update_cursor_and_previews(city: Dictionary, state: Dictionary) -> void:
	for c in cursor_root.get_children():
		c.queue_free()

	var tool_id: String = str(state.tool)
	var hover: Variant = state.hover_tile
	var preview_tiles: Array = state.preview_tiles

	# Preview tiles during drag-painting with cumulative budget check
	for entry in evaluate_drag_previews(city, preview_tiles, tool_id):
		var p: Vector2i = entry.pos
		var mat := _preview_ok_mat if bool(entry.ok) else _preview_bad_mat
		var t: Dictionary = city.grid[p.y][p.x]
		var py: float = get_tile_surface_y(t) + 0.03
		_add_box(cursor_root, Vector3(TILE_SIZE * 0.92, 0.06, TILE_SIZE * 0.92), Vector3((float(p.x) + 0.5) * TILE_SIZE, py, (float(p.y) + 0.5) * TILE_SIZE), mat)

	# Hover tile outline & service radius ring
	if hover != null and hover is Vector2i:
		var hp: Vector2i = hover
		if CityState.in_bounds(city, hp.x, hp.y):
			var cx: float = (float(hp.x) + 0.5) * TILE_SIZE
			var cz: float = (float(hp.y) + 0.5) * TILE_SIZE
			var hy: float = get_tile_surface_y(city.grid[hp.y][hp.x]) + 0.04
			var half: float = TILE_SIZE * 0.48
			_add_box(cursor_root, Vector3(TILE_SIZE, 0.05, 0.08), Vector3(cx, hy, cz - half), _cursor_mat)
			_add_box(cursor_root, Vector3(TILE_SIZE, 0.05, 0.08), Vector3(cx, hy, cz + half), _cursor_mat)
			_add_box(cursor_root, Vector3(0.08, 0.05, TILE_SIZE), Vector3(cx - half, hy, cz), _cursor_mat)
			_add_box(cursor_root, Vector3(0.08, 0.05, TILE_SIZE), Vector3(cx + half, hy, cz), _cursor_mat)

			var rad_tiles: float = 0.0
			if tool_id == Constants.TOOLS.POWER:
				rad_tiles = float(Constants.TOOL_META[Constants.TOOLS.POWER].radius)
			elif tool_id == Constants.TOOLS.CLINIC:
				rad_tiles = float(Constants.TOOL_META[Constants.TOOLS.CLINIC].radius)
			elif tool_id == Constants.TOOLS.PARK or tool_id == Constants.TOOLS.INDUSTRIAL or tool_id == "bus_stop":
				rad_tiles = 3.0
			elif tool_id == "tram_stop":
				rad_tiles = 4.0

			if rad_tiles > 0.0:
				var world_r: float = rad_tiles * TILE_SIZE
				var segs: int = 36
				for i in range(segs):
					var a0: float = float(i) * TAU / float(segs)
					var px: float = cx + cos(a0) * world_r
					var pz: float = cz + sin(a0) * world_r
					var gx_r: int = clampi(int(floor(px / TILE_SIZE)), 0, int(city.width) - 1)
					var gy_r: int = clampi(int(floor(pz / TILE_SIZE)), 0, int(city.height) - 1)
					var ry: float = maxf(0.09, get_tile_surface_y(city.grid[gy_r][gx_r]) + 0.05)
					_add_box(cursor_root, Vector3(0.28, 0.05, 0.12), Vector3(px, ry, pz), _radius_mat, -a0 + PI * 0.5)

	# Selected tile highlight when inspecting
	var sel: Variant = state.selected_tile
	if sel != null and sel is Vector2i and tool_id == Constants.TOOLS.INSPECT:
		var sp: Vector2i = sel
		if CityState.in_bounds(city, sp.x, sp.y):
			var cx: float = (float(sp.x) + 0.5) * TILE_SIZE
			var cz: float = (float(sp.y) + 0.5) * TILE_SIZE
			var sy: float = get_tile_surface_y(city.grid[sp.y][sp.x]) + 0.05
			var half: float = TILE_SIZE * 0.46
			_add_box(cursor_root, Vector3(TILE_SIZE * 0.94, 0.08, 0.09), Vector3(cx, sy, cz - half), _radius_mat)
			_add_box(cursor_root, Vector3(TILE_SIZE * 0.94, 0.08, 0.09), Vector3(cx, sy, cz + half), _radius_mat)
			_add_box(cursor_root, Vector3(0.09, 0.08, TILE_SIZE * 0.94), Vector3(cx - half, sy, cz), _radius_mat)
			_add_box(cursor_root, Vector3(0.09, 0.08, TILE_SIZE * 0.94), Vector3(cx + half, sy, cz), _radius_mat)
	_disable_subtree_shadows(cursor_root)


func _get_overlay_mat(key: String, col: Color) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	_mat_cache[key] = mat
	return mat


func update_overlay(city: Dictionary, overlay_id: String) -> void:
	if overlay_root == null:
		return
	for c in overlay_root.get_children():
		c.queue_free()

	if overlay_id == Constants.OVERLAYS.NONE:
		return

	var w: int = int(city.width)
	var h: int = int(city.height)
	for y in range(h):
		for x in range(w):
			var tile: Dictionary = city.grid[y][x]
			var cx: float = (float(x) + 0.5) * TILE_SIZE
			var cz: float = (float(y) + 0.5) * TILE_SIZE
			var surf_y: float = get_tile_surface_y(tile)

			if overlay_id == Constants.OVERLAYS.TRAFFIC:
				if not CityState.is_road_like(tile):
					continue
				var ratio: float = float(tile.traffic) / float(Transit.get_road_capacity(tile))
				var col: Color
				var key: String
				if not bool(tile.connected):
					col = Color(0.55, 0.55, 0.58, 0.62)
					key = "ov_tr_off"
				elif ratio >= 0.85:
					col = Color(0.86, 0.25, 0.22, 0.72)
					key = "ov_tr_hi"
				elif ratio >= 0.50:
					col = Color(0.88, 0.64, 0.24, 0.66)
					key = "ov_tr_mid"
				else:
					col = Color(0.28, 0.68, 0.45, 0.56)
					key = "ov_tr_lo"
				_add_box(overlay_root, Vector3(TILE_SIZE * 0.82, 0.05, TILE_SIZE * 0.82), Vector3(cx, surf_y + 0.06, cz), _get_overlay_mat(key, col))

			elif overlay_id == Constants.OVERLAYS.HAPPINESS:
				if (
					tile.type != Constants.TILE_TYPE.RESIDENTIAL
					and tile.type != Constants.TILE_TYPE.COMMERCIAL
					and tile.type != Constants.TILE_TYPE.INDUSTRIAL
				):
					continue
				var hap: int = int(tile.happiness)
				var hcol: Color
				var hkey: String
				if hap >= 70:
					hcol = Color(0.28, 0.68, 0.44, 0.58)
					hkey = "ov_hap_hi"
				elif hap >= 45:
					hcol = Color(0.84, 0.68, 0.28, 0.58)
					hkey = "ov_hap_mid"
				else:
					hcol = Color(0.82, 0.27, 0.24, 0.66)
					hkey = "ov_hap_lo"
				_add_box(overlay_root, Vector3(TILE_SIZE * 0.90, 0.06, TILE_SIZE * 0.90), Vector3(cx, surf_y + 0.03, cz), _get_overlay_mat(hkey, hcol))
				var bar_h: float = 0.25 + float(hap) / 100.0 * 1.35
				var lvl_h: int = int(tile.level)
				var bar_base_y: float = 2.15 if lvl_h >= 3 else (1.58 if lvl_h == 2 else (1.18 if lvl_h == 1 else 0.35))
				_add_box(overlay_root, Vector3(0.24, bar_h, 0.24), Vector3(cx, bar_base_y + bar_h * 0.5, cz), _get_overlay_mat(hkey, hcol))

			elif overlay_id == Constants.OVERLAYS.POLLUTION:
				var pol: float = float(tile.pollution)
				if pol < 0.5:
					continue
				var strength: float = clampf(pol / 24.0, 0.15, 1.0)
				var bucket: int = int(roundf(strength * 4.0))
				var pcol := Color(0.56, 0.42, 0.28, 0.20 + float(bucket) * 0.13)
				var ph: float = 0.08 + strength * 0.85
				_add_box(overlay_root, Vector3(TILE_SIZE * 0.94, ph, TILE_SIZE * 0.94), Vector3(cx, surf_y + ph * 0.5, cz), _get_overlay_mat("ov_pol_%d" % bucket, pcol))

			elif overlay_id == Constants.OVERLAYS.SERVICES:
				var ov_y: float = surf_y + 0.04
				if bool(tile.power_overload):
					_add_box(overlay_root, Vector3(TILE_SIZE * 0.92, 0.06, TILE_SIZE * 0.92), Vector3(cx, ov_y, cz), _get_overlay_mat("ov_srv_pover", Color(0.88, 0.24, 0.22, 0.64)))
				elif bool(tile.clinic_overload):
					_add_box(overlay_root, Vector3(TILE_SIZE * 0.92, 0.06, TILE_SIZE * 0.92), Vector3(cx, ov_y, cz), _get_overlay_mat("ov_srv_cover", Color(0.82, 0.35, 0.48, 0.62)))
				elif bool(tile.powered) and bool(tile.clinic_covered):
					_add_box(overlay_root, Vector3(TILE_SIZE * 0.92, 0.05, TILE_SIZE * 0.92), Vector3(cx, ov_y, cz), _get_overlay_mat("ov_srv_both", Color(0.28, 0.66, 0.68, 0.46)))
				elif bool(tile.powered):
					_add_box(overlay_root, Vector3(TILE_SIZE * 0.92, 0.05, TILE_SIZE * 0.92), Vector3(cx, ov_y, cz), _get_overlay_mat("ov_srv_pwr", Color(0.88, 0.72, 0.30, 0.42)))
				elif bool(tile.clinic_covered):
					_add_box(overlay_root, Vector3(TILE_SIZE * 0.92, 0.05, TILE_SIZE * 0.92), Vector3(cx, ov_y, cz), _get_overlay_mat("ov_srv_cln", Color(0.32, 0.64, 0.78, 0.42)))

				if tile.type == Constants.TILE_TYPE.POWER or tile.type == Constants.TILE_TYPE.CLINIC:
					var cap: int = maxi(1, int(tile.service_capacity))
					var load_ratio: float = clampf(float(tile.service_load) / float(cap), 0.0, 1.0)
					var over: bool = bool(tile.service_overloaded)
					var bcol := Color(0.88, 0.25, 0.22, 0.85) if over else Color(0.32, 0.78, 0.56, 0.85)
					var bh: float = 0.3 + load_ratio * 1.4
					_add_box(overlay_root, Vector3(0.28, bh, 0.28), Vector3(cx + 0.65, 0.1 + bh * 0.5, cz - 0.65), _get_overlay_mat("ov_srv_bar_%s" % ("o" if over else "k"), bcol))

			elif overlay_id == Constants.OVERLAYS.TRANSIT:
				var stop_k: String = str(tile.get("transit_stop", ""))
				if not stop_k.is_empty():
					var scol := Color(0.28, 0.72, 0.54, 0.85) if stop_k == "bus" else Color(0.32, 0.55, 0.82, 0.85)
					_add_cyl(overlay_root, 0.55, 0.55, 0.26, Vector3(cx, surf_y + 0.17, cz), _get_overlay_mat("ov_trst_%s" % stop_k, scol), 12)
				elif bool(tile.get("transit_covered", false)):
					_add_box(overlay_root, Vector3(TILE_SIZE * 0.90, 0.05, TILE_SIZE * 0.90), Vector3(cx, surf_y + 0.04, cz), _get_overlay_mat("ov_trst_cov", Color(0.26, 0.62, 0.66, 0.40)))
	_disable_subtree_shadows(overlay_root)


func _create_transit_vehicle_node(kind: String) -> Node3D:
	var veh := Node3D.new()
	var is_tram: bool = (kind == "tram")
	var col: Color = Color("#5d846c") if not is_tram else Color("#526d8a")
	var trim_col: Color = Color("#e8dfd0")
	var body_mat := _get_mat("tr_body_%s" % kind, col, 0.42, 0.12)
	var trim_mat := _get_mat("tr_trim", trim_col, 0.5)
	var glass_mat := _get_mat("car_cabin", Color("#1e293b"), 0.25, 0.3)
	var metal_mat := _get_mat("tram_rail_steel", Color("#6c737c"), 0.45, 0.65)
	var width: float = 0.34 if is_tram else 0.30
	var length: float = 0.92 if is_tram else 0.66
	var tire_mat := _get_mat("veh_tire", Color("#26282c"), 0.88)
	var wheel_mat: StandardMaterial3D = metal_mat if is_tram else tire_mat
	var wheel_r: float = 0.044 if is_tram else 0.052
	var wheel_x: float = 0.16 if is_tram else (width * 0.5 - 0.01)
	var wheel_zs := [-0.28, 0.28] if is_tram else [-0.20, 0.20]
	for wx in [-wheel_x, wheel_x]:
		for wz in wheel_zs:
			var wh := _add_cyl(veh, wheel_r, wheel_r, 0.042, Vector3(wx, wheel_r, wz), wheel_mat, 8)
			wh.rotation.z = PI * 0.5
			wh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_box(veh, Vector3(width, 0.20, length), Vector3(0.0, 0.16, 0.0), body_mat)
	_add_box(veh, Vector3(width + 0.01, 0.06, length - 0.08), Vector3(0.0, 0.20, 0.0), glass_mat)
	_add_box(veh, Vector3(width + 0.015, 0.025, length + 0.01), Vector3(0.0, 0.125, 0.0), trim_mat)
	_add_box(veh, Vector3(width - 0.02, 0.04, length - 0.04), Vector3(0.0, 0.28, 0.0), trim_mat)
	if is_tram:
		# Overhead pantograph bow and warm front destination signboard
		var p1 := _add_box(veh, Vector3(0.025, 0.18, 0.025), Vector3(0.0, 0.37, -0.08), metal_mat)
		p1.rotation.x = deg_to_rad(28.0)
		var p2 := _add_box(veh, Vector3(0.025, 0.18, 0.025), Vector3(0.0, 0.37, 0.08), metal_mat)
		p2.rotation.x = deg_to_rad(-28.0)
		_add_box(veh, Vector3(0.22, 0.025, 0.03), Vector3(0.0, 0.46, 0.0), metal_mat)
		_no_shadow(_add_box(veh, Vector3(0.18, 0.035, 0.025), Vector3(0.0, 0.255, length * 0.5 + 0.008), _headlight_mat))
	else:
		# Compact rooftop AC pod for buses
		_add_box(veh, Vector3(0.18, 0.045, 0.24), Vector3(0.0, 0.315, -0.04), trim_mat)
	_no_shadow(_add_box(veh, Vector3(0.07, 0.05, 0.03), Vector3(-0.09, 0.11, length * 0.5 + 0.01), _headlight_mat))
	_no_shadow(_add_box(veh, Vector3(0.07, 0.05, 0.03), Vector3(0.09, 0.11, length * 0.5 + 0.01), _headlight_mat))
	_no_shadow(_add_box(veh, Vector3(0.07, 0.04, 0.025), Vector3(-0.09, 0.11, -length * 0.5 - 0.01), _taillight_mat))
	_no_shadow(_add_box(veh, Vector3(0.07, 0.04, 0.025), Vector3(0.09, 0.11, -length * 0.5 - 0.01), _taillight_mat))
	_add_headlight_beam(veh, length * 0.5 + 0.01, 0.48 if is_tram else 0.42, 0.96 if is_tram else 0.82)
	return veh


func sync_transit_vehicles(city: Dictionary, dt: float, paused: bool) -> void:
	if transit_root == null:
		return
	var routes: Array = city.get("transit_routes", [])
	var specs: Array = []
	for rt in routes:
		var path_r: Array = (rt as Dictionary).path
		var kind_r: String = str((rt as Dictionary).kind)
		if path_r.size() < 2:
			continue
		var vcnt: int = get_transit_vehicle_count(path_r.size())
		var p_first: Vector2i = path_r[0]
		for vi in range(vcnt):
			var init_seg: int = int(floor(float(vi * path_r.size()) / float(maxi(1, vcnt))))
			var rkey := "%s:%d,%d:%d" % [kind_r, p_first.x, p_first.y, vi]
			specs.append({"key": rkey, "kind": kind_r, "path": path_r, "init_seg": init_seg})

	# Re-key existing vehicles so adding/removing one route doesn't teleport vehicles on another
	var prev_by_key := {}
	for pi in range(_transit_states.size()):
		var pst: Dictionary = _transit_states[pi]
		var pk: String = str(pst.get("key", ""))
		if not pk.is_empty():
			prev_by_key[pk] = {"node": _transit_nodes[pi], "state": pst}
		elif pi < _transit_nodes.size() and is_instance_valid(_transit_nodes[pi]):
			(_transit_nodes[pi] as Node3D).queue_free()

	var next_nodes: Array = []
	var next_states: Array = []
	var used_keys := {}
	for sp_raw in specs:
		var sp: Dictionary = sp_raw
		var rkey_s: String = str(sp.key)
		var kind_s: String = str(sp.kind)
		used_keys[rkey_s] = true
		if prev_by_key.has(rkey_s):
			var entry: Dictionary = prev_by_key[rkey_s]
			var est: Dictionary = entry.state
			var enode: Node3D = entry.node
			if str(est.get("kind", "")) != kind_s or not is_instance_valid(enode):
				if is_instance_valid(enode):
					enode.queue_free()
				enode = _create_transit_vehicle_node(kind_s)
				transit_root.add_child(enode)
				est = {"key": rkey_s, "seg": int(sp.init_seg), "t": 0.0, "kind": kind_s, "yaw": 0.0, "lane": Vector3.ZERO, "dwell": 0.0}
			next_nodes.append(enode)
			next_states.append(est)
		else:
			var vnode := _create_transit_vehicle_node(kind_s)
			transit_root.add_child(vnode)
			next_nodes.append(vnode)
			next_states.append({
				"key": rkey_s,
				"seg": int(sp.init_seg),
				"t": 0.0,
				"kind": kind_s,
				"yaw": 0.0,
				"lane": Vector3.ZERO,
				"dwell": 0.0,
			})
	for old_k in prev_by_key.keys():
		if not used_keys.has(old_k):
			var old_n: Node3D = (prev_by_key[old_k] as Dictionary).node
			if is_instance_valid(old_n):
				old_n.queue_free()
	_transit_nodes = next_nodes
	_transit_states = next_states

	for i in range(specs.size()):
		var sp_i: Dictionary = specs[i]
		var path: Array = sp_i.path
		var st: Dictionary = _transit_states[i]
		var kind_s: String = str(sp_i.kind)
		var seg: int = posmod(int(st.seg), path.size())
		if not paused:
			var dwell_left: float = float(st.get("dwell", 0.0))
			if dwell_left > 0.0:
				st["dwell"] = maxf(0.0, dwell_left - dt)
			else:
				var speed: float = 0.95 if kind_s == "bus" else 1.25
				st.t = float(st.t) + dt * speed
				if float(st.t) >= 1.0:
					st.t = fmod(float(st.t), 1.0)
					seg = (seg + 1) % path.size()
					st.seg = seg
					var arr_pt: Vector2i = path[seg]
					var arr_tile: Variant = CityState.get_tile(city, arr_pt.x, arr_pt.y)
					if arr_tile != null and str(arr_tile.get("transit_stop", "")) == kind_s:
						st.t = 0.0
						st["dwell"] = 0.85
		var a: Vector2i = path[seg]
		var b: Vector2i = path[(seg + 1) % path.size()]
		var p0 := Vector3((float(a.x) + 0.5) * TILE_SIZE, 0.06, (float(a.y) + 0.5) * TILE_SIZE)
		var p1 := Vector3((float(b.x) + 0.5) * TILE_SIZE, 0.06, (float(b.y) + 0.5) * TILE_SIZE)
		var ta: Variant = CityState.get_tile(city, a.x, a.y)
		var tb: Variant = CityState.get_tile(city, b.x, b.y)
		if ta != null and ta.type == Constants.TILE_TYPE.BRIDGE:
			p0.y = 0.22
		if tb != null and tb.type == Constants.TILE_TYPE.BRIDGE:
			p1.y = 0.22
		var vn: Node3D = _transit_nodes[i]
		vn.visible = true
		var dir := p1 - p0
		var pos := p0.lerp(p1, float(st.t))
		if dir.length_squared() > 0.001:
			var target_yaw: float = atan2(dir.x, dir.z)
			var cur_yaw: float = float(st.get("yaw", target_yaw))
			cur_yaw = lerp_angle(cur_yaw, target_yaw, clampf(dt * 8.0, 0.0, 1.0)) if not paused else target_yaw
			st["yaw"] = cur_yaw
			vn.rotation.y = cur_yaw
			var lane_off: float = get_transit_lane_offset(kind_s)
			var target_lane := Vector3(-dir.z, 0.0, dir.x).normalized() * lane_off
			var cur_lane: Vector3 = st.get("lane", target_lane) as Vector3
			if cur_lane.length_squared() < 0.0001 or paused or kind_s == "tram":
				cur_lane = target_lane
			else:
				cur_lane = cur_lane.lerp(target_lane, clampf(dt * 7.0, 0.0, 1.0))
			st["lane"] = cur_lane
			pos += cur_lane
		else:
			pos += st.get("lane", Vector3.ZERO) as Vector3
		vn.position = pos
