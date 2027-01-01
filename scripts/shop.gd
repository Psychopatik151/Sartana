class_name Shop
extends Node3D
## Магазин напротив школы. Витрины светятся с вечера до утра, днём за стеклом просто видно товар.
## Вывеска это узлы «Название» и «Подпись»: текст меняется в инспекторе, в поле text у Mesh.

const CHECK := 1.0  # с, как часто смотреть на часы

@export var time: DayCycle
@export_range(0.0, 24.0) var lights_on := 19.5  # с этого часа горит свет
@export_range(0.0, 24.0) var lights_off := 6.0
@export var window: StandardMaterial3D  # картинка за витриной
@export var day_glow := 0.25
@export var night_glow := 2.6

var _left := 0.0

@onready var _light: OmniLight3D = $СветВитрины


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK
	var lit := time != null and time.is_between(lights_on, lights_off)
	_light.visible = lit
	window.emission_energy_multiplier = night_glow if lit else day_glow
