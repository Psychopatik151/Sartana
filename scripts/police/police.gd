class_name Police
extends Node3D
## Полиция. Приезжает очень редко: только если за короткое время случилось несколько тяжёлых происшествий.
## Одна драка или один наезд её не вызывают. Убрать полицию совсем: снимите галочку enabled.
##
## Едет к месту происшествия, а не за героем: можно просто уйти. Если герой остался, с ним говорят:
## заплатить, уболтать, оформить штраф или убежать. Без денег вместо штрафа несколько часов в отделении.
## Сообщить о происшествии: get_tree().call_group(&"police", &"report", &"knockout", место, житель).

signal called(place: Vector3)  # кто-то позвонил в полицию
signal finished(outcome: StringName)  # bribe, talked, fine, station, escaped или gone: никого не застали

enum State { QUIET, CALLED, DRIVING, SEARCH, TALK, CHASE, LEAVE }

@export var enabled := true  # главный выключатель
@export_group("Когда приезжает")
@export var threshold := 6.0  # сколько баллов должно набраться
@export var knockout_points := 1.0  # герой сам начал драку и уложил жителя
@export var run_over_points := 2.0  # герой сбил человека машиной
@export var memory := 240.0  # с, происшествия старше этого забываются
@export var rest := 1800.0  # с, столько после визита полиция не приезжает ни на что
@export var delay := Vector2(40.0, 70.0)  # с от звонка до выезда машины
@export var start_distance := 170.0  # м, на таком расстоянии машина появляется на дороге
@export_group("Деньги и разговор")
@export var bribe := 200  # грн, договориться на месте
@export var fine := 500  # грн, штраф по закону
@export_range(0.0, 1.0) var talk_chance := 0.5  # шанс уболтать. Не вышло: остаётся только по закону
@export var station_hours := 3.0  # игровых часов в отделении, если на штраф нет денег
@export_group("Поиск и погоня")
@export var find_distance := 45.0  # м от машины, дальше героя не ищут
@export var search_time := 25.0  # с, сколько идут к герою
@export var chase_time := 12.0  # с, сколько бегут за ним

const CAR := "res://scenes/police/police_car.tscn"
const SENIOR := "res://scenes/police/officer_senior.tscn"
const PARTNER := "res://scenes/police/officer_partner.tscn"
const TICK := 0.25
const TALK_REACH := 2.2  # м до героя, с которых начинается разговор
const SHOUT_REACH := 12.0  # м, если не подойти вплотную, говорят отсюда
const CATCH_REACH := 1.5
const HEAD_START := 1.5  # с форы у беглеца
const DRIVE_LIMIT := 150.0  # с, застрявшая в пути машина уезжает
const NEAR_ENOUGH := 25.0  # м до места: если дальше не проехать, выходят и идут пешком
const BLOCKED_TIME := 1.2  # с, меньше, чем ждёт сам CarPilot перед объездом
const LEAVE_LIMIT := 90.0
const HIDE_DISTANCE := 130.0  # м, дальше машину можно убрать
const TURN_TIME := 0.6  # с, за сколько герой поворачивается к полицейскому
const TURN_SIDE := 0.35  # рад, камера чуть сбоку, чтобы герой не закрывал собеседника
const DOORS: Array[Vector3] = [Vector3(1.35, 0.0, 0.3), Vector3(-1.35, 0.0, 0.3)]  # слева водитель

var state := State.QUIET
var terrain: Terrain3D  # рельеф, героя, транспорт и часы даёт main.gd
var player: Player
var transport: Transport
var day: DayCycle

var _clock := 0.0
var _rested := 0.0  # до этого времени полиция отдыхает
var _incidents: Array[Vector2] = []  # время и баллы
var _place := Vector3.ZERO
var _timer := 0.0
var _tick_left := 0.0
var _down := {}  # жители, которые сейчас лежат
var _crowds: Array[NpcCrowd] = []  # у школы, у «Спарты» и другие
var _car: PoliceCar
var _pilot: CarPilot
var _officers: Array[PoliceOfficer] = []
var _blocked := 0.0  # сколько машина стоит рядом с местом и не может проехать
var _boarding := false
var _held: Node3D  # кого держит разговор: герой, машина или велосипед
var _choices: Array[StringName] = []
var _lawful := false  # уболтать не вышло или догнали: взятку больше не берут
var _ran := false
var _turn_from := Vector3.ZERO
var _turn_done := 0.0

@onready var _panel: PolicePanel = $Panel


