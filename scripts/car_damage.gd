class_name CarDamage
extends Node3D
## Повреждения машины. Замечает удары, мнёт кузов в месте удара, бьёт стёкла, роняет бамперы, капот
## и багажник, портит мотор. Машина добавляет этот узел себе сама, в сцене ничего настраивать не нужно.
##
## hit(точка, куда, сила) мнёт машину вручную, repair() чинит. Точка и направление в координатах машины.

signal crashed(force: float, place: Vector3)  # м/с, которые машина потеряла за удар, и точка в мире
signal repaired

const SOFT := 1.8  # м/с, слабее удар следов не оставляет
const DEEPEST := 0.34  # м, глубина самой большой вмятины
const SIDE_DEEPEST := 0.2  # сбоку и сверху сидят люди, там мнётся меньше
const FARTHEST := 0.42  # м, дальше вершина от своего места не уходит, сколько ни бей
const SOLID := ["car_seat", "car_carpet", "car_headliner", "car_gauge", "car_tire", "car_rim"]  # не мнётся
const PARTS := ["Body", "Hood", "Trunk", "BumperFront", "BumperRear", "PlateFront", "PlateRear"]
const WEAK_POWER := 0.45  # доля мощности у разбитого мотора
const STEAM_HEALTH := 0.65
const SMOKE_HEALTH := 0.35
const DEBRIS_TIME := 60.0  # с, сколько лежат отвалившиеся части


## Поверхность модели, которую можно мять: вершины в памяти и байты, из которых их рисует видеокарта.
class Sheet:
	var node: MeshInstance3D
	var mesh: RID
	var index := 0
	var rest: PackedVector3Array
	var places: PackedVector3Array
	var rest_normals: PackedVector3Array
	var normals: PackedVector3Array
	var bytes: PackedByteArray
	var rest_bytes: PackedByteArray
	var normal_at := 0
	var normal_step := 0
	var changed := false


var health := 1.0  # 1 целая, 0 разбита
var pull := 0.0  # рад, на столько погнутая подвеска уводит руль
var broken_lamps := [false, false]  # фары: левая и правая

var _car: Car
var _model: Node3D
var _sheets: Array[Sheet] = []
var _prepared: Dictionary[MeshInstance3D, ArrayMesh] = {}
var _originals: Dictionary[MeshInstance3D, Mesh] = {}
var _shapes: Array[Dictionary] = []
var _to_build: Array[Array] = []
var _task := -1  # в потоке только счёт: обращаться к видеокарте оттуда нельзя, игра зависнет
var _queue: Array[Dictionary] = []
var _panes: Array[Dictionary] = []
var _loose := {}  # часть кузова: 1 погнута или приоткрыта, 2 отвалилась
var _rest_places := {}
var _debris: Array[RigidBody3D] = []
var _before := Vector3.ZERO  # скорость на прошлом шаге
var _spot := Vector3.ZERO
var _loss := Vector3.ZERO
var _points: Array[Vector3] = []
var _ticks := 0
var _flap := 0.0
var _glass_material: Material

@onready var _steam: GPUParticles3D = $Steam
@onready var _smoke: GPUParticles3D = $Smoke
@onready var _shards: GPUParticles3D = $Shards
@onready var _crash: AudioStreamPlayer3D = $Crash
@onready var _shatter: AudioStreamPlayer3D = $Shatter
@onready var _thump: AudioStreamPlayer3D = $Thump

static var _cracks: StandardMaterial3D


func _ready() -> void:
	_car = get_parent()
	_model = _car.get_node("Model")
	_car.contact_monitor = true
	_car.max_contacts_reported = 8
	for title: String in PARTS:
		var part: Node3D = _model.get_node_or_null(title)
		if part:
			_rest_places[part] = part.transform
			if part is MeshInstance3D and not title.begins_with("Plate"):
				_originals[part as MeshInstance3D] = part.mesh
	for shape: CollisionShape3D in _car.find_children("*", "CollisionShape3D", false):
		if shape.shape is ConvexPolygonShape3D:
			_shapes.append({"node": shape, "points": shape.shape.points})
			shape.shape = shape.shape.duplicate()
	_read_glass()
	_steam.emitting = false
	_smoke.emitting = false
	_shards.emitting = false
	_shards.one_shot = true


