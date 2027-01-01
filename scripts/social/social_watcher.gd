class_name SocialWatcher
extends Node
## Замечает, что герой кого-то сбил, врезался, перевернулся или дрифтует, и рассказывает соцсети.
## Сам ничего в игре не меняет, только смотрит.

@export var network: SocialNetwork

const IMPACT := 4.0  # м/с, настолько скорость падает за один шаг при ударе
const NOISE: Array[String] = ["Дорога", "Опора", "Щебень", "Газон", "Бордюр", "Дорожка", "Трава"]  # о землю не врезаются
const LOUD := 100.0 / 3.6

var _crowd: NpcCrowd
var _states := {}  # Npc: что делал в прошлый раз
var _bikes := {}  # Bike: лежал ли
var _speeds := {}  # машина: скорость в прошлом шаге
var _hits := {}  # машина: чего коснулась, когда, и когда был удар
var _drift := 0.0
var _upside := 0.0


func _ready() -> void:
	process_physics_priority = 1  # после прохожих: к этому времени они уже упали
	_start.call_deferred()


func _start() -> void:
	for node in get_parent().get_parent().find_children("*", "NpcCrowd", true, false):
		_crowd = node


func _physics_process(delta: float) -> void:
	if not _crowd:
		return
	for vehicle in _crowd.cars:
		_watch_car(vehicle.body, delta)
	for npc in _crowd.people:
		var was: int = _states.get(npc, npc.state)
		_states[npc] = npc.state
		if npc.state == was:
			continue
		if npc.state == Npc.State.FALL:
			if npc.get("fall_cause") == &"fight":  # о драке сообщают отдельно
				continue
			_report(&"hit", npc)
		elif npc.state == Npc.State.DODGE and randf() < 0.5:
			_report(&"dodge", npc)
	var transport := get_tree().get_first_node_in_group(&"transport") as Transport
	if transport:
		for bike in transport.parked:
			if bike.lying and not _bikes.get(bike, bike.lying):
				_report(&"bike", bike)
			_bikes[bike] = bike.lying


func _report(kind: StringName, node: Node3D) -> void:
	var car := _nearest_car(node.global_position)
	network.report(kind, node.global_position, node, {"car": car, "speed": _speeds.get(car, Vector3.ZERO).length()})


func _nearest_car(place: Vector3) -> VehicleBody3D:
	var found: VehicleBody3D
	var best := 12.0
	for vehicle in _crowd.cars:
		var distance := vehicle.body.global_position.distance_to(place)
		if distance < best:
			best = distance
			found = vehicle.body
	return found


func _watch_car(body: VehicleBody3D, delta: float) -> void:
	if not body.contact_monitor:
		body.contact_monitor = true
		body.max_contacts_reported = 6
	var speed := body.linear_velocity
	var before: Vector3 = _speeds.get(body, speed)
	_speeds[body] = speed
	if not body.get("occupied") or body.is_in_group(&"yablochko"):  # об авариях Яблочка сообщает он сам
		return
	var now := Time.get_ticks_msec()
	# касание физика иногда сообщает на шаг раньше или позже, чем падает скорость
	var hit: Dictionary = _hits.get_or_add(body, {"node": null, "touched": -1000, "struck": -1000, "speed": 0.0})
	for other in body.get_colliding_bodies():
		if other is Node3D and not other is Npc and not other is Terrain3D and not _is_ground(other):
			hit.node = other
			hit.touched = now
	if before.length() > IMPACT and ((before - speed) * Vector3(1, 0, 1)).length() > IMPACT:
		hit.struck = now
		hit.speed = before.length()
	if hit.touched > 0 and hit.struck > 0 and absi(hit.touched - hit.struck) < 60 and is_instance_valid(hit.node):
		network.report(&"crash", body.to_global(Vector3(0, 0, 1.9)), hit.node, {"car": body, "speed": hit.speed})
		hit.struck = -1000
	_drift = _drift + delta if body.get("skid") > 0.5 else maxf(_drift - delta, 0.0)
	if _drift > 2.2:
		_drift = 0.0
		network.report(&"drift", body.global_position, null, {"car": body, "speed": speed.length()})
	_upside = _upside + delta if body.global_basis.y.y < 0.3 else 0.0
	if _upside > 1.0:
		_upside = -1000.0  # об одном перевороте пишут один раз
		network.report(&"flip", body.global_position, null, {"car": body, "speed": speed.length()})
	if speed.length() > LOUD:
		network.report(&"speed", body.global_position, null, {"car": body, "speed": speed.length()})


func _is_ground(node: Node) -> bool:
	while node and node.name != &"Main":
		for title in NOISE:
			if str(node.name).contains(title):
				return true
		node = node.get_parent()
	return false
