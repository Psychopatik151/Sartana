class_name TuningCatalog
extends RefCounted
## Всё, что продаёт Михалыч. Цены, названия и числа меняются только здесь.
##
## Раздел, в нём узлы машины (slots), в каждом варианты. Первый вариант всегда родной и бесплатный.
## Что умеет вариант:
##   mul: во сколько раз меняет характеристики из CarSpecs; set: просто ставит число
##   parts: какие детали показать, имена узлов в assets/models/tuning/parts_*.glb
##   color и look: краска или материал, wheel: диски из wheels.glb, steering: руль
##   drop: на сколько метров опустить кузов, stiff: жёсткость пружин, loud: громкость выхлопа
## camera: откуда смотреть в меню, виды описаны в tuning_menu.gd.

const GROUPS: Array[Dictionary] = [
	{"title": "Кузов и покраска", "slots": [
		{"id": "paint", "title": "Цвет", "camera": "front", "options": [
			{"id": "stock", "title": "Родной цвет"},
			{"id": "white", "title": "Белый", "price": 150, "color": Color(0.94, 0.94, 0.92)},
			{"id": "black", "title": "Чёрный", "price": 200, "color": Color(0.11, 0.11, 0.12)},
			{"id": "graphite", "title": "Мокрый асфальт", "price": 200, "color": Color(0.29, 0.31, 0.35)},
			{"id": "silver", "title": "Снежная королева", "price": 200, "color": Color(0.74, 0.75, 0.77)},
			{"id": "cherry", "title": "Вишня", "price": 180, "color": Color(0.44, 0.09, 0.16)},
			{"id": "red", "title": "Красный", "price": 180, "color": Color(0.79, 0.13, 0.11)},
			{"id": "orange", "title": "Апельсин", "price": 180, "color": Color(0.95, 0.53, 0.15)},
			{"id": "yellow", "title": "Жёлтый, как у такси", "price": 180, "color": Color(0.95, 0.79, 0.15)},
			{"id": "green", "title": "Зелёный «Сад»", "price": 180, "color": Color(0.13, 0.41, 0.25)},
			{"id": "lime", "title": "Кислотный", "price": 250, "color": Color(0.63, 0.88, 0.19)},
			{"id": "sea", "title": "Азовское море", "price": 200, "color": Color(0.1, 0.58, 0.63)},
			{"id": "blue", "title": "Синий", "price": 180, "color": Color(0.11, 0.27, 0.65)},
			{"id": "violet", "title": "Баклажан", "price": 220, "color": Color(0.33, 0.11, 0.45)},
			{"id": "beige", "title": "Бежевый, дедушкин", "price": 120, "color": Color(0.81, 0.74, 0.6)},
		]},
		{"id": "finish", "title": "Покрытие", "camera": "front", "options": [
			{"id": "stock", "title": "Обычный лак"},
			{"id": "metallic", "title": "Металлик", "price": 250, "look": {"metallic": 0.7, "roughness": 0.3, "clearcoat": 1.0}},
			{"id": "gloss", "title": "Полировка до зеркала", "price": 200, "look": {"metallic": 0.3, "roughness": 0.08, "clearcoat": 1.0}},
			{"id": "matte", "title": "Матовая плёнка", "price": 350, "look": {"metallic": 0.0, "roughness": 0.85, "clearcoat": 0.0}},
		]},
		{"id": "tint", "title": "Тонировка", "camera": "side", "options": [
			{"id": "stock", "title": "Без тонировки"},
			{"id": "light", "title": "Лёгкая", "price": 60, "color": Color(0.05, 0.06, 0.06, 0.5)},
			{"id": "dark", "title": "Тёмная", "price": 90, "color": Color(0.02, 0.022, 0.025, 0.78)},
			{"id": "full", "title": "В ноль", "price": 120, "color": Color(0.006, 0.006, 0.008, 0.95)},
		]},
		{"id": "front", "title": "Передняя губа", "camera": "nose", "options": [
			{"id": "stock", "title": "Без губы"},
			{"id": "lip", "title": "Чёрная губа", "price": 130, "parts": ["FrontLip"], "mul": {"front_grip": 1.01}},
		]},
		{"id": "skirts", "title": "Пороги и юбка", "camera": "side", "options": [
			{"id": "stock", "title": "Родные пороги"},
			{"id": "sides", "title": "Накладки на пороги", "price": 160, "parts": ["SideSkirts"]},
			{"id": "full", "title": "Пороги и задняя юбка", "price": 280, "parts": ["SideSkirts", "RearLip"]},
		]},
		{"id": "spoiler", "title": "Спойлер", "camera": "tail", "options": [
			{"id": "stock", "title": "Без спойлера"},
			{"id": "lip", "title": "Полоска на багажник", "price": 90, "parts": ["SpoilerLip"], "mul": {"rear_grip": 1.01}},
			{"id": "duck", "title": "Утиный хвост", "price": 170, "parts": ["SpoilerDuck"], "mul": {"rear_grip": 1.02}},
			{"id": "wing", "title": "Антикрыло, чтоб сушить бельё", "price": 300, "parts": ["SpoilerWing"], "mul": {"rear_grip": 1.04}},
		]},
		{"id": "lights", "title": "Фары", "camera": "nose", "options": [
			{"id": "stock", "title": "Родные"},
			{"id": "lashes", "title": "Реснички", "price": 50, "parts": ["Lashes"]},
			{"id": "fog", "title": "Противотуманки", "price": 120, "parts": ["FogLights"]},
			{"id": "both", "title": "Реснички и противотуманки", "price": 160, "parts": ["Lashes", "FogLights"]},
		]},
		{"id": "rack", "title": "Багажник на крышу", "camera": "high", "options": [
			{"id": "stock", "title": "Чистая крыша"},
			{"id": "rack", "title": "Дачный багажник", "price": 100, "parts": ["RoofRack"]},
		]},
		{"id": "neon", "title": "Неон под днищем", "camera": "low", "options": [
			{"id": "stock", "title": "Без неона"},
			{"id": "blue", "title": "Синий", "price": 250, "color": Color(0.1, 0.3, 1.0)},
			{"id": "green", "title": "Зелёный", "price": 250, "color": Color(0.1, 1.0, 0.25)},
			{"id": "violet", "title": "Фиолетовый", "price": 250, "color": Color(0.6, 0.12, 1.0)},
			{"id": "red", "title": "Красный", "price": 250, "color": Color(1.0, 0.08, 0.05)},
		]},
	]},
	{"title": "Колёса", "slots": [
		{"id": "wheels", "title": "Диски", "camera": "wheel", "options": [
			{"id": "stock", "title": "Родная штамповка"},
			{"id": "wide", "title": "Широкая штамповка", "price": 180, "wheel": "WheelSteelWide"},
			{"id": "star", "title": "Литьё «Звезда»", "price": 320, "wheel": "WheelStar"},
			{"id": "mesh", "title": "Литьё «Сетка»", "price": 400, "wheel": "WheelMesh"},
			{"id": "deep", "title": "С глубокой полкой", "price": 450, "wheel": "WheelDeep"},
		]},
		{"id": "rims", "title": "Цвет дисков", "camera": "wheel", "options": [
			{"id": "stock", "title": "Серебро"},
			{"id": "black", "title": "Чёрные", "price": 60, "color": Color(0.13, 0.13, 0.14)},
			{"id": "white", "title": "Белые", "price": 60, "color": Color(0.93, 0.93, 0.92)},
			{"id": "gold", "title": "Золотые", "price": 90, "color": Color(0.88, 0.71, 0.38)},
			{"id": "red", "title": "Красные", "price": 60, "color": Color(0.77, 0.15, 0.15)},
		]},
		{"id": "tires", "title": "Резина", "camera": "wheel", "options": [
			{"id": "stock", "title": "Дедовская, ещё живая"},
			{"id": "summer", "title": "Свежая летняя", "price": 200, "mul": {"front_grip": 1.08, "rear_grip": 1.08, "braking": 1.05, "wet_grip": 1.15}},
			{"id": "sport", "title": "Полуслики", "price": 480, "mul": {"front_grip": 1.17, "rear_grip": 1.17, "braking": 1.12, "wet_grip": 0.88}},
			{"id": "drift", "title": "Лысая, для заноса", "price": 120, "mul": {"rear_grip": 0.93, "drift_grip": 0.88, "drift_recovery": 1.25, "wet_grip": 0.85}},
		]},
	]},
	{"title": "Двигатель и ходовая", "slots": [
		{"id": "engine", "title": "Двигатель", "camera": "front", "options": [
			{"id": "stock", "title": "Родной, с завода"},
			{"id": "carb", "title": "Капремонт и карбюратор", "price": 300, "mul": {"power": 1.18, "drive_force": 1.08, "max_speed": 1.05}},
			{"id": "cam", "title": "Злой распредвал", "price": 650, "mul": {"power": 1.42, "drive_force": 1.16, "max_speed": 1.11, "shift_rpm": 1.08}},
			{"id": "valves", "title": "16 клапанов", "price": 1200, "mul": {"power": 1.8, "drive_force": 1.3, "max_speed": 1.2, "shift_rpm": 1.13}},
			{"id": "turbo", "title": "16 клапанов и турбина", "price": 2200, "mul": {"power": 2.5, "drive_force": 1.5, "max_speed": 1.34, "shift_rpm": 1.17}},
		]},
		{"id": "gearbox", "title": "Коробка передач", "camera": "side", "options": [
			{"id": "stock", "title": "Родная"},
			{"id": "five", "title": "Пятиступка", "price": 350, "mul": {"max_speed": 1.05}, "set": {"gears": [3.67, 2.1, 1.36, 1.0, 0.82]}},
			{"id": "short", "title": "Спортивный ряд", "price": 600, "mul": {"drive_force": 1.15, "power": 1.04}, "set": {"gears": [2.92, 2.05, 1.56, 1.24, 1.0]}},
		]},
		{"id": "exhaust", "title": "Выхлоп", "camera": "tail", "options": [
			{"id": "stock", "title": "Родной глушитель"},
			{"id": "sport", "title": "Прямоток", "price": 150, "parts": ["ExhaustSport"], "mul": {"power": 1.04}, "loud": 1.3},
			{"id": "twin", "title": "Двойной прямоток", "price": 240, "parts": ["ExhaustTwin"], "mul": {"power": 1.06}, "loud": 1.5},
		]},
		{"id": "brakes", "title": "Тормоза", "camera": "wheel", "options": [
			{"id": "stock", "title": "Родные"},
			{"id": "pads", "title": "Новые колодки", "price": 120, "mul": {"braking": 1.12}},
			{"id": "vented", "title": "Вентилируемые диски", "price": 350, "mul": {"braking": 1.26}},
			{"id": "sport", "title": "Спортивные, на все колёса", "price": 700, "mul": {"braking": 1.42}},
		]},
		{"id": "suspension", "title": "Подвеска", "camera": "side", "options": [
			{"id": "stock", "title": "Родная, мягкая"},
			{"id": "low", "title": "Пружины минус полтора витка", "price": 150, "drop": 0.035, "stiff": 1.3, "mul": {"body_roll": 0.8, "front_grip": 1.02, "rear_grip": 1.02}},
			{"id": "sport", "title": "Спортивная", "price": 420, "drop": 0.05, "stiff": 1.7, "mul": {"body_roll": 0.55, "front_grip": 1.06, "rear_grip": 1.06}},
			{"id": "slammed", "title": "В пол", "price": 300, "drop": 0.075, "stiff": 2.2, "mul": {"body_roll": 0.5, "front_grip": 1.03, "rear_grip": 1.03}},
			{"id": "high", "title": "Проставки, для грунтовки", "price": 130, "drop": -0.05, "mul": {"body_roll": 1.15}},
		]},
		{"id": "diff", "title": "Редуктор", "camera": "tail", "options": [
			{"id": "stock", "title": "Родной"},
			{"id": "lsd", "title": "Самоблок", "price": 400, "mul": {"drive_force": 1.05, "drift_angle": 1.1, "drift_hold": 1.05}},
			{"id": "welded", "title": "Заваренный, для дрифта", "price": 180, "mul": {"drift_angle": 1.22, "drift_grip": 0.94, "drift_hold": 1.1}},
		]},
	]},
	{"title": "Салон", "slots": [
		{"id": "seats", "title": "Сиденья", "camera": "seats", "options": [
			{"id": "stock", "title": "Родная обивка"},
			{"id": "black", "title": "Чёрный кожзам", "price": 120, "color": Color(0.15, 0.15, 0.16)},
			{"id": "red", "title": "Красный кожзам", "price": 140, "color": Color(0.63, 0.11, 0.13)},
			{"id": "cream", "title": "Кремовая кожа", "price": 220, "color": Color(0.8, 0.72, 0.6)},
			{"id": "bucket", "title": "Спортивные ковши", "price": 450, "parts": ["BucketSeats"], "color": Color(0.15, 0.15, 0.16), "mul": {"mass": 0.97}},
		]},
		{"id": "trim", "title": "Обшивка дверей", "camera": "doors", "options": [
			{"id": "stock", "title": "Родная"},
			{"id": "black", "title": "Чёрная", "price": 80, "color": Color(0.15, 0.15, 0.16)},
			{"id": "red", "title": "Красная", "price": 90, "color": Color(0.61, 0.11, 0.13)},
			{"id": "cream", "title": "Кремовая", "price": 90, "color": Color(0.8, 0.72, 0.6)},
		]},
		{"id": "ceiling", "title": "Потолок", "camera": "dash", "options": [
			{"id": "stock", "title": "Родной"},
			{"id": "black", "title": "Чёрный", "price": 70, "color": Color(0.17, 0.17, 0.18)},
			{"id": "red", "title": "Бордовый бархат", "price": 110, "color": Color(0.48, 0.1, 0.17)},
		]},
		{"id": "steering", "title": "Руль", "camera": "dash", "options": [
			{"id": "stock", "title": "Родной"},
			{"id": "sport", "title": "Маленький спортивный", "price": 140, "steering": "WheelSport", "rim": 0.166, "mul": {"steer_rate": 1.15}},
			{"id": "wood", "title": "Деревянный", "price": 190, "steering": "WheelWood", "rim": 0.19, "mul": {"steer_rate": 1.05}},
		]},
		{"id": "gauges", "title": "Подсветка приборов", "camera": "dash", "options": [
			{"id": "stock", "title": "Родная"},
			{"id": "blue", "title": "Синяя", "price": 50, "color": Color(0.12, 0.4, 1.0)},
			{"id": "green", "title": "Зелёная", "price": 50, "color": Color(0.15, 1.0, 0.3)},
			{"id": "red", "title": "Красная", "price": 50, "color": Color(1.0, 0.1, 0.06)},
		]},
		{"id": "knob", "title": "Ручка передач", "camera": "knob", "options": [
			{"id": "stock", "title": "Родная"},
			{"id": "rose", "title": "С розочкой", "price": 40, "parts": ["RoseKnob"]},
		]},
		{"id": "mirror", "title": "На зеркало", "camera": "mirror", "options": [
			{"id": "stock", "title": "Ничего"},
			{"id": "tree", "title": "Ёлочка", "price": 15, "parts": ["AirTree"]},
			{"id": "dice", "title": "Кубики", "price": 35, "parts": ["Dice"]},
			{"id": "both", "title": "Ёлочка и кубики", "price": 45, "parts": ["AirTree", "Dice"]},
		]},
		{"id": "icons", "title": "На панель", "camera": "mirror", "options": [
			{"id": "stock", "title": "Ничего"},
			{"id": "icons", "title": "Три иконки", "price": 25, "parts": ["Icons"]},
		]},
	]},
]


static func slot(id: String) -> Dictionary:
	for group in GROUPS:
		for found: Dictionary in group.slots:
			if found.id == id:
				return found
	return {}


## Вариант узла. Незнакомый (например, из старого сохранения) считается родным.
static func option(slot_id: String, option_id: String) -> Dictionary:
	var found := slot(slot_id)
	if found.is_empty():
		return {}
	for choice: Dictionary in found.options:
		if choice.id == option_id:
			return choice
	return found.options[0]
