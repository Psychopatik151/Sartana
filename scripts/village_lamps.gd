class_name VillageLamps
extends Node3D
## Редкие фонари на перекрёстках посёлка, подальше от школы. Горят, когда темно, вместе с уличными у школы.
## Фонарь можно двигать и удалять прямо в сцене world/village_lamps.tscn, высоту игра находит сама.
## Лампы без теней и гаснут вдали, поэтому сразу светят одна или две.

@export var terrain: Terrain3D
@export var power := 9.0
@export var light_color := Color(1.0, 0.73, 0.24)

const BULB := Vector3(0.0, 7.547, 1.77)  # где плафон у модели pole_lamp

var _bulb := StandardMaterial3D.new()
var _lights: Array[SpotLight3D] = []
var _level := -1.0
var _wait := 0.0
var _clock: DayCycle


func _ready() -> void:
	_clock = get_tree().get_first_node_in_group(&"day_cycle")
	_bulb.albedo_color = Color(0.82, 0.83, 0.8)
	_bulb.emission_enabled = true
	_bulb.emission = light_color
	var lens := BoxMesh.new()
	lens.size = Vector3(0.18, 0.073, 0.43)
	lens.material = _bulb
	for pole: Node3D in get_children():
		var ground := terrain.data.get_height(pole.global_position)
		if not is_nan(ground):
			pole.global_position.y = ground
		var glass := MeshInstance3D.new()
		glass.mesh = lens
		glass.position = BULB
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pole.add_child(glass)
		_lights.append(_lamp(pole))
	_update()


func _lamp(pole: Node3D) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.position = BULB + Vector3.DOWN * 0.07
	light.rotation.x = -1.16  # вниз и немного вперёд, на дорогу
	light.rotation.y = PI
	light.light_color = light_color
	light.spot_range = 22.0
	light.spot_angle = 64.0
	light.spot_attenuation = 0.75
	light.spot_angle_attenuation = 0.65
	light.distance_fade_enabled = true
	light.distance_fade_begin = 75.0
	light.distance_fade_length = 36.0
	pole.add_child(light)
	return light


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.25
		_update()


func _update() -> void:
	var level := _clock.darkness()
	if is_equal_approx(level, _level):
		return
	_level = level
	_bulb.emission_energy_multiplier = 4.5 * level
	for light in _lights:
		light.visible = level > 0.0
		light.light_energy = power * level
