class_name BikeCamera
extends Node3D
## Камера за велосипедом. Появляется, когда герой сел, и исчезает, когда сошёл.

@export var mouse_sensitivity := 0.002

const LOOK_RETURN := 1.5  # через столько секунд без мыши встаёт за велосипедом
const TILT := -0.17
const FOV := 65.0
const FOV_SPEED := 10.0
const HEIGHT := 1.45

var _bike: Bike
var _look_idle := 10.0
var _zoom := 3.9

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _view: Camera3D = $SpringArm3D/Camera3D


func follow(bike: Bike) -> void:
	_bike = bike
	_zoom = maxf(_zoom, bike.size.z * 2.1)
	_arm.add_excluded_object(bike.get_rid())
	global_position = bike.global_position + Vector3.UP * HEIGHT
	rotation = Vector3(TILT, bike.global_rotation.y + PI, 0.0)


func use(terrain: Terrain3D) -> void:
	_view.make_current()
	terrain.set_camera(_view)


func _unhandled_input(event: InputEvent) -> void:
	if not _bike or not _bike.active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_idle = 0.0
		rotation.y -= event.relative.x * mouse_sensitivity
		rotation.x = clampf(rotation.x - event.relative.y * mouse_sensitivity, -1.2, 0.3)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom * 0.9, 2.4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom / 0.9, 9.0)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not _bike:
		return
	global_position = _bike.get_global_transform_interpolated().origin + Vector3.UP * HEIGHT
	_arm.spring_length = lerpf(_arm.spring_length, _zoom, 1.0 - exp(-10.0 * delta))
	var speed := _bike.forward_speed()
	_view.fov = lerpf(_view.fov, FOV + FOV_SPEED * minf(absf(speed) / 12.0, 1.0), 1.0 - exp(-3.0 * delta))
	_look_idle += delta
	if _look_idle > LOOK_RETURN and speed > 1.0:
		var ease_out := 1.0 - exp(-3.0 * delta)
		rotation.y = lerp_angle(rotation.y, _bike.global_rotation.y + PI, ease_out)
		rotation.x = lerpf(rotation.x, TILT, ease_out)
