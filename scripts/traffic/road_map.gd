class_name RoadMap
extends Node
## Сеть дорог посёлка для машин, которые ездят сами. Собирается при запуске по самой карте:
## асфальт из сцен world и серые дороги, нарисованные на рельефе. Отдельных файлов с путями нет,
## поэтому новая, передвинутая или удалённая дорога учитывается сама. Если на нарисованной дороге
## вырос забор или дом, машина найдёт это при прокладке пути и поедет в объезд.
##
## Найти: get_tree().get_first_node_in_group(&"road_map"). Пока ready_to_use = false, дорог ещё нет.

signal built

const CELL := 2.0  # м, клетка, в которой дорога либо есть, либо нет
const STEP := 7.0  # м между точками сети
const LINK := 15.0  # м, самое длинное звено
const BRIGHT := 115  # дороги на раскраске рельефа тёмно-серые, как в GroundSurface
const ASPHALT := "asphalt"
const WALKWAY := "asphalt_walk"
const CLEAR := Vector2(1.9, 0.8)  # ширина и высота коридора, который должен быть свободен
const RETRY_BLOCKED := 120.0  # с, через столько перегороженный участок проверят снова
const RETRY_CLOSED := 25.0  # с, а место, где кто-то стоял, раньше: он мог уйти

var ready_to_use := false
var terrain: Terrain3D

var _graph := AStar3D.new()
var _checked := {}  # звенья, про которые уже известно, что заборов на них нет
var _blocked := {}  # звено и время, когда его можно попробовать снова
var _closed := {}  # точки, у которых кто-то стоит и не пускает, и время, когда их откроют
var _main := PackedInt64Array()  # точки самой большой связной части: отсюда можно доехать куда угодно
var _task := -1


## Собирает сеть в фоне, игра в это время идёт.
func build(world: Node, land: Terrain3D) -> void:
	terrain = land
	ready_to_use = false
	var meshes: Array = []
	_find_asphalt(world, meshes)
	var regions: Array = []
	for region: Terrain3DRegion in terrain.data.get_regions_active():
		if region.color_map:
			regions.append([region.location, region.color_map])
	_task = WorkerThreadPool.add_task(_build.bind(meshes, regions, terrain.region_size), false, "Сеть дорог")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Случайное место на дороге не дальше far и не ближе near от точки at. INF, если дорог там нет.
func random_place(at: Vector3, near: float, far: float) -> Vector3:
	if not ready_to_use:
		return Vector3.INF
	for i in 60:
		var spot := _graph.get_point_position(_main[randi() % _main.size()])
		var away := _flat(spot - at).length()
		if away >= near and away <= far:
			return spot
	# посёлок большой, рядом с героем случайная точка попадается редко
	var fitting: Array[Vector3] = []
	for id in _main:
		var spot := _graph.get_point_position(id)
		var away := _flat(spot - at).length()
		if away >= near and away <= far:
			fitting.append(spot)
	return Vector3.INF if fitting.is_empty() else fitting.pick_random()


## Путь по дорогам из from в to: точки через 2 м, по правой стороне. Пустой, если проехать нельзя.
## Запоминает, где стоят заборы и стены, поэтому вызывайте из _physics_process.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	for id: int in _closed.keys():
		if Time.get_ticks_msec() > _closed[id]:
			_closed.erase(id)
			_graph.set_point_disabled(id, false)
	var start := _closest(from)
	var goal := _closest(to)
	if start < 0 or goal < 0 or start == goal:
		return PackedVector3Array()
	for key: Vector2i in _blocked.keys():
		if Time.get_ticks_msec() > _blocked[key]:
			_blocked.erase(key)
			if _graph.has_point(key.x) and _graph.has_point(key.y):
				_graph.connect_points(key.x, key.y)
	for attempt in 12:
		var ids := _graph.get_id_path(start, goal)
		if ids.size() < 2:
			return PackedVector3Array()
		var clear := true
		for i in ids.size() - 1:
			if not _is_clear(ids[i], ids[i + 1]):
				clear = false
		if clear:
			return _smooth(ids)
	return PackedVector3Array()


## Соседние точки дороги: в какие стороны отсюда можно ехать.
func exits(at: Vector3) -> PackedVector3Array:
	var found := PackedVector3Array()
	var id := _closest(at)
	if id >= 0:
		for other in _graph.get_point_connections(id):
			found.append(_graph.get_point_position(other))
	return found


## Здесь не проехать: участок дороги рядом с at некоторое время в пути не участвует.
func avoid(at: Vector3) -> void:
	var id := _closest(at)
	if id >= 0:
		_graph.set_point_disabled(id)
		_closed[id] = Time.get_ticks_msec() + int(RETRY_CLOSED * 1000.0)


## Есть ли здесь проезжая часть. Край неровный, с точностью до клетки в 2 м.
func is_road(at: Vector2) -> bool:
	return _cells.has(_cell(at))


