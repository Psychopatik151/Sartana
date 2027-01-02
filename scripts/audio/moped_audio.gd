class_name MopedAudio
extends Node3D
## Звук мопеда: запуск, мотор, шорох колёс, занос. Появляется, когда герой сел, и исчезает, когда заглох.
## Записи и обороты, на которых они сделаны, лежат в specs мопеда.

const START_TIME := 0.7
const ROAD := preload("res://assets/audio/car/road_roll.wav")
const SKID := preload("res://assets/audio/car/skid.wav")

var moped: Moped

var _age := 0.0
var _power := 0.0
var _load := 0.0
var _off := false
var _loops: Array[AudioStreamPlayer3D] = []
var _road: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D


func _ready() -> void:
	position = Vector3(0.0, 0.4, -0.3)
	var specs: MopedSpecs = moped.specs
	for stream in specs.loops:
		_loops.append(_player(stream, 0.0))
	_road = _player(ROAD, 0.0)
	_skid = _player(SKID, 0.0)
	_player(specs.start_sound, 0.6)


func finish() -> void:
	_off = true
	var stop := _player(moped.specs.stop_sound, 0.55)
	stop.finished.connect(queue_free)


func _player(stream: AudioStream, volume: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_linear = volume
	player.unit_size = 5.0
	player.max_distance = 200.0
	player.bus = &"Машина"
	add_child(player)
	player.play()
	return player


func _process(delta: float) -> void:
	_age += delta
	_power = move_toward(_power, 1.0 if _age > START_TIME and not _off else 0.0, delta * 3.5)
	_load = lerpf(_load, moped.throttle, 1.0 - exp(-10.0 * delta))
	var steps: PackedFloat32Array = moped.specs.loop_rpm
	var rpm := maxf(moped.rpm, steps[0] * 0.8) if not _off else steps[0]
	var place := 0.0
	for i in steps.size() - 1:
		place += clampf(inverse_lerp(log(steps[i]), log(steps[i + 1]), log(rpm)), 0.0, 1.0)
	var loudness := _power * lerpf(0.4, 0.9, clampf(rpm / steps[-1], 0.0, 1.0)) * lerpf(0.65, 1.0, _load)
	for i in _loops.size():
		_loops[i].volume_linear = loudness * sin(maxf(0.0, 1.0 - absf(place - i)) * PI / 2.0)
		_loops[i].pitch_scale = clampf(rpm / steps[i], 0.4, 2.5)
	var rolling := 0.0 if _off else clampf(absf(moped.forward_speed()) / 20.0, 0.0, 1.0)
	_road.volume_linear = 0.25 * rolling
	_road.pitch_scale = lerpf(0.8, 1.3, rolling)
	_skid.volume_linear = move_toward(_skid.volume_linear, 0.4 if moped.skidding else 0.0, delta * 3.0)
