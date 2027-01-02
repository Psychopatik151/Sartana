@tool
extends RefCounted
## Делает то же, что кнопка Pull origin: скачивает свежий main и заменяет файлы игры.
##
## Чужие правки не трогает: если обновление задевает изменённые на компьютере файлы,
## Git ничего не меняет, а игрок видит, какие файлы мешают. Исключение: файлы .uid, .import
## и project.godot, которые Godot создаёт и переписывает сам. Их скрипт сначала копирует
## в .git/auto_update_backup, потом ставит версию из main и возвращает поверх неё правки пользователя.
## Работает только в Windows и только на ветке main. Для проверки в другой системе
## задайте переменную окружения SARTANA_UPDATE=1.

const BRANCH := "main"
const PLUGIN_BIN := "addons/terrain_3d/bin/"  # эти файлы заняты, пока открыт Godot
# Без окон входа: репозиторий открыт для чтения. Зависшая загрузка прерывается через 20 секунд.
const GIT_OPTIONS := ["-c", "credential.helper=", "-c", "core.quotepath=false",
		"-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=20"]

var _git := ""
var _folder := ""


static func is_allowed() -> bool:
	return DisplayServer.get_name() != "headless" \
			and (OS.get_name() == "Windows" or OS.get_environment("SARTANA_UPDATE") == "1")


## Выполняется в отдельном потоке. Возвращает restart, problem или note.
func run() -> Dictionary:
	_folder = ProjectSettings.globalize_path("res://").trim_suffix("/")
	OS.set_environment("GIT_TERMINAL_PROMPT", "0")
	OS.set_environment("LC_ALL", "C")
	_git = _find_git()
	if _git == "":
		return {"problem": "Не нашёл Git. Установите GitHub Desktop, он ставит Git вместе с собой, и откройте проект снова."}
	if not FileAccess.file_exists(_folder + "/.git/HEAD"):
		return {"problem": "Эта папка не связана с GitHub, обновляться она не может:\n%s\n\nОткройте в Godot ту папку, которую показывает GitHub Desktop: Repository → Show in Explorer." % _folder}
	var branch := _call(["rev-parse", "--abbrev-ref", "HEAD"])
	if branch.code != 0:
		return {"problem": "Git не смог прочитать папку проекта.\n\n" + branch.text}
	if branch.text != BRANCH:
		return {"note": "Открыта ветка %s, автообновление работает только на %s." % [branch.text, BRANCH], "warning": true}
	_forget_line_endings()
	var fetch := _call(["fetch", "--quiet", "origin", BRANCH])
	if fetch.code != 0:
		push_warning("Автообновление: " + fetch.text)
		return {"note": "Не удалось проверить обновления, возможно, нет интернета. Открыта версия от %s." % _version(), "warning": true}
	if _call(["rev-list", "--count", "HEAD..FETCH_HEAD"]).text == "0":
		return {"note": "Установлена последняя версия игры, от %s." % _version()}
	if _call(["rev-list", "--count", "FETCH_HEAD..HEAD"]).text != "0":
		return {"problem": "Вышла новая версия, но у вас есть свои коммиты, которых нет на GitHub. Я ничего не менял.\n\nЗакройте Godot, в GitHub Desktop нажмите Pull origin, затем Push origin и откройте проект снова."}
	if _call(["diff", "--name-only", "HEAD", "FETCH_HEAD", "--", PLUGIN_BIN]).text != "":
		return {"problem": "Вышла новая версия с обновлением плагина рельефа. Пока Godot открыт, его файлы заняты.\n\nЗакройте Godot, в GitHub Desktop нажмите Pull origin и откройте проект снова."}
	var merge := _call(["merge", "--ff-only", "FETCH_HEAD"])
	var blocked := _blocked_files(merge.text)
	if merge.code != 0 and not blocked.is_empty():
		var plan := _plan_merge(blocked)
		if not plan.conflicts.is_empty():
			blocked = plan.conflicts
		else:
			var backup := "%s/.git/auto_update_backup/%s" % [_folder, Time.get_datetime_string_from_system().replace(":", "-")]
			if _move_files(blocked, _folder, backup):
				merge = _call(["merge", "--ff-only", "FETCH_HEAD"])
				if merge.code == 0:
					_write_files(plan.texts)
				else:
					_move_files(blocked, backup, _folder)
					blocked = _blocked_files(merge.text)
	if merge.code == 0:
		return {"restart": true}
	if blocked.is_empty():
		return {"problem": "Не получилось установить новую версию.\n\nЗакройте Godot, в GitHub Desktop нажмите Pull origin и откройте проект снова.\n\n" + merge.text}
	var names := "\n".join(blocked.slice(0, 10))
	if blocked.size() > 10:
		names += "\nи ещё %d" % (blocked.size() - 10)
	return {"problem": "Вышла новая версия, но она меняет файлы, которые вы тоже изменили. Ваши правки целы, я ничего не менял.\n\n%s\n\nЕсли правки нужны, сохраните их в GitHub Desktop кнопкой Commit to main и нажмите Pull origin.\nЕсли не нужны, там же щёлкните по файлу правой кнопкой и выберите Discard changes. Потом откройте проект снова." % names}


