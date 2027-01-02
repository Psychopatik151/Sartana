class_name PoliceCar
extends Car
## Патрульная машина: та же Car, плюс мигалка. Ведёт её CarPilot, герой сесть не может.

var beacon := false:
	set(on):
		beacon = on
		_show_beacon(0.0)

const FLASH := 0.28  # с, вспышка одной стороны

var _time := 0.0

@onready var _lamps: Array[Node] = [$Beacon/Left, $Beacon/Right]
@onready var _light: OmniLight3D = $Beacon/Light
@onready var _screen: VisibleOnScreenNotifier3D = $Screen


func is_seen() -> bool:
	return _screen.is_on_screen()


func _process(delta: float) -> void:
	super(delta)
	if beacon:
		_time += delta
		_show_beacon(_time)


func _show_beacon(time: float) -> void:
	if not is_node_ready():
		return
	var side := int(time / FLASH) % 2
	_light.visible = beacon
	_light.position.x = _lamps[side].position.x
	for i in 2:
		var look: StandardMaterial3D = (_lamps[i] as MeshInstance3D).material_override
		look.emission_enabled = beacon and i == side
