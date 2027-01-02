extends Control
## Первая сцена игры. Проверяет, что Godot обработал все файлы проекта, и только потом открывает главное меню.
##
## После Pull новые модели и скрипты ещё не импортированы. Если запустить игру сразу, карта откроется
## без героя, земли и надписей. Поэтому игра сама запускает импорт, а если не может, пишет, что делать.
## Скрипт не должен ссылаться на другие классы проекта и на Terrain3D: он нужен, когда они не загрузились.

const MENU_SCENE := "res://scenes/main_menu.tscn"
const SCRIPTS := "res://scripts"
const SKIP := ["res://.godot", "res://addons", "res://raw_data", "res://build"]
const RETRY := "--after-import"  # метка второго запуска, чтобы не импортировать по кругу

const TEXT_IMPORT := "Готовлю новые файлы игры, это может занять пару минут.\nОкно откроется заново само, ничего не закрывайте."
const TEXT_EDITOR := "Godot ещё не обработал новые файлы.\n\n1. Закройте эту игру.\n2. Щёлкните по окну Godot и подождите, пока пропадёт полоса загрузки.\n3. Запустите игру снова кнопкой ▶ справа вверху."
const TEXT_CACHE := "Не получилось подготовить файлы игры.\n\n1. Закройте игру и Godot.\n2. В папке проекта удалите папку .godot, в ней только временные файлы.\n3. Откройте Godot, выберите проект и нажмите «Редактировать».\n4. Дождитесь конца импорта и нажмите ▶ справа вверху."
const TEXT_PLUGIN := "Не загрузился плагин рельефа Terrain3D, без него у карты нет земли.\n\n1. Проверьте, что версия Godot 4.8.\n2. В GitHub Desktop нажмите Fetch origin, затем Pull origin.\n3. Посмотрите, не удалил ли антивирус файлы из папки addons/terrain_3d/bin.\n4. Закройте Godot и откройте проект снова."

const UPDATER := "res://addons/auto_update/updater.gd"
const TEXT_UPDATE := "Проверяю и скачиваю обновления игры…"
const TEXT_PLAY := "\n\nЧтобы играть в старой версии, нажмите пробел."

var _import_pid := -1
var _can_skip := false

@onready var _text: Label = $Text


func _ready() -> void:
	if OS.has_feature("template"):  # в собранной игре всё уже внутри
		_open_game()
		return
	# Из редактора обновляет плагин auto_update, здесь только запуск без редактора.
	if not EngineDebugger.is_active() and RETRY not in OS.get_cmdline_user_args() and await _update():
		return
	_check()


## Скачивает новую версию. Возвращает true, если игру сейчас открывать не нужно.
func _update() -> bool:
	var script: GDScript = load(UPDATER) if ResourceLoader.exists(UPDATER) else null
	if script == null or not script.can_instantiate() or not script.is_allowed():
		return false
	var updater: RefCounted = script.new()  # переменная держит объект, пока работает поток
	_show(TEXT_UPDATE, "")
	var thread := Thread.new()
	thread.start(updater.run)
	while thread.is_alive():
		await get_tree().process_frame
	var result: Dictionary = thread.wait_to_finish()
	_show("", "")
	if result.get("restart", false):
		_import()
		return true
	if result.has("problem"):
		push_warning("Автообновление: " + result.problem)
		_show(result.problem + TEXT_PLAY, "")
		_text.add_theme_font_size_override("font_size", 28)
		_can_skip = true
		return true
	print("Автообновление: ", result.note)
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if _can_skip and event.is_pressed() and event.keycode == KEY_SPACE:
		_can_skip = false
		_text.remove_theme_font_size_override("font_size")
		_show("", "")
		_check()


func _check() -> void:
	var problem := _find_problem()
	if problem == "":
		_open_game()
		return
	push_warning("Игра не готова к запуску: " + problem)
	if not ClassDB.class_exists("Terrain3D") and FileAccess.file_exists("res://.godot/extension_list.cfg"):
		_show(TEXT_PLUGIN, problem)
	elif EngineDebugger.is_active():  # запуск из редактора: импортирует он сам
		_show(TEXT_EDITOR, problem)
	elif RETRY in OS.get_cmdline_user_args():
		_show(TEXT_CACHE, problem)
	else:
		_import()


## Импортирует новые файлы отдельным процессом, потом _process запускает игру заново.
func _import() -> void:
	_show(TEXT_IMPORT, "")
	await get_tree().create_timer(0.3).timeout  # чтобы надпись успела появиться
	_import_pid = OS.create_process(OS.get_executable_path(),
			["--headless", "--path", ProjectSettings.globalize_path("res://"), "--import"])
	if _import_pid < 0:
		_show(TEXT_CACHE, "не запустился импорт")


func _process(_delta: float) -> void:
	if _import_pid < 0 or OS.is_process_running(_import_pid):
		return
	_import_pid = -1
	OS.create_process(OS.get_executable_path(),
			["--path", ProjectSettings.globalize_path("res://"), "--", RETRY])
	get_tree().quit()


func _open_game() -> void:
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


func _show(text: String, details: String) -> void:
	_text.text = text + ("\n\n(%s)" % details if details != "" else "")


## Возвращает первую найденную проблему или пустую строку.
func _find_problem() -> String:
	if not ClassDB.class_exists("Terrain3D"):
		return "нет класса Terrain3D"
	var known := ProjectSettings.get_global_class_list().map(func(item: Dictionary) -> String: return item.path)
	var new_script := _find_unregistered_script(SCRIPTS, known)
	if new_script != "":
		return "новый скрипт " + new_script
	return _find_unimported("res://")


## Ищет новые глобальные классы во всех подпапках scripts.
func _find_unregistered_script(folder: String, known: Array) -> String:
	for file in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		if file.ends_with(".gd") and path not in known \
				and "\nclass_name " in "\n" + FileAccess.get_file_as_string(path):
			return path.trim_prefix("res://")
	for child in DirAccess.get_directories_at(folder):
		var path := folder.path_join(child)
		var new_script := _find_unregistered_script(path, known)
		if new_script != "":
			return new_script
	return ""


## Ищет модели и текстуры, которые Godot ещё не импортировал или импортировал в старой версии.
func _find_unimported(folder: String) -> String:
	if FileAccess.file_exists(folder.path_join(".gdignore")):
		return ""
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".import"):
			continue
		var source := folder.path_join(file.trim_suffix(".import"))
		var settings := ConfigFile.new()
		if not FileAccess.file_exists(source) or settings.load(folder.path_join(file)) != OK:
			continue
		for result: String in settings.get_value("deps", "dest_files", []):
			if not FileAccess.file_exists(result):
				return "новый файл " + source.get_file()
		var stamp := "res://.godot/imported/%s-%s.md5" % [source.get_file(), source.md5_text()]
		if FileAccess.file_exists(stamp) \
				and FileAccess.get_md5(source) not in FileAccess.get_file_as_string(stamp):
			return "обновлённый файл " + source.get_file()
	for child in DirAccess.get_directories_at(folder):
		var path := folder.path_join(child)
		if path in SKIP:
			continue
		var problem := _find_unimported(path)
		if problem != "":
			return problem
	return ""

