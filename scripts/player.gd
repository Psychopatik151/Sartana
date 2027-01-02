class_name Player
extends CharacterBody3D
## Игрок от третьего лица: WASD или стрелки, Shift бег, Ctrl/Alt шаг, пробел прыжок,
## мышь обзор, колесо приближение, Esc отпускает мышь.

static var arrows := 1.0  # 0, пока стрелками листают телефон

@export var active := true
@export var terrain: Node  # Terrain3D, необязательно: защита от падения под землю
@export var walk_speed := 1.6
@export var jog_speed := 4.0
@export var sprint_speed := 7.5
@export var jump_height := 1.0
@export var gravity := 14.0
@export var acceleration := 14.0
@export var air_acceleration := 4.0
@export var turn_speed := 10.0
@export var max_step := 0.26
@export var mouse_sensitivity := 0.002
@export var min_zoom := 1.5
@export var max_zoom := 7.0

const WALK_STRIDE := 1.6  # метров за цикл анимации, измерено по стопам
const RUN_STRIDE := 5.4
const JUMP_BUFFER := 0.12
const FALL_DELAY := 0.12  # столько секунд без опоры ещё не считается падением
const CLIMB_TIME := 0.5
const MAX_SINK := 3.0

var downed := false  # лежит после драки и не слушается. Эти четыре поля меняет HeroFists
var slow := 1.0  # множитель скорости
var dash := Vector3.ZERO  # м/с, рывок вместо обычного движения
var face := Vector3.ZERO  # куда повёрнут в драке, ноль: куда идёт
var can_sprint := true  # HeroNeeds запрещает, когда кончились силы
var frozen := false  # стоит на месте и не слушает WASD и пробел, камера работает

var _jump_left := 0.0
var _air_time := 0.0
var _airborne := false
var _climb_left := 0.0
var _climb_height := 0.0
var _step_offset := 0.0  # сглаживает подъём на бордюр для модели и камеры
var _previous_position := Vector3.ZERO
var _speed := 0.0

@onready var _visual: Node3D = $Visual
@onready var _model: Node3D = $Visual/Model
@onready var _pivot: Node3D = $Visual/CameraPivot
@onready var _arm: SpringArm3D = $Visual/CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $Visual/CameraPivot/SpringArm3D/Camera3D
@onready var _animation: AnimationTree = $AnimationTree
@onready var _zoom := _arm.spring_length


func _enter_tree() -> void:
	add_to_group(&"saved")


func _ready() -> void:
	_previous_position = global_position
	# поворот корня задаёт начальный взгляд (-Z), дальше крутятся только модель и камера
	_pivot.rotation.y = rotation.y
	_model.rotation.y = rotation.y + PI
	rotation = Vector3.ZERO
	_arm.add_excluded_object(get_rid())
	if terrain and "collision_target" in terrain:
		terrain.set("collision_target", self)  # коллизия рельефа остаётся у игрока, даже если камера улетела
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_animation.set("parameters/state/transition_request", "ground")  # без этого дерево стоит в T-позе
	set_active(active)


## Включает управление и камеру игрока, другая камера при этом отключается.
func set_active(on: bool) -> void:
	active = on
	_jump_left = 0.0
	set_process_unhandled_input(on)
	_camera.current = on
	if on and terrain and terrain.has_method("set_camera"):
		terrain.call("set_camera", _camera)


## Прячет персонажа, пока он едет в машине. При выходе возвращает управление.
func set_riding(on: bool) -> void:
	visible = not on
	$CollisionShape3D.disabled = on
	set_physics_process(not on)
	set_process(not on)
	velocity = Vector3.ZERO
	_speed = 0.0
	_step_offset = 0.0
	_climb_left = 0.0
	_previous_position = global_position
	set_active(not on)


func is_sprinting() -> bool:
	return active and is_physics_processing() and can_sprint and _speed > jog_speed + 0.5 \
			and Input.is_physical_key_pressed(KEY_SHIFT)


## Куда смотрит модель, поворот вокруг вертикали. Лицо по +Z.
func facing() -> float:
	return _model.rotation.y


func turn_to(angle: float) -> void:
	_model.rotation.y = angle


