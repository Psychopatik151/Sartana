class_name Moped
extends Bike
## Мопед, скутер или мотоцикл: E сесть и сойти, W газ, S тормоз и назад ногами, A/D руль,
## пробел задний тормоз с заносом, L фара. Ездит как велосипед (bike.gd), только с мотором.
##
## Где седок держит руль, куда ставит ноги, где фара и глушитель, задают пустые узлы в модели:
## Seat, GripL, GripR, PegL, PegR, Lamp, Exhaust. Колесо WheelS бывает только у коляски.

@export var second_paint: Material  # полосы и вставки, пусто: белые

const HIP_ABOVE_SEAT := 0.095
const SIDECAR_SIZE := Vector3(1.65, 0.8, 2.3)
const SMOKE := preload("res://scenes/moped_smoke.tscn")
const AUDIO := preload("res://scripts/audio/moped_audio.gd")
const LAMP_RANGE := 32.0

# для звука
var rpm := 0.0
var throttle := 0.0

var _side: Node3D  # колесо коляски
var _gear := 1
var _smoke: GPUParticles3D
var _lamp: SpotLight3D
var _audio: MopedAudio

@onready var _motor := specs as MopedSpecs
@onready var _seat: Node3D = $Visual/Model/Seat
@onready var _pegs: Dictionary[bool, Node3D] = {true: $Visual/Model/PegL, false: $Visual/Model/PegR}
@onready var _grips: Dictionary[bool, Node3D] = {true: $Visual/Model/Steer/GripL, false: $Visual/Model/Steer/GripR}


func _ready() -> void:
	wheel = _rear.position.y
	wheelbase = _bar.position.z + _front.position.z - _rear.position.z
	rider_seat = _seat.position + Vector3.UP * HIP_ABOVE_SEAT
	_side = get_node_or_null("Visual/Model/WheelS")
	if _side:
		size = SIDECAR_SIZE
		size_offset = _side.position.x * 0.36
	# скутер стоит ровно на центральной подножке, коляска на своих колёсах
	park_lean = 0.0 if _side or wheel < 0.25 else 0.13
	super()
	if _side:
		collision_layer = 1  # тяжёлый, машина его не сбивает


func _paint_for(file: String) -> Material:
	if file == "moto_paint.tres":
		return paint
	return second_paint if file == "moto_second.tres" else null


func offer() -> String:
	return "E  сесть на " + _motor.hint


func pedal_place(left: bool) -> Vector3:
	return _pegs[left].position


func grip_place(left: bool) -> Vector3:
	return _bar.transform * _grips[left].position


func mount() -> void:
	super()
	_gear = 1
	rpm = _motor.idle_rpm
	_smoke = SMOKE.instantiate()
	_smoke.position = $Visual/Model/Exhaust.position
	_visual.add_child(_smoke)
	_lamp = SpotLight3D.new()
	_lamp.rotation = Vector3(-0.09, PI, 0.0)
	_lamp.spot_range = LAMP_RANGE
	_lamp.spot_angle = 26.0
	_lamp.light_energy = 20.0
	_lamp.light_color = Color(1.0, 0.9, 0.72)
	_lamp.visible = false
	$Visual/Model/Steer/Lamp.add_child(_lamp)
	if _audio:
		_audio.queue_free()
	_audio = AUDIO.new()
	_audio.moped = self
	add_child(_audio)


func _get_off() -> void:
	await super()
	if occupied:
		return  # сойти было негде
	throttle = 0.0
	rpm = 0.0
	_smoke.queue_free()
	_lamp.queue_free()
	_audio.finish()
	_audio = null
	if _side:
		collision_layer = 1


## Коляску машина с места не сдвинет.
func knock(from: Vector3) -> void:
	if not _side:
		super(from)


func _unhandled_key_input(event: InputEvent) -> void:
	if active and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L:
		_lamp.visible = not _lamp.visible
		get_viewport().set_input_as_handled()


func _drag(speed: float) -> float:
	return 0.25 + 0.0012 * speed * speed


func _push(_sprint: bool) -> float:
	var top: float = specs.cruise_speed / 3.6
	# запас мотора тает к наибольшей скорости, на ней тяга равна сопротивлению
	var spare := clampf(1.0 - _speed / top, 0.0, 1.0)
	var power := _drag(top) * top * (1.0 + _motor.thrust * spare)
	return minf(power / maxf(_speed, 1.0), specs.acceleration)


func _pedal(gas: float, sprint: bool, skid: bool, delta: float) -> void:
	super(gas, sprint, skid, delta)
	effort = 0.0
	throttle = move_toward(throttle, 1.0 if gas > 0.0 and not skid else 0.0, delta * 5.0)
	_rev(delta)
	_smoke.amount_ratio = clampf((0.15 + 0.85 * throttle) * _motor.smoke, 0.02, 1.0)


func _rev(delta: float) -> void:
	var part := clampf(absf(_speed) / (specs.cruise_speed / 3.6), 0.0, 1.2)
	var wanted: float
	if _motor.gears == 0:
		# вариатор: под газом обороты сразу высокие, дальше растёт только скорость
		wanted = lerpf(_motor.idle_rpm, _motor.top_rpm, maxf(throttle * lerpf(0.72, 1.0, part), part * 0.6))
	else:
		var span := 1.0 / _motor.gears
		if part > span * _gear and _gear < _motor.gears:
			_gear += 1
		elif part < span * (_gear - 1) * 0.8:
			_gear -= 1
		wanted = lerpf(_motor.idle_rpm, _motor.top_rpm, maxf(clampf(part / (span * _gear), 0.0, 1.1), 0.3 * throttle))
	rpm = lerpf(rpm, wanted, 1.0 - exp(-7.0 * delta))


func _wanted_lean(lean: float) -> float:
	if not _side:
		return super(lean)
	# на трёх колёсах не наклоняется, кренится только вместе с дорогой
	foot_down = 0.0
	return _side_tilt()


func _side_tilt() -> float:
	var side := _ground(_side.position.z, _side.position.x)
	if is_nan(side):
		return 0.0
	var ahead := sin(_pitch) * _side.position.z
	return clampf(atan2(side - global_position.y - ahead, -_side.position.x), -0.3, 0.3)


func _stand() -> void:
	super()
	if _side and settled:
		_lean = _side_tilt()
		_visual.rotation.z = -_lean


func _pose(delta: float) -> void:
	super(delta)
	if _side:
		_side.rotate_x(_speed * delta / wheel)
