class_name CarPilot
extends Node
## Водитель, который сам ведёт машину по дорогам. Положите узел внутрь машины (Car) и вызывайте
## drive_to(место). Рядом с героем машина едет по-настоящему, на физике. Вдали под колёсами нет
## коллизии рельефа, поэтому там она плавно скользит по пути и почти ничего не стоит.
##
## Перед людьми и машинами тормозит. Если упёрся или застрял, сдаёт назад и ищет объезд.

signal arrived
signal hit(place: Vector3, body: Node3D)  # во что-то врезался носом

enum Mode { STOP, DRIVE, RAM, BACK }

@export var cruise_speed := 45.0  # км/ч по прямой
@export var side_grip := 3.2  # м/с², с таким ускорением проходит повороты

const PHYSICS_NEAR := 40.0  # м до героя: ближе едет на физике
const PHYSICS_FAR := 48.0  # дальше скользит; коллизия рельефа есть до 64 м
const LAZY := 180.0  # м, дальше машина двигается реже
const COMFORT := 3.5  # м/с², обычное торможение
const LOOK_TIME := 0.1  # с, как часто смотрит вперёд
const GAP := 3.0  # м, останавливается за столько до помехи
const PATIENCE := 5.0  # с, сколько ждёт, пока освободят дорогу
const STUCK_TIME := 1.6
const HARD_HIT := 2.5  # м/с, потеря скорости за кадр при ударе
const MORE_BACK := 2.5  # с, на столько дольше сдаёт назад, если нос ещё не смотрит на дорогу
const TRIES := 3  # неудачных попыток выбраться, после этого машина переставляется
const OFF_PATH_SPEED := 4.5  # м/с, так возвращается на дорогу, если съехал или стоит к ней боком
const HALF_LENGTH := 2.1

var road_map: RoadMap
var mode := Mode.STOP
var at_wheel := true  # водитель в машине и мотор работает
var gliding := false  # едет вдали от героя без физики

# то, что у героя клавиши
var gas := 0.0
var turn := 0.0
var handbrake := true

var _path := PackedVector3Array()
var _along := 0.0  # м от начала пути
var _goal := Vector3.INF
var _target := Vector3.ZERO  # во что едет при таране
var _speed_wanted := 0.0
var _look_left := 0.0
var _free := INF  # м до помехи впереди
var _waiting := 0.0
var _stuck := 0.0
var _fails := 0
var _timer := 0.0
var _reroute_left := 0.0
var _tilted := 0.0
var _back_turn := 0.0
var _was := Vector3.ZERO  # скорость в прошлом кадре
var _skip := 0
var _lag := 0.0
var _pace := 0.0  # м/с, пока скользит
var _shift := Vector3.ZERO  # на сколько машина стояла в стороне от пути, когда начала скользить
var _shape := BoxShape3D.new()
var _bumper := BoxShape3D.new()

@onready var car: Car = get_parent()


func _ready() -> void:
	car.pilot = self
	car.show_driver.call_deferred(true)
	process_physics_priority = -1  # решение нужно раньше, чем поедет машина
	_shape.size = Vector3(2.0, 1.0, 2.6)
	_bumper.size = Vector3(1.5, 0.8, 0.5)


## Едет по дорогам к ближайшему к point месту. false, если дороги туда нет.
func drive_to(point: Vector3) -> bool:
	if not _find_map():
		return false
	var path := road_map.find_path(car.global_position, point)
	if path.size() < 2:
		return false
	_goal = point
	_path = path
	_shift = Vector3.INF
	_along = 0.0
	_along = _closest_along(40.0)
	_waiting = 0.0
	_stuck = 0.0
	mode = Mode.DRIVE
	return true


func stop() -> void:
	mode = Mode.STOP
	_goal = Vector3.INF


## Глушит ход на месте, но помнит, куда ехал: back_off потом продолжит путь.
func stop_here() -> void:
	mode = Mode.STOP


## Разгоняется и едет прямо в эту точку, пока не врежется. Только рядом с героем, на физике.
func ram(point: Vector3, speed: float) -> void:
	mode = Mode.RAM
	_target = point
	_speed_wanted = speed / 3.6
	_timer = 4.0


## Сдаёт назад, потом сам едет дальше, куда ехал.
func back_off(seconds := 1.8) -> void:
	mode = Mode.BACK
	_timer = seconds
	# задом нужно повернуть так, чтобы нос вернулся к дороге
	_back_turn = 0.0
	if _path.size() > 1:
		var to := car.to_local(_point(_along + 6.0))
		_back_turn = -signf(to.x) * clampf(absf(to.x) / 3.0, 0.3, 1.0)
	if _fails % 2 == 0 and _fails > 0:
		_back_turn = -_back_turn  # в ту сторону не вышло, пробует в другую


