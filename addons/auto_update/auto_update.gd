@tool
extends EditorPlugin
## При открытии проекта в Godot делает то же, что кнопка Pull origin: скачивает свежий main
## и перезапускает редактор, чтобы он прочитал новые файлы.
##
## Чужие правки не трогает: если обновление задевает изменённые на компьютере файлы,
## Git ничего не меняет, а плагин показывает, какие файлы мешают.
## Работает только в Windows и только на ветке main. Для проверки в другой системе
## задайте переменную окружения SARTANA_UPDATE=1.

const BRANCH := "main"
const PLUGIN_BIN := "addons/terrain_3d/bin/"  # эти файлы заняты, пока открыт Godot
const TITLE := "Обновление игры"
# Без окон входа: репозиторий открыт для чтения. Зависшая загрузка прерывается через 20 секунд.
const GIT_OPTIONS := ["-c", "credential.helper=", "-c", "core.quotepath=false",
		"-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=20"]

var _git := ""
var _folder := ""
var _thread: Thread
var _wait_window: AcceptDialog


func _enter_tree() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.get_name() != "Windows" and OS.get_environment("SARTANA_UPDATE") != "1":
		return
	_run.call_deferred()


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	if _wait_window != null:
		_wait_window.queue_free()


func _run() -> void:
	# Пока Godot читает и импортирует файлы, менять их нельзя.
	var files := EditorInterface.get_resource_filesystem()
	while files.is_scanning() or (files.has_method("is_importing") and files.call("is_importing")):
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(0.5).timeout

	_folder = ProjectSettings.globalize_path("res://").trim_suffix("/")
	OS.set_environment("GIT_TERMINAL_PROMPT", "0")
	OS.set_environment("LC_ALL", "C")
	_show_wait()
	# Правки, сделанные до этого окна, сначала попадают в файлы, чтобы Git их увидел.
	if not EditorInterface.get_unsaved_scenes().is_empty():
		EditorInterface.save_all_scenes()
	_thread = Thread.new()
	_thread.start(_update)
	while _thread.is_alive():
		await get_tree().process_frame
	var result: Dictionary = _thread.wait_to_finish()
	_wait_window.hide()  # иначе следующее окно не сможет открыться
	_wait_window.queue_free()
	_wait_window = null

	if result.get("restart", false):
		EditorInterface.restart_editor(false)
	elif result.has("problem"):
		_show_problem(result.problem)
	else:
		_toast(result.note, result.get("warning", false))


## Выполняется в отдельном потоке. Возвращает restart, problem или note.
func _update() -> Dictionary:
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
	if merge.code == 0:
		return {"restart": true}
	var blocked := PackedStringArray()
	for line: String in merge.text.split("\n"):
		if line.begins_with("\t"):
			blocked.append(line.strip_edges())
	if blocked.is_empty():
		return {"problem": "Не получилось установить новую версию.\n\nЗакройте Godot, в GitHub Desktop нажмите Pull origin и откройте проект снова.\n\n" + merge.text}
	var names := "\n".join(blocked.slice(0, 10))
	if blocked.size() > 10:
		names += "\nи ещё %d" % (blocked.size() - 10)
	return {"problem": "Вышла новая версия, но она меняет файлы, которые вы тоже изменили. Ваши правки целы, я ничего не менял.\n\n%s\n\nЕсли правки нужны, сохраните их в GitHub Desktop кнопкой Commit to main и нажмите Pull origin.\nЕсли не нужны, там же щёлкните по файлу правой кнопкой и выберите Discard changes. Потом откройте проект снова." % names}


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


func _show_wait() -> void:
	_wait_window = AcceptDialog.new()
	_wait_window.title = TITLE
	_wait_window.dialog_text = "Проверяю и скачиваю обновления игры.\nЕсли они есть, Godot перезапустится сам."
	_wait_window.dialog_close_on_escape = false
	_wait_window.dialog_hide_on_ok = false
	_wait_window.get_ok_button().hide()
	EditorInterface.get_base_control().add_child(_wait_window)
	_wait_window.popup_centered()


func _show_problem(text: String) -> void:
	push_warning("Автообновление: " + text)
	var dialog := AcceptDialog.new()
	dialog.title = TITLE
	dialog.dialog_text = text
	dialog.dialog_autowrap = true
	dialog.ok_button_text = "Понятно"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_centered(Vector2i(720, 300))


func _toast(text: String, warning: bool) -> void:
	print("Автообновление: " + text)
	EditorInterface.get_editor_toaster().push_toast(text,
			EditorToaster.SEVERITY_WARNING if warning else EditorToaster.SEVERITY_INFO)
