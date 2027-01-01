class_name CarAudio
extends Node3D
## Звук машины: мотор, шины, двери. Лежит внутри машины и только читает у неё
## occupied, rpm, throttle и skid. Для другой машины можно заменить записи и обороты в инспекторе.

@export_range(0.0, 2.0) var engine_volume := 1.0
@export_range(0.0, 2.0) var tire_volume := 1.0
@export_group("Обороты в записях")  # на каких оборотах записана каждая петля
@export var idle_rpm := 1032.0
@export var load_low_rpm := 1290.0
@export var load_mid_rpm := 2556.0
@export var load_high_rpm := 6210.0
@export var coast_mid_rpm := 3120.0
@export var coast_high_rpm := 6294.0

const START_TIME := 0.8  # столько крутит стартер, потом слышен сам мотор
const FLARE_RPM := 2400.0  # до этих оборотов мотор подхватывает при запуске
const TOP_RPM := 5800.0

var _running := false
var _age := 0.0  # секунд с поворота ключа
var _power := 0.0  # громкость мотора: 0 заглушен, 1 работает
var _rpm := 0.0
var _load := 0.0
var _skid := 0.0
var _surface := &"asphalt"
var _surface_timer := 0.0

@onready var _car: Car = get_parent()
@onready var _cabin: Camera3D = _car.get_node("CabinCamera")
@onready var _pulling := {$LoadLow: load_low_rpm, $LoadMid: load_mid_rpm, $LoadHigh: load_high_rpm}
@onready var _coasting := {$Idle: idle_rpm, $CoastMid: coast_mid_rpm, $CoastHigh: coast_high_rpm}
@onready var _loops: Array[AudioStreamPlayer3D] = [
	$LoadLow, $LoadMid, $LoadHigh, $Idle, $CoastMid, $CoastHigh, $Skid, $Gravel, $Road]


func _process(delta: float) -> void:
	if _car.occupied != _running:
		_switch(_car.occupied)
	if not _running and _power <= 0.0:
		return
	_age += delta
	_update_engine(delta)
	_update_tires(delta)
	_update_cabin()
	if not _running and _power <= 0.0:
		for player in _loops:
			player.stop()


func _switch(on: bool) -> void:
	_running = on
	_age = 0.0
	if not on:
		$Start.stop()
		$Stop.play()
		$Door.stream = preload("res://assets/audio/car/door_open.wav")
		$Door.play()
		return
	$Door.stream = preload("res://assets/audio/car/door_close.wav")
	$Door.play()
	$Start.play()
	_rpm = FLARE_RPM
	_skid = 0.0
	for player in _loops:
		player.volume_linear = 0.0
		player.play()


func _update_engine(delta: float) -> void:
	var started := _running and _age > START_TIME
	_power = move_toward(_power, 1.0 if started else 0.0, delta * (1.6 if _running else 4.0))
	if started:
		# сразу после запуска обороты спадают медленно, потом точно следуют за машиной
		_rpm = lerpf(_rpm, _car.rpm, 1.0 - exp(-delta * (3.0 if _age < 2.5 else 25.0)))
	_load = lerpf(_load, _car.throttle, 1.0 - exp(-10.0 * delta))
	var revs := clampf(_rpm / TOP_RPM, 0.0, 1.1)
	var loudness := _power * engine_volume * lerpf(0.3, 1.0, revs) * lerpf(0.6, 1.0, _load)
	_mix(_pulling, loudness * sin(_load * PI / 2.0))
	_mix(_coasting, loudness * cos(_load * PI / 2.0))


## Смешивает две петли, между оборотами которых сейчас работает мотор, и подгоняет их высоту.
func _mix(layers: Dictionary, loudness: float) -> void:
	var players := layers.keys()
	var steps: Array = layers.values()
	var place := 0.0
	for i in steps.size() - 1:
		place += clampf(inverse_lerp(log(steps[i]), log(steps[i + 1]), log(maxf(_rpm, 1.0))), 0.0, 1.0)
	for i in players.size():
		var share := maxf(0.0, 1.0 - absf(place - i))
		players[i].volume_linear = loudness * sin(share * PI / 2.0)
		players[i].pitch_scale = clampf(_rpm / steps[i], 0.3, 3.0)


func _update_tires(delta: float) -> void:
	_surface_timer -= delta
	if _surface_timer <= 0.0:
		_surface_timer = 0.1
		_surface = GroundSurface.under(_car, 0.5, 1.5)
	var speed := _car.linear_velocity.length()
	var rolling := clampf(speed / 25.0, 0.0, 1.0)
	var target := clampf(inverse_lerp(0.15, 0.9, _car.skid), 0.0, 1.0) * clampf(speed / 3.0, 0.0, 1.0)
	_skid = lerpf(_skid, target, 1.0 - exp(-delta * (18.0 if target > _skid else 9.0)))
	var hard := 1.0 if _surface == &"asphalt" else 0.0
	_ease($Skid, hard * _skid, delta)
	$Skid.pitch_scale = lerpf(0.86, 1.08, _skid) * lerpf(0.94, 1.04, rolling)
	_ease($Road, rolling * lerpf(0.5, 1.0, hard), delta)
	$Road.pitch_scale = lerpf(0.7, 1.3, rolling)
	_ease($Gravel, (1.0 - hard) * clampf(rolling * 0.9 + _skid * 0.8, 0.0, 1.0), delta)
	$Gravel.pitch_scale = lerpf(0.75, 1.15, rolling)


func _ease(player: AudioStreamPlayer3D, volume: float, delta: float) -> void:
	var goal := volume * tire_volume * (1.0 if _running else 0.0)
	player.volume_linear = move_toward(player.volume_linear, goal, delta * 5.0)


## Из салона мотор и улица слышны глуше.
func _update_cabin() -> void:
	var inside := _cabin.current and _running
	for title: String in ["Машина", "Фон"]:
		var bus := AudioServer.get_bus_index(title)
		if bus >= 0:
			AudioServer.set_bus_effect_enabled(bus, 0, inside)


func _exit_tree() -> void:
	for title: String in ["Машина", "Фон"]:
		var bus := AudioServer.get_bus_index(title)
		if bus >= 0:
			AudioServer.set_bus_effect_enabled(bus, 0, false)