func _enter_tree() -> void:
	add_to_group(&"police")


func _ready() -> void:
	set_physics_process(enabled)
	set_process_input(false)


## Тяжёлое происшествие по вине героя. kind: knockout или run_over.
func report(kind: StringName, place: Vector3, _who: Node3D = null) -> void:
	var points: float = {&"knockout": knockout_points, &"run_over": run_over_points}.get(kind, 0.0)
	if not enabled or points <= 0.0 or state != State.QUIET or _clock < _rested:
		return
	_incidents.append(Vector2(_clock, points))
	_incidents = _incidents.filter(func(one: Vector2) -> bool: return _clock - one.x <= memory)
	var sum := 0.0
	for one in _incidents:
		sum += one.y
	if sum >= threshold:
		call_to(place)


## Вызывает полицию к месту сразу, без счёта происшествий. Пригодится для сюжета и проверки.
func call_to(place: Vector3) -> void:
	if not enabled or state != State.QUIET:
		return
	_place = place
	_incidents.clear()
	state = State.CALLED
	_timer = randf_range(delay.x, delay.y)
	_panel.notice("Кто-то вызвал полицию")
	# модели грузятся заранее и в фоне, чтобы приезд не дёргал картинку
	for path: String in [CAR, SENIOR, PARTNER]:
		ResourceLoader.load_threaded_request(path)
	called.emit(place)


func _physics_process(delta: float) -> void:
	_clock += delta
	_timer -= delta
	_give_control_back()
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = TICK
		_watch_run_overs()
	match state:
		State.CALLED:
			if _timer <= 0.0:
				_send_car()
		State.DRIVING:
			if _timer <= 0.0:
				_leave(&"gone")
			elif _is_blocked_near(delta):
				_on_arrived()
		State.SEARCH:
			_search()
		State.TALK:
			_talk(delta)
		State.CHASE:
			_chase()
		State.LEAVE:
			_drive_away()


# --- происшествия ---

## Наезд виден по тому, что житель упал рядом с машиной, за рулём которой герой.
func _watch_run_overs() -> void:
	if state != State.QUIET:
		_down.clear()
		return
	if _crowds.is_empty():
		for node in get_parent().find_children("*", "Node3D", true, false):
			if node is NpcCrowd:
				_crowds.append(node)
	var car := transport.ridden() as Car
	for crowd in _crowds:
		for npc in crowd.people:
			if npc.state != Npc.State.FALL and npc.state != Npc.State.LIE:
				_down.erase(npc)
			elif not _down.has(npc):
				_down[npc] = true
				if car and car.distance_to(npc.global_position) < 8.0:
					report(&"run_over", npc.global_position, npc)


# --- дорога ---

func _send_car() -> void:
	_car = (ResourceLoader.load_threaded_get(CAR) as PackedScene).instantiate()
	_car.terrain = terrain
	_car.player = player
	_pilot = _car.get_node("Pilot")
	_pilot.arrived.connect(_on_arrived)
	add_child(_car)
	for path: String in [SENIOR, PARTNER]:
		var officer: PoliceOfficer = (ResourceLoader.load_threaded_get(path) as PackedScene).instantiate()
		officer.terrain = terrain
		officer.visible = false
		officer.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(officer)
		_officers.append(officer)
	if not _put_out_of_sight() or not _pilot.drive_to(_place):
		_finish(&"gone")
		return
	_car.beacon = true
	_blocked = 0.0
	state = State.DRIVING
	_timer = DRIVE_LIMIT


## Ставит машину на дорогу там, где герой не увидит, как она появилась.
func _put_out_of_sight() -> bool:
	var camera := get_viewport().get_camera_3d()
	var done := false
	for i in 8:
		done = _pilot.place_on_road(_place, start_distance) or done
		if done and not camera.is_position_in_frustum(_car.global_position):
			break
	return done


## Дорогу у самого места перегородили: в объезд по всему посёлку ехать незачем.
func _is_blocked_near(delta: float) -> bool:
	var near := _car.global_position.distance_to(_place) < NEAR_ENOUGH
	_blocked = _blocked + delta if near and absf(_car.forward_speed()) < 0.6 else 0.0
	return _blocked > BLOCKED_TIME