## Godot сохраняет файлы с концами строк LF. Если Git при загрузке записал CRLF, он считает такой файл
## изменённым и не даёт обновиться, хотя внутри всё то же самое. Здесь Git запоминает новый вид файла,
## настоящие правки не затрагиваются.
func _forget_line_endings() -> void:
	var real: PackedStringArray = _call(["diff", "--name-only"]).text.split("\n")
	var same := Array(_call(["ls-files", "--modified"]).text.split("\n", false)).filter(
			func(file: String) -> bool: return file not in real and FileAccess.file_exists(_folder.path_join(file)))
	for start in range(0, same.size(), 100):  # длина команды в Windows ограничена
		_call(["update-index", "--"] + same.slice(start, start + 100))


## Файлы, из-за которых Git отказался обновляться: в его ответе они идут с отступом.
func _blocked_files(text: String) -> PackedStringArray:
	var files := PackedStringArray()
	for line: String in text.split("\n"):
		if line.begins_with("\t"):
			files.append(line.strip_edges())
	return files


## Решает, что делать с мешающими файлами. conflicts: файлы с настоящими правками, их трогать нельзя.
## texts: файлы, где правки пользователя нужно вернуть поверх новой версии.
## Остальные Godot создал или переписал сам, их достаточно заменить версией из main.
func _plan_merge(files: PackedStringArray) -> Dictionary:
	var conflicts := PackedStringArray()
	var texts := {}
	var tracked: PackedStringArray = _call(["ls-files"]).text.split("\n")
	var changed := PackedStringArray()
	for file in files:
		if file not in tracked:
			if file.get_extension() not in ["uid", "import"]:
				conflicts.append(file)
		elif file != "project.godot" and file.get_extension() != "import" or not FileAccess.file_exists(_folder.path_join(file)):
			conflicts.append(file)
		else:
			changed.append(file)
	var old := _read_version("HEAD", changed)
	var new := _read_version("FETCH_HEAD", changed)
	for file in changed:
		if file not in old:
			conflicts.append(file)
			continue
		var mine := FileAccess.get_file_as_string(_folder.path_join(file)).replace("\r", "")
		var result := _merge_settings(old[file], mine, new.get(file, ""), file == "project.godot")
		if result.conflict or (result.changed and file not in new):
			conflicts.append(file)
		elif result.changed:
			texts[file] = result.text
	return {"conflicts": conflicts, "texts": texts}


## Читает файлы из нужной версии. Через архив, а не через вывод Git: так русские буквы не портятся.
func _read_version(version: String, files: PackedStringArray) -> Dictionary:
	var texts := {}
	var present: PackedStringArray = _call(["ls-tree", "-r", "--name-only", version]).text.split("\n")
	var wanted := Array(files).filter(func(file: String) -> bool: return file in present)
	var path := _folder + "/.git/auto_update.zip"
	for start in range(0, wanted.size(), 100):  # длина команды в Windows ограничена
		var zip := ZIPReader.new()
		if _call(["archive", "--format=zip", "--output=" + path, version, "--"] + wanted.slice(start, start + 100)).code == 0 \
				and zip.open(path) == OK:
			for file: String in zip.get_files():
				texts[file] = zip.read_file(file).get_string_from_utf8().replace("\r", "")
			zip.close()
		DirAccess.remove_absolute(path)
	return texts


## Сливает project.godot или .import по отдельным настройкам, порядок строк не важен.
## changed: в новой версии нужно сохранить правки пользователя, conflict: main изменил то же самое иначе.
func _merge_settings(old_text: String, my_text: String, new_text: String, is_project: bool) -> Dictionary:
	var old := _parse_settings(old_text)
	var mine := _parse_settings(my_text)
	var new := _parse_settings(new_text)
	var result := new.duplicate()
	var keys := old.duplicate()
	keys.merge(mine)
	for key: String in keys:
		var value: Variant = mine.get(key)
		if _is_generated(key, is_project) or value == old.get(key) or value == new.get(key):
			continue
		if new.get(key) != old.get(key):
			return {"conflict": true, "changed": true, "text": ""}
		if value == null:
			result.erase(key)
		else:
			result[key] = value
	return {"conflict": false, "changed": result != new, "text": _format_settings(new_text, result)}