## Готовит копию кузова, которую можно мять: по одной поверхности за шаг, чтобы игра не дёрнулась.
func prepare() -> void:
	if not _prepared.is_empty():
		return
	for node: MeshInstance3D in _originals:
		_prepared[node] = ArrayMesh.new()
		for i in _originals[node].get_surface_count():
			_to_build.append([node, i])


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## force это сколько м/с машина потеряла за удар, spread сколько метров удара приходится в стороны.
func hit(place: Vector3, toward: Vector3, force: float, spread := 0.0) -> void:
	var inward := toward.normalized()
	var world := _car.to_global(place)
	if force > SOFT:
		health = maxf(health - (force - SOFT) * 0.021, 0.0)
		var deepest := DEEPEST if absf(inward.z) > 0.6 else SIDE_DEEPEST
		var depth := clampf((force - SOFT) * 0.026 + 0.015, 0.0, deepest)
		_queue.append({"at": place, "toward": inward, "depth": depth, "spread": spread,
				"radius": 0.3 + clampf(force * 0.035, 0.0, 0.5)})
		prepare()
		_bend_shapes(_queue.back())
		_break_parts(place, inward, force)
		_break_glass(place, force, _queue.back())
		_push_plates(_queue.back())
		if absf(inward.x) > 0.4 and absf(absf(place.z) - 1.2) < 0.7 and force > 5.0:
			pull = clampf(pull + randf_range(-0.03, 0.03), -0.035, 0.035)
		_car.shake(force * 0.05)
	_crash.volume_db = linear_to_db(clampf(force / 12.0, 0.08, 1.0))
	_crash.pitch_scale = randf_range(0.9, 1.1) * lerpf(1.25, 0.85, clampf(force / 15.0, 0.0, 1.0))
	_crash.position = place
	_crash.play()
	_update_smoke()
	crashed.emit(force, world)


## Глухой удар подвески о бордюр или яму в точке place мира.
func thump(place: Vector3, force: float) -> void:
	_thump.global_position = place
	_thump.volume_db = linear_to_db(clampf(force / 7.0, 0.05, 1.0))
	_thump.pitch_scale = randf_range(0.92, 1.08)
	_thump.play()


func repair() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_queue.clear()
	health = 1.0
	pull = 0.0
	broken_lamps = [false, false]
	for sheet in _sheets:
		sheet.places = sheet.rest.duplicate()
		sheet.normals = sheet.rest_normals.duplicate()
		sheet.bytes = sheet.rest_bytes.duplicate()
		RenderingServer.mesh_surface_update_vertex_region(sheet.mesh, sheet.index, 0, sheet.bytes)
	for part: Node3D in _rest_places:
		part.transform = _rest_places[part]
		part.visible = true
	for part in _extras():
		part.transform = Transform3D.IDENTITY
		part.visible = true
	_loose.clear()
	for piece in _debris:
		if is_instance_valid(piece):
			piece.queue_free()
	_debris.clear()
	for row in _shapes:
		row.node.shape.points = row.points
	_read_glass()
	_update_smoke()
	repaired.emit()