func _on_arrived() -> void:
	if state != State.DRIVING:
		return
	_pilot.stop()
	_car.show_driver(false)
	get_tree().call_group(&"fists", &"stop_fight")
	state = State.SEARCH
	_timer = search_time
	for i in _officers.size():
		var officer := _officers[i]
		officer.global_position = _car.to_global(DOORS[i])
		officer.rotation.y = _car.global_rotation.y
		officer.visible = true
		officer.process_mode = Node.PROCESS_MODE_INHERIT
		officer.reset_physics_interpolation()


# --- герой ---

func _hero() -> Node3D:
	var ridden := transport.ridden()
	return ridden if ridden else player


func _gap(officer: PoliceOfficer) -> float:
	var hero := _hero()
	if hero is Car:
		return (hero as Car).distance_to(officer.global_position)
	return officer.global_position.distance_to(hero.global_position)


## Герой на земле и слушает клавиши: не летает над картой и не смотрит в телефон.
func _is_free(hero: Node3D) -> bool:
	return hero.get("active") and hero.is_ancestor_of(get_viewport().get_camera_3d())


func _speed_of(hero: Node3D) -> float:
	return hero.get("linear_velocity").length() if hero is Car else (hero as CharacterBody3D).velocity.length()


func _search() -> void:
	var hero := _hero()
	var senior := _officers[0]
	var gap := _gap(senior)
	_officers[1].watch(_eyes(hero))
	senior.watch(_eyes(hero))
	if _car.global_position.distance_to(hero.global_position) > find_distance:
		senior.stand()
		_panel.say(senior.title, "Никого. Опять зря ехали.")
		_leave(&"gone")
		return
	senior.go(hero.global_position, TALK_REACH * 0.8 if not hero is Car else 1.0)
	var close := gap < TALK_REACH or (_timer <= 0.0 and gap < SHOUT_REACH)
	if close and _speed_of(hero) < 2.0 and _is_free(hero):
		_start_talk()
	elif _timer <= 0.0 and gap >= SHOUT_REACH:
		_leave(&"gone")
	elif _timer < -search_time:
		_leave(&"gone")


func _eyes(hero: Node3D) -> Vector3:
	return hero.global_position + Vector3.UP * (1.1 if hero is Car else 1.6)


# --- разговор ---

func _start_talk() -> void:
	state = State.TALK
	_held = _hero()
	_held.set("active", false)
	_turn_from = -get_viewport().get_camera_3d().global_basis.z
	_turn_done = 0.0
	set_process_input(true)
	get_tree().call_group(&"fists", &"stop_fight")
	_officers[0].stand(true)
	if _ran:
		_ask("Набегался? Теперь только по закону.")
	else:
		_ask("Здравствуйте, патрульная полиция. На вас тут пол-улицы жалуется. Что делать будем?")


func _ask(line: String) -> void:
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	var money := wallet.money if wallet else 0
	_choices.clear()
	var rows := PackedStringArray()
	if not _lawful:
		if money >= bribe:
			_choices.append(&"bribe")
			rows.append("Договориться на месте, %s" % Wallet.in_hryvnias(bribe))
		_choices.append(&"talk")
		rows.append("Уболтать")
	if money >= fine:
		_choices.append(&"fine")
		rows.append("Оформить штраф, %s" % Wallet.in_hryvnias(fine))
	else:
		_choices.append(&"station")
		rows.append("На штраф не хватает: поехать в отделение, %d ч" % roundi(station_hours))
	if not _ran:
		_choices.append(&"run")
		rows.append("Убежать")
	_panel.ask(_officers[0].title, line, rows)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := (event as InputEventKey).physical_keycode
	var number := key - KEY_1 if key >= KEY_1 and key <= KEY_9 else key - KEY_KP_1
	if number >= 0 and number < _choices.size():
		get_viewport().set_input_as_handled()
		_choose(_choices[number])
	elif key == KEY_F2:  # полёт над картой посреди разговора запутал бы управление
		get_viewport().set_input_as_handled()


func _choose(choice: StringName) -> void:
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	match choice:
		&"bribe":
			if wallet.spend(bribe, "Патруль"):
				_part("Ну вот, культурный человек. Мы вас не видели.", &"bribe")
		&"talk":
			if randf() < talk_chance:
				_part("Ладно, насмешил. Иди, и чтоб я тебя тут больше не видел.", &"talked")
			else:
				_lawful = true
				_ask("Сказки бабушке расскажешь. Будем оформлять.")
		&"fine":
			if wallet.spend(fine, "Штраф"):
				_part("Вот квитанция. Всего доброго, не нарушайте.", &"fine")
		&"station":
			_go_to_station()
		&"run":
			_ran = true
			_lawful = true
			_end_talk()
			_panel.say(_officers[0].title, "Стой! Куда?!")
			state = State.CHASE
			_timer = chase_time


