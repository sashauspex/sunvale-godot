extends RefCounted

const GRID_WIDTH: int = 24
const GRID_HEIGHT: int = 18
const BASE_TILE: float = 44.0

const TERRAIN := {
	"GRASS": "grass",
	"WATER": "water",
	"FOREST": "forest",
}

const TILE_TYPE := {
	"EMPTY": "empty",
	"ROAD": "road",
	"BRIDGE": "bridge",
	"RESIDENTIAL": "residential",
	"COMMERCIAL": "commercial",
	"INDUSTRIAL": "industrial",
	"PARK": "park",
	"POWER": "power",
	"CLINIC": "clinic",
}

const TOOLS := {
	"INSPECT": "inspect",
	"ROAD": "road",
	"RESIDENTIAL": "residential",
	"COMMERCIAL": "commercial",
	"INDUSTRIAL": "industrial",
	"PARK": "park",
	"POWER": "power",
	"CLINIC": "clinic",
	"BULLDOZE": "bulldoze",
}

const TOOL_ORDER := [
	"inspect",
	"road",
	"residential",
	"commercial",
	"industrial",
	"park",
	"power",
	"clinic",
	"bulldoze",
]

const TOOL_META := {
	"inspect": {
		"id": "inspect",
		"label": "Осмотр",
		"shortcut": "1",
		"cost": 0,
		"description": "Осмотр клетки: доступ к дороге, трафик, счастье, службы.",
	},
	"road": {
		"id": "road",
		"label": "Дорога",
		"shortcut": "2",
		"cost": 15,
		"bridge_cost": 60,
		"upkeep": 1,
		"bridge_upkeep": 3,
		"description": "Соединяет зоны для поездок и роста. Через реку строится мост ($60).",
	},
	"residential": {
		"id": "residential",
		"label": "Жильё",
		"shortcut": "3",
		"cost": 30,
		"description": "Дома жителей. Нужны дорога, работа и электричество для роста выше ур. 1.",
	},
	"commercial": {
		"id": "commercial",
		"label": "Коммерция",
		"shortcut": "4",
		"cost": 40,
		"description": "Магазины и офисы. Рабочие места и сильные налоговые поступления.",
	},
	"industrial": {
		"id": "industrial",
		"label": "Промышленность",
		"shortcut": "5",
		"cost": 45,
		"description": "Мастерские и заводы. Много рабочих мест и налогов, но загрязнение рядом.",
	},
	"park": {
		"id": "park",
		"label": "Парк",
		"shortcut": "6",
		"cost": 35,
		"upkeep": 3,
		"description": "Зелёный сквер: счастье рядом и буфер от промышленного смога.",
	},
	"power": {
		"id": "power",
		"label": "Ветряк",
		"shortcut": "7",
		"cost": 220,
		"upkeep": 14,
		"radius": 5,
		"capacity": 240,
		"description": "Ветрогенератор: электричество в радиусе 5, мощность 240. Без энергии зоны не растут выше ур. 1.",
	},
	"clinic": {
		"id": "clinic",
		"label": "Клиника",
		"shortcut": "8",
		"cost": 260,
		"upkeep": 18,
		"radius": 4,
		"capacity": 300,
		"description": "Клиника: +счастье жилью в радиусе 4, обслуживает до 300 жителей. Нужна дорога рядом.",
	},
	"bulldoze": {
		"id": "bulldoze",
		"label": "Снос",
		"shortcut": "9",
		"cost": 5,
		"description": "Снести здание, дорогу или расчистить лес.",
	},
}

const OVERLAYS := {
	"NONE": "none",
	"TRAFFIC": "traffic",
	"HAPPINESS": "happiness",
	"POLLUTION": "pollution",
	"SERVICES": "services",
	"TRANSIT": "transit",
}

const LEVEL_POPULATION := [2, 12, 28, 52]
const LEVEL_JOBS_C := [1, 8, 20, 40]
const LEVEL_JOBS_I := [2, 12, 26, 48]

const ROAD_CAPACITY: int = 42
const MAX_COMMUTE_STEPS: int = 30
const INITIAL_FUNDS: int = 2500
const DEFAULT_TAX_RATE: int = 9

const MILESTONES := [
	{"id": "hamlet", "title": "Посёлок", "population": 60, "grant": 250},
	{"id": "village", "title": "Деревня", "population": 160, "grant": 450},
	{"id": "town", "title": "Городок", "population": 360, "grant": 800},
	{"id": "city", "title": "Город", "population": 700, "grant": 1400},
	{"id": "metropolis", "title": "Мегаполис", "population": 1200, "grant": 2400},
]
