class_name PauseMenu
extends CanvasLayer
## Пауза по Esc: продолжить, сохранить, настройки, выйти. Ещё показывает надпись о сохранении.
## Если у вашего окна Esc закрывает само окно, ловите его в _input и вызывайте
## get_viewport().set_input_as_handled(), тогда пауза поверх него не откроется.

const MENU := "res://scenes/main_menu.tscn"
const NOTE_TIME := 2.0
const TEXT_FAILED := "Не получилось сохранить игру. Проверьте, есть ли место на диске.\nЧтобы выйти без сохранения, нажмите ещё раз."

var save_game: SaveGame  # даёт main.gd

var _failed := false  # прошлая попытка сохраниться перед выходом не удалась
var _note: Tween

@onready var _menu: Control = $Menu
@onready var _buttons: VBoxContainer = $Menu/Column/Buttons
@onready var _resume: Button = $Menu/Column/Buttons/Resume
@onready var _settings: SettingsPanel = $Menu/Column/Settings
@onready var _message: Label = $Menu/Column/Buttons/Message
@onready var _saved: Label = $Saved


func _ready() -> void:
	GameSettings.load_once()
	_menu.hide()
	_saved.modulate.a = 0.0
	_resume.pressed.connect(close)
	$Menu/Column/Buttons/Save.pressed.connect(_save)
	$Menu/Column/Buttons/Settings.pressed.connect(func() -> void:
		_buttons.hide()
		_settings.open())
	$Menu/Column/Buttons/ToMenu.pressed.connect(_leave.bind(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file(MENU)))
	$Menu/Column/Buttons/Quit.pressed.connect(_leave.bind(func() -> void: get_tree().quit()))
	_settings.closed.connect(_show_buttons)
	save_game.saved.connect(_on_saved)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if not _menu.visible:
		open()
	elif _settings.visible:
		_settings.close()
	else:
		close()


func open() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_failed = false
	_message.text = ""
	_menu.show()
	_show_buttons()


func close() -> void:
	_menu.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show_buttons() -> void:
	_settings.hide()
	_buttons.show()
	_resume.grab_focus()


func _save() -> void:
	_message.text = "Игра сохранена" if save_game.save() else "Не получилось сохранить игру. Проверьте, есть ли место на диске."


func _leave(go: Callable) -> void:
	if not _failed and not save_game.save():
		_failed = true
		_message.text = TEXT_FAILED
		return
	go.call()


func _on_saved(ok: bool) -> void:
	_saved.text = "Игра сохранена" if ok else "Не получилось сохранить игру"
	if _menu.visible:
		return  # на паузе об этом пишет само меню
	if _note:
		_note.kill()
	_saved.modulate.a = 1.0
	_note = create_tween()
	_note.tween_property(_saved, "modulate:a", 0.0, 0.5).set_delay(NOTE_TIME)