func view_yaw() -> float:
	return _pivot.rotation.y


## Не даёт камере отвернуться от yaw дальше, чем на limit.
func hold_view(yaw: float, limit: float) -> void:
	_pivot.rotation.y = yaw + clampf(angle_difference(yaw, _pivot.rotation.y), -limit, limit)


## Где модель видна сейчас, без её масштаба.
func visual_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _model.rotation.y), _visual.global_position)


## Поворачивает взгляд и модель вдоль направления.
func look_along(direction: Vector3) -> void:
	_pivot.rotation = Vector3(0.0, atan2(-direction.x, -direction.z), 0.0)
	_model.rotation.y = atan2(direction.x, direction.z)


## Куда смотрит модель.
func model_direction() -> Vector3:
	return Vector3(sin(_model.rotation.y), 0.0, cos(_model.rotation.y))


## Куда игрок ведёт героя клавишами. Ноль, если стоит.
func wanted_direction() -> Vector3:
	return _input_direction()


## Откуда и куда смотрит герой. Для камеры телефона.
func view() -> Transform3D:
	return _pivot.global_transform


## Поворачивает тело туда же, куда смотрит герой.
func face_view() -> void:
	_model.rotation.y = _pivot.rotation.y + PI


func save_key() -> String:
	return "player"


func save_state() -> Dictionary:
	return {"place": SaveGame.lower(global_transform, terrain), "look": _pivot.rotation, "facing": _model.rotation.y, "zoom": _zoom}


func load_state(state: Dictionary) -> void:
	if state.has("place"):
		global_position = SaveGame.lift(state.place, terrain).origin + Vector3.UP * 0.05
	_previous_position = global_position
	velocity = Vector3.ZERO
	_pivot.rotation = state.get("look", _pivot.rotation)
	_model.rotation.y = state.get("facing", _model.rotation.y)
	_zoom = state.get("zoom", _zoom)
	_arm.spring_length = _zoom
	reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		_pivot.rotation.x = clampf(_pivot.rotation.x - event.relative.y * mouse_sensitivity, -1.3, 0.9)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom * 0.88, min_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom / 0.88, max_zoom)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		_jump_left = JUMP_BUFFER


func _physics_process(delta: float) -> void:
	_return_to_ground()
	_previous_position = global_position
	var direction := _input_direction()
	var climbing := _climb_left > 0.0
	var grounded := is_on_floor() or climbing

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if grounded else air_acceleration
	horizontal = horizontal.move_toward(direction * _target_speed() * slow, rate * delta)
	if dash != Vector3.ZERO:
		horizontal = dash
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	_jump_left = _jump_left - delta if dash == Vector3.ZERO and not downed and not frozen else 0.0
	if _jump_left > 0.0 and (grounded or (_air_time < FALL_DELAY and not _airborne)):
		# половина шага гравитации: иначе прыжок ниже заданного
		velocity.y = sqrt(2.0 * gravity * jump_height) + gravity * delta * 0.5
		_jump_left = 0.0
		_climb_left = 0.0
		_set_airborne(true)
	elif grounded:
		if climbing:
			velocity.y = 0.0
		if not direction.is_zero_approx():
			_climb_step(direction, horizontal.length() * delta)
	if not grounded or _airborne:
		velocity.y -= gravity * delta

	floor_snap_length = 0.0 if _climb_left > 0.0 else 0.3
	move_and_slide()
	_update_climb(delta, direction)

	if is_on_floor() or _climb_left > 0.0:
		_air_time = 0.0
		_set_airborne(false)
	else:
		_air_time += delta
		if _air_time > FALL_DELAY:
			_set_airborne(true)
	var real := get_real_velocity()
	_speed = lerpf(_speed, Vector2(real.x, real.z).length(), 1.0 - exp(-15.0 * delta))


