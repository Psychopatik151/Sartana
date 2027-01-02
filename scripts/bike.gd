class_name Bike
extends CharacterBody3D
## Велосипед: E сесть и сойти, W крутить педали, Shift быстрее, S тормоз и пятиться, A/D руль,
## пробел задний тормоз с заносом, B подогнать свой велосипед. Нос смотрит по +Z.
##
## Высоту держат лучи под колёсами, а не столкновения, поэтому бордюры и бугры ему нипочём,
## какой бы ни была дорога. Стоящий велосипед ничего не считает, за ним следит Transport.

@export var specs: BikeSpecs
@export var paint: Material  # цвет рамы, пусто: как в модели
@export var available := true  # может ли герой на него сесть
@export var own := false  # велосипед героя: виден издалека, его можно подогнать клавишей B

const CRANK_ARM := 0.17
const GEAR := 2.6  # оборотов колеса на оборот педалей
const GRAVITY := 9.8
const PARKED_LAYER := 2  # стоящий велосипед мешает только герою, машина его сбивает
const FALLEN := 1.42
const STEP := 0.27  # м, на такую ступеньку колесо заезжает
const MAX_LEAN := 0.6
const EXIT_SPEED := 1.5
const MAP_EDGE := 2030.0
const MAX_SINK := 3.0
const CAMERA := preload("res://scenes/bike_camera.tscn")

var transport: Transport
var occupied := false
var active := false  # слушает клавиши и показывает свою камеру
var home := Transform3D.IDENTITY  # сюда чужой велосипед возвращается, когда герой далеко
var lying := false  # сбит машиной
var settled := false  # уже поставлен на настоящую землю, а не на высоту рельефа
var steer := 0.0
var effort := 0.0  # 0 обычная езда, 1 спринт
var foot_down := 1.0  # 1 стоит, левая нога на земле

# для звука
var pedalling := false
var skidding := false

# размеры, у мопедов и мотоциклов они из модели
var wheelbase := 1.06
var wheel := 0.34
var size := Vector3(0.45, 0.8, 1.7)  # сколько места нужно, чтобы поставить
var size_offset := 0.0  # на сколько середина этого места левее
var park_lean := 0.13  # рад, наклон на подножке
var rider_seat := Vector3(0.0, 1.0, -0.25)  # таз седока

var _speed := 0.0
var _slip := 0.0  # м/с вбок, в заносе
var _fall := 0.0  # м/с вниз
var _grounded := true
var _stopping := false  # герой нажал E на ходу: тормозит и сходит
var _leaving := false
var _pitch := 0.0
var _lean := 0.0
var _crank := 0.0
var _crank_before := 0.0
var _safe := Transform3D.IDENTITY
var _grip := 1.0  # 1 сухая дорога, на мокрой меньше
var _rider: BikeRider
var _camera: BikeCamera

@onready var _visual: Node3D = $Visual
@onready var _model: Node3D = $Visual/Model
@onready var _bar: Node3D = $Visual/Model/Steer
@onready var _front: Node3D = $Visual/Model/Steer/WheelF
@onready var _rear: Node3D = $Visual/Model/WheelR
@onready var _cranks: Node3D = get_node_or_null("Visual/Model/Crank")  # у мопеда нет
@onready var _kickstand: Node3D = get_node_or_null("Visual/Model/Kickstand")  # у коляски нет
@onready var _bar_rest := _bar.transform


func _ready() -> void:
	home = global_transform
	collision_layer = PARKED_LAYER
	collision_mask = 0  # иначе машина упрётся в него, как в столб
	set_physics_process(false)
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		# мелочь вблизи, чтобы издалека велосипед почти ничего не стоил
		var small: bool = part.name in ["Crank", "PedalL", "PedalR", "Kickstand"]
		part.visibility_range_end = 30.0 if small else 110.0
		part.visibility_range_end_margin = 2.0 if small else 8.0
		if small:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var own_paint := _paint_for(part.mesh.surface_get_material(i).resource_path.get_file())
			if own_paint:
				part.set_surface_override_material(i, own_paint)
	_stand()


## Чем покрасить поверхность с этим материалом, null: оставить как есть.
func _paint_for(file: String) -> Material:
	return paint if file == "bike_paint.tres" else null