## Ставит машину на дорогу примерно в distance метрах от near, носом вдоль дороги.
func place_on_road(near: Vector3, distance: float) -> bool:
	if not _find_map():
		return false
	var spot := road_map.random_place(near, distance * 0.85, distance * 1.2)
	return spot != Vector3.INF and _put(spot)


## Где машина едет по своему пути, для тех, кто выбирает место впереди.
func point_ahead(distance: float) -> Vector3:
	return _point(_along + distance) if _path.size() > 1 else car.global_position


func distance_to_hero() -> float:
	var hero := car.terrain.collision_target as Node3D
	return car.global_position.distance_to(hero.global_position) if hero else INF


func _find_map() -> bool:
	if not road_map:
		road_map = get_tree().get_first_node_in_group(&"road_map")
	return road_map != null and road_map.ready_to_use


func _physics_process(delta: float) -> void:
	var away := distance_to_hero()
	if gliding != (away > (PHYSICS_NEAR if gliding else PHYSICS_FAR)):
		_set_gliding(not gliding)
	if gliding:
		_lag += delta
		_skip = (_skip + 1) % 6
		if away < LAZY or _skip == 0:
			_glide(_lag)
			_lag = 0.0
		return
	_watch_hits()
	_rescue(delta)
	match mode:
		Mode.STOP:
			gas = 0.0
			turn = 0.0
			handbrake = car.linear_velocity.length() < 1.0
			if not handbrake:
				_follow_speed(0.0)
		Mode.DRIVE:
			handbrake = false
			_along = _closest_along(8.0)
			_look(delta)
			_follow_speed(_allowed_speed())
			_steer_to(_point(_along + 3.5 + absf(car.forward_speed()) * 0.45))
			_check_progress(delta)
		Mode.RAM:
			handbrake = false
			_timer -= delta
			_follow_speed(_speed_wanted)
			_steer_to(_target)
			if _timer <= 0.0:
				_resume()
		Mode.BACK:
			_back(delta)
	_was = car.linear_velocity


# --- управление ---

## Сколько можно ехать сейчас: впереди повороты, помехи и конец пути.
func _allowed_speed() -> float:
	var best := cruise_speed / 3.6
	var left := _length() - _along
	best = minf(best, sqrt(2.0 * COMFORT * maxf(left - 0.5, 0.0)))
	if _is_off_path():
		best = minf(best, OFF_PATH_SPEED)
	if _free < INF:
		best = minf(best, sqrt(2.0 * COMFORT * maxf(_free - GAP, 0.0)))
	for ahead: float in [0.0, 6.0, 12.0, 20.0, 28.0]:
		var a := _point(_along + ahead)
		var b := _point(_along + ahead + 4.0)
		var c := _point(_along + ahead + 8.0)
		var bend := absf(Vector2(b.x - a.x, b.z - a.z).angle_to(Vector2(c.x - b.x, c.z - b.z))) / 4.0
		if bend > 0.005:
			best = minf(best, sqrt(side_grip / bend + 2.0 * COMFORT * ahead))
	return best


func _follow_speed(wanted: float) -> void:
	var error := wanted - car.forward_speed()
	if error > 0.0:
		gas = clampf(error * 0.5, 0.0, 1.0)
	elif error > -0.7 and wanted > 0.5:
		gas = 0.0  # накат
	else:
		gas = clampf(error * 0.25, -1.0, -0.1) if car.forward_speed() > 0.3 else 0.0


func _steer_to(point: Vector3) -> void:
	var to := car.to_local(point)
	var away := Vector2(to.x, to.z).length()
	if away < 0.5:
		return
	var angle := atan(2.0 * 2.46 * (to.x / away) / away)
	if to.z < 0.0:
		angle = signf(to.x) * 1.0  # цель позади: самый крутой поворот
	turn = clampf(angle / car.steer_limit(car.forward_speed()), -1.0, 1.0)


func _back(delta: float) -> void:
	_timer -= delta
	handbrake = false
	turn = _back_turn
	var behind := _is_touching(-1.0)
	gas = -0.5 if car.forward_speed() > -2.5 else 0.0
	if behind:
		gas = 1.0 if car.forward_speed() < -0.3 else 0.0
		_timer -= delta  # сзади кто-то есть, ждать долго не будет
	if _timer <= 0.0 and (_timer < -MORE_BACK or behind or _is_facing_path()):
		_resume()


## Можно ли уже ехать вперёд, или нос всё ещё смотрит в забор.
func _is_facing_path() -> bool:
	var to := car.to_local(_point(_closest_along(8.0) + 7.0))
	return absf(atan2(to.x, to.z)) < deg_to_rad(55.0)