func _talk(delta: float) -> void:
	if not is_instance_valid(_held):
		_leave(&"gone")
		return
	_held.set("active", false)  # телефон или полёт могли вернуть управление
	_officers[0].watch(_eyes(_held))
	_officers[1].watch(_eyes(_held))
	if _held == player and _turn_done < 1.0:
		_turn_done = minf(_turn_done + delta / TURN_TIME, 1.0)
		var to := (_officers[0].global_position - player.global_position).rotated(Vector3.UP, TURN_SIDE)
		var from := atan2(_turn_from.x, _turn_from.z)
		var angle := lerp_angle(from, atan2(to.x, to.z), smoothstep(0.0, 1.0, _turn_done))
		player.look_along(Vector3(sin(angle), 0.0, cos(angle)))


func _part(line: String, outcome: StringName) -> void:
	_end_talk()
	_panel.say(_officers[0].title, line)
	_leave(outcome)


func _end_talk() -> void:
	set_process_input(false)
	_choices.clear()
	_panel.close()


## Возвращает управление, когда разговор кончился и на героя снова смотрит его камера.
func _give_control_back() -> void:
	if _held and state != State.TALK:
		if not is_instance_valid(_held):
			_held = null
		elif _held.is_ancestor_of(get_viewport().get_camera_3d()):
			_held.set("active", true)
			_held = null


func _go_to_station() -> void:
	_end_talk()
	state = State.LEAVE
	_timer = LEAVE_LIMIT
	await _panel.fade(true)
	day.skip(station_hours)
	_finish(&"station")
	_panel.notice("Отпустили через %d ч с предупреждением" % roundi(station_hours))
	await _panel.fade(false)


# --- погоня ---

func _chase() -> void:
	var hero := _hero()
	var gap := _gap(_officers[0])
	for officer in _officers:
		officer.watch(_eyes(hero))
		if _timer < chase_time - HEAD_START:
			officer.go(hero.global_position, 1.0, true)
	if _timer > chase_time - HEAD_START:
		return
	if gap < CATCH_REACH and _speed_of(hero) < PoliceOfficer.CATCH_SPEED and _is_free(hero):
		_start_talk()
	elif _timer <= 0.0 or gap > find_distance:
		_panel.say(_officers[0].title, "Да ну его. Жарко.")
		_leave(&"escaped")


# --- отъезд ---

func _leave(outcome: StringName) -> void:
	state = State.LEAVE
	_timer = LEAVE_LIMIT
	_boarding = _officers.any(func(one: PoliceOfficer) -> bool: return one.visible)
	finished.emit(outcome)
	_car.beacon = false
	for i in _officers.size():
		_officers[i].watch(Vector3.INF)
		_officers[i].go(_car.to_global(DOORS[i]), 0.6)
	if not _boarding:
		_pilot.drive_to(_far_point())


func _drive_away() -> void:
	if not is_instance_valid(_car):
		return
	if _boarding:
		for officer in _officers:
			# застрявший полицейский садится, не дойдя
			if officer.visible and (officer.is_there() or _timer < LEAVE_LIMIT - 30.0):
				officer.visible = false
				officer.process_mode = Node.PROCESS_MODE_DISABLED
		if _officers.any(func(one: PoliceOfficer) -> bool: return one.visible):
			return
		_boarding = false
		_car.show_driver(true)
		_timer = LEAVE_LIMIT
		_pilot.drive_to(_far_point())
		return
	var away := _car.global_position.distance_to(get_viewport().get_camera_3d().global_position)
	if away > HIDE_DISTANCE or (_timer <= 0.0 and not _car.is_seen()):
		_remove()


## Куда уехать: вдоль улицы прочь от героя.
func _far_point() -> Vector3:
	var away := _car.global_position - _hero().global_position
	away.y = 0.0
	var way := away.normalized() if away.length() > 1.0 else _car.global_basis.z
	return _car.global_position + way * start_distance * 1.5


func _finish(outcome: StringName) -> void:
	finished.emit(outcome)
	_remove()


func _remove() -> void:
	for node: Node in [_car] + _officers:
		if is_instance_valid(node):
			node.queue_free()
	_car = null
	_pilot = null
	_officers.clear()
	_boarding = false
	_lawful = false
	_ran = false
	_rested = _clock + rest
	state = State.QUIET
