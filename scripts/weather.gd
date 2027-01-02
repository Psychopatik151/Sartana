class_name Weather
extends Node3D
## Погода: летом иногда налетает гроза. Сначала тучи, потом ливень с молниями, дороги мокнут и скользят.
## Когда начнётся и кончится гроза, считается по часам DayCycle, поэтому ночёвка или загрузка игры её не сбивают.
## Найти из любого места: get_tree().get_first_node_in_group(&"weather").

@export var day: DayCycle
@export var drops := 1600  # капель вокруг камеры в самый ливень
@export var first_storm := Vector2(3.0, 6.0)  # через сколько игровых часов после начала игры первая гроза
@export var pause := Vector2(10.0, 26.0)  # сколько игровых часов ясно между грозами
@export var length := Vector2(1.5, 3.0)  # сколько игровых часов льёт
@export var lightning := Vector2(5.0, 16.0)  # секунд между молниями в разгар грозы
@export var drying := 150.0  # с, за сколько высыхает дорога
@export_range(0.0, 2.0) var volume := 1.0
@export var test_key := true  # F4 начинает и заканчивает грозу, в собранной игре не работает

const CLOUDS_COME := 25.0  # игровых минут собираются тучи
const CLOUDS_GO := 35.0
const RAIN_COMES := 6.0
const RAIN_GOES := 10.0
const WETTING := 25.0  # с, за сколько дорога становится мокрой
const WIND := Vector2(2.2, 1.1)  # м/с, куда сносит капли
const SOUND_SPEED := 340.0
const ROADS := "res://assets/materials/"
## Материалы, которые темнеют и блестят в дождь. Сами файлы не меняются, только картинка в игре.
const WET_MATERIALS: Array[String] = ["asphalt_street", "asphalt", "asphalt_worn", "asphalt_walk", "asphalt_patch",
		"asphalt_dark", "asphalt_broken", "asphalt_crumb", "paving", "soil"]
const WET_CODE := """
	ALBEDO *= mix(1.0, 0.58, wetness);
	ROUGHNESS = mix(ROUGHNESS, 0.3, wetness * 0.85);
	SPECULAR = mix(SPECULAR, 0.5, wetness);
	NORMAL_MAP_DEPTH *= mix(1.0, 0.45, wetness);
}
"""

var rain := 0.0  # 0 сухо, 1 ливень
var clouds := 0.0  # 0 ясно, 1 всё затянуто
var wetness := 0.0  # 0 сухая дорога, 1 мокрая. Читают машины и велосипеды

var _starts := 0.0  # игровые минуты, как у DayCycle.total_minutes()
var _ends := 0.0
var _flash := 0.0
var _flash_time := INF
var _next_flash := 8.0
var _shown_wet := -1.0
var _roof := 0.0  # 1 когда камера под крышей или в салоне
var _roof_wait := 0.0
var _wet_roads: Array[ShaderMaterial] = []
var _plain_roads: Array[Dictionary] = []
var _thunder: Array[AudioStream] = [preload("res://assets/audio/weather/thunder_1.ogg"),
		preload("res://assets/audio/weather/thunder_2.ogg"), preload("res://assets/audio/weather/thunder_3.ogg")]

@onready var _drops: MultiMeshInstance3D = $Drops
@onready var _drop_material: ShaderMaterial = _drops.material_override
@onready var _bolt: MeshInstance3D = $Bolt
@onready var _sound: AudioStreamPlayer = $Rain


func _enter_tree() -> void:
	add_to_group(&"weather")
	add_to_group(&"saved")


func _ready() -> void:
	_plan(first_storm)
	_make_drops()
	_prepare_roads()
	_bolt.visible = false
	(_sound.stream as AudioStreamOggVorbis).loop = true


func _exit_tree() -> void:
	_show_wet(0.0)  # материалы общие, после выхода в меню дорога должна быть сухой


## Льёт ли так, что прохожим пора домой.
func is_pouring() -> bool:
	return rain > 0.25


