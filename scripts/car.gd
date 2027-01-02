class_name Car
extends VehicleBody3D
## Машина, в которую можно сесть: E сесть и выйти, W газ, S тормоз и задний ход, A/D руль,
## пробел ручник, V вид из салона, L фары, R поставить на колёса, держать R починить. Нос смотрит по +Z.
##
## Подвеску считает VehicleBody3D, а сцепление шин эта программа: так машина поворачивает
## на любой скорости и управляемо идёт боком. Числа каждой модели лежат в specs.

@export var terrain: Terrain3D  # рельеф: коллизия земли следует за машиной, пока в ней едут
@export var player: Player
@export var specs: CarSpecs  # характеристики этой модели, файл в assets/cars
@export var mouse_sensitivity := 0.002
@export var available := true  # герой может сесть; запертую машину откроет available = true
@export var paint: Material  # другой цвет кузова вместо общего материала car_paint
@export var driver_model: PackedScene  # кто за рулём, пусто: герой

const REACH := 1.6  # м от кузова, с которых можно сесть
const EXIT_SPEED := 2.0
const MAP_EDGE := 2030.0
const MAX_SINK := 3.0
const MAX_FALL := 40.0
const WHEELS := ["FL", "FR", "RL", "RR"]
const STEERING_RATIO := 4.0  # во сколько раз руль крутится больше колёс
const LOOK_RETURN := 1.5  # через столько секунд без мыши камера встаёт за машиной
const FOV := 60.0
const FOV_SPEED := 10.0  # на скорости обзор шире, так она лучше чувствуется
const GRAVITY := 9.8
const SLIDING_GRIP := 0.85  # доля сцепления у шины, которая уже скользит
const ROLLING := 0.25  # м/с², накат без газа
const STICK_SPEED := 3.0  # м/с, медленнее шины просто держат машину на месте
const DRIFT_SPEED := 4.0  # м/с, медленнее заноса нет
const KERB_GIVE := 0.5  # какую долю удара о бордюр кузов получает сразу, остальное съедают шина и пружина
const REPAIR_HOLD := 1.5  # с, сколько держать R, чтобы починить машину

var transport: Transport  # решает, что герою ближе: машина или велосипед; без него машина работает сама
var occupied := false
var active := false  # машина слушает клавиши и показывает свою камеру
var pilot: CarPilot  # если машину ведёт житель, герой в неё не сядет

# для звука и дыма
var rpm := 0.0
var throttle := 0.0
var skid := 0.0  # 0 шины держат, 1 полный занос

var damage: CarDamage  # вмятины, стёкла, мотор
var lights: CarLights

var _steer := 0.0
var _slide := 0.0  # 0 задние шины держат, 1 сорваны ручником
var _course := 0.0  # куда едет машина
var _path := 0.0  # рад/с, как быстро это направление меняется
var _gear := 0
var _box: AABB  # габариты кузова
var _wheelbase := 2.4
var _wheels: Array[VehicleWheel3D] = []
var _contacts: Array[Vector3] = []  # где колёса касались земли на прошлом шаге
var _shake := 0.0
var _repairing := 0.0
var _smoke: Array[GPUParticles3D] = []
var _still := 0.0
var _look_idle := 10.0
var _inside := false
var _zoom := 6.3
var _cabin_look := Vector2.ZERO
var _safe := Transform3D.IDENTITY
var _grip := 1.0  # 1 сухая дорога, на мокрой меньше
var _weather: Weather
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
	mass = specs.mass
	continuous_cd = true  # на скорости иначе проскакивает низкие стенки
	physics_material_override = PhysicsMaterial.new()
	rpm = specs.idle_rpm
	_steering_rest = _steering_wheel.basis
	_arm.add_excluded_object(get_rid())
	_rig.top_level = true
	_rig.rotation = Vector3(-0.22, rotation.y + PI, 0.0)
	for title: String in WHEELS:
		# в модели колёса лежат рядом с кузовом, а крутить их должна физика
		var wheel: Node3D = _model.get_node("Wheel" + title)
		wheel.reparent(get_node(title), false)
		wheel.transform = Transform3D.IDENTITY
		var place: VehicleWheel3D = get_node(title)
		place.wheel_friction_slip = 0.0  # сцепление считает _tyre
		place.suspension_stiffness = specs.spring
		place.damping_compression = specs.damping * 0.7
		place.damping_relaxation = specs.damping
		_wheels.append(place)
		_contacts.append(Vector3.INF)
	_wheelbase = _wheels[0].position.z - _wheels[2].position.z
	for shape: CollisionShape3D in find_children("*", "CollisionShape3D", false):
		var part := shape.transform * shape.shape.get_debug_mesh().get_aabb()
		_box = _box.merge(part) if _box.has_volume() else part
	_smoke.assign([$SmokeL, $SmokeR])
	_prepare_brake_light()
	damage = preload("res://scenes/car_damage.tscn").instantiate()
	add_child(damage)
	lights = preload("res://scenes/car_lights.tscn").instantiate()
	add_child(lights)
	add_child(preload("res://scenes/car_exhaust.tscn").instantiate())
	_repaint()
	var lights := Headlights.new()
	lights.setup(self, Vector3(0.0, 1.15, _box.end.z + 0.05))
	add_child(lights)
	_driver.visible = false
	_driver.seat(driver_model if driver_model else load(player.get_node("Visual/Model").scene_file_path))
	_hint.text = ""


