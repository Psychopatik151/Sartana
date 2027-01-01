class_name Car
extends VehicleBody3D
## Машина, в которую можно сесть: E сесть и выйти, W газ, S тормоз и задний ход, A/D руль,
## пробел ручник, V вид из салона, R поставить на колёса. Нос смотрит по +Z.

@export var terrain: Terrain3D  # рельеф: коллизия земли следует за машиной, пока в ней едут
@export var player: Player
@export_group("Ход")
@export var engine_power := 62000.0  # Вт на колёсах, у настоящей 2103 около 55000
@export var max_drive_force := 3800.0  # Н, предел тяги с места
@export var reverse_speed := 8.0  # м/с
@export var drag := 0.75  # сопротивление воздуха, от него зависит максимальная скорость
@export var brake_strength := 32.0
@export var handbrake_strength := 45.0
@export_group("Руль")
@export var max_steer := 0.56  # рад на малой скорости
@export var max_side_pull := 6.5  # м/с², предельное ускорение в повороте
@export var steer_rate := 2.2
@export var mouse_sensitivity := 0.002

const REACH := 1.6  # м от кузова, с которых можно сесть
const HALF_SIZE := Vector3(0.85, 0.7, 2.05)
const MIDDLE_Z := -0.2  # кузов сдвинут назад от середины колёсной базы
const EXIT_SPEED := 2.0
const WHEELBASE := 2.424
const MAP_EDGE := 2030.0
const MAX_SINK := 3.0
const MAX_FALL := 40.0
const WHEELS := ["FL", "FR", "RL", "RR"]
const STEERING_RATIO := 4.0  # во сколько раз руль крутится больше колёс
const LOOK_RETURN := 1.5  # через столько секунд без мыши камера встаёт за машиной

var occupied := false
var active := false  # машина слушает клавиши и показывает свою камеру

var _steer := 0.0
var _still := 0.0
var _look_idle := 10.0
var _inside := false
var _zoom := 5.2
var _cabin_look := Vector2.ZERO
var _safe := Transform3D.IDENTITY
var _brake_light: StandardMaterial3D
var _steering_rest := Basis.IDENTITY

@onready var _model: Node3D = $Model
@onready var _steering_wheel: Node3D = $Model/SteeringWheel
@onready var _driver: CarDriver = $Driver
@onready var _rig: Node3D = $CameraRig
@onready var _arm: SpringArm3D = $CameraRig/SpringArm3D
@onready var _chase: Camera3D = $CameraRig/SpringArm3D/Camera3D
@onready var _cabin: Camera3D = $CabinCamera
@onready var _hint: Label = $HUD/Hint


func _ready() -> void:
	_safe = global_transform
	_steering_rest = _steering_wheel.basis
	_arm.add_excluded_object(get_rid())
	_rig.top_level = true
	_rig.rotation = Vector3(-0.22, rotation.y + PI, 0.0)
	for title: String in WHEELS:
		# в модели колёса лежат рядом с кузовом, а крутить их должна физика
		var wheel: Node3D = _model.get_node("Wheel" + title)
		wheel.reparent(get_node(title), false)
		wheel.transform = Transform3D.IDENTITY
	_prepare_brake_light()
	_driver.visible = false
	_driver.seat(load(player.get_node("Visual/Model").scene_file_path))
	_hint.text = ""


## Скорость вперёд в м/с, назад отрицательная.
func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


