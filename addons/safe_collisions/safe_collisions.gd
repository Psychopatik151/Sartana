@tool
extends EditorPlugin
## Обходит вылет редактора Godot 4.8 при открытии карты.
##
## Редактор рисует форму столкновений у каждого объекта сцены и для сложных форм читает сетку обратно
## из видеопамяти. На ноутбуке с AMD Radeon это чтение вернуло пустые данные на беседке, и Godot упал.
## С этой настройкой форма рисуется только у выбранного объекта. На саму игру настройка не влияет.

const SETTING := "editors/3d_gizmos/gizmo_settings/show_collision_shapes_only_when_selected"


func _enter_tree() -> void:
	var settings := EditorInterface.get_editor_settings()
	if settings.has_setting(SETTING) and not settings.get_setting(SETTING):
		settings.set_setting(SETTING, true)