## Скорость вперёд в м/с, назад отрицательная.
func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


## Работает ли мотор: за рулём герой или житель.
func is_running() -> bool:
	return occupied or (pilot != null and pilot.at_wheel)


## Показывает или прячет водителя.
func show_driver(on: bool) -> void:
	_driver.visible = on
	_driver.set_process(on)


## Самый большой угол колёс на этой скорости, рад. Больше шины всё равно не держат.
func steer_limit(speed: float) -> float:
	var back := speed < 0.0  # задом рулят колёса, которые сзади по ходу: без запаса машину закрутит
	var pull := specs.front_grip * _grip * GRAVITY * (0.4 if back else 1.0)
	var needed := atan(_wheelbase * pull / maxf(speed * speed, 1.0))
	return minf(deg_to_rad(specs.steer_angle), needed + (0.0 if back else deg_to_rad(specs.slip_angle)))


## Машину двигают по дороге без физики: мотор звучит, колёса крутятся.
func glide(delta: float) -> void:
	var speed := forward_speed()
	_update_rpm(speed, delta)
	skid = 0.0
	for wheel in _wheels:
		wheel.position.y = wheel.wheel_radius
		(wheel.get_child(0) as Node3D).rotate_x(speed / wheel.wheel_radius * delta)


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
			elif _can_enter() and available:
				_enter()
			else:
				return
			get_viewport().set_input_as_handled()
			return
		if active and event.physical_keycode == KEY_V:
			_inside = not _inside
			_cabin_look = Vector2.ZERO
			_use_camera()
		elif active and event.physical_keycode == KEY_R:
			put_on_wheels(global_position)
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
			_zoom = maxf(_zoom * 0.9, 4.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom / 0.9, 14.0)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if pilot and pilot.gliding:
		return
	var speed := forward_speed()
	var gas := 0.0
	var turn := 0.0
	var handbrake := true  # пустая машина стоит на ручнике
	if active:
		gas = _axis(KEY_S, KEY_W) + _axis(KEY_DOWN, KEY_UP) * Player.arrows
		turn = _axis(KEY_D, KEY_A) + _axis(KEY_RIGHT, KEY_LEFT) * Player.arrows
		handbrake = Input.is_physical_key_pressed(KEY_SPACE)
	elif pilot:
		gas = pilot.gas
		turn = pilot.turn
		handbrake = pilot.handbrake
	_drive(clampf(gas, -1.0, 1.0), clampf(turn, -1.0, 1.0), handbrake, speed, delta)
	# севшая на брюхо машина должна суметь съехать сама
	physics_material_override.friction = 0.3 if is_running() and linear_velocity.length() < 4.0 else 1.0
	_park(delta)
	if occupied:
		_guard_map()


