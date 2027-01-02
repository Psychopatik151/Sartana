class_name Yablochko
extends Node
## Яблочко: катается по посёлку на четырке и изредка врезается в забор. Потом отъезжает и едет дальше.
## Сам водить умеет CarPilot, здесь только характер: куда ехать и когда зазеваться.
##
## О каждой аварии сообщает сигналом crashed и узлам группы "social" (соцсеть в телефоне героя).

signal crashed(place: Vector3, fence: Node3D)

@export var fence_damage: FenceDamage
@export var breaks_fences := false  # true: забор в месте удара остаётся сломанным до утра
@export var first_crash := Vector2(30.0, 60.0)  # с рядом с героем до первой аварии
@export var next_crash := Vector2(100.0, 220.0)  # и между следующими
@export var crash_speed := Vector2(26.0, 38.0)  # км/ч
@export var daze := Vector2(2.5, 4.5)  # с, приходит в себя после удара

const ROAM := Vector2(60.0, 600.0)  # м от героя, где выбирает, куда поехать
const CLOSE_BY := 130.0  # каждая вторая поездка мимо героя, иначе его никогда не увидеть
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

@onready var car: Car = get_parent()
@onready var pilot: CarPilot = $"../Pilot"
@onready var _bubble: Label3D = $"../Bubble"


func _ready() -> void:
	_timer = randf_range(first_crash.x, first_crash.y)
	pilot.hit.connect(_on_hit)
	pilot.arrived.connect(_on_arrived)
	_bubble.hide()


## Ставит машину на дорогу неподалёку от героя, когда готова сеть дорог.
func start(road_map: RoadMap) -> void:
	pilot.road_map = road_map
	for i in 10:
		if pilot.place_on_road(_hero().global_position, 120.0):
			break
	_go()


func _hero() -> Node3D:
	return car.terrain.collision_target


func _go() -> void:
	_near_trip = not _near_trip
	var far := CLOSE_BY if _near_trip else ROAM.y
	for i in 4:
		var place := pilot.road_map.random_place(_hero().global_position, 10.0 if _near_trip else ROAM.x, far)
		if place == Vector3.INF:
			far *= 2.0
		elif pilot.drive_to(place):
			return
	_rest = 3.0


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
	if pilot.mode == CarPilot.Mode.STOP and pilot.road_map:
		_rest -= delta
		if _rest <= 0.0:
			_go()
		return
	if pilot.gliding or pilot.mode != CarPilot.Mode.DRIVE:
		return
	_timer -= delta
	_search -= delta
	if _timer <= 0.0 and _search <= 0.0 and car.forward_speed() > 4.0:
		_search = SEARCH
		var place := _find_fence()
		if place != Vector3.INF:
			pilot.ram(place, randf_range(crash_speed.x, crash_speed.y))


func _on_hit(place: Vector3, body: Node3D) -> void:
	if not _is_fence(body):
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
		if not found or not _is_fence(found.collider):
			continue
		var away: float = from.distance_to(found.position)
		if away < SIGHT.x or not _is_way_clear(from, way, away) or not _is_quiet(found.position):
			continue
		return found.position
	return Vector3.INF


## Кузов проходит до самого забора, не задевая деревьев, столбов и людей.
func _is_way_clear(from: Vector3, way: Vector3, away: float) -> bool:
	var box := BoxShape3D.new()
	var length := away - 3.0
	box.size = Vector3(1.9, 0.9, length)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.looking_at(way), from + way * (1.0 + length * 0.5) + Vector3.UP * 0.35)
	query.collision_mask = 1 | Bike.PARKED_LAYER
	query.exclude = [car.get_rid()]
	return car.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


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
static func _is_fence(body: Node) -> bool:
	for i in 4:
		if not body:
			return false
		var title := (String(body.name) + " " + body.scene_file_path.get_file()).to_lower()
		if FENCES.any(func(part: String) -> bool: return part in title):
			return true
		body = body.get_parent()
	return false
