class_name Transport
extends Node3D
## Весь транспорт героя: что ему доступно, к чему он ближе, где его собственный велосипед.
##
## only_bikes это начало истории: машины и мопеды заперты, герой ездит на велосипеде. Открыть машину потом:
## car.available = true. Закрыть отдельный велосипед или машину можно той же галочкой available в инспекторе.

@export var only_bikes := false  # включите, чтобы в начале игры был только велосипед
const REACH := 1.5  # м до велосипеда, с которых можно сесть
const SETTLE_DISTANCE := 35.0  # м, ближе под велосипедом уже есть настоящая земля
const RETURN_DISTANCE := 150.0  # м, дальше чужой велосипед возвращается на место
const CALL_DISTANCE := 12.0  # м, ближе свой велосипед не подгоняют
const MARK_DISTANCE := 15.0  # м, дальше над своим велосипедом видна метка
const TICK := 0.2

var terrain: Terrain3D  # рельеф и героя даёт main.gd
var player: Player
var parked: Array[Bike] = []  # стоят рядом с героем, прохожие их обходят
var offered: Node3D  # во что герой сядет по клавише E

var _bikes: Array[Bike] = []
var _own: Bike
var _props: Array[Node]  # стойки, которые ещё не поставлены на землю
var _cars: Array[Car] = []
var _tick_left := 0.0
var _say_left := 0.0

@onready var _hint: Label = $HUD/Hint
@onready var _mark: Label3D = $OwnMark


func _enter_tree() -> void:
	add_to_group(&"saved")


func _ready() -> void:
	player.collision_mask |= Bike.PARKED_LAYER
	_hint.text = ""
	_mark.visible = false
	for node in get_parent().find_children("*", "VehicleBody3D", true, false):
		if node is Car:
			_cars.append(node)
			node.transport = self
			if only_bikes:
				node.available = false
	for bike: Bike in $"Велосипеды".get_children() + $"Мопеды".get_children():
		_bikes.append(bike)
		bike.transport = self
		if only_bikes and bike is Moped:
			bike.available = false
		if bike.own:
			_own = bike
	_props = $"Предметы".get_children()
	_lay_out.call_deferred()


## Ставит велосипеды на рельеф. Высота в сцене не важна: земля и дороги могут поменяться.
func _lay_out() -> void:
	for prop: Node3D in _props:
		prop.global_position.y = terrain.data.get_height(prop.global_position)
	for bike in _bikes:
		var ground := terrain.data.get_height(bike.home.origin)
		if not is_nan(ground):
			bike.home.origin.y = ground
			bike.put(bike.home)


## Машина или велосипед, на котором герой едет сейчас, или null.
func ridden() -> Node3D:
	for car in _cars:
		if car.occupied:
			return car
	for bike in _bikes:
		if bike.occupied:
			return bike
	return null


func save_key() -> String:
	return "transport"


## Чужие велосипеды на своих местах не записываются: если их переставят на карте, сохранение не помешает.
func save_state() -> Dictionary:
	var cars := {}
	for car in _cars:
		if car.pilot:
			continue  # житель ездит сам, его место хранить незачем
		cars[String(car.name)] = {"place": SaveGame.lower(car.global_transform, terrain), "available": car.available}
	var bikes := {}
	for bike in _bikes:
		if bike.own or bike.occupied or bike.global_position.distance_to(bike.home.origin) > 1.0:
			bikes[String(bike.name)] = SaveGame.lower(bike.global_transform, terrain)
	var now := ridden()
	return {"cars": cars, "bikes": bikes, "ridden": String(now.name) if now else ""}


func load_state(state: Dictionary) -> void:
	var was_ridden: String = state.get("ridden", "")
	var cars: Dictionary = state.get("cars", {})
	for car in _cars:
		if not car.pilot and cars.has(String(car.name)):
			var saved: Dictionary = cars[String(car.name)]
			car.available = saved.get("available", car.available)
			car.restore(SaveGame.lift(saved.place, terrain) if saved.has("place") else car.global_transform,
					was_ridden == String(car.name))
	var bikes: Dictionary = state.get("bikes", {})
	for bike in _bikes:
		if bikes.has(String(bike.name)):
			bike.put(SaveGame.lift(bikes[String(bike.name)], terrain))
		if was_ridden == String(bike.name):
			bike.mount()


func say(text: String) -> void:
	_hint.text = text
	_hint.visible = true
	_say_left = 2.0


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_E:
		var now := ridden()
		if now is Bike and now.active:
			now.try_exit()
		elif offered is Bike and player.active and offered.available:
			offered.mount()
			offered = null
		else:
			return  # машина разберётся сама
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_B and player.active:
		_call_own()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_find_offered()
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = TICK
	parked.clear()
	_props = _props.filter(_is_floating)
	for bike in _bikes:
		if not bike.occupied:
			_look_after(bike)


## Из всего, что рядом, выбирает ближайшее доступное.
func _find_offered() -> void:
	offered = null
	if not player.active:
		return
	var best := INF
	for bike in _bikes:
		var to := bike.global_position - player.global_position
		var distance := Vector2(to.x, to.z).length()
		if bike.available and not bike.occupied and distance < REACH and absf(to.y) < 1.5 and distance < best:
			best = distance
			offered = bike
	for car in _cars:
		# у машины расстояние до кузова, у велосипеда до середины
		var distance := car.distance_to(player.global_position) + 0.5
		if not car.occupied and not car.pilot and distance < Car.REACH + 0.5 and distance < best and (car.available or offered == null):
			best = distance
			offered = car


