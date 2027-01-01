extends Node3D
## Сцена осмотра рельефа: подписи контрольных точек и координаты камеры.

## X и Z в метрах от начала координат игры. Источник: контуры OpenStreetMap.
const CONTROL_POINTS := {
	"Свято-Георгиевский храм": Vector2(479, 883),
	"Школа №8": Vector2(407, 278),
	"Аграрный лицей": Vector2(265, -81),
	"Детсад №166": Vector2(774, 86),
	"Перекрёсток Челюскінців / Куркчі": Vector2(484, 722),
}
const LABEL_HEIGHT := 25.0

@onready var _terrain: Terrain3D = $Terrain3D
@onready var _camera: Camera3D = $FlyCamera
@onready var _info: Label = $HUD/Info


func _ready() -> void:
	for title: String in CONTROL_POINTS:
		var point: Vector2 = CONTROL_POINTS[title]
		var label := Label3D.new()
		label.text = title
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.0008
		label.outline_size = 12
		add_child(label)
		var ground := _terrain.data.get_height(Vector3(point.x, 0.0, point.y))
		label.global_position = Vector3(point.x, ground + LABEL_HEIGHT, point.y)


func _process(_delta: float) -> void:
	var p := _camera.global_position
	var ground := _terrain.data.get_height(p)
	_info.text = "X %.0f   Z %.0f   земля %s\n%d кадров/с\nWASD движение, Q/E ниже и выше, Shift быстрее, Esc отпустить мышь" % [
			p.x, p.z, "нет" if is_nan(ground) else "%.1f м" % ground, Engine.get_frames_per_second()]
