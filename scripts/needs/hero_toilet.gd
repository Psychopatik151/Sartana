class_name HeroToilet
extends Node3D
## Герой справляет нужду там, где стоит, по клавише P. Отворачивается от камеры, одежда на месте.
## Взрослые прохожие, которые это увидели, возмущаются или смеются. Дети отворачиваются и молчат.

signal seen(witness: Npc)  # прохожий увидел, один раз за каждый поход

@export var see_distance := 15.0  # м, с какого расстояния прохожие замечают
@export_multiline var witness_lines := ""  # что говорят прохожие, одна строка одна реплика
@export_multiline var post_lines := ""  # что первый увидевший пишет в соцсети

const ENOUGH := 8.0  # меньше этого не хочется
const TURN_TIME := 0.5
const SHORT := 2.5  # с, сколько длится, если почти не хотелось
const LONG := 7.0
const LOOK := 0.6  # с между проверками, кто видит
const LINE_TIME := 4.0
const SIDE_VIEW := 1.1  # рад, на столько можно повернуть камеру в сторону
const STREAM_PLACE := Vector3(0.0, 0.8, 0.2)
const PUDDLE_AHEAD := 0.85
const PUDDLE_SIZE := 0.75
const PUDDLE_LIFE := 45.0

var busy := false

var _time := 0.0
var _flow := 0.0  # сколько длится струя в этот раз
var _from := 0.0
var _back := 0.0  # куда смотрит камера, когда герой к ней спиной
var _look_left := 0.0
var _seen: Array[Npc] = []
var _lines: Array = []
var _posts: Array = []
var _pose: ToiletPose
var _puddle: Decal

@onready var _needs: HeroNeeds = get_parent()
@onready var _stream: CPUParticles3D = $Stream
@onready var _sound: AudioStreamPlayer3D = $Sound


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P):
		return
	var player := _needs.player
	if not player.active:  # в машине, на велосипеде или в полёте
		return
	get_viewport().set_input_as_handled()
	if busy:
		_stop()
	elif player.is_on_floor() and not _in_fight():
		if _needs.bladder < ENOUGH:
			_needs.voice.say(&"no_toilet", true)
		else:
			_start()


func _in_fight() -> bool:
	var fists := get_tree().get_first_node_in_group(&"fists")
	return fists != null and fists.is_busy()


func _start() -> void:
	if not _pose:
		_pose = ToiletPose.new()
		_needs.player.find_children("*", "Skeleton3D", true, false)[0].add_child(_pose)
	busy = true
	_time = 0.0
	_look_left = 0.0
	_flow = lerpf(SHORT, LONG, _needs.bladder / 100.0)
	_seen.clear()
	_needs.player.frozen = true
	_from = _needs.player.facing()
	_back = _needs.player.view_yaw()
	_pose.influence = 0.0
	_pose.active = true


func _stop() -> void:
	busy = false
	_stream.emitting = false
	_sound.stop()
	_puddle = null
	_needs.player.frozen = false
	_hide_from_kids(false)
	create_tween().tween_property(_pose, "influence", 0.0, 0.3)


func _process(delta: float) -> void:
	if not busy:
		if _pose and _pose.influence <= 0.0:
			_pose.active = false
		return
	var player := _needs.player
	if not player.active or _in_fight():  # сел на велосипед, улетел камерой или его ударили
		_stop()
		return
	_time += delta
	# разворачивается спиной к камере, обойти его спереди нельзя
	player.hold_view(_back, SIDE_VIEW)
	player.turn_to(lerp_angle(_from, _back + PI, smoothstep(0.0, TURN_TIME, _time)))
	_pose.influence = smoothstep(0.0, TURN_TIME, _time)
	if _time < TURN_TIME:
		return
	var place := player.visual_transform()
	global_transform = place
	if not _puddle:
		_stream.position = STREAM_PLACE
		_stream.emitting = true
		_sound.play()
		_add_puddle(place)
	_needs.bladder = maxf(_needs.bladder - delta * 100.0 / LONG, 0.0)
	var part := clampf((_time - TURN_TIME) / _flow, 0.0, 1.0)
	_puddle.size = Vector3(PUDDLE_SIZE, 0.0, PUDDLE_SIZE) * lerpf(0.25, 1.0, sqrt(part)) + Vector3.UP * 0.4
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = LOOK
		_look_for_witness()
	if part >= 1.0:
		_needs.bladder = 0.0
		_stop()
		if _seen.is_empty():
			_needs.voice.say(&"relief", true)


func _add_puddle(place: Transform3D) -> void:
	_puddle = Decal.new()
	_puddle.texture_albedo = $Puddle.texture
	_puddle.texture_orm = null
	_puddle.upper_fade = 0.1
	_puddle.lower_fade = 0.1
	get_tree().current_scene.add_child(_puddle)
	_puddle.global_position = place * Vector3(0.0, 0.0, PUDDLE_AHEAD)
	var fade := _puddle.create_tween()
	fade.tween_interval(PUDDLE_LIFE)
	fade.tween_property(_puddle, "albedo_mix", 0.0, 8.0)
	fade.tween_callback(_puddle.queue_free)


# --- свидетели ---

func _hide_from_kids(on: bool) -> void:
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		crowd.kids_look_away = on


## За раз замечает один ближайший, чтобы реплики не звучали хором.
func _look_for_witness() -> void:
	_hide_from_kids(true)
	var best := see_distance
	var found: Npc
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		for npc in crowd.people:
			var distance := npc.global_position.distance_to(global_position)
			if distance < best and npc.is_adult() and npc not in _seen and npc.can_react() and npc.sees(crowd.player_head):
				best = distance
				found = npc
	if not found:
		return
	_seen.append(found)
	if _lines.is_empty():
		_lines = Array(witness_lines.split("\n", false))
		_lines.shuffle()
	if not _lines.is_empty():
		found.react(_lines.pop_back(), LINE_TIME)
	if _seen.size() == 1:
		_needs.voice.say(&"caught", true)
		if _posts.is_empty():
			_posts = Array(post_lines.split("\n", false))
			_posts.shuffle()
		if not _posts.is_empty():
			get_tree().call_group(&"social", &"tell", _posts.pop_back(), found)
	seen.emit(found)
