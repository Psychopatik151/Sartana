extends Node
## Фон вокруг игрока: ветер, тихий гул посёлка, кузнечики и отдельные голоса птиц и животных.
## Где посёлок, а где поле или деревья, сказано в assets/audio/zones.png.

@export_range(0.0, 2.0) var wind_volume := 1.0
@export_range(0.0, 2.0) var village_volume := 1.0
@export_range(0.0, 2.0) var birds_volume := 1.0
@export var terrain: Terrain3D  # чтобы на высоте птицы стихали, а ветер усиливался

const MAP_SIZE := 4096.0
const FOLDER := "res://assets/audio/voices/%s.ogg"
## Голос: где слышен (посёлок, поле, деревья), пауза в секундах, расстояние и высота в метрах, громкость.
const VOICES := [
	{files = ["sparrows_1", "sparrows_2", "sparrows_3"], zones = [1.0, 0.1, 0.3], pause = [3.0, 11.0], range = [8.0, 30.0], height = 4.0, volume = 0.7},
	{files = ["songbird_1", "songbird_2"], zones = [0.5, 0.2, 1.0], pause = [14.0, 35.0], range = [15.0, 45.0], height = 7.0, volume = 0.6},
	{files = ["dove"], zones = [1.0, 0.0, 0.7], pause = [16.0, 45.0], range = [20.0, 50.0], height = 8.0, volume = 0.8},
	{files = ["martins"], zones = [0.8, 0.2, 0.0], pause = [18.0, 50.0], range = [10.0, 30.0], height = 12.0, volume = 0.6},
	{files = ["skylark_1", "skylark_2"], zones = [0.0, 1.0, 0.1], pause = [6.0, 18.0], range = [20.0, 50.0], height = 30.0, volume = 0.9},
	{files = ["rooster_1", "rooster_2"], zones = [1.0, 0.0, 0.0], pause = [40.0, 110.0], range = [50.0, 110.0], height = 1.0, volume = 1.2},
	{files = ["dog"], zones = [1.0, 0.05, 0.0], pause = [25.0, 80.0], range = [50.0, 120.0], height = 1.0, volume = 1.2},
	{files = ["hen"], zones = [1.0, 0.0, 0.0], pause = [30.0, 80.0], range = [25.0, 50.0], height = 0.5, volume = 0.7},
]

var _zones: Image
var _noise := FastNoiseLite.new()
var _time := randf() * 1000.0
var _timers: Array[float] = []


func _ready() -> void:
	_zones = (load("res://assets/audio/zones.png") as Texture2D).get_image()
	if _zones.is_compressed():
		_zones.decompress()
	_noise.frequency = 0.05
	for voice: Dictionary in VOICES:
		_timers.append(randf_range(0.0, voice.pause[1]) * 0.6)
	for player: AudioStreamPlayer in [$Wind, $Hum, $Crickets]:
		player.volume_linear = 0.0
		player.play(randf() * player.stream.get_length())


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var ear := camera.global_position
	var zone := _zone(ear)
	var altitude := 0.0
	if terrain:
		var ground := terrain.data.get_height(ear)
		altitude = 0.0 if is_nan(ground) else maxf(ear.y - ground, 0.0)
	var near_ground := clampf(1.0 - (altitude - 15.0) / 100.0, 0.0, 1.0)
	_time += delta
	var gust := 0.55 + 0.45 * _noise.get_noise_1d(_time * 4.0)
	var open := lerpf(1.0, 0.6, zone.x)
	_ease($Wind, wind_volume * gust * lerpf(1.3, open, near_ground), delta)
	_ease($Hum, village_volume * zone.x * lerpf(0.3, 1.0, near_ground) * 0.5, delta)
	_ease($Crickets, birds_volume * lerpf(0.9, 0.15, zone.x) * near_ground * 0.5, delta)
	for i in VOICES.size():
		_timers[i] -= delta
		if _timers[i] > 0.0:
			continue
		var voice: Dictionary = VOICES[i]
		_timers[i] = randf_range(voice.pause[0], voice.pause[1])
		var weight: float = voice.zones[0] * zone.x + voice.zones[1] * zone.y + voice.zones[2] * zone.z
		if randf() < weight * near_ground:
			_call_out(voice, ear)


func _ease(player: AudioStreamPlayer, volume: float, delta: float) -> void:
	player.volume_linear = lerpf(player.volume_linear, volume, 1.0 - exp(-1.5 * delta))


## Доли посёлка, поля и деревьев вокруг точки.
func _zone(at: Vector3) -> Vector3:
	var size := _zones.get_width()
	var place := (Vector2(at.x, at.z) / MAP_SIZE + Vector2(0.5, 0.5)) * size
	var color := _zones.get_pixelv(Vector2i(place).clamp(Vector2i.ZERO, Vector2i(size - 1, size - 1)))
	return Vector3(color.r, maxf(1.0 - color.r - color.g, 0.0), color.g)


func _call_out(voice: Dictionary, ear: Vector3) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(FOLDER % voice.files.pick_random())
	player.bus = &"Фон"
	player.unit_size = 12.0
	player.max_distance = 200.0
	player.volume_linear = voice.volume * birds_volume * randf_range(0.7, 1.0)
	player.pitch_scale = randf_range(0.95, 1.05)
	add_child(player)
	var side := Vector2.from_angle(randf() * TAU) * randf_range(voice.range[0], voice.range[1])
	player.global_position = ear + Vector3(side.x, voice.height, side.y)
	player.finished.connect(player.queue_free)
	player.play()
