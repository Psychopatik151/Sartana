class_name NpcCrowd
extends Node3D
## Прохожие квартала: знает, где игрок, машины и остановка, и раз в четверть секунды решает,
## кого обновлять каждый кадр, кого редко, а кого не показывать.

signal person_hit(npc: Npc, car: VehicleBody3D, speed: float)  # скорость в м/с

@export var bus_stop_route: Path3D  # путь в координатах остановки, встаёт на ближайшую к нему

const TIER_TIME := 0.25
const TALK_DISTANCE := 2.6  # м, с какого расстояния можно заговорить


class Vehicle:
	var body: VehicleBody3D
	var centre := Vector3(0.0, 0.7, 0.0)
	var half := Vector3(0.9, 0.8, 2.1)
	var half_width := 0.9
	var reach := 2.3

	func _init(vehicle: VehicleBody3D) -> void:
		body = vehicle
		var box := AABB()
		for node in vehicle.find_children("*", "CollisionShape3D", true, false):
			var shape := node as CollisionShape3D
			if shape.shape:
				var part := vehicle.global_transform.affine_inverse() * shape.global_transform \
						* shape.shape.get_debug_mesh().get_aabb()
				box = part if box.size == Vector3.ZERO else box.merge(part)
		if box.size != Vector3.ZERO:
			centre = box.get_center()
			half = box.size * 0.5
			half_width = half.x
			reach = half.z + absf(centre.z)

	## Достаёт ли кузов до человека, стоящего в точке at.
	func touches(at: Vector3, height: float, margin: float) -> bool:
		var p := (body.to_local(at + Vector3.UP * height * 0.5) - centre).abs() - half
		return p.x < margin and p.z < margin and p.y < height * 0.5


var people: Array[Npc] = []
var cars: Array[Vehicle] = []
var bodies: Array[RID] = []
var obstacles := PackedVector2Array()  # все, кого надо обходить: прохожие, игрок, стоящие машины
var owners: Array[Node] = []
var velocities := PackedVector2Array()  # кто куда идёт, чтобы обходить заранее
var player_head := Vector3.INF
var kids_look_away := false  # пока герой справляет нужду

var _player: Node3D
var _terrain: Terrain3D
var _transport: Transport
var _tier_left := 0.0
var _panel := NpcTalkPanel.new()
var _near: Npc  # с кем можно заговорить
var _near_score := INF
var _speaker: Npc  # с кем игрок говорит сейчас
var _talk: NpcTalk
var _lines := PackedStringArray()
var _line := 0
var _thud: AudioStreamPlayer3D


func _enter_tree() -> void:
	add_to_group(&"crowd")


func _ready() -> void:
	process_physics_priority = -1  # места людей нужны раньше, чем они пойдут
	add_child(_panel)
	get_tree().node_added.connect(_on_node_added)
	_start.call_deferred()


func _start() -> void:
	var scene := get_tree().current_scene if get_tree().current_scene else owner
	_player = get_tree().get_first_node_in_group("player")
	_transport = get_tree().get_first_node_in_group("transport")
	for node in scene.find_children("*", "Terrain3D", true, false):
		_terrain = node
	for node in scene.find_children("*", "VehicleBody3D", true, false):
		_add_car(node)
	if _player is CollisionObject3D:
		bodies.append((_player as CollisionObject3D).get_rid())
	for node in find_children("*", "AnimatableBody3D", true, false):
		if node is Npc:
			people.append(node)
			bodies.append(node.get_rid())
	_place_bus_stop(scene)
	for npc in people:
		npc.crowd = self
		npc.setup()
	var chats := NpcSmallTalk.new()
	chats.crowd = self
	add_child(chats)


func _on_node_added(node: Node) -> void:
	if node is VehicleBody3D:
		_add_car.call_deferred(node)


func _add_car(node: VehicleBody3D) -> void:
	if not is_instance_valid(node) or cars.any(func(car: Vehicle) -> bool: return car.body == node):
		return
	cars.append(Vehicle.new(node))
	node.tree_exiting.connect(func() -> void:
		cars = cars.filter(func(car: Vehicle) -> bool: return car.body != node))