## Сколько игровых часов осталось до дождя, по этому жители угадывают погоду. INF, если он уже идёт или прошёл.
func hours_to_rain() -> float:
	var left := (_starts - day.total_minutes()) / 60.0
	return left if left > 0.0 else INF


## Во сколько раз шины держат хуже, чем на сухом. wet: сцепление этой машины на мокром.
func grip(wet: float) -> float:
	return lerpf(1.0, wet, wetness)


## Начинает грозу сейчас. hours: сколько игровых часов льёт.
func start_storm(hours := 2.0) -> void:
	_starts = day.total_minutes()
	_ends = _starts + hours * 60.0


func stop_storm() -> void:
	_ends = minf(_ends, day.total_minutes())


func save_key() -> String:
	return "weather"


func save_state() -> Dictionary:
	return {"starts": _starts, "ends": _ends, "wetness": wetness}


func load_state(state: Dictionary) -> void:
	_starts = float(state.get("starts", _starts))
	_ends = float(state.get("ends", _ends))
	wetness = float(state.get("wetness", wetness))
	(func() -> void:  # часы могут загрузиться после погоды
		clouds = _cloudy()
		rain = _rainy()).call_deferred()


func _plan(after: Vector2) -> void:
	_starts = day.total_minutes() + randf_range(after.x, after.y) * 60.0
	_ends = _starts + randf_range(length.x, length.y) * 60.0


func _cloudy() -> float:
	var now := day.total_minutes()
	return smoothstep(_starts - CLOUDS_COME, _starts, now) * (1.0 - smoothstep(_ends, _ends + CLOUDS_GO, now))


func _rainy() -> float:
	var now := day.total_minutes()
	return smoothstep(_starts, _starts + RAIN_COMES, now) * (1.0 - smoothstep(_ends, _ends + RAIN_GOES, now))


func _unhandled_input(event: InputEvent) -> void:
	if test_key and OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_F4:
		var now := day.total_minutes()
		if now >= _starts and now < _ends:
			stop_storm()
		else:
			start_storm()


func _process(delta: float) -> void:
	if day.total_minutes() > _ends + CLOUDS_GO:
		_plan(pause)
	# плавно, даже если грозу включили клавишей или время перемотали
	clouds = move_toward(clouds, _cloudy(), delta / 5.0)
	rain = move_toward(rain, minf(_rainy(), clouds), delta / 5.0)
	wetness = move_toward(wetness, 1.0 if rain > 0.1 else 0.0, delta / (WETTING if rain > 0.1 else drying))
	if absf(wetness - _shown_wet) > 0.02 or (wetness != _shown_wet and wetness in [0.0, 1.0]):
		_show_wet(wetness)
	day.overcast = clouds
	_update_lightning(delta)
	_update_rain(delta)


func _update_rain(delta: float) -> void:
	var on := rain > 0.0
	_drops.visible = on
	if on != _sound.playing:
		_sound.playing = on
	if not on:
		return
	_roof_wait -= delta
	var camera := get_viewport().get_camera_3d()
	if _roof_wait <= 0.0 and camera:
		_roof_wait = 0.2
		_roof = 1.0 if _under_roof(camera) else 0.0
		_drops.multimesh.visible_instance_count = int(drops * rain)
		_drop_material.set_shader_parameter(&"gap", lerpf(0.5, 3.0, _roof))
		# капли того же цвета, что небо у горизонта, поэтому ночью не светятся
		var tint := day.sky_horizon_color.lightened(0.16)
		_drop_material.set_shader_parameter(&"tint", Color(tint.r, tint.g, tint.b, 1.0))
	var loud := rain * volume * lerpf(1.0, 0.5, _roof)
	_sound.volume_linear = lerpf(_sound.volume_linear, loud, 1.0 - exp(-3.0 * delta))