func _drive(gas: float, turn: float, handbrake: bool, speed: float, delta: float) -> void:
	if not _weather:
		_weather = get_tree().get_first_node_in_group(&"weather")
	_grip = _weather.grip(specs.wet_grip) if _weather else 1.0
	var braking := gas * speed < 0.0 and absf(speed) > 0.1
	var force := 0.0
	throttle = 0.0 if braking else absf(gas)
	if not braking:
		force = gas * minf(specs.drive_force, specs.power / maxf(absf(speed), 1.0)) * damage.power()
		if gas < 0.0:
			force *= clampf((1.0 - absf(speed) * 3.6 / specs.reverse_speed) * 4.0, 0.0, 1.0)
	var top := specs.max_speed / 3.6
	apply_central_force(-linear_velocity * linear_velocity.length() * specs.power / pow(top, 3.0))

	# угол между тем, куда смотрит нос, и тем, куда машина едет; в левом заносе он отрицательный
	var drifting := 0.0
	if speed > DRIFT_SPEED:
		drifting = atan2(linear_velocity.dot(global_basis.x), speed)
	_update_slide(gas, turn, handbrake, speed, drifting, delta)
	_turn_wheels(turn, speed, drifting, delta)

	var stop := 0.0
	if braking or (is_zero_approx(gas) and absf(speed) < 1.0):  # на склоне без газа машина стоит
		stop = specs.braking * _grip * (absf(gas) if braking else 1.0)
	elif is_zero_approx(gas):
		stop = ROLLING
	var worst := 0.0
	for i in _wheels.size():
		_climb(i)
		var rear := i > 1
		var share := (specs.rear_drive if rear else 1.0 - specs.rear_drive) * 0.5
		var locked := handbrake and rear
		worst = maxf(worst, _tyre(_wheels[i], rear, 0.0 if locked else force * share, stop, locked, delta))
	if not _on_ground() and linear_velocity.length() < 1.5 and global_basis.y.y > 0.3:
		# все колёса висят, машина лежит на днище: помогаем ей сползти
		apply_central_force(global_basis.z * gas * mass * GRAVITY * 0.5)
	_balance(turn, drifting, delta)
	skid = move_toward(skid, worst, delta * 6.0)
	_update_rpm(speed, delta)
	_brake_light.emission_energy_multiplier = 2.5 if is_running() and (braking or handbrake) else (0.7 if lights.mode > 0 else 0.0)


## Ручник срывает заднюю ось. Дальше занос держится, пока нажаты газ и поворот.
func _update_slide(gas: float, turn: float, handbrake: bool, speed: float, drifting: float, delta: float) -> void:
	if speed < DRIFT_SPEED:
		_slide = 0.0
	elif handbrake:
		# прямо ручник только тормозит, срывает он в повороте
		if not is_zero_approx(turn) or absf(drifting) > deg_to_rad(specs.slip_angle):
			_slide = 1.0
	else:
		var sideways := clampf(absf(drifting) / deg_to_rad(specs.drift_angle * 0.4), 0.0, 1.0)
		var into := drifting * turn < 0.0  # руль повёрнут туда же, куда идёт занос
		var held := specs.drift_hold * sideways if gas > 0.0 and into else 0.0
		_slide = move_toward(_slide, minf(held, _slide), delta / specs.drift_recovery)


## Колёса сами доворачивают в сторону движения, поэтому в заносе не нужно ловить машину рулём.
## Нажатая клавиша добавляет угол, при котором шины держат лучше всего, и не больше.
func _turn_wheels(turn: float, speed: float, drifting: float, delta: float) -> void:
	var lock := deg_to_rad(specs.steer_angle)
	_steer = move_toward(_steer, clampf(drifting + turn * steer_limit(speed) + damage.pull, -lock, lock), specs.steer_rate * delta)
	steering = _steer
	_steering_wheel.basis = _steering_rest * Basis(Vector3.UP, _steer * STEERING_RATIO)
	_driver.turn = _steer * STEERING_RATIO


