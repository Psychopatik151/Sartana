class_name FacadeLights
extends Node3D
## Фонарики на стенах: вечером загораются вместе с уличными, утром гаснут.
## Пятна света на стене это прозрачная сетка «Сияние», поэтому десятки фонариков почти ничего не стоят.
## Настоящих ламп мало, они лежат в узле «Лампы» и нужны, чтобы свет падал на землю и людей.

var _bulb: StandardMaterial3D = preload("res://assets/materials/facade_lamp.tres")

@export var brightness := 2.4  # яркость самих фонариков

var _clock: DayCycle
var _level := -1.0
var _wait := 0.0
var _power: Array[float] = []

@onready var _glow: MeshInstance3D = $Сияние
@onready var _lamps: Array[Node] = $Лампы.get_children()


func _ready() -> void:
	_clock = get_tree().get_first_node_in_group(&"day_cycle")
	for lamp: OmniLight3D in _lamps:
		_power.append(lamp.light_energy)
	_apply(0.0)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not _clock:
		return
	_wait = 0.25
	var level := smoothstep(20.5, 21.0, _clock.hour) if _clock.hour > 12.0 else 1.0 - smoothstep(5.5, 6.0, _clock.hour)
	if not is_equal_approx(level, _level):
		_apply(level)


func _apply(level: float) -> void:
	_level = level
	_bulb.emission_energy_multiplier = brightness * level
	_glow.visible = level > 0.0
	_glow.transparency = 1.0 - level
	for i in _lamps.size():
		var lamp: OmniLight3D = _lamps[i]
		lamp.visible = level > 0.0
		lamp.light_energy = _power[i] * level
