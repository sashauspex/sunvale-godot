extends RefCounted

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")

const FOUNDING_GRANT: int = 500

const INTRO_TITLE := "Основание долины Sunvale"
const INTRO_TEXT := (
	"Закатный ветер несёт запах хвои и речной воды. К берегам тихой долины прибывают первые переселенцы — "
	+ "по западной дороге тянется караван, а у реки причалила лодка с припасами.\n\n"
	+ "Штат вручил вам мандат мэра и стартовый грант основания (+$500 к базовой казне, итого $3000 — "
	+ "компенсация отсутствия готового посёлка при сохранении баланса эталона).\n\n"
	+ "Начните историю города с чистого листа: протяните дорогу от внешнего мира к поляне, "
	+ "выделите участки для жилья, поставьте ветряк и откройте первый магазин."
)

const CHAPTER_NAMES := {
	"hamlet": "Глава I: Поселение",
	"village": "Глава II: Деревня",
	"town": "Глава III: Городок",
	"city": "Глава IV: Город",
	"metropolis": "Эпилог: Мегаполис",
}

const FOUNDER_FAMILIES := [
	"Приехала семья Морозовых: пекарь Илья и учительница Анна привезли старую тетрадь рецептов.",
	"Поселилась семья Ковалёвых: плотник Сергей мечтает однажды построить мост через реку.",
	"Прибыла семья Орловых: фельдшер Елена открыла домашнюю аптечку для соседей.",
	"Обосновалась семья Литвиных: садоводы посадили первые цветущие деревья у дома.",
]


static func init_story_state() -> Dictionary:
	return {
		"active": true,
		"intro_seen": false,
		"steps_done": [],
		"families_arrived": 0,
	}


static func get_tutorial_steps(city: Dictionary) -> Array:
	var road_conn: int = 0
	var homes_conn: int = 0
	var power_conn: int = 0
	var shop_conn: int = 0

	for y in range(int(city.height)):
		for x in range(int(city.width)):
			var t: Dictionary = city.grid[y][x]
			if CityState.is_road_like(t) and bool(t.connected):
				road_conn += 1
			elif t.type == Constants.TILE_TYPE.RESIDENTIAL and bool(t.connected):
				homes_conn += 1
			elif t.type == Constants.TILE_TYPE.POWER and bool(t.connected):
				power_conn += 1
			elif t.type == Constants.TILE_TYPE.COMMERCIAL and bool(t.connected):
				shop_conn += 1

	return [
		{
			"id": "road",
			"label": "Дорога от въезда к поляне (%d/4)" % mini(4, road_conn),
			"done": road_conn >= 4,
		},
		{
			"id": "homes",
			"label": "Разметить жильё у дороги (%d/2)" % mini(2, homes_conn),
			"done": homes_conn >= 2,
		},
		{
			"id": "power",
			"label": "Поставить ветряк у дороги (%d/1)" % mini(1, power_conn),
			"done": power_conn >= 1,
		},
		{
			"id": "shop",
			"label": "Открыть магазин у дороги (%d/1)" % mini(1, shop_conn),
			"done": shop_conn >= 1,
		},
	]


static func get_active_step_text(city: Dictionary) -> String:
	var st: Variant = city.get("story", null)
	if st == null or not (st is Dictionary) or not bool((st as Dictionary).get("active", false)):
		return ""
	var steps := get_tutorial_steps(city)
	var done_count: int = 0
	var next_label: String = ""
	for s in steps:
		if bool(s.done):
			done_count += 1
		elif next_label.is_empty():
			next_label = str(s.label)
	if done_count >= steps.size():
		return "Основание завершено! Развивайте главы города."
	return "Глава 0 (%d/%d): %s" % [done_count, steps.size(), next_label]


static func get_chapter_title(milestone_id: String, fallback: String) -> String:
	return str(CHAPTER_NAMES.get(milestone_id, fallback))


static func advance_story_on_tick(city: Dictionary) -> void:
	var st_var: Variant = city.get("story", null)
	if st_var == null or not (st_var is Dictionary):
		return
	var st: Dictionary = st_var
	if not bool(st.get("active", false)):
		return

	var arrived: int = int(st.get("families_arrived", 0))
	if arrived >= FOUNDER_FAMILIES.size():
		return

	# Check if at least one connected residential zone exists
	var has_home := false
	for y in range(int(city.height)):
		for x in range(int(city.width)):
			var t: Dictionary = city.grid[y][x]
			if t.type == Constants.TILE_TYPE.RESIDENTIAL and bool(t.connected):
				has_home = true
				break
		if has_home:
			break

	if has_home:
		var elog: Array = city.get("event_log", [])
		elog.append({
			"tick": int(city.tick),
			"text": FOUNDER_FAMILIES[arrived],
		})
		if elog.size() > 12:
			elog.pop_front()
		city.event_log = elog
		st["families_arrived"] = arrived + 1
		city.story = st
