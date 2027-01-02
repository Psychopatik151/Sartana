class_name SettingsPanel
extends VBoxContainer
## Настройки: одни и те же в главном меню и на паузе.

signal closed

@onready var _volume: HSlider = $Volume
@onready var _percent: Label = $VolumeTitle
@onready var _fullscreen: CheckButton = $Fullscreen


func _ready() -> void:
	_volume.value_changed.connect(_on_volume)
	_fullscreen.toggled.connect(func(on: bool) -> void:
		GameSettings.set_fullscreen(on)
		_show_values())
	$Back.pressed.connect(close)


func open() -> void:
	_volume.set_value_no_signal(GameSettings.volume * 100.0)
	_fullscreen.set_pressed_no_signal(GameSettings.fullscreen)
	_show_values()
	show()
	_volume.grab_focus()


func close() -> void:
	GameSettings.store()
	hide()
	closed.emit()


func _on_volume(value: float) -> void:
	GameSettings.set_volume(value / 100.0)
	_show_values()


func _show_values() -> void:
	_percent.text = "Громкость: %d%%" % roundi(_volume.value)
	_fullscreen.text = "Полный экран: " + ("да" if _fullscreen.button_pressed else "нет")