## Какую долю мощности ещё выдаёт мотор.
func power() -> float:
	return lerpf(WEAK_POWER, 1.0, clampf(health / STEAM_HEALTH, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	if _car.pilot and _car.pilot.gliding:  # машину жителя чинят, пока её никто не видит
		if health < 1.0 and _task < 0:
			repair()
		return
	_watch(delta)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show_dents()
	if not _to_build.is_empty():
		_build_sheet.callv(_to_build.pop_front())
		if _to_build.is_empty():
			_show_dents()  # подмена кузова занимает кадр, пусть это будет не в момент аварии
	elif _task < 0 and not _queue.is_empty():
		var dents := _queue.duplicate()
		_queue.clear()
		for dent in dents:  # части кузова могут быть повёрнуты, считаем место в их координатах
			dent.frames = {}
			for part: Node3D in _originals:
				dent.frames[part] = _rest_places[part].affine_inverse()
		_task = WorkerThreadPool.add_task(_press.bind(dents))
	_swing(delta)


## Удар виден по скорости: за один шаг физики машина не может ни разогнаться, ни затормозить так резко сама.
func _watch(delta: float) -> void:
	var velocity := _car.linear_velocity
	var change := velocity - _before
	var jumped := _before.length() * delta + 0.5
	var moved := _car.global_position.distance_to(_spot)
	_before = velocity
	_spot = _car.global_position
	if _car.freeze or moved > jumped:  # машину переставили
		_ticks = 0
		_loss = Vector3.ZERO
		_points.clear()
		return
	var touching := false
	if change.length() > 0.6:
		var state := PhysicsServer3D.body_get_direct_state(_car.get_rid())
		for i in state.get_contact_count():
			var other := state.get_contact_collider_object(i)
			if other is CharacterBody3D or other is Npc:
				continue
			# земля под колёсами это не удар, разве что машина на неё упала
			if absf(state.get_contact_local_normal(i).y) > 0.75 and change.y < 3.0:
				continue
			touching = true
			_points.append(_car.to_local(state.get_contact_collider_position(i)))
	if touching:
		_loss += change
		_ticks += 1
	if _ticks > 0 and (not touching or _ticks >= 4):
		_finish()


func _finish() -> void:
	var middle := Vector3.ZERO
	for point in _points:
		middle += point / _points.size()
	var spread := 0.0
	for point in _points:
		spread = maxf(spread, middle.distance_to(point))
	if _loss.length() > 0.9:
		hit(middle, _car.global_basis.inverse() * _loss, _loss.length(), spread * 0.9)
	_loss = Vector3.ZERO
	_points.clear()
	_ticks = 0


# --- железо ---

func _build_sheet(node: MeshInstance3D, i: int) -> void:
	var source := _originals[node]
	var copy := _prepared[node]
	var arrays := source.surface_get_arrays(i)
	copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := source.surface_get_material(i)
	copy.surface_set_material(i, material)
	if material and material.resource_path.get_file().get_basename() in SOLID:
		return
	var data := RenderingServer.mesh_get_surface(copy.get_rid(), i)
	var sheet := Sheet.new()
	sheet.node = node
	sheet.mesh = copy.get_rid()
	sheet.index = i
	sheet.rest = arrays[Mesh.ARRAY_VERTEX]
	sheet.places = sheet.rest.duplicate()
	sheet.rest_normals = arrays[Mesh.ARRAY_NORMAL]
	sheet.normals = sheet.rest_normals.duplicate()
	sheet.rest_bytes = data.vertex_data
	sheet.bytes = sheet.rest_bytes.duplicate()
	sheet.normal_at = RenderingServer.mesh_surface_get_format_offset(data.format, sheet.rest.size(), Mesh.ARRAY_NORMAL)
	sheet.normal_step = RenderingServer.mesh_surface_get_format_normal_tangent_stride(data.format, sheet.rest.size())
	_sheets.append(sheet)


## Сминает металл: ближние к удару слои уходят внутрь сильнее дальних, как гармошка.
func _press(dents: Array[Dictionary]) -> void:
	for sheet in _sheets:
		for dent in dents:
			var frame: Transform3D = dent.frames[sheet.node]
			_press_sheet(sheet, frame * (dent.at as Vector3), (frame.basis * (dent.toward as Vector3)).normalized(),
					dent.depth, dent.spread, dent.radius)


func _press_sheet(sheet: Sheet, at: Vector3, toward: Vector3, depth: float, spread: float, radius: float) -> void:
	var length := 0.45 + depth * 1.7
	var reach := spread + radius
	var places := sheet.places
	var normals := sheet.normals
	for i in places.size():
		var place := places[i]
		var from := place - at
		var inside := from.dot(toward)
		if inside > length:
			continue
		var aside := from - toward * inside
		var far := aside.length()
		if far > reach:
			continue
		var across := clampf((far - spread) / radius, 0.0, 1.0)
		var near := 1.0 - across * across * (3.0 - 2.0 * across)
		var layer := 1.0 - maxf(inside, 0.0) / length
		var fold := sin(place.x * 21.0 + place.y * 13.0) * sin(place.z * 24.0 - place.y * 17.0)
		var press := depth * near * layer * (1.0 + 0.35 * fold)
		var moved := place + toward * press
		moved.y += press * 0.3 * sin(layer * PI)  # смятый металл встаёт горбом
		var away := moved - sheet.rest[i]
		if away.length() > FARTHEST:
			moved = sheet.rest[i] + away.normalized() * FARTHEST
		places[i] = moved
		# наклон металла: производная вмятины, плюс мелкие складки
		var slope := toward * (-depth * near / length)
		if far > 0.001 and across > 0.0 and across < 1.0:
			slope += aside / far * (-depth * layer * 6.0 * across * (1.0 - across) / radius)
		var normal := normals[i]
		normal -= slope * (toward.dot(normal) / maxf(1.0 + toward.dot(slope), 0.2))
		var crease := near * layer * minf(depth * 4.0, 0.5)
		normal += Vector3(cos(place.z * 31.0 + place.y * 9.0), sin(place.x * 27.0), cos(place.y * 29.0 + place.x * 15.0)) * crease * 0.5
		normal = normal.normalized()
		normals[i] = normal
		sheet.bytes.encode_float(i * 12, moved.x)
		sheet.bytes.encode_float(i * 12 + 4, moved.y)
		sheet.bytes.encode_float(i * 12 + 8, moved.z)
		var packed := normal.octahedron_encode()
		var n := sheet.normal_at + i * sheet.normal_step
		sheet.bytes.encode_u16(n, clampi(roundi(packed.x * 65535.0), 0, 65535))
		sheet.bytes.encode_u16(n + 2, clampi(roundi(packed.y * 65535.0), 0, 65535))
		sheet.changed = true
	sheet.places = places
	sheet.normals = normals


func _show_dents() -> void:
	for node in _prepared:
		if node.mesh != _prepared[node]:
			node.mesh = _prepared[node]
	for sheet in _sheets:
		if sheet.changed:
			sheet.changed = false
			RenderingServer.mesh_surface_update_vertex_region(sheet.mesh, sheet.index, 0, sheet.bytes)


## Вместе с железом мнётся и то, чем машина упирается в стены, иначе перед ней остался бы зазор.
func _bend_shapes(dent: Dictionary) -> void:
	for row in _shapes:
		var shape: ConvexPolygonShape3D = row.node.shape
		var points := shape.points
		for i in points.size():
			var from: Vector3 = points[i] - dent.at
			var inside: float = from.dot(dent.toward)
			var far: float = (from - dent.toward * inside).length() - dent.spread
			if inside < 0.45 and far < dent.radius:
				var push: float = dent.depth * 0.8 * (1.0 - clampf(far / dent.radius, 0.0, 1.0))
				var moved: Vector3 = points[i] + dent.toward * push
				if moved.distance_to(row.points[i]) < FARTHEST:
					points[i] = moved
		shape.points = points


# --- части ---

## Номер это тонкая жестянка: целиком уходит внутрь вместе с тем, к чему прикручен, и чуть перекашивается.
func _push_plates(dent: Dictionary) -> void:
	for title: String in ["PlateFront", "PlateRear"]:
		var plate: Node3D = _model.get_node_or_null(title)
		if plate and plate.position.distance_to(_rest_places[plate].origin) < FARTHEST * 0.6 \
				and plate.position.distance_to(dent.at) < dent.spread + dent.radius:
			plate.position += dent.toward * dent.depth * 0.75 + Vector3.DOWN * 0.01
			plate.rotate_object_local(Vector3.BACK, randf_range(-0.12, 0.12))
	for part in _extras():
		var box := part.transform * part.get_aabb()
		if not part.name.begins_with("Spoiler") and part.position.length() < 0.2 \
				and box.grow(dent.radius * 0.5).has_point(dent.at):
			part.position += dent.toward * dent.depth * 0.75


## Детали тюнинга поверх кузова: губы, пороги, спойлеры. Их ставит CarTuning, начало у них в нуле машины.
func _extras() -> Array[MeshInstance3D]:
	var extras: Array[MeshInstance3D] = []
	for node in _model.get_children():
		if node is MeshInstance3D and not node.name in PARTS and not node.name in ["Glass", "SteeringWheel"]:
			extras.append(node)
	return extras


## Спойлер прикручен к багажнику: качается и отлетает вместе с ним.
func _spoilers() -> Array[MeshInstance3D]:
	return _extras().filter(func(part: MeshInstance3D) -> bool: return part.name.begins_with("Spoiler"))



func _break_parts(place: Vector3, toward: Vector3, force: float) -> void:
	if place.z > 0.9:
		if toward.z < -0.5:
			_loosen("BumperFront", force, 5.0, 9.0)
			_loosen("Hood", force, 6.0, 14.0)
		for i in 2:
			if force > 3.5 and absf(place.x - (0.5 if i == 0 else -0.5)) < 0.3 + force * 0.05:
				broken_lamps[i] = true
	elif place.z < -1.1 and toward.z > 0.5:
		_loosen("BumperRear", force, 5.0, 9.0)
		_loosen("Trunk", force, 5.0, 14.0)
		_loosen("PlateRear", force, 6.0, 6.0)


func _loosen(title: String, force: float, bend: float, tear: float) -> void:
	var part: Node3D = _model.get_node_or_null(title)
	var was: int = _loose.get(title, 0)
	if not part or was == 2 or force < bend:
		return
	if force < tear and was == 0:
		_loose[title] = 1
		if title.begins_with("Bumper"):  # повис на одном креплении
			var side := 1.0 if randf() < 0.5 else -1.0
			var turn := Transform3D(Basis(Vector3.BACK, 0.13 * side), Vector3.ZERO)
			var hook := Vector3(0.7 * side, 0.4, 0.0)
			var tilt := Transform3D(Basis.IDENTITY, hook) * turn * Transform3D(Basis.IDENTITY, -hook)
			part.transform = tilt * part.transform
			var plate: Node3D = _model.get_node_or_null("PlateFront")
			if title == "BumperFront" and plate:
				plate.transform = tilt * plate.transform
		return
	_loose[title] = 2
	_throw_off(part, title)


## Отрывает часть: на машине её больше нет, а на дороге лежит копия.
func _throw_off(part: Node3D, title: String) -> void:
	var debris := RigidBody3D.new()
	debris.mass = 12.0
	debris.collision_layer = 0
	debris.collision_mask = 1
	debris.add_collision_exception_with(_car)
	var copies: Array[Node3D] = [part]
	var plate: Node3D = _model.get_node_or_null("PlateFront")
	if title == "BumperFront" and plate and plate.visible:
		copies.append(plate)  # номер прикручен к бамперу
	if title == "Trunk":
		copies.append_array(_spoilers())
	var box := AABB()
	for node: MeshInstance3D in copies:
		var copy := MeshInstance3D.new()
		copy.mesh = node.mesh.duplicate() if node.mesh is ArrayMesh else node.mesh
		for i in node.get_surface_override_material_count():
			copy.set_surface_override_material(i, node.get_surface_override_material(i))
		copy.transform = part.transform.affine_inverse() * node.transform
		debris.add_child(copy)
		if node == part:
			box = node.get_aabb()
		node.visible = false
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size.max(Vector3.ONE * 0.08)
	shape.position = box.get_center()
	debris.add_child(shape)
	_car.get_parent().add_child(debris)
	_debris.append(debris)
	debris.global_transform = part.global_transform
	debris.linear_velocity = _before * 0.7 + Vector3.UP * randf_range(1.5, 3.0)
	debris.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	debris.reset_physics_interpolation()
	var wait := debris.create_tween()
	wait.tween_interval(DEBRIS_TIME)
	wait.tween_callback(debris.queue_free)


## Приоткрытые капот и багажник хлопают на ходу.
func _swing(delta: float) -> void:
	if _loose.is_empty():
		return
	_flap += delta * (2.0 + _car.linear_velocity.length() * 0.8)
	var shaking := clampf(_car.linear_velocity.length() / 25.0, 0.0, 1.0)
	for title: String in ["Hood", "Trunk"]:
		if _loose.get(title, 0) != 1:
			continue
		var part: Node3D = _model.get_node(title)
		var open := deg_to_rad(14.0 + shaking * (8.0 + 6.0 * sin(_flap * 1.7)))
		var rest: Transform3D = _rest_places[part]
		part.transform = Transform3D(Basis(Vector3.RIGHT, -open if title == "Hood" else open) * rest.basis, rest.origin)
		if title == "Trunk":
			for spoiler in _spoilers():
				spoiler.transform = part.transform * rest.affine_inverse()


# --- стёкла ---

## Делит остекление на отдельные стёкла, чтобы они бились по одному.
func _read_glass() -> void:
	var node: MeshInstance3D = _model.get_node_or_null("Glass")
	if not node:
		return
	if not _originals.has(node):
		_originals[node] = node.mesh
		_glass_material = node.mesh.surface_get_material(0)
		_rest_places[node] = node.transform
	_panes.clear()
	var arrays := _originals[node].surface_get_arrays(0)
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var group := {}  # место вершины, к нему номер стекла
	var panes := {}
	for t in range(0, indices.size(), 3):
		var keys: Array = [0, 1, 2].map(func(k: int) -> Vector3i: return Vector3i((places[indices[t + k]] * 500.0).round()))
		var found: Array = keys.filter(func(key: Vector3i) -> bool: return group.has(key)).map(func(key: Vector3i) -> int: return group[key])
		var id: int = found[0] if not found.is_empty() else t
		for other: int in found:
			if other != id and panes.has(other):
				panes[id].append_array(panes[other])
				panes.erase(other)
				for key: Vector3i in group:
					if group[key] == other:
						group[key] = id
		for key: Vector3i in keys:
			group[key] = id
		if not panes.has(id):
			panes[id] = []
		panes[id].append_array([indices[t], indices[t + 1], indices[t + 2]])
	for id: int in panes:
		var at := PackedVector3Array()
		var facing := PackedVector3Array()
		for i: int in panes[id]:
			at.append(places[i])
			facing.append(normals[i])
		_panes.append({"places": at, "normals": facing, "state": 0})
	if node.mesh != _originals[node]:
		var tint := _tint(node)
		node.mesh = _originals[node]
		node.set_surface_override_material(0, tint)
	node.material_override = null


func _break_glass(place: Vector3, force: float, dent: Dictionary) -> void:
	var node: MeshInstance3D = _model.get_node_or_null("Glass")
	if not node or force < 4.0:
		return
	var changed := false
	for pane in _panes:
		if pane.state == 2:
			continue
		var near := INF
		var middle := Vector3.ZERO
		for at: Vector3 in pane.places:
			near = minf(near, at.distance_to(place))
			middle += at / pane.places.size()
		if near > 0.35 + force * 0.09:
			continue
		changed = true
		pane.state = 2 if pane.state == 1 or force > 10.0 or near < 0.35 else 1
		if pane.state == 2:
			_shards.position = middle
			_shards.restart()
			_shatter.position = middle
			_shatter.pitch_scale = randf_range(0.9, 1.15)
			_shatter.play()
	if not changed:
		return
	var tint := _tint(node)
	var mesh := ArrayMesh.new()
	for state in 2:
		var at := PackedVector3Array()
		var facing := PackedVector3Array()
		for pane in _panes:
			if pane.state == state:
				at.append_array(pane.places)
				facing.append_array(pane.normals)
		if at.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = at
		arrays[Mesh.ARRAY_NORMAL] = facing
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _glass_material if state == 0 else _cracked())
	# наклейка на заднем стекле держится, пока стекло не высыпалось
	var source := _originals[node]
	for i in range(1, source.get_surface_count()):
		var middle := Vector3.ZERO
		var spots: PackedVector3Array = source.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for spot in spots:
			middle += spot / spots.size()
		var holder: Dictionary = _panes[0]
		for pane in _panes:
			if _gap(pane, middle) < _gap(holder, middle):
				holder = pane
		if holder.state < 2:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i))
			mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(i))
	node.mesh = mesh
	for i in mesh.get_surface_count():
		node.set_surface_override_material(i, tint if mesh.surface_get_material(i) == _glass_material else null)