## Сила одной шины. Возвращает, насколько она скользит, от 0 до 1.
func _tyre(wheel: VehicleWheel3D, rear: bool, force: float, stop: float, locked: bool, delta: float) -> float:
	if not wheel.is_in_contact():
		return 0.0
	var up := wheel.get_contact_normal()
	var ahead := global_basis.z if rear else global_basis.z.rotated(global_basis.y, _steer)
	ahead = ahead.slide(up).normalized()
	var left := up.cross(ahead)
	var center := to_global(center_of_mass)
	var arm := wheel.get_contact_point() - center
	if arm.length() > 5.0:
		return 0.0  # машину только что переставили, колесо помнит старую точку
	var velocity := linear_velocity + angular_velocity.cross(arm)
	var along := velocity.dot(ahead)
	var across := velocity.dot(left)

	var share := mass / _wheels.size()
	var grip := specs.front_grip
	if rear:
		grip = specs.rear_grip * lerpf(1.0, specs.drift_grip, _slide)
	var most := share * GRAVITY * grip * _grip

	# вдоль: мотор или тормоз; тормоз не сильнее, чем нужно для остановки
	var slope := Vector3.DOWN * GRAVITY * share
	var to_stop := -along * share / delta * 0.5 - slope.dot(ahead)
	var push := force
	if locked:
		push = clampf(to_stop, -most * 0.7, most * 0.7)
	elif stop > 0.0:
		push = clampf(to_stop, -stop * share, stop * share)

	# поперёк: чем больше увод, тем сильнее держит шина, пока не сорвётся
	var slip := atan2(absf(across), maxf(absf(along), 1.0)) / deg_to_rad(specs.slip_angle)
	var curve := sin(slip * PI * 0.5) if slip < 1.0 else lerpf(1.0, SLIDING_GRIP, smoothstep(1.0, 4.0, slip))
	var to_hold := -across * share / delta * 0.4 - slope.dot(left)
	var hold := -signf(across) * minf(most * curve, absf(across) * share / delta * 0.4)
	hold = lerpf(clampf(to_hold, -most, most), hold, smoothstep(STICK_SPEED * 0.5, STICK_SPEED, absf(along)))
	# шина, занятая тормозом или тягой, вбок держит хуже
	hold *= sqrt(1.0 - pow(minf(absf(push) / most, 0.8), 2.0))

	# силу прикладываем почти на высоте центра масс, иначе машина опрокинется
	arm -= global_basis.y * arm.dot(global_basis.y) * (1.0 - specs.body_roll)
	apply_force(ahead * push + left * hold, center + arm - global_position)
	var fast := smoothstep(2.0, 6.0, velocity.length())
	return fast * maxf(smoothstep(1.3, 3.5, slip) * (1.0 if rear else 0.5), 1.0 if locked else 0.0)


## Наезд на бордюр или лежачего полицейского. Колесо упирается в край и получает толчок назад и вверх:
## шагом машина переваливается, на скорости её бьёт и подбрасывает.
func _climb(i: int) -> void:
	var wheel := _wheels[i]
	var before := _contacts[i]
	if not wheel.is_in_contact():
		_contacts[i] = Vector3.INF
		return
	var now := wheel.get_contact_point()
	_contacts[i] = now
	var step := now - before
	if before == Vector3.INF or step.length() > 1.5:
		return
	var rise := step.dot(global_basis.y)
	var along := step - global_basis.y * rise
	var run := along.length()
	var speed := linear_velocity.slide(global_basis.y).length()
	if rise < 0.015 or speed < 0.4 or rise < run * 0.1:
		return
	var ahead := along / run if run > 0.01 else linear_velocity.slide(global_basis.y).normalized()
	# у отвесного края колесо касается его боком, у пологого горба ход вверх виден по самому подъёму
	var lean := rise / sqrt(rise * rise + run * run)
	var low := before + global_basis.y * rise * 0.5
	var ray := PhysicsRayQueryParameters3D.create(low - ahead * 0.05, low + ahead * (run + 0.1), 1, [get_rid()])
	var edge := get_world_3d().direct_space_state.intersect_ray(ray)
	if not edge.is_empty() and absf(edge.normal.dot(global_basis.y)) < 0.4:
		var part := clampf(1.0 - rise / wheel.wheel_radius, 0.0, 1.0)
		lean = sqrt(1.0 - part * part)
	var share := mass / _wheels.size()
	var back := share * speed * lean * KERB_GIVE
	# заехать наверх не бесплатно: на подъём уходит скорость
	var toll := minf(share * GRAVITY * rise / speed, share * speed * 0.9)
	var push := -ahead * (back * lean * 0.5 + toll) + global_basis.y * back * sqrt(1.0 - lean * lean) * lerpf(0.9, 0.25, lean)
	apply_impulse(push, now + global_basis.y * 0.2 - global_position)
	var jolt := speed * lean * 0.5
	if jolt > 0.5:
		shake(jolt * 0.05)
		damage.thump(now, jolt)
	if jolt > 6.0:  # на такой скорости гнутся диски и рычаги
		damage.health = maxf(damage.health - 0.03, 0.0)
		damage.pull = clampf(damage.pull + randf_range(-0.012, 0.012), -0.035, 0.035)


