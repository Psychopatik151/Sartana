class_name DayCycle
extends Node
## Смена дня и ночи: двигает солнце, ночью вместо него светит луна, меняет небо, туман и рассеянный свет.
## Светит всегда один источник, поэтому ночь не дороже дня. Время видно в hour, например 21.5 это 21:30.
## Это единственные часы игры. Найти их из любого места: get_tree().get_first_node_in_group(&"day_cycle").

@export var day_minutes := 48.0  # сколько настоящих минут длятся игровые сутки, как в GTA 5; 0 останавливает время
@export_range(0.0, 24.0) var hour := 16.0  # с этого часа начинается игра
@export_enum("Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье") var first_weekday := 4  # с этого дня недели начинается игра
@export var sun: DirectionalLight3D
@export var world: WorldEnvironment
@export_group("Ночь")
@export var moon_energy := 0.38
@export var moon_angles := Vector2(-42.0, 150.0)  # наклон и поворот лунного света, градусы
@export var night_ambient := 0.85  # рассеянный свет, больше число, светлее ночь

const WEEKDAYS: Array[String] = ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]
const SUN_TILT := 22.0  # склонение солнца в конце июля, градусы
const LATITUDE := 47.17
const NOON := 13.0  # летнее время
const LOWEST := 15.0  # ниже этого угла свет не опускается: длинные тени на закате вдвое дороже
const LOW_SHADOWS := 0.4  # доля дальности теней при самом низком солнце
const SKY_STEP := 0.5  # с, как часто перекрашивается небо: это дороже, чем повернуть солнце

const SUN_ENERGY := 1.75  # солнце в полдень
const SUN_COLOR := Color(1.0, 0.93, 0.8)
const LOW_SUN_COLOR := Color(1.0, 0.6, 0.34)
const MOON_COLOR := Color(0.72, 0.81, 1.0)
const DAY_TOP := Color(0.2, 0.42, 0.7)
const DAY_HORIZON := Color(0.85, 0.82, 0.765)  # пыльная южная дымка
const DAY_GROUND := Color(0.45, 0.45, 0.38)
const DUSK_TOP := Color(0.2, 0.27, 0.48)
const DUSK_HORIZON := Color(0.98, 0.67, 0.43)
const NIGHT_TOP := Color(0.015, 0.025, 0.065)
const NIGHT_HORIZON := Color(0.06, 0.085, 0.15)
const NIGHT_GROUND := Color(0.03, 0.035, 0.05)
const DAY_SHADE := Color(0.52, 0.64, 0.84)  # голубой свет неба в тенях
const NIGHT_LIGHT := Color(0.37, 0.43, 0.56)
const DAY_GLARE := 1.6  # насколько ярче светит дневное небо, чтобы облака были белыми, а не серыми
const DAY_HAZE := 0.0011  # густота дымки днём: 100 м скрывают десятую часть цвета
const NIGHT_HAZE := 0.0004
const NIGHT_SHADOWS := 0.6  # доля дальности теней под луной, дальше их не видно

const STORM_TOP := Color(0.2, 0.225, 0.26)  # небо, затянутое тучами, днём
const STORM_HORIZON := Color(0.42, 0.45, 0.48)
const STORM_HAZE := 0.0042  # дождь скрывает даль
const STORM_SUN := 0.12  # сколько солнца проходит сквозь тучи
const FLASH_COLOR := Color(0.8, 0.87, 1.0)

var days := 0  # сколько полуночей прошло с начала игры
var overcast := 0.0  # 0 ясно, 1 грозовые тучи. Ставит weather.gd
var flash := 0.0  # вспышка молнии, 1 самая яркая. Ставит weather.gd

var sky_top_color := DAY_TOP
var sky_horizon_color := DAY_HORIZON
var _sky_left := 0.0

@onready var _environment: Environment = world.environment
@onready var _sky := ShaderMaterial.new()
@onready var shadow_distance := sun.directional_shadow_max_distance  # на слабом компьютере уменьшает graphics_quality.gd
@onready var _day_ambient := _environment.ambient_light_energy


func _enter_tree() -> void:
	add_to_group(&"day_cycle")


func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = .014
	noise.fractal_octaves = 6
	var clouds := NoiseTexture2D.new()
	clouds.seamless = true
	clouds.noise = noise
	var shader := Shader.new()
	shader.code = """
shader_type sky;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 ground : source_color;
uniform vec3 ivory : source_color;
uniform float wind;
uniform float glare = 1.0;
uniform float storm = 0.0;
void sky() {
	vec3 d = EYEDIR;
	vec3 sky_color = mix(horizon, zenith, pow(max(d.y,0.0),.48));
	if (d.y > .012) {
		vec2 p = d.xz * .19 / (d.y+.12) + vec2(wind,wind*.38);
		float billow = texture(clouds,p).r;
		float detail = texture(clouds,p*3.5).r;
		float field = billow*.82 + detail*.18;
		float cover = smoothstep(mix(.49,.2,storm),mix(.65,.42,storm),field) * smoothstep(.015,.22,d.y);
		float shade = smoothstep(.42,.66,texture(clouds,p+vec2(.01,.014)).r);
		vec3 puff = mix(ivory, mix(ivory,zenith,.45),shade);
		sky_color = mix(sky_color,puff,cover*.94);
		if (LIGHT0_ENABLED) {
			float alignment = max(dot(d,LIGHT0_DIRECTION),0.0);
			sky_color += LIGHT0_COLOR * LIGHT0_ENERGY * (.25*pow(alignment,24.0)+1.8*smoothstep(.99992,.99998,alignment))*(1.0-cover*.9);
		}
	}
	COLOR = mix(sky_color,ground,smoothstep(.0,.48,-d.y)) * glare;
}
"""
	_sky.shader = shader
	_sky.set_shader_parameter("clouds",clouds)
	_environment.sky.sky_material = _sky
	_update_light()
	_update_sky()