## Отдаёт или забирает управление и камеру. Водитель при этом остаётся в машине.
func set_active(on: bool) -> void:
	active = on
	if on:
		_use_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_E:
			if active:
				_try_exit()
			elif _can_enter():
				_enter()
			return
		if active and event.physical_keycode == KEY_V:
			_inside = not _inside
			_cabin_look = Vector2.ZERO
			_use_camera()
		elif active and event.physical_keycode == KEY_R:
			_put_on_wheels(global_position)
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var move: Vector2 = -event.relative * mouse_sensitivity
		if _inside:
			_cabin_look.x = clampf(_cabin_look.x + move.x, -2.2, 2.2)
			_cabin_look.y = clampf(_cabin_look.y + move.y, -0.8, 0.5)
		else:
			_look_idle = 0.0
			_rig.rotation.y += move.x
			_rig.rotation.x = clampf(_rig.rotation.x + move.y, -1.2, 0.15)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom * 0.9, 3.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom / 0.9, 12.0)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	var speed := forward_speed()
	var gas := 0.0
	var turn := 0.0
	var handbrake := true  # пустая машина стоит на ручнике
	if active:
		gas = _axis(KEY_S, KEY_W) + _axis(KEY_DOWN, KEY_UP)
		turn = _axis(KEY_D, KEY_A) + _axis(KEY_RIGHT, KEY_LEFT)
		handbrake = Input.is_physical_key_pressed(KEY_SPACE)
	_drive(clampf(gas, -1.0, 1.0), clampf(turn, -1.0, 1.0), handbrake, speed, delta)
	_park(delta)
	if occupied:
		_guard_map()


func _drive(gas: float, turn: float, handbrake: bool, speed: float, delta: float) -> void:
	var braking := gas * speed < 0.0 and absf(speed) > 0.6
	var force := 0.0
	if not braking and not handbrake:
		force = gas * minf(max_drive_force, engine_power / maxf(absf(speed), 1.0))
		if gas < 0.0:
			force *= clampf(1.0 - absf(speed) / reverse_speed, 0.0, 1.0) * 0.7
	# у VehicleBody3D сила задаётся на каждое ведущее колесо, их два
	engine_force = force * 0.5
	brake = brake_strength * absf(gas) if braking else (0.6 if is_zero_approx(gas) else 0.0)
	for title: String in WHEELS:
		var wheel: VehicleWheel3D = get_node(title)
		wheel.brake = handbrake_strength if handbrake and title[0] == "R" else brake
	apply_central_force(-linear_velocity * linear_velocity.length() * drag)
	# на скорости руль поворачивается меньше, иначе машина переворачивается
	var limit := minf(max_steer, WHEELBASE * max_side_pull / maxf(speed * speed, 1.0))
	_steer = move_toward(_steer, turn * limit, steer_rate * delta * (0.4 + limit))
	steering = _steer
	_steering_wheel.basis = _steering_rest * Basis(Vector3.UP, _steer * STEERING_RATIO)
	_driver.turn = _steer * STEERING_RATIO
	_brake_light.emission_energy_multiplier = 2.5 if occupied and (braking or handbrake) else 0.0


## Остановившуюся пустую машину закрепляет: без игрока рядом у земли под ней нет коллизии.
func _park(delta: float) -> void:
	if occupied or freeze:
		return
	var grounded := WHEELS.any(func(title: String) -> bool: return (get_node(title) as VehicleWheel3D).is_in_contact())
	_still = _still + delta if grounded and linear_velocity.length() < 0.05 else 0.0
	if _still > 0.5:
		freeze = true


func _process(delta: float) -> void:
	var near := _can_enter()
	_hint.visible = near or (active and _hint.text != "")
	if near:
		_hint.text = "E  сесть в машину"
	elif active and absf(forward_speed()) < EXIT_SPEED:
		_hint.text = ""
	if not active:
		return
	var body := get_global_transform_interpolated()
	_rig.global_position = body.origin + Vector3.UP * 1.25
	_arm.spring_length = lerpf(_arm.spring_length, _zoom, 1.0 - exp(-10.0 * delta))
	_look_idle += delta
	if _look_idle > LOOK_RETURN and absf(forward_speed()) > 2.0:
		var ahead := body.basis.z * signf(forward_speed())
		var ease_out := 1.0 - exp(-3.0 * delta)
		_rig.rotation.y = lerp_angle(_rig.rotation.y, atan2(-ahead.x, -ahead.z), ease_out)
		_rig.rotation.x = lerpf(_rig.rotation.x, -0.22, ease_out)
	_cabin.rotation = Vector3(_cabin_look.y, PI + _cabin_look.x, 0.0)


func _can_enter() -> bool:
	if occupied or not player or not player.active:
		return false
	var at := to_local(player.global_position + Vector3.UP * 0.9) - Vector3(0.0, HALF_SIZE.y, MIDDLE_Z)
	return (at.abs() - HALF_SIZE).max(Vector3.ZERO).length() < REACH


