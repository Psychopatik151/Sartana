class_name Footsteps
extends Node3D
## Шаги персонажа. Положите сцену внутрь CharacterBody3D со скелетом: звук совпадёт с касанием стоп.

@export_range(0.0, 2.0) var volume := 1.0

const FEET := ["DEF-foot.L", "DEF-foot.R"]
const CONTACT := 0.07  # м, стопа ниже этого над самой низкой точкой считается опущенной
const MIN_PAUSE := 0.16
const HEARING := 35.0  # м, дальше шаги не считаются
const LANDING_TIME := 0.25
const COUNT := 6

static var _sounds := {}

var _skeleton: Skeleton3D
var _feet: Array[int] = []
var _heights: Array[float] = []
var _falling: Array[bool] = []
var _lowest: Array[float] = []
var _pause := 0.0
var _air := 0.0
var _last_sound := -1

@onready var _body: CharacterBody3D = get_parent()
@onready var _player: AudioStreamPlayer3D = $Player


func _ready() -> void:
	if _sounds.is_empty():
		for surface: String in ["asphalt", "soil", "gravel", "grass"]:
			_sounds[StringName(surface)] = range(1, COUNT + 1).map(
					func(i: int) -> AudioStream: return load("res://assets/audio/steps/%s_%d.wav" % [surface, i]))
	_find_skeleton.call_deferred()


func _find_skeleton() -> void:
	for skeleton: Skeleton3D in _body.find_children("*", "Skeleton3D", true, false):
		if skeleton.find_bone(FEET[0]) < 0:
			continue
		_skeleton = skeleton
		for title: String in FEET:
			_feet.append(skeleton.find_bone(title))
			_heights.append(0.0)
			_falling.append(false)
			_lowest.append(INF)
		return
	push_warning("Footsteps: у %s нет скелета со стопами" % _body.name)


func _process(delta: float) -> void:
	_pause -= delta
	var camera := get_viewport().get_camera_3d()
	if _skeleton == null or not _body.is_visible_in_tree() or camera == null \
			or camera.global_position.distance_to(global_position) > HEARING:
		_air = 0.0
		return
	if not _body.is_on_floor():
		_air += delta
		return
	if _air > LANDING_TIME:
		_play(1.0, 0.82)
	_air = 0.0
	var speed := Vector2(_body.velocity.x, _body.velocity.z).length()
	for i in _feet.size():
		var height := _skeleton.get_bone_global_pose(_feet[i]).origin.y
		_lowest[i] = minf(_lowest[i], height)
		var falling := height < _heights[i] - 0.0005
		# стопа опускалась и остановилась у земли
		if _falling[i] and not falling and height < _lowest[i] + CONTACT and speed > 0.4 and _pause <= 0.0:
			_play(clampf(remap(speed, 1.0, 7.5, 0.35, 1.0), 0.3, 1.0), 1.0)
		_falling[i] = falling
		_heights[i] = height


func _play(loudness: float, pitch: float) -> void:
	_pause = MIN_PAUSE
	var index := randi() % COUNT
	if index == _last_sound:
		index = (index + 1) % COUNT
	_last_sound = index
	_player.stream = _sounds[GroundSurface.under(_body)][index]
	_player.pitch_scale = pitch * randf_range(0.92, 1.08)
	_player.volume_linear = volume * loudness * randf_range(0.8, 1.0)
	_player.play()
