class_name Sparta
extends ClearGround
## Клуб «Спарта». Днём просто здание, с вечера до утра неон, музыка и гости.
## При запуске убирает со своего участка старый дом, шиферный забор, деревья и траву улицы.

@export_range(0.0, 24.0) var opens_at := 20.0  # с этого часа сходятся гости и играет музыка
@export_range(0.0, 24.0) var closes_at := 4.0
@export var window_glow := 0.7  # яркость окон ночью
@export var neon_glow := 2.6  # яркость неона ночью
@export var day_neon := 0.35  # и днём, чтобы вывеска читалась
@export_range(0.0, 1.0) var beat_blink := 0.35  # насколько неон мигает в такт

const BPM := 120.0  # темп из tools/audio/make_club_music.py
const OLD_HOUSE := "Дома/w775752694"
const HEAR := 130.0  # м, дальше музыка не играет
var _windows: Array[StandardMaterial3D] = [preload("res://assets/materials/sparta_window_warm.tres"), preload("res://assets/materials/sparta_window_green.tres"), preload("res://assets/materials/sparta_window_violet.tres")]
var _neons: Array[StandardMaterial3D] = [preload("res://assets/materials/sparta_neon_pink.tres"), preload("res://assets/materials/sparta_neon_cyan.tres"), preload("res://assets/materials/sparta_neon_amber.tres"), preload("res://assets/materials/sparta_neon_blue.tres")]

var _clock: DayCycle
var _power: Array[float] = []
var _night := -1.0
var _wait := 0.0
var _open := false

@onready var _music: AudioStreamPlayer3D = $Музыка
@onready var _glow: MeshInstance3D = $Сияние
@onready var _lights: Array[Node] = $Свет.get_children()
@onready var _guests: NpcCrowd = $Гости


func _ready() -> void:
	super()
	_clock = get_tree().get_first_node_in_group(&"day_cycle")
	for light: OmniLight3D in _lights:
		_power.append(light.light_energy)
	(_music.stream as AudioStreamOggVorbis).loop = true
	if street:
		_clear_old(street)
	_set_night(0.0)
	# люди собираются после того, как толпа расставит их по местам
	_gather.call_deferred(_clock != null and _clock.is_between(opens_at, closes_at), true)


func _clear_old(from: Node3D) -> void:
	var house := from.get_node_or_null(OLD_HOUSE)
	if house:
		house.hide()
		house.queue_free()
	for wall: CollisionShape3D in from.get_node("СтеныЗаборов").get_children():
		# узкие формы это опоры газовой трубы, они остаются
		if (wall.shape as BoxShape3D).size.x > 0.2 and _inside(wall.global_position):
			wall.queue_free()
	for node: MultiMeshInstance3D in from.get_node("Повторы").get_children():
		if node.multimesh and node.name.begins_with("fence"):
			_thin(node)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.25
		_check()
	if _night > 0.0 and _music.playing:
		# бочка бьёт на каждую долю, неон вспыхивает вместе с ней
		var beat := fposmod(_music.get_playback_position() + AudioServer.get_time_since_last_mix(), 60.0 / BPM) * BPM / 60.0
		var flash := exp(-beat * 3.5)
		_neons[0].emission_energy_multiplier = _neon() * (1.0 - beat_blink + beat_blink * 1.5 * flash)
		(_lights[1] as OmniLight3D).light_energy = _power[1] * _night * (0.7 + 0.6 * flash)
		(_lights[2] as OmniLight3D).light_energy = _power[2] * _night * (0.5 + 1.0 * flash)


func _check() -> void:
	if not _clock:
		return
	var hour := _clock.hour
	var night := smoothstep(20.0, 21.0, hour) if hour > 12.0 else 1.0 - smoothstep(5.0, 6.0, hour)
	if not is_equal_approx(night, _night):
		_set_night(night)
	var open := _clock.is_between(opens_at, closes_at)
	_gather(open, false)
	var camera := get_viewport().get_camera_3d()
	var near := camera != null and camera.global_position.distance_to(_music.global_position) < HEAR
	if (open and near) != _music.playing:
		if _music.playing:
			_music.stop()
		else:
			_music.play(randf() * 32.0)


func _neon() -> float:
	return lerpf(day_neon, neon_glow, _night)


func _set_night(amount: float) -> void:
	_night = amount
	for window in _windows:
		window.emission_energy_multiplier = window_glow * amount
	for neon in _neons:
		neon.emission_energy_multiplier = _neon()
	_glow.visible = amount > 0.3
	for i in _lights.size():
		var light: OmniLight3D = _lights[i]
		light.visible = amount > 0.0
		light.light_energy = _power[i] * amount


## Гости приходят и уходят, когда на них не смотрят. Если стоять и ждать, меняются через полчаса игры.
func _gather(open: bool, now: bool) -> void:
	_open = open
	var camera := get_viewport().get_camera_3d()
	var late := now
	if _clock and not late:
		var since := fposmod(_clock.hour - (opens_at if open else closes_at), 24.0)
		late = since > 0.5
	for npc in _guests.find_children("*", "AnimatableBody3D", false):
		if not npc is Npc or npc.school_away != open:
			continue
		if late or not camera or not camera.is_position_in_frustum(npc.global_position + Vector3.UP):
			npc.set_away(not open)