func _process(delta: float) -> void:
	# положение между физическими тиками, чтобы картинка не дрожала на быстрых мониторах
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-14.0 * delta))
	_visual.global_position = _previous_position.lerp(
			global_position, Engine.get_physics_interpolation_fraction()) + Vector3.UP * _step_offset
	var horizontal := Vector2(velocity.x, velocity.z)
	if face != Vector3.ZERO:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(face.x, face.z), 1.0 - exp(-18.0 * delta))
	elif horizontal.length() > 0.3:
		_model.rotation.y = lerp_angle(
				_model.rotation.y, atan2(horizontal.x, horizontal.y), 1.0 - exp(-turn_speed * delta))
	_arm.spring_length = lerpf(_arm.spring_length, _zoom, 1.0 - exp(-12.0 * delta))
	_model.visible = not _camera.current or _arm.get_hit_length() > 0.8  # у стены камера не заходит внутрь тела
	_animate()


func _animate() -> void:
	# 1 шаг, 2 трусца, 3 спринт; длина цикла подобрана под скорость, чтобы стопы не скользили
	var gait := remap(_speed, walk_speed, jog_speed, 1.0, 1.5)
	if _speed > jog_speed:
		gait = remap(_speed, jog_speed, sprint_speed, 1.5, 3.0)
	gait = clampf(gait, 1.0, 3.0)
	var stride := lerpf(WALK_STRIDE, RUN_STRIDE, minf(gait - 1.0, 1.0))
	_animation.set("parameters/gait/blend_position", gait)
	_animation.set("parameters/pace/scale", maxf(_speed, 0.6) / stride)
	_animation.set("parameters/move/blend_amount", clampf(_speed / 1.2, 0.0, 1.0))
	if _speed > 1.0 and _animation.get("parameters/land/active"):
		_animation.set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func _set_airborne(on: bool) -> void:
	if on == _airborne:
		return
	_airborne = on
	_animation.set("parameters/state/transition_request", "air" if on else "ground")
	if not on and _speed < 1.0:
		_animation.set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _input_direction() -> Vector3:
	if not active or downed or frozen:
		return Vector3.ZERO
	var input := Vector3(
			_axis(KEY_A, KEY_D) + _axis(KEY_LEFT, KEY_RIGHT) * arrows, 0.0,
			_axis(KEY_W, KEY_S) + _axis(KEY_UP, KEY_DOWN) * arrows)
	return input.rotated(Vector3.UP, _pivot.rotation.y).normalized()


func _target_speed() -> float:
	if can_sprint and Input.is_physical_key_pressed(KEY_SHIFT):
		return sprint_speed
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_ALT):
		return walk_speed
	return jog_speed


## Если впереди невысокая ступень, поднимает тело на неё.
func _climb_step(direction: Vector3, distance: float) -> void:
	var motion := direction * maxf(distance, 0.05)
	var collision := KinematicCollision3D.new()
	if not test_move(global_transform, motion, collision):
		return
	if collision.get_normal().y >= cos(floor_max_angle):
		return  # обычный склон
	var feet := global_position
	var point := collision.get_position() + direction * 0.03
	var hit := _ray_down(Vector3(point.x, feet.y + max_step, point.z), max_step)
	if hit.is_empty() or hit.normal.y < cos(floor_max_angle):
		return
	var height: float = hit.position.y - feet.y + 0.01
	var lift := Vector3.UP * height
	if test_move(global_transform, lift) or test_move(global_transform.translated(lift), motion):
		return
	global_position += lift
	_previous_position += lift
	_step_offset -= height
	_climb_height = hit.position.y
	_climb_left = CLIMB_TIME
	velocity.y = 0.0


## Держит высоту, пока под серединой тела не окажется сама ступень.
func _update_climb(delta: float, direction: Vector3) -> void:
	if _climb_left <= 0.0:
		return
	_climb_left -= delta
	var hit := _ray_down(global_position + Vector3.UP * 0.1, 0.16)
	if direction.is_zero_approx() or (not hit.is_empty() and hit.position.y > _climb_height - 0.05):
		_climb_left = 0.0


func _ray_down(from: Vector3, length: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
			from, from + Vector3.DOWN * length, collision_mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


func _return_to_ground() -> void:
	if not terrain or not terrain.get("data"):
		return
	var ground: float = terrain.get("data").get_height(global_position)
	if not is_nan(ground) and global_position.y < ground - MAX_SINK:  # за краем карты высоты нет
		global_position.y = ground + 0.1
		velocity = Vector3.ZERO


func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))
