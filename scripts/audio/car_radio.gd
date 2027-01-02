class_name CarRadio
extends Node3D
## Радио в машине. Лежит внутри машины, слушает клавиши, только пока герой за рулём:
## Q следующая станция, Z предыдущая, C другая песня, [ и ] громкость.
##
## Станции из assets/radio идут «в эфире»: пока слушаешь одну, на другой песня продолжается.
## «Своя музыка» играет файлы из папки на компьютере игрока, в проект они не попадают.

@export var stations: Array[RadioStation]
@export_range(-24.0, 6.0) var cabin_db := -12.0  # громкость в салоне
@export_range(-24.0, 6.0) var street_db := -3.0  # и снаружи, там её ещё гасит расстояние

const SONGS := "res://assets/audio/radio/"
const OWN_FOLDER := "Сартана радио"  # внутри папки «Музыка»
const OWN_TYPES := ["mp3", "ogg", "wav"]
const OWN_LIMIT := 1000  # песен в своей папке
const CLOSED_HZ := 1100.0  # выше через закрытые двери почти не слышно
const OPEN_HZ := 16000.0
const TUNING := 0.45  # секунд помех при смене станции
const AWAY_LIMIT := 600.0  # дольше этого неважно, сколько минут эфира пропущено
const SHOW_TIME := 6.0
const LINE_TIME := 9.0
const LINE_PAUSE := Vector2(22.0, 40.0)
const VOLUME_STEP := 0.1

# общее для всех машин: пересел, а станция та же
static var _choice := 0
static var _volume := 0.7
static var _air := {}  # станция -> {queue, at, left}

var _running := false
var _request := {}  # песня, которую читает другой поток
var _task := -1
var _hold := 0.0  # сколько ещё звучат помехи или позывные
var _song := {}
var _failed := 0
var _own: Array[String] = []
var _look := 0.0  # когда снова заглянуть в пустую папку
var _shown := 0.0
var _until_line := 0.0
var _lines: Array[String] = []
var _muffled := 1.0

@onready var _car: Car = get_parent()
@onready var _cabin: Camera3D = _car.get_node("CabinCamera")
@onready var _music: AudioStreamPlayer3D = $Music
@onready var _jingle: AudioStreamPlayer3D = $Jingle
@onready var _static: AudioStreamPlayer3D = $Static
@onready var _panel: Control = $HUD/Panel
@onready var _name: Label = $HUD/Panel/Rows/Station
@onready var _what: Label = $HUD/Panel/Rows/Song
@onready var _said: Label = $HUD/Panel/Rows/Line


func _ready() -> void:
	_panel.visible = false
	_music.finished.connect(_next_song.bind(true))


func _exit_tree() -> void:
	_leave()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _unhandled_input(event: InputEvent) -> void:
	if not (_running and _car.active and event is InputEventKey and event.pressed):
		return
	match event.physical_keycode:
		KEY_BRACKETLEFT:
			_change_volume(-VOLUME_STEP)
		KEY_BRACKETRIGHT:
			_change_volume(VOLUME_STEP)
		KEY_Q when not event.echo:
			_tune(_choice + 1)
		KEY_Z when not event.echo:
			_tune(_choice - 1)
		KEY_C when not event.echo:
			if _is_own() and _own.is_empty():
				OS.shell_open(own_folder())
			elif not _is_off():
				_next_song(false)
		_:
			return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# включает радио только герой, а молчит оно, как только машина пуста
	if _running != (_car.occupied and (_running or _car.active)):
		_running = not _running
		if _running:
			_tune(_choice)
		else:
			_leave()
	if _running:
		_hold -= delta
		_finish_loading()
		_wait_for_files(delta)
		_talk(delta)
		_update_sound(delta)
	_shown -= delta
	_panel.visible = _running and _car.active and _shown > 0.0
	_panel.modulate.a = clampf(_shown * 2.0, 0.0, 1.0)