## Остановки стоят там, где их поставила сборка улицы, поэтому путь подстраивается под ближайшую.
func _place_bus_stop(scene: Node) -> void:
	var stops := scene.find_child("Остановки", true, false)
	if not stops or not bus_stop_route:
		return
	var best := INF
	var place := bus_stop_route.global_transform
	for stop: Node3D in stops.get_children():
		var distance := stop.global_position.distance_to(bus_stop_route.global_position)
		if distance < best:
			best = distance
			place = stop.global_transform
	if best < 60.0:
		bus_stop_route.global_transform = place.orthonormalized()


func _physics_process(delta: float) -> void:
	obstacles.clear()
	owners.clear()
	velocities.clear()
	player_head = Vector3.INF
	if _player and _player.visible:  # в машине игрок спрятан
		player_head = _player.global_position + Vector3.UP * 1.65
		_add_obstacle(_player, _player.global_position, _flat(_player.get("velocity")))
	elif _transport and _transport.ridden() is Bike:  # на велосипеде героя видят и обходят, как пешего
		var bike := _transport.ridden()
		player_head = bike.global_position + Vector3.UP * 1.75
		_add_obstacle(bike, bike.global_position, _flat(bike.get("velocity")))
	if _transport:
		for bike in _transport.parked:
			_add_obstacle(bike, bike.global_position)
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):  # гости «Спарты» и прохожие обходят и друг друга
		for npc in crowd.people:
			if npc.tier < 2:
				_add_obstacle(npc, npc.global_position, npc.velocity)
	for car in cars:
		if car.body.linear_velocity.length_squared() < 4.0:
			# стоящую машину обходят как ряд точек вдоль кузова
			for k: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				_add_obstacle(car.body, car.body.to_global(car.centre + Vector3(0.0, 0.0, car.half.z * k)))
	_update_talk()
	_tier_left -= delta
	if _tier_left > 0.0:
		return
	_tier_left = TIER_TIME
	var camera := get_viewport().get_camera_3d()
	if camera:
		for npc in people:
			npc.set_tier(camera.global_position.distance_to(npc.global_position))


func _flat(velocity: Variant) -> Vector2:
	return Vector2(velocity.x, velocity.z) if velocity is Vector3 else Vector2.ZERO


## Занято ли место кем-то, кроме самого жителя.
func is_taken(npc: Npc, at: Vector2, margin: float) -> bool:
	for i in obstacles.size():
		if owners[i] != npc and obstacles[i].distance_to(at) < margin:
			return true
	return false


func _add_obstacle(node: Node, at: Vector3, velocity := Vector2.ZERO) -> void:
	velocities.append(velocity)
	obstacles.append(Vector2(at.x, at.z))
	owners.append(node)


## Машина сбила жителя: глухой удар, вмятина на кузове, остальным частям игры сигнал.
func hit_person(npc: Npc, car: VehicleBody3D, speed: float) -> void:
	if not _thud:
		_thud = AudioStreamPlayer3D.new()
		_thud.stream = preload("res://assets/audio/car/body.wav")
		_thud.unit_size = 8.0
		add_child(_thud)
	_thud.global_position = npc.global_position + Vector3.UP * 0.8
	_thud.play()
	var damage: CarDamage = car.get("damage")
	if damage:
		var at := car.to_local(npc.global_position)
		at = Vector3(clampf(at.x, -0.75, 0.75), 0.65, clampf(at.z, -2.1, 1.75))
		damage.hit(at, Vector3(0.0, 0.0, -signf(at.z)), minf(1.0 + speed * 0.11, 3.6))
	car.linear_velocity *= 0.95
	person_hit.emit(npc, car, speed)


func land_height(at: Vector3) -> float:
	return _terrain.data.get_height(at) if _terrain and _terrain.data else NAN