## Подсказка, когда герой стоит рядом.
func offer() -> String:
	return "E  сесть на свой велосипед" if own else "E  сесть на велосипед"


## Скорость вперёд в м/с, назад отрицательная.
func forward_speed() -> float:
	return _speed


func set_active(on: bool) -> void:
	active = on
	if on and _camera:
		_camera.use(transport.terrain)


## Середина педали в координатах велосипеда.
func pedal_place(left: bool) -> Vector3:
	var turn := lerp_angle(_crank_before, _crank, Engine.get_physics_interpolation_fraction())
	var side := 1.0 if left else -1.0
	return _cranks.position + Vector3(side * 0.15, 0.0, 0.0) + Basis(Vector3.RIGHT, turn) * Vector3(0.0, 0.0, side * CRANK_ARM)


## Середина ручки руля в координатах велосипеда.
func grip_place(left: bool) -> Vector3:
	return _bar_turned(steer) * Vector3(0.268 if left else -0.268, 0.35, -0.265)


func mount() -> void:
	occupied = true
	lying = false
	_show_kickstand(false)
	_stopping = false
	_speed = 0.0
	_slip = 0.0
	_fall = 0.0
	_grounded = true
	_safe = global_transform
	collision_layer = 1
	collision_mask = 1
	transport.player.set_riding(true)
	transport.terrain.collision_target = self
	_rider = BikeRider.new()
	_rider.bike = self
	_rider.hip = Vector3.ZERO
	_rider.position = rider_seat
	_rider.lean_forward = specs.rider_lean
	_rider.scale = Vector3.ONE * 0.984
	_visual.add_child(_rider)
	_rider.seat(load(transport.player.get_node("Visual/Model").scene_file_path))
	_camera = CAMERA.instantiate()
	add_child(_camera)
	_camera.follow(self)
	set_physics_process(true)
	set_active(true)


func try_exit() -> void:
	if _leaving:
		return
	_stopping = true


func _get_off() -> void:
	var place := transport.free_place(self, [Vector3(0.75, 0, 0), Vector3(-0.75, 0, 0), Vector3(0, 0, -1.4), Vector3(0, 0, 1.4)])
	_stopping = false
	if place == Vector3.INF:
		transport.say("Здесь не сойти, отъезжайте")
		return
	_leaving = true
	active = false
	set_physics_process(false)
	_speed = 0.0
	steer = 0.0
	pedalling = false
	skidding = false
	var player := transport.player
	player.global_position = place
	player.look_along(global_basis.z)
	collision_layer = PARKED_LAYER
	collision_mask = 0
	# тело игрока должно переехать до включения столкновений
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rider.queue_free()
	_rider = null
	_camera.queue_free()
	_camera = null
	_stand()
	occupied = false
	_leaving = false
	player.set_riding(false)
	transport.terrain.collision_target = player


## Ставит велосипед в точку at и сразу на подножку.
func put(at: Transform3D) -> void:
	global_transform = at
	settled = false
	_pitch = 0.0
	_stand()
	reset_physics_interpolation()


## Наклон земли и высота по лучам под колёсами. Если под ними пусто, остаётся как было.
func sit_on_ground() -> void:
	var front := _ground(wheelbase * 0.5)
	var rear := _ground(-wheelbase * 0.5)
	if not is_nan(front) and not is_nan(rear):
		global_position.y = (front + rear) * 0.5
		_pitch = atan2(front - rear, wheelbase)
	_stand()
	reset_physics_interpolation()


## Машина сбила: падает набок и лежит, пока герой не поднимет.
func knock(from: Vector3) -> void:
	lying = true
	var side := -1.0 if to_local(from).x > 0.0 else 1.0
	var tween := create_tween().set_parallel().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_visual, "rotation:z", -side * FALLEN, 0.45)
	tween.tween_property(_visual, "position:y", 0.06, 0.45)


func _stand() -> void:
	_show_kickstand(true)
	lying = false
	_visual.position = Vector3.ZERO
	_visual.rotation = Vector3(-_pitch, 0.0, -park_lean)
	_lean = park_lean
	_bar.transform = _bar_turned(0.35)


func _show_kickstand(on: bool) -> void:
	if _kickstand:
		_kickstand.visible = on