## Папка для своей музыки. Создаётся, когда эту станцию включили в первый раз.
func own_folder() -> String:
	var music := OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if music.is_empty() or not DirAccess.dir_exists_absolute(music):
		music = OS.get_user_data_dir()
	return music.path_join(OWN_FOLDER)


func _is_own() -> bool:
	return _choice == stations.size()


func _is_off() -> bool:
	return _choice > stations.size()


func _tune(choice: int) -> void:
	_leave()
	_choice = posmod(choice, stations.size() + 2)
	_song = {}
	_failed = 0
	_lines.clear()
	_until_line = randf_range(LINE_PAUSE.x, LINE_PAUSE.y)
	if _is_off():
		_show("Радио выключено", "", "")
		return
	_static.play()
	_hold = TUNING
	_show_station("" if _is_own() else stations[_choice].slogan)
	if _is_own():
		_find_own()
		if _own.is_empty():
			return
	if not _air.has(_choice):
		_air[_choice] = {"queue": [], "at": 0.0 if _is_own() else randf_range(5.0, 60.0), "left": Time.get_ticks_msec()}
	var air: Dictionary = _air[_choice]
	if not _is_own():
		air.at += minf((Time.get_ticks_msec() - air.left) / 1000.0, AWAY_LIMIT)
	_load_song()


## Запоминает, на каком месте осталась станция, и замолкает.
func _leave() -> void:
	if _air.has(_choice):
		if _music.playing:
			_air[_choice].at = _music.get_playback_position()
		_air[_choice].left = Time.get_ticks_msec()
	_request = {}
	_music.stop()
	_music.stream = null
	_jingle.stop()
	_static.stop()


func _next_song(with_jingle: bool) -> void:
	if not _running or not _air.has(_choice):
		return
	_music.stop()
	_air[_choice].queue.pop_front()
	_air[_choice].at = 0.0
	if with_jingle and not _is_own():
		_jingle.stream = stations[_choice].jingle
		_jingle.play()
		_hold = _jingle.stream.get_length() if _jingle.stream else 0.0
		_show_station(stations[_choice].slogan)
	else:
		_said.text = ""
	_load_song()


## Просит другой поток прочитать первую песню очереди, чтобы игра не дёрнулась.
func _load_song() -> void:
	var queue: Array = _air[_choice].queue
	if queue.is_empty():
		queue.assign(Array(_own) if _is_own() else Array(stations[_choice].songs))
		queue.shuffle()
		if queue.size() > 1 and queue[0] == _song.get("entry"):
			queue.push_back(queue.pop_front())  # одна и та же песня подряд не звучит
	if queue.is_empty():
		return
	_request = _describe(queue[0])


func _describe(entry: String) -> Dictionary:
	if _is_own():
		return {"entry": entry, "path": entry, "title": entry.get_file().get_basename()}
	var parts := entry.split("|")
	return {"entry": entry, "path": SONGS + parts[0].strip_edges(),
			"title": "%s — %s" % [parts[1].strip_edges(), parts[2].strip_edges()]}


func _finish_loading() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _request.is_empty():
		if _hold <= 0.0:
			_static.stop()
		return
	if not _request.has("done"):
		_request.done = true
		_task = WorkerThreadPool.add_task(_read.bind(_request))
		return
	if _hold > 0.0:
		return
	var song := _request
	_request = {}
	_play(song)


static func _read(song: Dictionary) -> void:
	var path: String = song.path
	if path.begins_with("res://"):
		song.stream = load(path) as AudioStream if ResourceLoader.exists(path) else null
		return
	match path.get_extension().to_lower():
		"mp3":
			song.stream = AudioStreamMP3.load_from_file(path)
		"ogg":
			song.stream = AudioStreamOggVorbis.load_from_file(path)
		"wav":
			song.stream = AudioStreamWAV.load_from_file(path)