## Высота дороги или земли в этом месте. Под колёсами дороги чуть выше рельефа.
func height(at: Vector3, exclude: Array[RID] = []) -> float:
	var land := terrain.data.get_height(at)
	if is_nan(land):
		return land
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, land + 1.0, at.z), Vector3(at.x, land - 0.5, at.z), 1, exclude)
	var hit := terrain.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit and hit.normal.y > 0.8 and hit.collider is StaticBody3D else land


func _closest(at: Vector3) -> int:
	return _graph.get_closest_point(Vector3(at.x, 0.0, at.z)) if ready_to_use else -1


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func _block(a: int, b: int) -> void:
	_graph.disconnect_points(a, b)
	_blocked[_key(a, b)] = Time.get_ticks_msec() + int(RETRY_BLOCKED * 1000.0)
	_checked.erase(_key(a, b))


## Нет ли на звене забора, стены, столба или закрытых ворот. Машины и люди не в счёт: они уедут и уйдут.
func _is_clear(a: int, b: int) -> bool:
	if _checked.has(_key(a, b)):
		return true
	var from := _graph.get_point_position(a)
	var to := _graph.get_point_position(b)
	from.y = height(from)
	to.y = height(to)
	if is_nan(from.y) or is_nan(to.y):
		_block(a, b)
		return false
	var box := BoxShape3D.new()
	box.size = Vector3(CLEAR.x, CLEAR.y, from.distance_to(to))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1
	query.transform = Transform3D(Basis.looking_at(to - from), (from + to) * 0.5 + Vector3.UP * (0.6 + CLEAR.y * 0.5))
	for hit in terrain.get_world_3d().direct_space_state.intersect_shape(query, 8):
		if hit.collider is StaticBody3D and not hit.collider is Npc:
			_block(a, b)
			return false
	_checked[_key(a, b)] = true
	return true


## Ломаную из точек сети превращает в плавный путь и сдвигает вправо по ходу.
func _smooth(ids: PackedInt64Array) -> PackedVector3Array:
	var line := PackedVector2Array()
	for i in ids.size() - 1:
		var a := _flat(_graph.get_point_position(ids[i]))
		var b := _flat(_graph.get_point_position(ids[i + 1]))
		var parts := maxi(roundi(a.distance_to(b) / 2.0), 1)
		for k in parts:
			line.append(a.lerp(b, float(k) / parts))
	line.append(_flat(_graph.get_point_position(ids[-1])))
	for turn in 10:
		var old := line.duplicate()
		for i in range(1, line.size() - 1):
			line[i] = (old[i - 1] + old[i] * 2.0 + old[i + 1]) * 0.25
	var path := PackedVector3Array()
	for i in line.size():
		var ahead := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var at := line[i] + Vector2(-ahead.y, ahead.x) * _lane(line[i], ahead)
		path.append(Vector3(at.x, terrain.data.get_height(Vector3(at.x, 0.0, at.y)), at.y))
	return path


## На сколько метров можно держаться правее середины, чтобы не съехать с узкой дороги.
func _lane(at: Vector2, ahead: Vector2) -> float:
	var right := Vector2(-ahead.y, ahead.x)
	return 1.2 if _cells.has(_cell(at + right * 3.0)) else 0.4


# --- сборка, работает в фоновом потоке ---

var _cells := {}  # клетка дороги и сколько дорожных клеток вокруг


func _cell(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL).floor())


func _find_asphalt(node: Node, found: Array) -> void:
	if node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			var material: Material = node.get_active_material(i)
			var title := material.resource_path.get_file() if material else ""
			if title.begins_with(ASPHALT) and not title.begins_with(WALKWAY):
				found.append([node.mesh.surface_get_arrays(i), node.global_transform])
	for child in node.get_children():
		_find_asphalt(child, found)


func _build(meshes: Array, regions: Array, region_size: int) -> void:
	var cells := {}
	for row: Array in regions:
		_read_colors(row[0], row[1], region_size, cells)
	for row: Array in meshes:
		_read_mesh(row[0], row[1], cells)
	_count_neighbours(cells)
	var graph := _make_graph(cells)
	_finish.call_deferred(cells, graph[0], graph[1])


func _finish(cells: Dictionary, graph: AStar3D, main: PackedInt64Array) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_cells = cells
	_graph = graph
	_main = main
	_checked.clear()
	_blocked.clear()
	_closed.clear()
	ready_to_use = not main.is_empty()
	built.emit()


## Уменьшенная вдвое копия раскраски уже лежит в самой текстуре, точка в ней это 2 × 2 м.
func _read_colors(location: Vector2i, colors: Image, size: int, cells: Dictionary) -> void:
	if colors.get_format() != Image.FORMAT_RGBA8:
		return
	var half := size / 2
	if not colors.has_mipmaps():
		colors = colors.duplicate()
		colors.generate_mipmaps()
	var start := colors.get_mipmap_offset(1)
	var bytes := colors.get_data().slice(start, start + half * half * 4)
	var corner := location * half
	for i in half * half:
		var red := bytes[i * 4]
		if red >= BRIGHT:
			continue
		var green := bytes[i * 4 + 1]
		var blue := bytes[i * 4 + 2]
		var most := maxi(red, maxi(green, blue))
		if most < BRIGHT and (most - mini(red, mini(green, blue))) * 10 < most:
			cells[corner + Vector2i(i % half, i / half)] = 0


