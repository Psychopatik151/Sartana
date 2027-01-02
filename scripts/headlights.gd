class_name Headlights
extends SpotLight3D
## Фары машины: сами включаются в темноте и в грозу, пока за рулём кто-то есть.
## Один источник света без тени на обе фары, поэтому почти ничего не стоят. Добавляет car.gd.
## Светит с высоты капота: от настоящих низких фар дорога почти не видна.

const POWER := 18.0
const GLASS := "car_lens.tres"  # материал стёкол фар в модели

var car: Car
var _glass: Array[StandardMaterial3D] = []
var _clock: DayCycle
var _wait := 0.0


## front: точка посередине между фарами в осях машины.
func setup(owner_car: Car, front: Vector3) -> void:
	car = owner_car
	position = front
	rotation = Vector3(-0.1, PI, 0.0)
	light_color = Color(1.0, 0.89, 0.7)
	spot_range = 38.0
	spot_angle = 40.0
	spot_attenuation = 0.6
	spot_angle_attenuation = 0.7
	light_energy = POWER
	distance_fade_enabled = true
	distance_fade_begin = 100.0
	visible = false


func _ready() -> void:
	_clock = get_tree().get_first_node_in_group(&"day_cycle")
	for mesh: MeshInstance3D in car.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as StandardMaterial3D
			if material and material.resource_path.ends_with(GLASS):
				var own := material.duplicate() as StandardMaterial3D  # у других машин фары свои
				own.emission_enabled = true
				own.emission = light_color
				own.emission_energy_multiplier = 0.0
				mesh.set_surface_override_material(i, own)
				_glass.append(own)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	var on := car.is_running() and _clock != null and (_clock.darkness() > 0.2 or _clock.overcast > 0.6)
	if on == visible:
		return
	visible = on
	for material in _glass:
		material.emission_energy_multiplier = 3.0 if on else 0.0