func _play(song: Dictionary) -> void:
	var stream: AudioStream = song.get("stream")
	var air: Dictionary = _air[_choice]
	if stream == null or stream.get_length() <= 0.0:
		_failed += 1
		air.queue.pop_front()
		if _is_own():
			_own.erase(song.path)
			_show_station("Не читается: " + song.title)
			if _own.is_empty():
				_static.stop()
				return
		elif _failed > stations[_choice].songs.size():
			_static.stop()
			_show_station("Профилактика на передатчике")
			return
		air.at = 0.0
		_load_song()
		return
	_song = song
	if air.at > stream.get_length() - 2.0:  # пока слушали другое, эта песня кончилась
		air.at = maxf(air.at - stream.get_length(), 0.0)
		air.queue.pop_front()
		_load_song()
		return
	_failed = 0
	_static.stop()
	_music.stream = stream
	_music.play(air.at)
	_show_station(_said.text)


func _find_own() -> void:
	_own.clear()
	_look = 2.0
	var folder := own_folder()
	if not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_recursive_absolute(folder)
	_collect(folder, 3)
	if _air.has(_choice):  # убираем из очереди удалённое
		var queue: Array = _air[_choice].queue
		if not queue.is_empty() and queue[0] not in _own:
			_air[_choice].at = 0.0
		_air[_choice].queue = queue.filter(func(path: String) -> bool: return path in _own)
	if _own.is_empty():
		_show("Своя музыка", "Положите песни mp3, ogg или wav в папку", folder + "\nC  открыть папку")


func _collect(folder: String, depth: int) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.get_extension().to_lower() in OWN_TYPES and _own.size() < OWN_LIMIT:
			_own.append(folder.path_join(file))
	if depth > 0:
		for inner in DirAccess.get_directories_at(folder):
			_collect(folder.path_join(inner), depth - 1)


## Папка пуста: ждём, пока в неё что-нибудь положат.
func _wait_for_files(delta: float) -> void:
	if not _is_own() or not _own.is_empty() or _failed > 0:
		return
	_look -= delta
	if _look <= 0.0:
		_find_own()
		if not _own.is_empty():
			_tune(_choice)


func _talk(delta: float) -> void:
	if _is_off() or _is_own() or not _music.playing:
		return
	_until_line -= delta
	if _until_line > 0.0:
		return
	_until_line = LINE_TIME + randf_range(LINE_PAUSE.x, LINE_PAUSE.y)
	if _lines.is_empty():
		_lines.assign(Array(stations[_choice].lines))
		_lines.shuffle()
	if not _lines.is_empty():
		_show_station(_lines.pop_back())
		_shown = LINE_TIME


func _change_volume(step: float) -> void:
	_volume = clampf(snappedf(_volume + step, VOLUME_STEP), 0.0, 1.0)
	if not _is_off():
		_show_station("Громкость %d" % roundi(_volume * 10.0))


func _show_station(line: String) -> void:
	var title: String = _song.get("title", "")
	if _is_own():
		_show("Своя музыка", title, line)
	else:
		_show("%s  %s" % [stations[_choice].title, stations[_choice].wave], title, line, stations[_choice].color)


func _show(station: String, song: String, line: String, color := Color.WHITE) -> void:
	_name.text = station
	_name.add_theme_color_override("font_color", color)
	_what.text = song
	_what.visible = song != ""
	_said.text = line
	_said.visible = line != ""
	_shown = SHOW_TIME


## В салоне слышно всё, на улице только низ, как из чужой машины.
func _update_sound(delta: float) -> void:
	_muffled = move_toward(_muffled, 0.0 if _cabin.current else 1.0, delta * 8.0)
	var bus := AudioServer.get_bus_index(&"Радио")
	if bus >= 0:
		AudioServer.get_bus_effect(bus, 0).cutoff_hz = OPEN_HZ * pow(CLOSED_HZ / OPEN_HZ, _muffled)
	# на слух громкость растёт неравномерно, поэтому квадрат
	var level := db_to_linear(lerpf(cabin_db, street_db, _muffled)) * _volume * _volume * 2.0
	_music.volume_linear = level
	_jingle.volume_linear = level
	_static.volume_linear = level * 0.5
