@tool
extends EditorPlugin
## При открытии проекта в Godot делает то же, что кнопка Pull origin: скачивает свежий main
## и перезапускает редактор, чтобы он прочитал новые файлы.
##
## Само обновление описано в updater.gd. При запуске игры без редактора его вызывает scripts/boot.gd.

const TITLE := "Обновление игры"
const Updater := preload("res://addons/auto_update/updater.gd")

var _busy := 0  # сколько раз Godot начал импорт и ещё не закончил
var _thread: Thread
var _wait_window: AcceptDialog


func _enter_tree() -> void:
	if not Updater.is_allowed():
		return
	_run.call_deferred()


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	if _wait_window != null:
		_wait_window.queue_free()


func _run() -> void:
	# Пока Godot читает и импортирует файлы, менять их нельзя. Ждём двух спокойных секунд подряд:
	# часть текстур он переимпортирует уже после первого показа сцены.
	var files := EditorInterface.get_resource_filesystem()
	files.resources_reimporting.connect(func(_list: PackedStringArray) -> void: _busy += 1)
	files.resources_reimported.connect(func(_list: PackedStringArray) -> void: _busy = maxi(_busy - 1, 0))
	var calm := 0
	while calm < 8:
		await get_tree().create_timer(0.25).timeout
		calm = 0 if files.is_scanning() or _busy > 0 else calm + 1

	_show_wait()
	# Правки, сделанные до этого окна, сначала попадают в файлы, чтобы Git их увидел.
	if not EditorInterface.get_unsaved_scenes().is_empty():
		EditorInterface.save_all_scenes()
	_thread = Thread.new()
	var updater := Updater.new()  # переменная держит объект, пока работает поток
	_thread.start(updater.run)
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
