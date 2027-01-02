class_name Yablochko
extends Node
## Яблочко: катается по посёлку на четырке и изредка врезается в забор. Потом отъезжает и едет дальше.
## Сам водить умеет CarPilot, здесь только характер: куда ехать и когда зазеваться.
##
## О каждой аварии сообщает сигналом crashed и узлам группы "social" (соцсеть в телефоне героя).

signal crashed(place: Vector3, fence: Node3D)

@export var fence_damage: FenceDamage
@export var breaks_fences := false  # true: забор в месте удара остаётся сломанным до утра
@export var first_crash := Vector2(20.0, 40.0)  # с до первой аварии; врезается, только когда герой рядом
@export var next_crash := Vector2(60.0, 120.0)  # и между следующими
@export var crash_speed := Vector2(26.0, 38.0)  # км/ч
@export var daze := Vector2(2.5, 4.5)  # с, приходит в себя после удара

const ROAM := Vector2(60.0, 350.0)  # м от героя, где выбирает, куда поехать
const CLOSE_BY := 60.0  # две поездки из трёх мимо героя, иначе его никогда не увидеть
const SEARCH := 0.25  # с, как часто высматривает забор, когда пора врезаться
const SIGHT := Vector2(7.0, 17.0)  # м до забора
const CLEAR_OF_PEOPLE := 5.0  # м, ближе к людям не врезается
const FENCES := ["забор", "fence", "оград"]
const LINES: Array[String] = ["Ой.", "Та ё-моё!", "Тормоза, блин!", "Забор сам выскочил!", "Нормально, заполируется.",
		"Кто тут забор поставил?", "Ничё не было, едем дальше.", "Очки запотели."]

var _timer := 0.0
var _search := 0.0
var _dazed := 0.0
var _rest := 0.0
var _say_left := 0.0
var _near_trip := false
var _trips := 0
var _no_way := 0  # сколько раз подряд не нашлось, куда поехать
var _on_road := false  # пока дорог нет, машина спрятана под землёй

@onready var car: Car = get_parent()
@onready var pilot: CarPilot = $"../Pilot"
@onready var _bubble: Label3D = $"../Bubble"


func _ready() -> void:
	_timer = randf_range(first_crash.x, first_crash.y)
	pilot.hit.connect(_on_hit)
	pilot.arrived.connect(_on_arrived)
	_bubble.hide()
	pilot.at_wheel = false


## Сеть дорог готова, можно выезжать.
func start(road_map: RoadMap) -> void:
	pilot.road_map = road_map


func _hero() -> Node3D:
	return car.terrain.collision_target


func _go() -> void:
	_trips += 1
	_near_trip = _trips % 3 != 0
	var far := CLOSE_BY if _near_trip else ROAM.y
	for i in 4:
		var place := pilot.road_map.random_place(_hero().global_position, 10.0 if _near_trip else ROAM.x, far)
		if place == Vector3.INF:
			far *= 2.0
		elif pilot.drive_to(place):
			_no_way = 0
			return
	_rest = 3.0
	_no_way += 1
	if _no_way > 2 and pilot.gliding:  # заперт со всех сторон, а герой далеко и не видит
		_no_way = 0
		pilot.place_on_road(_hero().global_position, 120.0)


func _on_arrived() -> void:
	_rest = randf_range(0.5, 3.0)


func _physics_process(delta: float) -> void:
	_say_left -= delta
	if _say_left <= 0.0 and _bubble.visible:
		_bubble.hide()
	if _dazed > 0.0:
		_dazed -= delta
		if _dazed <= 0.0:
			pilot.back_off()
		return
	if pilot.road_map and not _on_road:
		_on_road = pilot.place_on_road(_hero().global_position, 120.0)
		pilot.at_wheel = _on_road
		return
	if pilot.mode == CarPilot.Mode.STOP and _on_road:
		_rest -= delta
		if _rest <= 0.0:
			_go()
		return
	_timer -= delta
	if pilot.gliding or pilot.mode != CarPilot.Mode.DRIVE:
		return
	_search -= delta
	if _timer <= 0.0 and _search <= 0.0 and car.forward_speed() > 4.0:
		_search = SEARCH
		var place := _find_fence()
		if place != Vector3.INF:
			pilot.ram(place, randf_range(crash_speed.x, crash_speed.y))