func _read_mesh(arrays: Array, place: Transform3D, cells: Dictionary) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
	for i in range(0, order.size() - 2, 3):
		var a := _flat(place * points[order[i]])
		var b := _flat(place * points[order[i + 1]])
		var c := _flat(place * points[order[i + 2]])
		if a == b and b == c:
			continue
		# точки по всему треугольнику чаще, чем через клетку
		var parts := ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / (CELL * 0.7))
		for j in parts + 1:
			for k in parts + 1 - j:
				cells[_cell(a + (b - a) * (float(j) / parts) + (c - a) * (float(k) / parts))] = 0


## Сколько дорожных клеток вокруг. Одиночные пятна на земле дорогой не считаются.
func _count_neighbours(cells: Dictionary) -> void:
	var lonely: Array[Vector2i] = []
	for cell: Vector2i in cells:
		var count := 0
		for x in range(-2, 3):
			for z in range(-2, 3):
				if cells.has(cell + Vector2i(x, z)):
					count += 1
		cells[cell] = count
		if count < 6:
			lonely.append(cell)
	for cell in lonely:
		cells.erase(cell)


func _make_graph(cells: Dictionary) -> Array:
	# точки ставим сначала туда, где дороги больше всего: на перекрёстки и на середину полосы
	var by_count: Array = []
	by_count.resize(26)
	for i in 26:
		by_count[i] = []
	for cell: Vector2i in cells:
		by_count[cells[cell]].append(cell)
	var graph := AStar3D.new()
	var buckets := {}
	for count in range(25, 0, -1):
		for cell: Vector2i in by_count[count]:
			var at := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
			if not _is_free(at, STEP - 1.5, graph, buckets):
				continue
			at = _middle_of_road(at, cells)
			var bucket := Vector2i((at / LINK).floor())
			if _is_free(at, STEP - 1.5, graph, buckets):
				var id := graph.get_point_count()
				graph.add_point(id, Vector3(at.x, 0.0, at.y))
				buckets.get_or_add(bucket, []).append(id)
	for id in graph.get_point_ids():
		var at := _flat(graph.get_point_position(id))
		var bucket := Vector2i((at / LINK).floor())
		for x in range(-1, 2):
			for z in range(-1, 2):
				for other: int in buckets.get(bucket + Vector2i(x, z), []):
					if other > id and _is_road(at, _flat(graph.get_point_position(other)), cells):
						graph.connect_points(id, other)
	# обрывки, с которых никуда не уехать, не нужны
	var main := _largest_part(graph)
	var wanted := {}
	for id in main:
		wanted[id] = true
	for id in graph.get_point_ids():
		if not wanted.has(id):
			graph.remove_point(id)
	return [graph, main]


func _is_free(at: Vector2, radius: float, graph: AStar3D, buckets: Dictionary) -> bool:
	var bucket := Vector2i((at / LINK).floor())
	for x in range(-1, 2):
		for z in range(-1, 2):
			for id: int in buckets.get(bucket + Vector2i(x, z), []):
				if _flat(graph.get_point_position(id)).distance_squared_to(at) < radius * radius:
					return false
	return true


## Середина дороги рядом с at. Второй проход нужен широким улицам: первый до середины не дотягивается.
func _middle_of_road(at: Vector2, cells: Dictionary) -> Vector2:
	for turn in 2:
		var cell := _cell(at)
		var sum := Vector2.ZERO
		var count := 0
		for x in range(-4, 5):
			for z in range(-4, 5):
				if x * x + z * z <= 17 and cells.has(cell + Vector2i(x, z)):
					sum += Vector2(cell.x + x, cell.y + z) + Vector2(0.5, 0.5)
					count += 1
		if count > 0:
			at = sum / count * CELL
	return at


func _is_road(a: Vector2, b: Vector2, cells: Dictionary) -> bool:
	var away := a.distance_to(b)
	if away > LINK:
		return false
	var parts := ceili(away)
	var misses := 0
	for i in range(1, parts):
		if not cells.has(_cell(a.lerp(b, float(i) / parts))):
			misses += 1
	return misses <= 2  # края клеток неровные


func _largest_part(graph: AStar3D) -> PackedInt64Array:
	var seen := {}
	var best := PackedInt64Array()
	for first in graph.get_point_ids():
		if seen.has(first):
			continue
		seen[first] = true
		var part := PackedInt64Array([first])
		var i := 0
		while i < part.size():
			for other in graph.get_point_connections(part[i]):
				if not seen.has(other):
					seen[other] = true
					part.append(other)
			i += 1
		if part.size() > best.size():
			best = part
	return best