## Трясёт камеру, force 1 это очень сильный удар.
func shake(force: float) -> void:
	_shake = clampf(maxf(_shake, force), 0.0, 1.0)


## Помогает держать угол. В заносе клавиша поворота разворачивает машину боком, отпущенная
## выравнивает. Без ручника задняя часть далеко не уходит, даже если резко крутить руль на скорости.
func _balance(turn: float, drifting: float, delta: float) -> void:
	var course := atan2(linear_velocity.x, linear_velocity.z)
	var path := clampf(wrapf(course - _course, -PI, PI) / delta, -3.0, 3.0)
	_course = course
	_path = lerpf(_path, path, 1.0 - exp(-12.0 * delta))
	if not _on_ground() and global_basis.y.y > 0.3:  # в воздухе выравнивается, чтобы сесть на колёса
		var level := global_basis.y.cross(Vector3.UP) * 8.0 - angular_velocity * 3.0
		apply_torque((level - global_basis.y * level.dot(global_basis.y)) * mass * 1.6)
	if absf(linear_velocity.dot(global_basis.z)) < DRIFT_SPEED or not _on_ground(2):
		return
	var spin := angular_velocity.dot(global_basis.y)
	var calm := deg_to_rad(specs.slip_angle) * 0.6
	var excess := drifting - clampf(drifting, -calm, calm)
	var grip_help := excess * 30.0 + (_path - spin) * (4.0 if excess != 0.0 else 0.0)
	var slide_help := (_path + (turn * deg_to_rad(specs.drift_angle) + drifting) * 3.0 - spin) * 9.0
	var inertia := mass * 1.6  # кг·м², у легковых машин примерно столько
	apply_torque(global_basis.y * clampf(lerpf(grip_help, slide_help, _slide), -14.0, 14.0) * inertia)


func _update_rpm(speed: float, delta: float) -> void:
	var shaft := absf(speed) / _wheels[2].wheel_radius * specs.final_drive * 60.0 / TAU
	if shaft * specs.gears[_gear] > specs.shift_rpm and _gear < specs.gears.size() - 1 and speed > 0.0:
		_gear += 1
	elif _gear > 0 and shaft * specs.gears[_gear - 1] < specs.shift_rpm * 0.75:
		_gear -= 1
	var wanted := maxf(shaft * specs.gears[_gear], specs.idle_rpm * (1.0 + throttle * 0.8))
	wanted = minf(wanted + _slide * throttle * 900.0, specs.shift_rpm * 1.1)
	rpm = lerpf(rpm, wanted, 1.0 - exp(-9.0 * delta))


func _on_ground(from := 0) -> bool:
	return _wheels.slice(from).any(func(wheel: VehicleWheel3D) -> bool: return wheel.is_in_contact())


## Остановившуюся пустую машину закрепляет: без игрока рядом у земли под ней нет коллизии.
func _park(delta: float) -> void:
	if is_running() or freeze:
		return
	_still = _still + delta if _on_ground() and linear_velocity.length() < 0.05 else 0.0
	if _still > 0.5:
		freeze = true
		skid = 0.0


