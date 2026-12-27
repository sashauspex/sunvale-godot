extends SceneTree

const AudioManager = preload("res://src/audio_manager.gd")
const CityRenderer3D = preload("res://src/city_renderer_3d.gd")
const Sim = preload("res://src/sim.gd")


var _failed: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed = true
		printerr("FAIL: " + msg)
		quit(1)


func _init() -> void:
	# 1. Procedural audio synthesis check (SFX + looping ambience WAVs)
	var audio := AudioManager.new()
	audio.muted = true
	audio._build_sfx_streams()
	audio._build_players()
	_assert(audio._sfx_build != null and audio._sfx_build.data.size() > 0, "build SFX generated")
	_assert(audio._sfx_bulldoze != null and audio._sfx_bulldoze.data.size() > 0, "bulldoze SFX generated")
	_assert(audio._sfx_error != null and audio._sfx_error.data.size() > 0, "error SFX generated")
	_assert(audio._sfx_milestone != null and audio._sfx_milestone.data.size() > 0, "milestone SFX generated")
	_assert(audio._sfx_upgrade != null and audio._sfx_upgrade.data.size() > 0, "upgrade SFX generated")
	_assert(audio._sfx_growth != null and audio._sfx_growth.data.size() > 0, "growth SFX generated")
	var birds_wav := audio._build_birds_loop()
	var crickets_wav := audio._build_crickets_loop()
	var hum_wav := audio._build_city_hum_loop()
	_assert(birds_wav != null and birds_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "birds ambience loops")
	_assert(crickets_wav != null and crickets_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "crickets ambience loops")
	_assert(hum_wav != null and hum_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "city hum loops")
	_assert(audio._birds_player != null and audio._crickets_player != null and audio._hum_player != null, "ambience players created")
	_assert(audio.muted, "initial muted state preserved during _build_players")
	audio.set_muted(false)
	_assert(not audio.muted, "unmute clears muted flag")
	audio.update_ambience(0.0, 120)
	var day_birds_db: float = audio._birds_player.volume_db
	audio.update_ambience(0.95, 120)
	_assert(audio._birds_player.volume_db < day_birds_db, "evening dims daytime birds volume")
	audio.update_ambience(0.95, 120)
	_assert(is_equal_approx(audio._last_amb_evening, 0.95) and audio._last_amb_pop == 120, "ambience caches last evening/population")
	audio.set_muted(true)
	_assert(audio.muted, "mute toggle sets muted flag")
	audio.free()

	# 2. Renderer day/sunset cycle & season mapping check
	var renderer := CityRenderer3D.new()
	_assert(absf(renderer.get_time_of_day() - 0.72) < 0.01, "starts at approved muted golden sunset")
	renderer.set_day_cycle_enabled(false)
	_assert(not renderer.day_cycle_enabled, "day cycle can be locked to sunset")

	var city := Sim.create_city(2026, 24, 18, true)
	city.tick = 0
	renderer.sync_season(city)
	_assert(renderer.get_season_index() == 1, "initial frame tick=0 preserves lush green season")
	city.tick = 3
	renderer.sync_season(city)
	_assert(renderer.get_season_index() == 0, "April maps to spring")
	city.tick = 9
	renderer.sync_season(city)
	_assert(renderer.get_season_index() == 2, "October maps to autumn")
	city.tick = 12
	renderer.sync_season(city)
	_assert(renderer.get_season_index() == 3, "January (year 2) maps to winter")
	renderer.free()

	if _failed:
		quit(1)
		return
	print("ALL LIVING CITY & AUDIO TESTS PASSED")
	quit(0)
