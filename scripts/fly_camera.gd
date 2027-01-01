extends Camera3D
## Свободная камера для осмотра карты: WASD, Q/E вниз и вверх, Shift быстрее, Esc отпускает мышь.

@export var terrain: Terrain3D
@export var speed := 40.0
@export var fast_speed := 250.0
@export var mouse_sensitivity := 0.002
@export var min_clearance := 1.7  # не ниже роста человека над землёй


func _ready() -> void:
	terrain.set_camera(self)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * mouse_sensitivity
		rotation.x = clampf(rotation.x - event.relative.y * mouse_sensitivity, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	var direction := Vector3(
			_axis(KEY_A, KEY_D), _axis(KEY_Q, KEY_E), _axis(KEY_W, KEY_S))
	var current_speed := fast_speed if Input.is_physical_key_pressed(KEY_SHIFT) else speed
	global_position += global_basis * direction.normalized() * current_speed * delta
	var ground := terrain.data.get_height(global_position)
	if not is_nan(ground):  # за краем карты высоты нет
		global_position.y = maxf(global_position.y, ground + min_clearance)


func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))
