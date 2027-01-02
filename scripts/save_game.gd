class_name SaveGame
extends Node
## Сохранение игры: одно на компьютере, лежит в папке данных игры (user://), а не в проекте.
## Само записывается раз в минуту, при выходе в меню и при закрытии окна.
##
## Чтобы сохранялось что-то новое, добавьте в узел с данными группу и три функции:
##     func _enter_tree() -> void: add_to_group(&"saved")
##     func save_key() -> String: return "needs"  # уникальное имя
##     func save_state() -> Dictionary: return {"food": food}
##     func load_state(state: Dictionary) -> void: food = state.get("food", food)
## Можно хранить числа, строки, Vector3, Transform3D, массивы и словари, но не узлы и ресурсы.

signal saved(ok: bool)

enum Start { PREVIEW, NEW, CONTINUE }

const PATH := "user://save.dat"
const BACKUP := "user://save_old.dat"  # предыдущее сохранение, если основное испортится
const DRAFT := "user://save_new.dat"
const VERSION := 1
const AUTOSAVE := 60.0  # с

## Как открыли карту. Выбирает главное меню. PREVIEW значит, что main.tscn запустили отдельно для проверки:
## тогда игра сама ничего не записывает, чтобы не испортить настоящее сохранение.
static var start := Start.PREVIEW

var _left := AUTOSAVE
var _sections := {}  # всё из файла, даже части, которых в этой версии игры нет
var _ready_to_save := false


func _ready() -> void:
	_begin.call_deferred()  # после того, как карта расставит велосипеды


func _begin() -> void:
	if start == Start.CONTINUE:
		_sections = read().get("sections", {})
		for node in get_tree().get_nodes_in_group(&"saved"):
			var state: Variant = _sections.get(node.save_key())
			if state is Dictionary:
				node.load_state(state)
	_ready_to_save = true


func _process(delta: float) -> void:
	if start == Start.PREVIEW:
		return
	_left -= delta
	if _left <= 0.0:
		save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and start != Start.PREVIEW:
		save()


## Записывает игру. Возвращает false, если не получилось, старое сохранение тогда остаётся.
func save() -> bool:
	if not _ready_to_save:
		return false
	_left = AUTOSAVE
	for node in get_tree().get_nodes_in_group(&"saved"):
		_sections[node.save_key()] = node.save_state()
	var ok := _write({"version": VERSION, "saved_at": Time.get_datetime_dict_from_system(),
			"about": _about(), "sections": _sections})
	if not ok:
		push_warning("Не получилось сохранить игру: " + error_string(FileAccess.get_open_error()))
	saved.emit(ok)
	return ok


## Последнее целое сохранение или пустой словарь.
static func read() -> Dictionary:
	for path: String in [PATH, BACKUP]:
		var data := _read_file(path)
		if not data.is_empty():
			return data
	return {}


## Место для записи: высота считается от рельефа. Если рельеф потом поправят, никто не окажется под землёй.
static func lower(at: Transform3D, terrain: Terrain3D) -> Transform3D:
	return at.translated(Vector3.DOWN * _ground(at.origin, terrain))


## Обратно: место из сохранения на нынешнем рельефе.
static func lift(at: Transform3D, terrain: Terrain3D) -> Transform3D:
	return at.translated(Vector3.UP * _ground(at.origin, terrain))


static func _ground(at: Vector3, terrain: Terrain3D) -> float:
	var height := terrain.data.get_height(at) if terrain else 0.0
	return 0.0 if is_nan(height) else height


## Строка для меню: день, время и деньги героя.
func _about() -> String:
	var day := get_tree().get_first_node_in_group(&"day_cycle") as DayCycle
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	var parts := PackedStringArray()
	if day:
		parts.append("%s, %s" % [day.weekday_name(), day.clock()])
	if wallet:
		parts.append(Wallet.in_hryvnias(wallet.money))
	return "  ·  ".join(parts)


## Сначала пишет рядом и только потом заменяет: если выключат свет, старое сохранение уцелеет.
static func _write(data: Dictionary) -> bool:
	var file := FileAccess.open(DRAFT, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(data)
	file.close()
	if _read_file(DRAFT).is_empty():
		return false
	var folder := DirAccess.open("user://")
	if not _read_file(PATH).is_empty():  # испорченный файл не должен вытеснить целую копию
		folder.rename(PATH, BACKUP)
	return folder.rename(DRAFT, PATH) == OK


static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return {}
	var size := file.get_32()
	if size != file.get_length() - 4:  # файл записан не до конца
		return {}
	file.seek(0)
	var data: Variant = file.get_var()
	return data if data is Dictionary and data.get("version", 0) == VERSION else {}