## В салоне и под навесом капли у самого лица не летят.
func _under_roof(camera: Camera3D) -> bool:
	if camera.get_parent() is VehicleBody3D:
		return true
	var from := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 12.0, 1)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _update_lightning(delta: float) -> void:
	if rain > 0.5 or (clouds > 0.9 and _next_flash > 0.0):
		_next_flash -= delta * (1.0 if rain > 0.5 else 0.5)
		if _next_flash <= 0.0:
			_next_flash = randf_range(lightning.x, lightning.y)
			_strike()
	if _flash_time > 1.0 and _flash <= 0.0:
		return
	_flash_time += delta
	# две вспышки подряд: короткая и подлиннее
	_flash = maxf(exp(-_flash_time * 22.0), exp(-(_flash_time - 0.13) * 9.0) * 0.8 if _flash_time > 0.13 else 0.0)
	if _flash < 0.01:
		_flash = 0.0
	_bolt.visible = _bolt.visible and _flash > 0.15
	day.flash = _flash


func _strike() -> void:
	_flash_time = 0.0
	_flash = 1.0
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var away := randf_range(350.0, 1700.0)
	var angle := randf() * TAU
	var at := camera.global_position + Vector3(cos(angle) * away, 0.0, sin(angle) * away)
	_draw_bolt(at, camera.global_position)
	var thunder := AudioStreamPlayer.new()
	thunder.stream = _thunder[0] if away < 700.0 else _thunder[randi_range(1, 2)]
	thunder.bus = &"Фон"
	thunder.volume_linear = volume * lerpf(1.6, 0.7, away / 1700.0)
	thunder.pitch_scale = randf_range(0.9, 1.05)
	add_child(thunder)
	thunder.finished.connect(thunder.queue_free)
	get_tree().create_timer(away / SOUND_SPEED, false).timeout.connect(thunder.play)


## Ломаная лента от тучи до земли, повёрнутая к камере.
func _draw_bolt(at: Vector3, eye: Vector3) -> void:
	var side := (at - eye).cross(Vector3.UP).normalized()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var width := eye.distance_to(at) * 0.0022
	var drift := 0.0
	for i in 15:
		var part := i / 14.0
		drift += randf_range(-22.0, 22.0)
		var point := Vector3(0.0, lerpf(420.0, -40.0, part), 0.0) + side * drift
		mesh.surface_add_vertex(point - side * width * (1.0 - part * 0.6))
		mesh.surface_add_vertex(point + side * width * (1.0 - part * 0.6))
	mesh.surface_end()
	_bolt.mesh = mesh
	_bolt.global_position = at
	_bolt.visible = true


## Капли не частицы: одна сетка, положение каждой капли считает шейдер вокруг камеры. Процессор не занят.
func _make_drops() -> void:
	var drop := QuadMesh.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = drop
	many.instance_count = drops
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	_drops.multimesh = many
	_drops.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	_drop_material.set_shader_parameter(&"wind", WIND)
	_drops.visible = false


func _prepare_roads() -> void:
	for title in WET_MATERIALS:
		var path := ROADS + title + ".tres"
		if not ResourceLoader.exists(path):
			continue
		var material: Material = load(path)
		if material is ShaderMaterial:
			_make_wettable(material)
			_wet_roads.append(material)
		elif material is BaseMaterial3D:
			_plain_roads.append({"material": material, "color": material.albedo_color, "rough": material.roughness})


## Добавляет в конец шейдера дороги мокрый блеск. Делается в игре, чтобы не трогать файлы карты.
func _make_wettable(material: ShaderMaterial) -> void:
	var code := material.shader.code
	if "wetness" in code:
		return
	var last := code.rfind("}")
	var head := code.find("void fragment()")
	if head < 0 or code.find("\nvoid ", head + 1) >= 0:
		return  # шейдер устроен иначе, пусть остаётся как был
	var shader := Shader.new()
	shader.code = code.substr(0, head) + "uniform float wetness = 0.0;\n" + code.substr(head, last - head) + WET_CODE
	material.shader = shader


func _show_wet(amount: float) -> void:
	_shown_wet = amount
	for material in _wet_roads:
		material.set_shader_parameter(&"wetness", amount)
	for road in _plain_roads:
		road.material.albedo_color = (road.color as Color) * Color(1, 1, 1).lerp(Color(0.62, 0.62, 0.62), amount)
		road.material.roughness = lerpf(road.rough, 0.45, amount)
