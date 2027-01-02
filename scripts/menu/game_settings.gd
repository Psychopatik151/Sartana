class_name GameSettings
## Громкость и полный экран. Хранятся отдельно от сохранения, поэтому новая игра их не сбрасывает.

const PATH := "user://settings.cfg"

static var volume := 1.0  # от 0 до 1
static var fullscreen := false

static var _loaded := false


## Читает настройки с диска один раз и применяет их.
static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	volume = clampf(float(file.get_value("sound", "volume", volume)), 0.0, 1.0)
	fullscreen = bool(file.get_value("window", "fullscreen", fullscreen))
	AudioServer.set_bus_volume_linear(0, volume)
	if fullscreen:
		_apply_window()


static func set_volume(value: float) -> void:
	volume = value
	AudioServer.set_bus_volume_linear(0, volume)


static func set_fullscreen(on: bool) -> void:
	fullscreen = on
	_apply_window()


static func store() -> void:
	var file := ConfigFile.new()
	file.set_value("sound", "volume", volume)
	file.set_value("window", "fullscreen", fullscreen)
	file.save(PATH)


static func _apply_window() -> void:
	DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