func _process(delta: float) -> void:
	var near := _can_enter()
	_hint.visible = near or (active and _hint.text != "")
	if near:
		_hint.text = "E  сесть в машину" if available else "Машина заперта"
	elif active and global_basis.y.y < 0.3:
		_hint.text = "R  поставить на колёса"
	elif active and (absf(forward_speed()) < EXIT_SPEED or _hint.text.begins_with("R")):
		_hint.text = ""
	for i in 2:
		_smoke[i].emitting = skid > 0.3 and _wheels[i + 2].is_in_contact()
		_smoke[i].amount_ratio = clampf(skid, 0.1, 1.0)
	if not active:
		return
	var body := get_global_transform_interpolated()
	_rig.global_position = body.origin + Vector3.UP * 1.25
	_arm.spring_length = lerpf(_arm.spring_length, _zoom, 1.0 - exp(-10.0 * delta))
	var wide := FOV + FOV_SPEED * minf(linear_velocity.length() / 40.0, 1.0)
	_chase.fov = lerpf(_chase.fov, wide, 1.0 - exp(-3.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * 1.8)
	var camera := _cabin if _inside else _chase
	camera.h_offset = randf_range(-0.12, 0.12) * _shake * _shake
	camera.v_offset = randf_range(-0.12, 0.12) * _shake * _shake
	_update_repair(delta)
	_look_idle += delta
	if _look_idle > LOOK_RETURN and absf(forward_speed()) > 2.0:
		var ahead := linear_velocity  # в заносе видно, куда машина едет, а не куда смотрит нос
		var ease_out := 1.0 - exp(-3.0 * delta)
		_rig.rotation.y = lerp_angle(_rig.rotation.y, atan2(-ahead.x, -ahead.z), ease_out)
		_rig.rotation.x = lerpf(_rig.rotation.x, -0.22, ease_out)
	_cabin.rotation = Vector3(_cabin_look.y, PI + _cabin_look.x, 0.0)


## Пока в посёлке нет автомеханика, разбитую машину чинит долгое нажатие R.
func _update_repair(delta: float) -> void:
	_repairing = _repairing + delta if Input.is_physical_key_pressed(KEY_R) else 0.0
	if _repairing > REPAIR_HOLD:
		_repairing = -INF  # один раз за нажатие
		damage.repair()


func _can_enter() -> bool:
	if occupied or pilot or not player or not player.active or (transport and transport.offered != self):
		return false
	return distance_to(player.global_position) < REACH


## Сколько метров от кузова до человека или предмета, стоящего в точке place.
func distance_to(place: Vector3) -> float:
	var at := to_local(place + Vector3.UP * 0.9) - _box.get_center()
	return (at.abs() - _box.size * 0.5).max(Vector3.ZERO).length()


func _enter() -> void:
	occupied = true
	freeze = false
	sleeping = false
	_still = 0.0
	damage.prepare()
	player.set_riding(true)
	terrain.collision_target = self
	_driver.visible = true
	_rig.rotation = Vector3(-0.22, atan2(-global_basis.z.x, -global_basis.z.z), 0.0)
	set_active(true)


## Ставит машину туда, где её сохранили. Пустая сразу закреплена, иначе упадёт: земли под ней ещё нет.
func restore(at: Transform3D, with_hero: bool) -> void:
	global_transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_safe = at
	freeze = not with_hero
	reset_physics_interpolation()
	if with_hero:
		player.global_position = at.origin
		_enter()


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
	var door := _box.end.x + 0.55
	for side: Vector3 in [Vector3(door, 0, 0.1), Vector3(-door, 0, 0.1),
			Vector3(0, 0, _box.position.z - 0.65), Vector3(0, 0, _box.end.z + 0.65)]:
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
		put_on_wheels(_safe.origin, _safe.basis)
	elif global_position.y < ground - MAX_SINK or global_position.y > ground + MAX_FALL:
		put_on_wheels(global_position)
	elif global_basis.y.y > 0.8 and maxf(absf(global_position.x), absf(global_position.z)) < MAP_EDGE - 15.0:
		_safe = global_transform


## Ставит машину на колёса в точке at, носом вдоль facing.z.
func put_on_wheels(at: Vector3, facing := global_basis) -> void:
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


func _repaint() -> void:
	if not paint:
		return
	for node: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			if node.mesh.surface_get_material(i).resource_path.get_file().begins_with("car_paint"):
				node.set_surface_override_material(i, paint)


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