func _resume() -> void:
	_stuck = 0.0
	_waiting = 0.0
	if _goal == Vector3.INF:
		mode = Mode.STOP
	elif not drive_to(_goal):
		mode = Mode.STOP
		arrived.emit()  # туда уже не доехать, пусть выберут другое место


# --- помехи ---

## Смотрит вдоль пути, нет ли людей, машин и стен.
func _look(delta: float) -> void:
	_look_left -= delta
	if _look_left > 0.0:
		return
	_look_left = LOOK_TIME
	_free = INF
	# прямо перед бампером: машина могла встать не вдоль пути
	if not gliding and _is_touching(1.0):
		_free = 0.0
		return
	var speed := maxf(car.forward_speed(), 0.0)
	var reach := HALF_LENGTH + GAP + speed * speed / (2.0 * COMFORT) + speed * 0.4
	# съехал с пути: важно и то, что прямо по ходу, хотя бы на тормозной путь
	if _is_off_path():
		var far := HALF_LENGTH + 2.0
		while far < reach - GAP + 1.0:
			if _look_at(car.global_transform.translated_local(Vector3(0.0, 0.0, far))):
				_free = far - HALF_LENGTH - 1.3
				return
			far += 2.4
	var at := HALF_LENGTH + 1.4
	while at < reach + 1.5:
		var here := _point(_along + at)
		var next := _point(_along + at + 1.0)
		if here.distance_to(next) > 0.1:
			here.y = car.global_position.y + (here.y - _point(_along).y)
			if _look_at(Transform3D(Basis.looking_at(here - next), here), gliding):
				_free = at - HALF_LENGTH - 1.3
				return
		at += 2.4


## Есть ли что-то у самого бампера, спереди (1) или сзади (-1). Уже машины: вдоль забора проехать можно.
func _is_touching(side: float) -> bool:
	return _look_at(car.global_transform.translated_local(Vector3(0.0, 0.0, side * (HALF_LENGTH + 0.2))), false, _bumper)


func _is_off_path() -> bool:
	if gliding:
		return false
	var to := car.to_local(_point(_along + 5.0))
	return _flat(_point(_along) - car.global_position) > 1.5 or absf(atan2(to.x, to.z)) > deg_to_rad(40.0)


## Есть ли что-то в коробке перед машиной. moving: только люди и машины, без стен.
func _look_at(place: Transform3D, moving := false, shape := _shape) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = place.translated(Vector3.UP * 1.05)
	query.collision_mask = 1
	query.exclude = [car.get_rid()]
	for found in car.get_world_3d().direct_space_state.intersect_shape(query, 6):
		var body: Object = found.collider
		if body is AnimatableBody3D or body is CharacterBody3D or body is RigidBody3D:
			return true
		if not moving and body is StaticBody3D:
			return true
	return false


func _check_progress(delta: float) -> void:
	if _length() - _along < 1.5:
		mode = Mode.STOP
		_goal = Vector3.INF
		_fails = 0
		arrived.emit()
		return
	var slow := absf(car.forward_speed()) < 0.6
	if _free < GAP + 1.0 and slow:
		_waiting += delta * (2.5 if _free == 0.0 else 1.0)
		if _waiting > PATIENCE:
			_give_up()
	elif slow and gas > 0.1:
		_stuck += delta
		if _stuck > STUCK_TIME:
			_give_up()
	else:
		_waiting = 0.0
		_stuck = 0.0
		if car.forward_speed() > 4.0:
			_fails = 0
	# выкинуло с дороги: прокладывает путь заново
	_reroute_left -= delta
	if _reroute_left <= 0.0 and not slow and _flat(_point(_along) - car.global_position) > 9.0:
		_reroute_left = 2.0
		_resume()


## Дальше не проехать: назад и в объезд. Если не выходит раз за разом, встаёт на дорогу неподалёку.
func _give_up() -> void:
	_fails += 1
	if _fails > (0 if gliding else TRIES) and not _is_seen() or _fails > TRIES * 2:
		_fails = 0
		place_on_road(car.global_position, 30.0)
		_resume()
		return
	road_map.avoid(_point(_along + 6.0))
	if gliding:  # вдали от героя разворот никто не увидит
		_resume()
		return
	back_off(1.5 + 0.5 * _fails)


func _is_seen() -> bool:
	var camera := car.get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(car.global_position)


## Перевернулся, лежит на боку или провалился.
func _rescue(delta: float) -> void:
	_tilted = _tilted + delta if car.global_basis.y.y < 0.5 else 0.0
	var land := car.terrain.data.get_height(car.global_position)
	if _tilted > 3.0 or (not is_nan(land) and car.global_position.y < land - 2.0):
		_tilted = 0.0
		car.put_on_wheels(car.global_position)