## Настройки, которые Godot меняет сам: версия движка, пути к кэшу и то, что он подбирает,
## когда впервые видит текстуру в 3D.
func _is_generated(key: String, is_project: bool) -> bool:
	if is_project:
		return key in ["|config_version", "application|config/features"]
	return not key.begins_with("params|") or key in ["params|compress/mode", "params|compress/normal_map",
			"params|mipmaps/generate", "params|roughness/mode", "params|roughness/src_normal", "params|detect_3d/compress_to"]


## Возвращает {"раздел|ключ": "строки файла с этой настройкой"}.
func _parse_settings(text: String) -> Dictionary:
	var settings := {}
	var section := ""
	var key := ""
	var section_line := RegEx.create_from_string("^\\[[\\w./-]+\\]$")
	var key_line := RegEx.create_from_string("^([\\w./@:-]+)=")
	for line in text.split("\n"):
		var found := key_line.search(line)
		if section_line.search(line) != null:
			section = line.trim_prefix("[").trim_suffix("]")
			key = ""
		elif found != null:
			key = section + "|" + found.get_string(1)
			settings[key] = line
		elif key != "":  # продолжение длинного значения
			settings[key] += "\n" + line
	for name: String in settings:
		settings[name] = settings[name].strip_edges(false, true)
	return settings


## Собирает файл: начало и порядок настроек из новой версии, добавленные пользователем в конце раздела.
func _format_settings(new_text: String, settings: Dictionary) -> String:
	var sections := {"": PackedStringArray()}
	for key: String in settings:
		var section := key.get_slice("|", 0)
		if section not in sections:
			sections[section] = PackedStringArray()
		sections[section].append(settings[key])
	var text := ""
	for line in new_text.split("\n"):  # пояснения в начале файла
		if line != "" and not line.begins_with(";"):
			break
		text += line + "\n"
	for section: String in sections:
		if not sections[section].is_empty():
			text += ("[%s]\n\n" % section if section != "" else "") + "\n".join(sections[section]) + "\n\n"
	return text.strip_edges(false, true) + "\n"


func _write_files(texts: Dictionary) -> void:
	for file: String in texts:
		var output := FileAccess.open(_folder.path_join(file), FileAccess.WRITE)
		if output != null:
			output.store_string(texts[file])


## Переносит файлы из папки в папку, ничего не перезаписывая. Если не вышло, возвращает всё назад.
func _move_files(files: PackedStringArray, from: String, to: String) -> bool:
	var moved := PackedStringArray()
	for file in files:
		var target := to.path_join(file)
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if FileAccess.file_exists(target) or DirAccess.rename_absolute(from.path_join(file), target) != OK:
			for done in moved:
				DirAccess.rename_absolute(to.path_join(done), from.path_join(done))
			return false
		moved.append(file)
	return true


func _find_git() -> String:
	var candidates := PackedStringArray()
	if OS.get_name() == "Windows":
		# GitHub Desktop держит свой Git внутри, в папке с номером версии. Берём самую новую.
		var desktop := OS.get_environment("LOCALAPPDATA").replace("\\", "/") + "/GitHubDesktop"
		var versions := Array(DirAccess.get_directories_at(desktop)) if DirAccess.dir_exists_absolute(desktop) else []
		versions.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) > 0)
		for version: String in versions:
			if version.begins_with("app-"):
				candidates.append("%s/%s/resources/app/git/cmd/git.exe" % [desktop, version])
		candidates.append(OS.get_environment("ProgramFiles").replace("\\", "/") + "/Git/cmd/git.exe")
	for path in candidates:
		if FileAccess.file_exists(path):
			return path
	return "git" if OS.execute("git", ["--version"]) == 0 else ""


func _call(arguments: Array) -> Dictionary:
	var output := []
	var code := OS.execute(_git, GIT_OPTIONS + ["-C", _folder] + arguments, output, true)
	var text: String = output[0] if not output.is_empty() else ""
	return {"code": code, "text": text.replace("\r", "").strip_edges(false, true)}


func _version() -> String:
	return _call(["log", "-1", "--date=format-local:%d.%m.%Y %H:%M", "--format=%cd"]).text