func _look_after(bike: Bike) -> void:
	var view := ridden()
	var hero := view if view else player as Node3D
	var away := bike.global_position.distance_to(hero.global_position)
	if away < SETTLE_DISTANCE:
		parked.append(bike)
	if not bike.settled and away < SETTLE_DISTANCE:
		_settle(bike)
	if away < SETTLE_DISTANCE and view is Car and not bike.lying:
		if view.linear_velocity.length() > 1.0 and view.distance_to(bike.global_position) < 0.35:
			bike.knock(view.global_position)
	if not bike.own and away > RETURN_DISTANCE and bike.global_position.distance_to(bike.home.origin) > 3.0 \
			and bike.home.origin.distance_to(hero.global_position) > RETURN_DISTANCE:
		bike.put(bike.home)


## Ставит стойку на землю, как только герой подошёл. Пока она не стоит, возвращает true.
func _is_floating(prop: Node3D) -> bool:
	var to := prop.global_position - player.global_position
	if Vector2(to.x, to.z).length() > SETTLE_DISTANCE or not player.active:
		return true
	var body := prop.find_children("*", "StaticBody3D", true, false).map(func(node: CollisionObject3D) -> RID: return node.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(
			prop.global_position + Vector3.UP * 1.8, prop.global_position + Vector3.DOWN * 2.5, 1)
	ray.exclude = Array(body, TYPE_RID, "", null)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return true
	prop.global_position.y = hit.position.y
	return false


## Ставит велосипед на то, что на самом деле есть под ним: дорогу, плитку или траву.
## Если на месте вырос забор или дом, отодвигает.
func _settle(bike: Bike) -> void:
	bike.settled = true
	var ahead := bike.global_basis.z
	for ring: float in [0.0, 1.0, 2.0, 3.5]:
		for k in (8 if ring > 0.0 else 1):
			var at := bike.global_position + Vector3.BACK.rotated(Vector3.UP, TAU * k / 8.0) * ring
			var spot := _spot(bike, at, ahead)
			if spot != Vector3.INF:
				bike.global_position = spot
				bike.sit_on_ground()
				return


## Точка на земле под at, если велосипед там помещается, иначе INF.
func _spot(bike: Bike, at: Vector3, ahead: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.8, at + Vector3.DOWN * 2.5, 1, [bike.get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.85:
		return Vector3.INF
	var box := BoxShape3D.new()
	box.size = bike.size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.looking_at(-ahead), hit.position + Vector3.UP * 0.75)
	query.transform.origin += query.transform.basis.x * bike.size_offset
	query.collision_mask = 1 | Bike.PARKED_LAYER
	query.exclude = [bike.get_rid()]
	return hit.position if space.intersect_shape(query, 1).is_empty() else Vector3.INF


## Свой велосипед не теряется: по клавише B он оказывается рядом с героем.
func _call_own() -> void:
	if not _own or not _own.available:
		return
	if _own.global_position.distance_to(player.global_position) < CALL_DISTANCE:
		say("Ваш велосипед рядом")
		return
	if not player.is_on_floor():
		return
	var camera := get_viewport().get_camera_3d()
	var behind := (camera.global_basis.z * Vector3(1, 0, 1)).normalized()
	var right := (camera.global_basis.x * Vector3(1, 0, 1)).normalized()
	for side: Vector3 in [right * 1.3, -right * 1.3, right * 1.3 - behind, -behind * 1.8, behind * 1.8, right * 2.2, -right * 2.2]:
		var spot := _spot(_own, player.global_position + side, -behind)
		if spot == Vector3.INF or not _is_open(player.global_position, spot):
			continue
		_own.put(Transform3D(Basis.looking_at(behind), spot))
		_own.settled = true
		_own.sit_on_ground()
		say("Ваш велосипед здесь")
		return
	say("Здесь тесно, отойдите на улицу")


func _is_open(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.9, to + Vector3.UP * 0.9, 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Первое свободное место для героя рядом с body, points заданы в его координатах.
func free_place(body: CollisionObject3D, points: Array[Vector3]) -> Vector3:
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	for point in points:
		var from := body.to_global(point + Vector3.UP)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.5, 1, [body.get_rid()]))
		if hit.is_empty() or hit.normal.y < 0.7:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform.origin = hit.position + Vector3.UP * 1.05
		query.collision_mask = 1 | Bike.PARKED_LAYER
		query.exclude = [body.get_rid()]
		if not space.intersect_shape(query, 1).is_empty():
			continue
		# между велосипедом и этим местом не должно быть забора
		var wall := PhysicsRayQueryParameters3D.create(body.to_global(Vector3.UP), query.transform.origin, 1, [body.get_rid()])
		if space.intersect_ray(wall).is_empty():
			return hit.position + Vector3.UP * 0.05
	return Vector3.INF


func _process(delta: float) -> void:
	_say_left -= delta
	if _say_left <= 0.0:
		_hint.visible = offered is Bike
		if offered is Bike:
			_hint.text = offered.offer()
	_mark.visible = false
	if _own and not _own.occupied and player.active:
		var away := _own.global_position.distance_to(player.global_position)
		if away > MARK_DISTANCE:
			_mark.visible = true
			_mark.global_position = _own.global_position + Vector3.UP * (1.6 + away * 0.02)
			_mark.text = "Мой велосипед, %d м\nB  подогнать" % roundi(away)