func _gap(pane: Dictionary, place: Vector3) -> float:
	var near := INF
	for at: Vector3 in pane.places:
		near = minf(near, at.distance_to(place))
	return near


## Тонировка, которую поставили на стёкла.
func _tint(node: MeshInstance3D) -> Material:
	for i in node.mesh.get_surface_count() if node.mesh else 0:
		if node.mesh.surface_get_material(i) == _glass_material:
			return node.get_surface_override_material(i)
	return null


static func _cracked() -> StandardMaterial3D:
	if _cracks:
		return _cracks
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.frequency = 0.03
	noise.fractal_octaves = 2
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.07, 0.16])
	ramp.colors = PackedColorArray([Color(0.95, 1, 1, 0.95), Color(0.85, 0.92, 0.92, 0.5), Color(0.7, 0.8, 0.8, 0.22)])
	var picture := NoiseTexture2D.new()
	picture.seamless = true
	picture.noise = noise
	picture.color_ramp = ramp
	_cracks = StandardMaterial3D.new()
	_cracks.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cracks.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cracks.albedo_texture = picture
	_cracks.roughness = 0.3
	_cracks.uv1_triplanar = true
	_cracks.uv1_scale = Vector3.ONE * 1.4
	return _cracks


func _update_smoke() -> void:
	_steam.emitting = health < STEAM_HEALTH and health >= SMOKE_HEALTH
	_smoke.emitting = health < SMOKE_HEALTH
