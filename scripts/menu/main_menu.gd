extends Control
## Главное меню. Открывается после проверки файлов в boot.gd, карту загружает только по кнопке.

const GAME := "res://world/main.tscn"
const PICTURES: Array[Texture2D] = [
	preload("res://assets/textures/menu_1.jpg"),
	preload("res://assets/textures/menu_2.jpg"),
	preload("res://assets/textures/menu_3.jpg"),
]
const SHOW_TIME := 11.0  # с, сколько видна одна картинка
const FADE := 2.0
const ZOOM := 1.06  # картинка медленно приближается

var _picture := 0
var _busy := false

@onready var _back: TextureRect = $Back
@onready var _front: TextureRect = $Front
@onready var _buttons: VBoxContainer = $Column/Buttons
@onready var _continue: Button = $Column/Buttons/Continue
@onready var _new: Button = $Column/Buttons/New
@onready var _about: Label = $Column/Buttons/About
@onready var _confirm: VBoxContainer = $Column/Confirm
@onready var _settings: SettingsPanel = $Column/Settings
@onready var _authors: VBoxContainer = $Column/Authors
@onready var _loading: Label = $Column/Loading


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameSettings.load_once()
	var save := SaveGame.read()
	_continue.visible = not save.is_empty()
	_about.visible = _continue.visible
	_about.text = save.get("about", "")
	_continue.pressed.connect(_play.bind(SaveGame.Start.CONTINUE))
	_new.pressed.connect(_ask_new)
	$Column/Buttons/Settings.pressed.connect(func() -> void:
		_buttons.hide()
		_settings.open())
	$Column/Buttons/Authors.pressed.connect(func() -> void:
		_open(_authors, $Column/Authors/Back))
	$Column/Buttons/Quit.pressed.connect(get_tree().quit)
	$Column/Confirm/Yes.pressed.connect(_play.bind(SaveGame.Start.NEW))
	$Column/Confirm/No.pressed.connect(_to_buttons)
	$Column/Authors/Back.pressed.connect(_to_buttons)
	_settings.closed.connect(_to_buttons)
	_to_buttons()
	_picture = randi() % PICTURES.size()
	_front.texture = PICTURES[_picture]
	_slide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _busy and not _buttons.visible:
		if _settings.visible:
			_settings.close()
		else:
			_to_buttons()
		get_viewport().set_input_as_handled()


func _ask_new() -> void:
	if _continue.visible:
		_open(_confirm, $Column/Confirm/No)
	else:
		_play(SaveGame.Start.NEW)


func _open(page: Control, focus: Control) -> void:
	_buttons.hide()
	page.show()
	focus.grab_focus()


func _to_buttons() -> void:
	_confirm.hide()
	_authors.hide()
	_settings.hide()
	_buttons.show()
	(_continue if _continue.visible else _new).grab_focus()


func _play(how: SaveGame.Start) -> void:
	if _busy:
		return
	_busy = true
	SaveGame.start = how
	_buttons.hide()
	_confirm.hide()
	_loading.show()
	for i in 3:  # надпись должна успеть нарисоваться, потом окно замрёт на время загрузки
		await get_tree().process_frame
	get_tree().change_scene_to_file(GAME)


## Картинки плавно сменяют друг друга и медленно приближаются.
func _slide() -> void:
	while is_inside_tree():
		_front.pivot_offset = size * 0.5
		_front.scale = Vector2.ONE
		var tween := create_tween()
		tween.tween_property(_front, "scale", Vector2.ONE * ZOOM, SHOW_TIME + FADE)
		tween.parallel().tween_property(_front, "modulate:a", 0.0, FADE).set_delay(SHOW_TIME)
		_picture = (_picture + 1) % PICTURES.size()
		_back.texture = PICTURES[_picture]
		await tween.finished
		_front.texture = _back.texture
		_front.modulate.a = 1.0