func _bar_turned(angle: float) -> Transform3D:
	# ось колонки слегка завалена назад, как у вилки
	return Transform3D(Basis(Vector3(0.0, 0.18, -0.05).normalized(), angle) * _bar_rest.basis, _bar_rest.origin)


func _physics_process(delta: float) -> void:
	var gas := 0.0
	var turn := 0.0
	var skid := false
	var sprint := false
	if active:
		gas = clampf(_axis(KEY_S, KEY_W) + _axis(KEY_DOWN, KEY_UP) * Player.arrows, -1.0, 1.0)
		turn = clampf(_axis(KEY_D, KEY_A) + _axis(KEY_RIGHT, KEY_LEFT) * Player.arrows, -1.0, 1.0)
		skid = Input.is_physical_key_pressed(KEY_SPACE)
		sprint = Input.is_physical_key_pressed(KEY_SHIFT)
	if _stopping:
		if gas > 0.0 and _speed > EXIT_SPEED:
			_stopping = false  # передумал
		elif absf(_speed) < EXIT_SPEED and _grounded:
			_get_off()
			return
		else:
			gas = -1.0 if _speed > 0.0 else 0.0
	var weather := get_tree().get_first_node_in_group(&"weather") as Weather
	_grip = weather.grip(specs.wet_grip) if weather else 1.0
	_pedal(gas, sprint, skid, delta)
	_turn(turn, skid, delta)
	_move(delta)
	_pose(delta)
	_guard_map()


func _pedal(gas: float, sprint: bool, skid: bool, delta: float) -> void:
	pedalling = gas > 0.0 and not skid and _speed > -0.1
	effort = move_toward(effort, 1.0 if sprint and pedalling else 0.0, delta * 3.0)
	if not _grounded:
		return
	var change := -signf(_speed) * _drag(_speed)
	if pedalling:
		change += _push(sprint)
	elif gas < 0.0:
		if _speed > 0.2:
			change -= specs.braking * _grip
		else:
			change = (-1.2 - _speed) * 4.0  # пятится, отталкиваясь ногами
	elif _speed < 0.0:
		change = -_speed * 4.0  # назад сам не катится, герой держит ногой
	if skid and _speed > 0.0:
		change -= 4.0 * _grip
	var hill := -GRAVITY * sin(_pitch) * specs.hill_effect if _speed >= 0.0 else 0.0
	var before := _speed
	_speed += (change + hill) * delta
	if gas == 0.0 or skid or _stopping:  # сам не трогается и при торможении назад не катится
		if before * _speed < 0.0 or (absf(before) < 0.15 and absf(hill) < 1.6):
			_speed = 0.0
	elif gas > 0.0:
		_speed = maxf(_speed, minf(before, 0.0) if before < 0.0 else 1.5 * minf(before + delta, 1.0))  # любую горку осилит хотя бы шагом
	_speed = minf(_speed, specs.max_speed / 3.6)


## Сопротивление на этой скорости, м/с².
func _drag(speed: float) -> float:
	return 0.2 + 0.0045 * speed * speed


## Ускорение от педалей. На ровном нужная скорость получается сама: сила педалей равна сопротивлению.
func _push(sprint: bool) -> float:
	var top := (specs.sprint_speed if sprint else specs.cruise_speed) / 3.6
	var power := _drag(top) * top
	# у самой скорости прибавляет плавно, в горку сбавляет
	var spare := clampf((top - _speed) * 1.2, 0.0, 1.0)
	return lerpf(minf(power / maxf(_speed, 1.0), specs.acceleration), specs.acceleration, spare * 0.5)