func _process(delta: float) -> void:
	if day_minutes > 0.0:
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


## Сколько игровых часов проходит за столько настоящих секунд. Нужно тому, кто в пути: шагает он в настоящем времени.
func hours_in(seconds: float) -> float:
	return seconds * 24.0 / (day_minutes * 60.0) if day_minutes > 0.0 else seconds / 120.0


## Насколько темно: 0 день, 1 ночь. По нему горят фонари за школой и фары.
func darkness() -> float:
	return smoothstep(20.5, 21.0, hour) if hour > 12.0 else 1.0 - smoothstep(5.5, 6.0, hour)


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
	var reach := 1.0
	if height > -1.0:
		sun.light_energy = SUN_ENERGY * smoothstep(-1.0, 12.0, height)
		sun.light_color = LOW_SUN_COLOR.lerp(SUN_COLOR, smoothstep(2.0, 37.0, height))
		# без поворота свет идёт на север, то есть солнце на юге
		sun.rotation = Vector3(-maxf(at.x, deg_to_rad(LOWEST)), -at.y, 0.0)
	else:
		sun.light_energy = moon_energy * smoothstep(-1.0, -8.0, height)
		sun.light_color = MOON_COLOR
		height = -moon_angles.x
		reach = NIGHT_SHADOWS
		sun.rotation_degrees = Vector3(moon_angles.x, moon_angles.y, 0.0)
	sun.light_energy *= lerpf(1.0, STORM_SUN, overcast)
	if flash > 0.0:  # молния светит вместо солнца, отдельной лампы для неё нет
		sun.light_color = sun.light_color.lerp(FLASH_COLOR, flash)
		sun.light_energy += flash * 1.6
	sun.directional_shadow_max_distance = shadow_distance * reach * lerpf(LOW_SHADOWS, 1.0, smoothstep(LOWEST, 42.0, height))


func _update_sky() -> void:
	var height := rad_to_deg(_sun_place().x)
	var day := smoothstep(-2.0, 14.0, height)
	var night := smoothstep(0.0, -10.0, height)
	var horizon := _mix(DAY_HORIZON, DUSK_HORIZON, NIGHT_HORIZON, day, night)
	# тучи днём серые, ночью почти чёрные
	var gloom := lerpf(1.0, 0.13, night) * lerpf(0.6, 1.0, maxf(day, night))
	horizon = horizon.lerp(STORM_HORIZON * gloom, overcast)
	sky_top_color = _mix(DAY_TOP,DUSK_TOP,NIGHT_TOP,day,night).lerp(STORM_TOP * gloom, overcast)
	sky_horizon_color = horizon
	_sky.set_shader_parameter("zenith",sky_top_color)
	_sky.set_shader_parameter("horizon",horizon)
	_sky.set_shader_parameter("ground",_mix(DAY_GROUND,DAY_GROUND*.6,NIGHT_GROUND,day,night))
	_sky.set_shader_parameter("ivory",_mix(Color("fff7e6"),Color("ffb28e"),Color("1b2339"),day,night).lerp(STORM_HORIZON * gloom * 0.9, overcast))
	_sky.set_shader_parameter("storm",overcast)
	_sky.set_shader_parameter("wind",total_minutes()*.00136)
	_sky.set_shader_parameter("glare",lerpf(lerpf(DAY_GLARE,1.0,night),1.0,overcast))
	_environment.fog_density = lerpf(lerpf(DAY_HAZE, NIGHT_HAZE, night), STORM_HAZE, overcast)
	_environment.fog_light_color = horizon
	# днём половину рассеянного света задаёт голубой цвет, чтобы тени были холодными, а солнце тёплым.
	# тёмное небо почти не светит, поэтому ночью остаётся только цвет
	_environment.ambient_light_color = DAY_SHADE.lerp(NIGHT_LIGHT, night)
	_environment.ambient_light_sky_contribution = 0.5 * (1.0 - night)
	_environment.ambient_light_energy = lerpf(_day_ambient, night_ambient, night) * lerpf(1.0, 0.8, overcast)


func _mix(by_day: Color, by_dusk: Color, by_night: Color, day: float, night: float) -> Color:
	return by_dusk.lerp(by_day, day).lerp(by_night, night)
