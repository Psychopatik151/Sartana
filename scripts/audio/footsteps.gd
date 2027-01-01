class_name Footsteps
extends Node3D
## Шаги персонажа. Положите сцену внутрь тела со скелетом, игрока или прохожего: звук совпадёт с касанием стоп.

@export_range(0.0, 2.0) var volume := 1.0

const FEET := ["DEF-foot.L", "DEF-foot.R"]
const LIFT := 0.12  # м над нижней точкой: стопу подняли, дальше ждём её касания
const CONTACT := 0.07  # м, ниже этого стопа уже у земли
const TOUCH := 0.02  # м, а тут точно стоит
const SETTLE_SPEED := 0.3  # м/с, медленнее стопа опускается только на опоре
const MIN_PAUSE := 0.16
const HEARING := 35.0  # м, дальше шаги не считаются
const FALL_SPEED := 2.5  # м/с, примерно с 20 см: бордюр и ступени не считаются приземлением
const COUNT := 6

static var _sounds := {}

var _skeleton: Skeleton3D
var _feet: Array[int] = []
var _heights: Array[float] = []
var _lifted: Array[bool] = []
var _lowest: Array[float] = []
var _pause := 0.0
var _fall := 0.0
var _speed := 0.0

@onready var _body: PhysicsBody3D = get_parent()
@onready var _walker := _body as CharacterBody3D  # у прохожих пусто: они не падают и не прыгают
@onready var _last_place := _body.global_position
@onready var _player: AudioStreamPlayer3D = $Player


func _ready() -> void:
	if _sounds.is_empty():
		for surface: String in ["asphalt", "soil", "gravel", "grass"]:
			var mix := AudioStreamRandomizer.new()
			mix.random_pitch = 1.08
			mix.random_volume_offset_db = 1.0
			for i in COUNT:
				mix.add_stream(-1, load("res://assets/audio/steps/%s_%d.wav" % [surface, i + 1]))
			_sounds[StringName(surface)] = mix
	_find_skeleton.call_deferred()


func _find_skeleton() -> void:
	for skeleton: Skeleton3D in _body.find_children("*", "Skeleton3D", true, false):
		if skeleton.find_bone(FEET[0]) < 0:
			continue
		_skeleton = skeleton
		for title: String in FEET:
			_feet.append(skeleton.find_bone(title))
			_heights.append(0.0)
			_lifted.append(false)
			_lowest.append(INF)
		return
	push_warning("Footsteps: у %s нет скелета со стопами" % _body.name)


func _process(delta: float) -> void:
	_pause -= delta
	var camera := get_viewport().get_camera_3d()
	if _skeleton == null or not _body.is_visible_in_tree() or camera == null \
			or camera.global_position.distance_to(global_position) > HEARING:
		_fall = 0.0
		return
	if _walker and not _walker.is_on_floor() and not is_zero_approx(_walker.velocity.y):  # при подъёме на ступень скорость ноль
		_fall = maxf(_fall, -_walker.velocity.y)
		return
	if _fall > FALL_SPEED:
		_play(clampf(_fall / 5.0, 0.5, 1.0), 0.82)
		_lifted.fill(false)
	_fall = 0.0
	var speed := Vector2(_walker.velocity.x, _walker.velocity.z).length() if _walker else _speed
	for i in _feet.size():
		var height := _skeleton.get_bone_global_pose(_feet[i]).origin.y
		if speed > 0.4:
			_lowest[i] = minf(_lowest[i], height)
		var above := height - _lowest[i]
		if above > LIFT:
			_lifted[i] = true
		elif _lifted[i] and (above < TOUCH or above < CONTACT and _heights[i] - height < SETTLE_SPEED * delta):
			# звук один на касание: следующий будет, когда стопа снова поднимется
			_lifted[i] = false
			if speed > 0.4 and _pause <= 0.0:
				_play(clampf(remap(speed, 1.0, 7.5, 0.35, 1.0), 0.3, 1.0), 1.0)
		_heights[i] = height


func _physics_process(delta: float) -> void:
	if _walker:
		set_physics_process(false)
		return
	_speed = lerpf(_speed, _last_place.distance_to(_body.global_position) / delta, 1.0 - exp(-10.0 * delta))
	_last_place = _body.global_position


func _play(loudness: float, pitch: float) -> void:
	_pause = MIN_PAUSE
	var sound: AudioStream = _sounds[GroundSurface.under(_body)]
	if _player.stream != sound:  # смена звука обрывает предыдущий шаг
		_player.stream = sound
	_player.pitch_scale = pitch
	_player.volume_linear = volume * loudness
	_player.play()