func _turn(turn: float, skid: bool, delta: float) -> void:
	var lock := deg_to_rad(specs.steer_angle)
	var limit := minf(lock, atan(wheelbase * specs.cornering * _grip / maxf(_speed * _speed, 0.5)))
	steer = move_toward(steer, turn * limit, lerpf(4.0, 1.2, clampf(absf(_speed) / 10.0, 0.0, 1.0)) * delta)
	skidding = skid and _speed > 2.5 and _grounded
	var spin := _speed * tan(steer) / wheelbase
	if skidding:
		spin *= 1.9
	var yaw := spin * delta
	rotate_y(yaw)
	# в заносе велосипед разворачивается быстрее, чем меняет направление
	if skidding:
		var was := Vector2(_slip, _speed).rotated(yaw)
		_speed = was.y
		_slip = was.x
	_slip *= exp(-(1.5 * _grip if skidding else 9.0) * delta)
	var lean := clampf(atan(_speed * spin / GRAVITY), -MAX_LEAN, MAX_LEAN)
	var standing := 1.0 - clampf(absf(_speed) / 1.2, 0.0, 1.0)
	foot_down = move_toward(foot_down, 1.0 if standing > 0.6 and not pedalling else 0.0, delta * 5.0)
	_lean = lerpf(_lean, _wanted_lean(lean), 1.0 - exp(-9.0 * delta))


## Куда наклониться, если для поворота нужен наклон lean.
func _wanted_lean(lean: float) -> float:
	return lean + 0.1 * foot_down


func _move(delta: float) -> void:
	var front := _ground(wheelbase * 0.5)
	var rear := _ground(-wheelbase * 0.5)
	var height := NAN
	if not is_nan(front) and not is_nan(rear):
		height = (front + rear) * 0.5
	elif not is_nan(front) or not is_nan(rear):
		height = rear if is_nan(front) else front
	var slope := 0.0
	if not is_nan(front) and not is_nan(rear):
		slope = atan2(front - rear, wheelbase)
	# на склоне вниз земля уходит из-под колёс, это ещё не прыжок
	var reach := 0.1 + absf(_speed) * delta * 1.5 if _grounded else 0.0
	_grounded = not is_nan(height) and global_position.y <= height + reach and _fall >= 0.0
	if _grounded:
		_fall = 0.0
		_pitch = lerpf(_pitch, slope, 1.0 - exp(-14.0 * delta))
		global_position.y = lerpf(global_position.y, height, 1.0 - exp(-24.0 * delta))
	else:
		_fall += GRAVITY * delta
	var wanted := global_basis.z * _speed + global_basis.x * _slip
	velocity = wanted * (cos(_pitch) if _grounded else 1.0)
	velocity.y = sin(_pitch) * _speed if _grounded else -_fall
	move_and_slide()
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.y > 0.6:
			continue
		# стена гасит скорость, вдоль неё велосипед скользит
		var flat := Vector3(normal.x, 0.0, normal.z).normalized()
		wanted -= flat * minf(wanted.dot(flat), 0.0)
		_speed = minf(absf(_speed), absf(wanted.dot(global_basis.z))) * signf(_speed)
		_slip = 0.0


func _pose(delta: float) -> void:
	_crank_before = _crank
	var roll := _speed * delta / wheel
	_front.rotate_x(roll)
	_rear.rotate_x(roll)
	if _cranks:
		_turn_cranks(roll, delta)
	_bar.transform = _bar_turned(steer)
	_visual.position.y = 0.0
	_visual.rotation = Vector3(-_pitch, 0.0, -_lean)


func _turn_cranks(roll: float, delta: float) -> void:
	if pedalling:
		_crank = wrapf(_crank + maxf(roll / GEAR, delta * 2.0), -PI, PI)
	_cranks.rotation.x = _crank
	for title: String in ["PedalL", "PedalR"]:
		(_cranks.get_node(title) as Node3D).rotation.x = -_crank


## Высота опоры под точкой на расстоянии ahead от середины и left влево от неё или NAN.
func _ground(ahead: float, left := 0.0) -> float:
	var from := global_position + global_basis.z * ahead + global_basis.x * left + Vector3.UP * 0.75
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.5, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < 0.5 or hit.position.y > global_position.y + STEP + absf(ahead):
		return NAN
	return hit.position.y


## Не даёт выехать за край карты и провалиться под землю.
func _guard_map() -> void:
	var ground := transport.terrain.data.get_height(global_position)
	var far := maxf(absf(global_position.x), absf(global_position.z))
	if far > MAP_EDGE or is_nan(ground):
		global_transform = _safe
		_speed = 0.0
		_fall = 0.0
		reset_physics_interpolation()
	elif global_position.y < ground - MAX_SINK:
		global_position.y = ground + 0.1
		_fall = 0.0
	elif _grounded and far < MAP_EDGE - 15.0:
		_safe = global_transform


func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))
