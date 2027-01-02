class_name GraphicsQuality
extends Node
## Подбирает качество картинки под компьютер, чтобы игра держала 60 кадров.
## Смотрит, сколько миллисекунд видеокарта рисует кадр: не успевает, качество ниже, есть большой запас, выше.
## F3 переключает: авто, высокое, среднее, низкое, минимум. Выбор запоминается в user://graphics.cfg.

const SETTINGS := "user://graphics.cfg"
const AUTO := -1
## scale: доля разрешения, в котором рисуется мир (надписи всегда чёткие), остальное дорисовывает FSR.
## shadow_map и shadow_reach: размер карты теней и их дальность в метрах. lod: во сколько пикселей можно упростить модель.
const LEVELS: Array[Dictionary] = [
	{"title": "высокое", "scale": 1.0, "ssao": true, "glow": true, "shadow_map": 4096, "shadow_reach": 120.0, "lod": 1.5},
	{"title": "среднее", "scale": 0.83, "ssao": true, "glow": true, "shadow_map": 4096, "shadow_reach": 100.0, "lod": 2.0},
	{"title": "низкое", "scale": 0.72, "ssao": false, "glow": true, "shadow_map": 2048, "shadow_reach": 80.0, "lod": 3.0},
	{"title": "минимум", "scale": 0.59, "ssao": false, "glow": false, "shadow_map": 2048, "shadow_reach": 55.0, "lod": 4.0},
]
const WARM_UP := 6.0  # с, после запуска и смены качества замерам верить рано
const LOOK := 3.0  # с, за сколько усредняются кадры
const SLOW_FPS := 56.0
const SLOW_GPU := 14.5  # мс, дольше этого видеокарта не успевает к 60 кадрам
const FREE_GPU := 7.0  # мс, при таком запасе можно поднять качество
const CALM := 5  # сколько замеров подряд нужен запас, чтобы поднять

@export var day: DayCycle

var level := 1
var mode := AUTO  # AUTO или номер уровня, который выбрал игрок
var gpu_ms := 0.0

var _wait := WARM_UP
var _time := 0.0
var _frames := 0
var _gpu_sum := 0.0
var _calm := 0
var _best := 0  # выше этого уровня авто больше не поднимается: там уже не хватило скорости


func _ready() -> void:
	# встроенной графике сразу даём средний уровень, чтобы не ждать рывков
	var weak := RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	level = 1 if weak else 0
	var saved := ConfigFile.new()
	if saved.load(SETTINGS) == OK:
		mode = clampi(int(saved.get_value("graphics", "mode", AUTO)), AUTO, LEVELS.size() - 1)
		level = clampi(int(saved.get_value("graphics", "level", level)), 0, LEVELS.size() - 1)
	if mode != AUTO:
		level = mode
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		mode = mode + 1 if mode + 1 < LEVELS.size() else AUTO
		_best = 0
		if mode != AUTO:
			level = mode
		_apply()
		_save()


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		return
	_time += delta
	_frames += 1
	_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if _time < LOOK:
		return
	var fps := _frames / _time
	gpu_ms = _gpu_sum / _frames
	_time = 0.0
	_frames = 0
	_gpu_sum = 0.0
	if mode == AUTO and get_window().has_focus():
		_adapt(fps)


## Одна строка для экрана: какое качество сейчас и сколько занята видеокарта.
func summary() -> String:
	return "F3 графика: %s%s, видеокарта %.0f мс" % ["авто, " if mode == AUTO else "", LEVELS[level].title, gpu_ms]


func _adapt(fps: float) -> void:
	# если видеокарта свободна, а кадров мало, мешает процессор, и ухудшать картинку бесполезно
	if fps < SLOW_FPS and gpu_ms > SLOW_GPU and level < LEVELS.size() - 1:
		_best = level + 1
		level += 1
	elif gpu_ms > 0.0 and gpu_ms < FREE_GPU and level > _best:
		_calm += 1
		if _calm < CALM:
			return
		level -= 1
	else:
		_calm = 0
		return
	_apply()
	_save()


func _apply() -> void:
	var now := LEVELS[level]
	var view := get_viewport()
	view.scaling_3d_scale = now.scale
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if now.scale == 1.0 else Viewport.SCALING_3D_MODE_FSR
	view.mesh_lod_threshold = now.lod
	RenderingServer.directional_shadow_atlas_set_size(now.shadow_map, true)
	day.shadow_distance = now.shadow_reach
	day.world.environment.ssao_enabled = now.ssao
	day.world.environment.glow_enabled = now.glow
	_wait = WARM_UP
	_calm = 0


func _save() -> void:
	var saved := ConfigFile.new()
	saved.set_value("graphics", "mode", mode)
	saved.set_value("graphics", "level", level)
	saved.save(SETTINGS)