## Никого и никакой машины вплотную, можно вставать.
func is_free(npc: Npc, margin: float) -> bool:
	if player_head != Vector3.INF and player_head.distance_to(npc.global_position + Vector3.UP * 1.65) < 0.65:
		return false
	return not cars.any(func(car: Vehicle) -> bool: return car.touches(npc.global_position, npc.height, 0.4 + margin))


# --- разговор с игроком ---

func is_talking() -> bool:
	return _speaker != null


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := (event as InputEventKey).physical_keycode
	var number := key - KEY_1 if key >= KEY_1 and key <= KEY_9 else key - KEY_KP_1
	if key == KEY_F:
		if _speaker:
			_next_line()
		elif _near:
			_start_talk(_near)
		else:
			return
	elif _speaker and number >= 0 and number <= 8:
		if _line == _lines.size() - 1 and number < _talk.options().size():
			_lines = _talk.choose(number)
			_line = 0
			_show_line()
	else:
		return
	get_viewport().set_input_as_handled()


func _start_talk(npc: Npc) -> void:
	_speaker = npc
	_talk = NpcTalk.new(npc, self)
	_lines = _talk.greeting()
	_line = 0
	npc.start_chat()
	_show_line()


## F листает ответ, а когда выбраны вопросы, прощается или возвращает к ним со страницы внутри.
func _next_line() -> void:
	if _line < _lines.size() - 1:
		_line += 1
	elif _talk.options().is_empty():
		_stop_talk()
		return
	elif _talk.is_inside():
		_talk.back()
	else:
		_lines = _talk.farewell()
		_line = 0
	_show_line()


func _show_line() -> void:
	var last := _line == _lines.size() - 1
	var options := _talk.options() if last else PackedStringArray()
	var hint := "F  дальше"
	if last:
		hint = "F  закончить" if options.is_empty() else "цифра  спросить     F  " + ("назад" if _talk.is_inside() else "попрощаться")
	_panel.show_line(_speaker.dialogue.title, _lines[_line], options, hint)


func _stop_talk() -> void:
	var was := _speaker
	_speaker = null
	_talk = null
	_near = null
	_panel.clear()
	was.end_chat()


# --- время и погода для разговоров ---

func weather() -> Weather:
	return get_tree().get_first_node_in_group(&"weather") as Weather


func hour() -> float:
	var day := get_tree().get_first_node_in_group(&"day_cycle") as DayCycle
	return day.hour if day else 12.0


## Игровые минуты с начала игры.
func minutes() -> float:
	var day := get_tree().get_first_node_in_group(&"day_cycle") as DayCycle
	return day.total_minutes() if day else 0.0


## Игрок ушёл, сел в машину или житель отскочил: разговор кончился. Иначе ищет, с кем заговорить.
func _update_talk() -> void:
	var here: bool = player_head != Vector3.INF and _player.get("active") != false and _player.get("downed") != true
	if _speaker:
		if not here or _speaker.state != Npc.State.CHAT \
				or _flat_distance(_speaker) > Npc.CHAT_LEAVE:
			_stop_talk()
		return
	var found: Npc
	var best := INF
	var camera := get_viewport().get_camera_3d()
	if here and camera:
		for npc in people:
			var distance := _flat_distance(npc)
			if distance > TALK_DISTANCE or not npc.can_talk():
				continue
			# из нескольких рядом выбирает того, на кого смотрит камера
			var to := (npc.global_position - _player.global_position) * Vector3(1.0, 0.0, 1.0)
			var ahead := -camera.global_basis.z * Vector3(1.0, 0.0, 1.0)
			var score := distance + 1.5 * ahead.angle_to(to)
			if score < best:
				best = score
				found = npc
	_near_score = best
	# рядом люди из другой толпы: заговорит только один, тот, кто ближе
	for other: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		if other != self and (other._speaker or (other._near and other._near_score < best)):
			found = null
	if found == _near:
		return
	_near = found
	if _near:
		_panel.show_prompt(_near.dialogue.title)
	else:
		_panel.clear()


func _flat_distance(npc: Npc) -> float:
	var to := player_head - npc.global_position
	return Vector2(to.x, to.z).length()