func _enter() -> void:
	occupied = true
	freeze = false
	sleeping = false
	_still = 0.0
	player.set_riding(true)
	terrain.collision_target = self
	_driver.visible = true
	_rig.rotation = Vector3(-0.22, atan2(-global_basis.z.x, -global_basis.z.z), 0.0)
	set_active(true)


func _try_exit() -> void:
	if linear_velocity.length() > EXIT_SPEED:
		_hint.text = "Сначала остановитесь"
		return
	var place := _exit_place()
	if place == Vector3.INF:
		_hint.text = "Здесь не выйти, отъезжайте"
		return
	active = false
	_hint.text = ""
	player.global_position = place
	player.look_along(global_basis.z)
	# тело игрока должно переехать до включения столкновений, иначе оно протаранит машину
	await get_tree().physics_frame
	await get_tree().physics_frame
	occupied = false
	_driver.visible = false
	player.set_riding(false)
	terrain.collision_target = player


## Свободное место рядом с машиной: сначала у водительской двери, потом с других сторон.
func _exit_place() -> Vector3:
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	for side: Vector3 in [Vector3(1.35, 0, 0.1), Vector3(-1.35, 0, 0.1), Vector3(0, 0, -2.8), Vector3(0, 0, 2.4)]:
		var from := to_global(side + Vector3.UP * 1.2)
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1, [get_rid()])
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.7:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform.origin = hit.position + Vector3.UP * 1.05
		if not space.intersect_shape(query, 1).is_empty():
			continue
		# между дверью и этим местом не должно быть забора
		var wall := PhysicsRayQueryParameters3D.create(to_global(Vector3(0, 1, 0)), query.transform.origin, 1, [get_rid()])
		if space.intersect_ray(wall).is_empty():
			return hit.position + Vector3.UP * 0.05
	return Vector3.INF


## Не даёт выехать за край карты и провалиться под землю.
func _guard_map() -> void:
	var ground := terrain.data.get_height(global_position)
	var outside := maxf(absf(global_position.x), absf(global_position.z)) > MAP_EDGE or is_nan(ground)
	if outside:
		_put_on_wheels(_safe.origin, _safe.basis)
	elif global_position.y < ground - MAX_SINK or global_position.y > ground + MAX_FALL:
		_put_on_wheels(global_position)
	elif global_basis.y.y > 0.8 and maxf(absf(global_position.x), absf(global_position.z)) < MAP_EDGE - 15.0:
		_safe = global_transform


func _put_on_wheels(at: Vector3, facing := global_basis) -> void:
	var ahead := Vector3(facing.z.x, 0.0, facing.z.z)
	if ahead.length() < 0.1:
		ahead = Vector3.BACK
	var ground := terrain.data.get_height(at)
	var ray := PhysicsRayQueryParameters3D.create(
			Vector3(at.x, at.y + 3.0, at.z), Vector3(at.x, at.y - 5.0, at.z), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and (is_nan(ground) or hit.position.y > ground - 0.5):
		ground = hit.position.y
	global_transform = Transform3D(Basis.looking_at(-ahead.normalized()), Vector3(at.x, ground + 0.4, at.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()


func _use_camera() -> void:
	var camera := _cabin if _inside else _chase
	camera.make_current()
	terrain.set_camera(camera)
	_driver.visible = occupied and not _inside  # в салоне голова водителя закрыла бы обзор


## Своя копия материала: общий красный фонарь на других машинах загораться не должен.
func _prepare_brake_light() -> void:
	var body: MeshInstance3D = _model.get_node("Body")
	for i in body.mesh.get_surface_count():
		var material := body.mesh.surface_get_material(i)
		if material.resource_path.ends_with("car_tail.tres"):
			_brake_light = material.duplicate()
			_brake_light.emission_enabled = true
			_brake_light.emission = Color(1.0, 0.03, 0.02)
			_brake_light.emission_energy_multiplier = 0.0
			body.set_surface_override_material(i, _brake_light)


func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))
