class_name DayCycle
extends Node
## Смена дня и ночи: двигает солнце, ночью вместо него светит луна, меняет небо, туман и рассеянный свет.
## Светит всегда один источник, поэтому ночь не дороже дня. Время видно в hour, например 21.5 это 21:30.
## Это единственные часы игры. Найти их из любого места: get_tree().get_first_node_in_group(&"day_cycle").

@export var day_minutes := 24.0  # сколько настоящих минут длятся игровые сутки, 0 останавливает время
@export_range(0.0, 24.0) var hour := 16.0  # с этого часа начинается игра
@export_enum("Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье") var first_weekday := 4  # с этого дня недели начинается игра
@export var sun: DirectionalLight3D
@export var world: WorldEnvironment
@export_group("Ночь")
@export var moon_energy := 0.35
@export var moon_angles := Vector2(-42.0, 150.0)  # наклон и поворот лунного света, градусы
@export var night_ambient := 0.55  # рассеянный свет, больше число, светлее ночь

const WEEKDAYS: Array[String] = ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]
const SUN_TILT := 22.0  # склонение солнца в конце июля, градусы
const LATITUDE := 47.17
const NOON := 13.0  # летнее время
const LOWEST := 15.0  # ниже этого угла свет не опускается: длинные тени на закате вдвое дороже
const LOW_SHADOWS := 0.4  # доля дальности теней при самом низком солнце
const SKY_STEP := 0.5  # с, как часто перекрашивается небо: это дороже, чем повернуть солнце

const SUN_COLOR := Color(1.0, 0.96, 0.88)
const LOW_SUN_COLOR := Color(1.0, 0.62, 0.36)
const MOON_COLOR := Color(0.62, 0.74, 1.0)
const DAY_TOP := Color(0.29, 0.5, 0.78)
const DAY_HORIZON := Color(0.74, 0.81, 0.87)
const DAY_GROUND := Color(0.45, 0.45, 0.38)
const DUSK_TOP := Color(0.2, 0.27, 0.48)
const DUSK_HORIZON := Color(0.9, 0.56, 0.38)
const NIGHT_TOP := Color(0.015, 0.025, 0.065)
const NIGHT_HORIZON := Color(0.06, 0.085, 0.15)
const NIGHT_GROUND := Color(0.03, 0.035, 0.05)
const NIGHT_LIGHT := Color(0.3, 0.4, 0.62)

var days := 0  # сколько полуночей прошло с начала игры

var _sky_left := 0.0

@onready var _environment: Environment = world.environment
@onready var _sky: ProceduralSkyMaterial = world.environment.sky.sky_material
@onready var _shadow_distance := sun.directional_shadow_max_distance
@onready var _day_ambient := _environment.ambient_light_energy


func _enter_tree() -> void:
	add_to_group(&"day_cycle")


func _ready() -> void:
	_update_light()
	_update_sky()


func _process(delta: float) -> void:
	if day_minutes <= 0.0:
		return
	hour += delta * 24.0 / (day_minutes * 60.0)
	while hour >= 24.0:
		hour -= 24.0
		days += 1
	_update_light()
	_sky_left -= delta
	if _sky_left <= 0.0:
		_sky_left = SKY_STEP
		_update_sky()


## Часы для экрана, например 07:05.
func clock() -> String:
	return "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]


## День недели: 0 понедельник, 6 воскресенье.
func weekday() -> int:
	return posmod(first_weekday + days, 7)


func weekday_name() -> String:
	return WEEKDAYS[weekday()]


## Сколько игровых минут прошло с полуночи первого дня. По разнице двух значений видно, как давно что-то было.
func total_minutes() -> float:
	return (days * 24.0 + hour) * 60.0


## Переводит часы вперёд на столько часов. Полночь и день недели учтёт _process.
func skip(hours: float) -> void:
	hour += maxf(hours, 0.0)


## Идёт ли сейчас время от часа from до часа to. Промежуток может переходить через полночь.
func is_between(from: float, to: float) -> bool:
	return hour >= from and hour < to if from <= to else hour >= from or hour < to


## Куда смотреть на солнце: высота над горизонтом и поворот от юга к западу, радианы.
func _sun_place() -> Vector2:
	var turn := deg_to_rad((hour - NOON) * 15.0)
	var tilt := deg_to_rad(SUN_TILT)
	var place := deg_to_rad(LATITUDE)
	var height := asin(sin(place) * sin(tilt) + cos(place) * cos(tilt) * cos(turn))
	return Vector2(height, atan2(sin(turn), cos(turn) * sin(place) - tan(tilt) * cos(place)))


func _update_light() -> void:
	var at := _sun_place()
	var height := rad_to_deg(at.x)
	if height > -1.0:
		sun.light_energy = smoothstep(-1.0, 12.0, height)
		sun.light_color = LOW_SUN_COLOR.lerp(SUN_COLOR, smoothstep(2.0, 25.0, height))
		# без поворота свет идёт на север, то есть солнце на юге
		sun.rotation = Vector3(-maxf(at.x, deg_to_rad(LOWEST)), -at.y, 0.0)
	else:
		sun.light_energy = moon_energy * smoothstep(-1.0, -8.0, height)
		sun.light_color = MOON_COLOR
		height = -moon_angles.x
		sun.rotation_degrees = Vector3(moon_angles.x, moon_angles.y, 0.0)
	sun.directional_shadow_max_distance = _shadow_distance * lerpf(LOW_SHADOWS, 1.0, smoothstep(LOWEST, 42.0, height))


func _update_sky() -> void:
	var height := rad_to_deg(_sun_place().x)
	var day := smoothstep(-2.0, 14.0, height)
	var night := smoothstep(0.0, -10.0, height)
	var horizon := _mix(DAY_HORIZON, DUSK_HORIZON, NIGHT_HORIZON, day, night)
	_sky.sky_top_color = _mix(DAY_TOP, DUSK_TOP, NIGHT_TOP, day, night)
	_sky.sky_horizon_color = horizon
	_sky.ground_horizon_color = horizon
	_sky.ground_bottom_color = _mix(DAY_GROUND, DAY_GROUND * 0.6, NIGHT_GROUND, day, night)
	_environment.fog_light_color = horizon
	_environment.ambient_light_color = NIGHT_LIGHT
	# тёмное небо почти не светит, поэтому ночью рассеянный свет задаёт цвет, а не небо
	_environment.ambient_light_sky_contribution = 1.0 - night
	_environment.ambient_light_energy = lerpf(_day_ambient, night_ambient, night)


func _mix(by_day: Color, by_dusk: Color, by_night: Color, day: float, night: float) -> Color:
	return by_dusk.lerp(by_day, day).lerp(by_night, night)
