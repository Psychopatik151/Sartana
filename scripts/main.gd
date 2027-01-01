extends Node3D
## Главная сцена: игрок на улице, по F2 камера для осмотра карты с подписями.

## X и Z в метрах от начала координат игры. Источник: контуры OpenStreetMap.
const CONTROL_POINTS := {
	"Свято-Георгиевский храм": Vector2(479, 883),
	"Школа №8": Vector2(407, 278),
	"Аграрный лицей": Vector2(265, -81),
	"Детсад №166": Vector2(774, 86),
	"Перекрёсток Челюскінців / Куркчі": Vector2(484, 722),
	"Въездной знак": Vector2(-1951, 664),
}
const LABEL_HEIGHT := 25.0
const PLAYER_HELP := "WASD бег, Shift быстрее, Ctrl шагом, пробел прыжок, колесо камера\nF2 полёт над картой, Esc отпустить мышь"
const FLY_HELP := "WASD движение, Q/E ниже и выше, Shift быстрее\nF2 вернуться к персонажу, Esc отпустить мышь"

var _flying := false
var _labels := Node3D.new()

@onready var _terrain: Terrain3D = $Terrain3D
@onready var _player: CharacterBody3D = $Player
@onready var _fly: Camera3D = $FlyCamera
@onready var _info: Label = $HUD/Info


func _ready() -> void:
	add_child(_labels)
	for title: String in CONTROL_POINTS:
		var point: Vector2 = CONTROL_POINTS[title]
		var label := Label3D.new()
		label.text = title
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.0008
		label.outline_size = 12
		_labels.add_child(label)
		var ground := _terrain.data.get_height(Vector3(point.x, 0.0, point.y))
		label.global_position = Vector3(point.x, ground + LABEL_HEIGHT, point.y)
	var start := _player.global_position
	_player.global_position.y = _terrain.data.get_height(start) + 0.3
	_set_flying(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F2:
		_set_flying(not _flying)


func _process(_delta: float) -> void:
	var p := _fly.global_position if _flying else _player.global_position
	_info.text = "X %.0f   Z %.0f   %d кадров/с\n%s" % [
			p.x, p.z, Engine.get_frames_per_second(), FLY_HELP if _flying else PLAYER_HELP]


func _set_flying(on: bool) -> void:
	_flying = on
	_labels.visible = on
	_fly.set_process(on)
	_fly.set_process_unhandled_input(on)
	_player.set_active(not on)
	if on:
		var view := get_viewport().get_camera_3d()
		_fly.global_position = _player.global_position + Vector3(0, 25, 0)
		_fly.rotation = Vector3(-0.35, view.global_rotation.y if view else 0.0, 0)
		_fly.make_current()
		_terrain.set_camera(_fly)
