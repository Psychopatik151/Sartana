extends Node
## Фон вокруг игрока: ветер, тихий гул посёлка, кузнечики и отдельные голоса птиц и животных.
## Где посёлок, а где поле или деревья, сказано в assets/audio/zones.png.

@export_range(0.0, 2.0) var wind_volume := 1.0
@export_range(0.0, 2.0) var village_volume := 1.0
@export_range(0.0, 2.0) var birds_volume := 1.0
@export var time: DayCycle  # ночью птицы молчат, сверчки громче
@export var terrain: Terrain3D  # чтобы на высоте птицы стихали, а ветер усиливался

const MAP_SIZE := 4096.0
const FOLDER := "res://assets/audio/voices/%s.ogg"
## Голос: где слышен (посёлок, поле, деревья), пауза в секундах, расстояние и высота в метрах, громкость,
## night во сколько раз реже слышен ночью.
const VOICES := [
	{files = ["sparrows_1", "sparrows_2", "sparrows_3"], zones = [1.0, 0.1, 0.3], pause = [6.0, 18.0], range = [12.0, 30.0], height = 4.0, volume = 0.75, night = 0.0},
	{files = ["songbird_1", "songbird_2"], zones = [0.5, 0.2, 1.0], pause = [14.0, 35.0], range = [15.0, 40.0], height = 7.0, volume = 1.05, night = 0.0},
	{files = ["dove"], zones = [1.0, 0.0, 0.7], pause = [16.0, 45.0], range = [20.0, 50.0], height = 8.0, volume = 1.4, night = 0.0},
	{files = ["martins"], zones = [0.8, 0.2, 0.0], pause = [18.0, 50.0], range = [12.0, 30.0], height = 12.0, volume = 0.95, night = 0.0},
	{files = ["skylark_1", "skylark_2"], zones = [0.0, 1.0, 0.1], pause = [13.0, 30.0], range = [20.0, 50.0], height = 30.0, volume = 1.3, night = 0.0},
	{files = ["rooster_1", "rooster_2"], zones = [1.0, 0.0, 0.0], pause = [60.0, 160.0], range = [50.0, 90.0], height = 1.0, volume = 1.9, night = 0.1},
	{files = ["dog"], zones = [1.0, 0.05, 0.0], pause = [40.0, 120.0], range = [50.0, 90.0], height = 1.0, volume = 2.8, night = 1.0},
	{files = ["hen"], zones = [1.0, 0.0, 0.0], pause = [45.0, 120.0], range = [25.0, 50.0], height = 0.5, volume = 1.3, night = 0.0},
]

var _zones: Image
var _noise := FastNoiseLite.new()
var _time := randf() * 1000.0
var _timers: Array[float] = []
var _ground := 0.0  # высота земли под игроком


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
	var ground := terrain.data.get_height(ear) if terrain else NAN
	if not is_nan(ground):
		_ground = ground  # за краем карты высоты нет, остаётся последняя
	var near_ground := clampf(1.0 - (ear.y - _ground - 15.0) / 100.0, 0.0, 1.0)
	var day := 1.0
	if time:
		day = smoothstep(4.0, 5.5, time.hour) * (1.0 - smoothstep(20.5, 22.0, time.hour))
	var weather := get_tree().get_first_node_in_group(&"weather") as Weather
	var dry := 1.0 - weather.rain if weather else 1.0  # в ливень птицы и сверчки молчат
	_time += delta
	var gust := 0.55 + 0.45 * _noise.get_noise_1d(_time * 2.0)
	var open := lerpf(1.0, 0.6, clampf(zone.x - zone.z, 0.0, 1.0))  # деревья шумят и внутри посёлка
	_ease($Wind, wind_volume * gust * lerpf(1.3, open, near_ground), delta)
	_ease($Hum, village_volume * zone.x * lerpf(0.3, 1.0, near_ground) * lerpf(0.3, 0.5, day), delta)
	_ease($Crickets, birds_volume * lerpf(0.9, lerpf(0.5, 0.15, day), zone.x) * near_ground * lerpf(0.8, 0.5, day) * dry, delta)
	for i in VOICES.size():
		_timers[i] -= delta
		if _timers[i] > 0.0:
			continue
		var voice: Dictionary = VOICES[i]
		_timers[i] = randf_range(voice.pause[0], voice.pause[1])
		var weight: float = voice.zones[0] * zone.x + voice.zones[1] * zone.y + voice.zones[2] * zone.z
		if randf() < weight * near_ground * dry * lerpf(voice.night, 1.0, day):
			_call_out(voice, ear)


func _ease(player: AudioStreamPlayer, volume: float, delta: float) -> void:
	player.volume_linear = lerpf(player.volume_linear, volume, 1.0 - exp(-1.5 * delta))


## Доли посёлка, поля и деревьев вокруг точки. Парк внутри посёлка относится и к посёлку, и к деревьям.
func _zone(at: Vector3) -> Vector3:
	var size := _zones.get_width()
	var place := (Vector2(at.x, at.z) / MAP_SIZE + Vector2(0.5, 0.5)) * size
	var color := _zones.get_pixelv(Vector2i(place).clamp(Vector2i.ZERO, Vector2i(size - 1, size - 1)))
	return Vector3(color.r, maxf(1.0 - color.r - color.g, 0.0), color.g)


func _call_out(voice: Dictionary, ear: Vector3) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(FOLDER % voice.files.pick_random())
	player.bus = &"Фон"
	player.unit_size = 25.0
	player.attenuation_filter_db = -10.0  # издали глуше, но птиц ещё слышно
	player.max_distance = 400.0
	player.volume_linear = voice.volume * birds_volume * randf_range(0.7, 1.0)
	player.pitch_scale = randf_range(0.95, 1.05)
	add_child(player)
	var side := Vector2.from_angle(randf() * TAU) * randf_range(voice.range[0], voice.range[1])
	player.global_position = Vector3(ear.x + side.x, _ground + voice.height, ear.z + side.y)
	player.finished.connect(player.queue_free)
	player.play()