## Резкая потеря скорости это удар. Что именно впереди, видно лучом.
func _watch_hits() -> void:
	var ahead := car.global_basis.z
	var before := _was.dot(ahead)
	if before < 4.0 or before - car.linear_velocity.dot(ahead) < HARD_HIT:
		return
	var space := car.get_world_3d().direct_space_state
	for side: float in [0.0, 0.7, -0.7]:
		var from := car.to_global(Vector3(side, 0.6, 1.0))
		var ray := PhysicsRayQueryParameters3D.create(from, from + _was.normalized() * 3.2, 1, [car.get_rid()])
		var found := space.intersect_ray(ray)
		if found:
			hit.emit(found.position, found.collider)
			return
	# задел углом, луч прошёл мимо
	var nose := car.to_global(Vector3(0.0, 0.7, HALF_LENGTH))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.transform = Transform3D(car.global_basis, nose)
	query.collision_mask = 1
	query.exclude = [car.get_rid()]
	var touched := space.intersect_shape(query, 1)
	hit.emit(nose, touched[0].collider if touched else null)


# --- вдали от героя ---

func _set_gliding(on: bool) -> void:
	gliding = on
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	if on:
		_pace = maxf(car.forward_speed(), 0.0)
		_shift = Vector3.INF
		car.freeze = true
		gas = 0.0
		if mode == Mode.RAM or mode == Mode.BACK:
			_resume()
		return
	car.freeze = false
	car.sleeping = false
	car.linear_velocity = car.global_basis.z * _pace
	car.angular_velocity = Vector3.ZERO
	_was = car.linear_velocity


func _glide(delta: float) -> void:
	var wanted := 0.0
	if mode == Mode.DRIVE:
		_look(delta)
		wanted = _allowed_speed()
	_pace = move_toward(_pace, wanted, (2.5 if wanted > _pace else 6.0) * delta)
	car.throttle = 0.4 if wanted > _pace else 0.0
	car.linear_velocity = car.global_basis.z * _pace
	car.glide(delta)
	if mode != Mode.DRIVE:
		return
	_along += _pace * delta
	_stand_on_path(delta)
	_check_progress(delta)


## Ставит машину на путь в месте _along: высота и наклон по дороге.
func _stand_on_path(delta: float) -> void:
	var back := _point(_along - 1.25)
	var front := _point(_along + 1.25)
	if back.distance_to(front) < 0.5:
		return
	back.y = _ground(back)
	front.y = _ground(front)
	var at := (back + front) * 0.5
	if _shift == Vector3.INF:
		_shift = (car.global_position - at) * Vector3(1.0, 0.0, 1.0)
	_shift = _shift.move_toward(Vector3.ZERO, _pace * 0.15 * delta)
	var facing := Basis.looking_at(back - front)
	car.global_transform = Transform3D(
			car.global_basis.orthonormalized().slerp(facing, 1.0 - exp(-4.0 * delta)), at + _shift)


func _ground(at: Vector3) -> float:
	var land := road_map.height(at, [car.get_rid()])
	return car.global_position.y if is_nan(land) else land


func _put(spot: Vector3) -> bool:
	var exits := Array(road_map.exits(spot)).filter(func(to: Vector3) -> bool: return _flat(to - spot) > 1.0)
	if exits.is_empty():
		return false
	var land := road_map.height(spot, [car.get_rid()])
	if is_nan(land):
		return false
	spot.y = land
	var facing := Basis.looking_at(spot - Vector3(exits[0].x, spot.y, exits[0].z))
	if distance_to_hero() < INF and _look_at(Transform3D(facing, spot)):
		return false
	car.global_transform = Transform3D(facing, spot)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	_pace = 0.0
	_was = Vector3.ZERO
	return true


# --- путь ---

func _length() -> float:
	return (_path.size() - 1) * 2.0


## Точки пути стоят почти ровно через 2 м.
func _point(along: float) -> Vector3:
	if _path.is_empty():
		return car.global_position
	var step := clampf(along / 2.0, 0.0, _path.size() - 1.0)
	var i := mini(int(step), _path.size() - 2)
	return _path[maxi(i, 0)].lerp(_path[mini(i + 1, _path.size() - 1)], step - i)


func _closest_along(reach: float) -> float:
	var best := _along
	var least := INF
	var at := maxf(_along - 2.0, 0.0)
	while at <= minf(_along + reach, _length()):
		var away := _flat(_point(at) - car.global_position)
		if away < least:
			least = away
			best = at
		at += 0.5
	return best


func _flat(to: Vector3) -> float:
	return Vector2(to.x, to.z).length()
