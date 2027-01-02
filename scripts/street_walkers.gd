class_name StreetWalkers
extends NpcCrowd
## Прохожие по всему посёлку. Их немного, но они всегда там, где герой: идут по обочине от дороги к дороге,
## а когда герой ушёл далеко и на них не смотрит, пропадают и появляются на другой улице.
## Где и так людно, например у школы, их не прибавляется.

@export var by_day := 8  # сколько прохожих вокруг героя, не больше, чем людей в сцене
@export var by_evening := 5  # с 21 до 23
@export var by_night := 1
@export var near := 42.0  # м от камеры, ближе не появляются
@export var far := 115.0
@export var gone := 165.0  # м, дальше пропадают

const TICK := 0.5
const SEEN_FROM := 95.0  # м, ближе появляются только за спиной у камеры
const ROOM := 45.0  # м
const MANY := 3  # столько людей в ROOM метрах это уже людно
const WALK_FAR := Vector2(70.0, 230.0)  # м до цели прогулки
const EDGE := 0.7  # м от края дороги до середины тропинки
const WIDEST := 8.0
const OFFSET_STEP := 0.5
const ON_ROAD := 1.5  # м от середины, если обочина занята забором

var roads: RoadMap  # даёт main.gd
var _wait := 1.0


func _ready() -> void:
	super()
	_hide_all.call_deferred()


func _hide_all() -> void:
	for npc in people:
		npc.set_away(true)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not roads or not roads.ready_to_use:
		return
	_wait = TICK
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var out := 0
	for npc in people:
		if npc.school_away:
			continue
		var away := npc.global_position.distance_to(camera.global_position)
		if away > gone or (away > near and _wanted() == 0 and not _is_seen(camera, npc.global_position)):
			npc.set_away(true)
		else:
			out += 1
	if out < _wanted():
		for npc in people:
			if npc.school_away:
				_bring(npc, camera)
				break


func _physics_process(delta: float) -> void:
	super(delta)
	for npc in people:
		# дошёл до конца: отсюда пойдёт куда-нибудь ещё
		if not npc.school_away and npc.route and npc.state == Npc.State.WALK and npc.route_left() < 2.0:
			if not _send(npc, npc.global_position, false):
				npc.set_away(not _is_seen(get_viewport().get_camera_3d(), npc.global_position))
			return


func _wanted() -> int:
	if weather() and weather().is_pouring():
		return 0
	var now := hour()
	if now >= 23.0 or now < 5.0:
		return by_night
	return by_evening if now >= 21.0 else by_day


func _is_seen(camera: Camera3D, at: Vector3) -> bool:
	return camera != null and camera.is_position_in_frustum(at + Vector3.UP) and camera.global_position.distance_to(at) < SEEN_FROM


## Ставит прохожего на дорогу недалеко от героя, но так, чтобы никто не видел, откуда он взялся.
func _bring(npc: Npc, camera: Camera3D) -> void:
	var spot := roads.random_place(camera.global_position, near, far)
	if spot == Vector3.INF:
		return
	spot.y = land_height(spot)
	if is_nan(spot.y) or _is_seen(camera, spot) or _is_crowded(spot):
		return
	if _send(npc, spot, true):
		npc.set_away(false)


func _is_crowded(at: Vector3) -> bool:
	var count := 0
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		for npc in crowd.people:
			if not npc.school_away and npc.global_position.distance_to(at) < ROOM:
				count += 1
	return count >= MANY


func _send(npc: Npc, from: Vector3, place: bool) -> bool:
	var goal := roads.random_place(from, WALK_FAR.x, WALK_FAR.y)
	if goal == Vector3.INF:
		return false
	var line := _roadside(roads.find_path(from, goal), from if not place else Vector3.INF)
	if line.size() < 4:
		return false
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.bake_interval = 0.5
	for point in line:
		path.curve.add_point(point)
	add_child(path)
	path.global_transform = Transform3D.IDENTITY
	if npc.route:
		npc.route.queue_free()
	npc.take_route(path, place)
	return true


## Сдвигает путь машины на обочину. Где там забор, столб или канава со стеной, прижимается к дороге.
func _roadside(way: PackedVector3Array, from: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if from != Vector3.INF:
		out.append(from)
	var offset := -1.0
	for i in range(0, way.size(), 2):
		var ahead := way[mini(i + 1, way.size() - 1)] - way[maxi(i - 1, 0)]
		var right := Vector3(-ahead.z, 0.0, ahead.x).normalized()
		var wide := ON_ROAD
		while wide < WIDEST and roads.is_road(Vector2(way[i].x + right.x * wide, way[i].z + right.z * wide)):
			wide += OFFSET_STEP
		wide += EDGE
		offset = wide if offset < 0.0 else lerpf(offset, wide, 0.4)
		var found := false
		var side := offset
		while side >= -0.01:
			var point := way[i] + right * side
			point.y = roads.height(point, bodies)
			if not is_nan(point.y) and _is_clear(out[-1] if not out.is_empty() else point, point):
				out.append(point)
				offset = side
				found = true
				break
			side -= OFFSET_STEP * 1.5
		if not found:
			break  # дальше не пройти, погуляет до этого места
	return out


func _is_clear(a: Vector3, b: Vector3) -> bool:
	var body := SphereShape3D.new()
	body.radius = 0.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.exclude = bodies
	query.collision_mask = 1
	for up: float in [0.75, 1.4]:
		query.transform.origin = a + Vector3.UP * up
		query.motion = b - a
		if a == b:
			query.motion = Vector3.ZERO
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				return false
		elif get_world_3d().direct_space_state.cast_motion(query)[0] < 0.99:
			return false
	return true