func _on_hit(place: Vector3, body: Node3D) -> void:
	if pilot.mode != CarPilot.Mode.RAM or not _is_fence(body):
		return
	_timer = randf_range(next_crash.x, next_crash.y)
	_dazed = randf_range(daze.x, daze.y)
	pilot.stop_here()
	_say(LINES.pick_random())
	$"../Crash".play()
	if breaks_fences and fence_damage:
		fence_damage.break_at(place)
	crashed.emit(place, body)
	get_tree().call_group(&"social", &"report", &"fence_crash", place, car)


func _say(line: String) -> void:
	_bubble.text = line
	_bubble.show()
	_say_left = 3.5


## Забор впереди сбоку, до которого можно доехать, никого и ничего по дороге не задев.
func _find_fence() -> Vector3:
	var space := car.get_world_3d().direct_space_state
	var from := car.to_global(Vector3(0.0, 0.7, 0.0))
	for degrees: float in [-28.0, 28.0, -38.0, 38.0, -48.0, 48.0]:
		var way := car.global_basis.z.rotated(Vector3.UP, deg_to_rad(degrees))
		way = Vector3(way.x, 0.0, way.z).normalized()
		var ray := PhysicsRayQueryParameters3D.create(from + way * 2.5, from + way * SIGHT.y, 1, [car.get_rid()])
		var found := space.intersect_ray(ray)
		if not found or not _is_fence(found.collider, found.shape):
			continue
		var away: float = from.distance_to(found.position)
		if away < SIGHT.x or not _is_way_clear(found.position) or not _is_quiet(found.position):
			continue
		return found.position
	return Vector3.INF


## Проезжает дугу до забора в уме: не зацепит ли дерево, столб или человека.
func _is_way_clear(target: Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(2.1, 0.9, 2.6)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1 | Bike.PARKED_LAYER
	query.exclude = [car.get_rid()]
	var space := car.get_world_3d().direct_space_state
	var at := car.global_position
	var way := Vector3(car.global_basis.z.x, 0.0, car.global_basis.z.z).normalized()
	var sharpest := 1.0 / maxf(5.5, car.linear_velocity.length_squared() / 8.0)  # рад на метр пути
	for i in 30:
		var to := (target - at) * Vector3(1.0, 0.0, 1.0)
		if to.length() < 3.6:  # дальше уже сам забор, рядом с ним не должно быть столба или дерева
			query.transform = Transform3D(Basis.looking_at(to), target + Vector3.UP * 0.4)
			return space.intersect_shape(query, 16).all(func(found: Dictionary) -> bool: return _is_fence(found.collider, found.shape))
		way = way.rotated(Vector3.UP, clampf(way.signed_angle_to(to, Vector3.UP), -sharpest, sharpest))
		at += way
		query.transform = Transform3D(Basis.looking_at(way), at + Vector3.UP * 1.1)
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return false


func _is_quiet(place: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = CLEAR_OF_PEOPLE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = place
	query.collision_mask = 1
	query.exclude = [car.get_rid()]
	return not car.get_world_3d().direct_space_state.intersect_shape(query, 32).any(func(found: Dictionary) -> bool:
		return found.collider is Npc or found.collider is CharacterBody3D or found.collider is RigidBody3D)


## Забор узнаётся по имени узла, его родителей или сцены, как их называет сборка улицы.
## Вместе с заборами в одном теле лежат узкие опоры газовой трубы, в них врезаться не нужно.
static func _is_fence(body: Node, shape := -1) -> bool:
	if body is CollisionObject3D and shape >= 0:
		var part := (body as CollisionObject3D).shape_owner_get_owner(body.shape_find_owner(shape)) as CollisionShape3D
		if part and part.shape is BoxShape3D and part.shape.size.x < 0.25:
			return false
	for i in 4:
		if not body:
			return false
		var title := (String(body.name) + " " + body.scene_file_path.get_file()).to_lower()
		if FENCES.any(func(part: String) -> bool: return part in title):
			return true
		body = body.get_parent()
	return false
