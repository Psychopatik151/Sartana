extends SceneTree
## Собирает world/school_sport.tscn: турники между беговой дорожкой и баскетбольной площадкой,
## асфальт с разметкой на баскетбольной площадке и волейбольную сетку.
## Запуск из корня проекта после tools/models/build_sport.py и импорта моделей:
##     godot --script res://tools/build_school_sport.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.
## Трава, которая проросла бы сквозь асфальт, убирается из world/street.

const SCENE := "res://world/school_sport.tscn"
const OUT := "res://world/school_sport/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # всё лежит в этом куске
const GRASS := "res://world/street_kurkchi.tscn"
const STEP := 0.5
const YAW := 0.2444  # поворот баскетбольной площадки, снаряды стоят вдоль неё

## Баскетбольная площадка: середина и половины сторон по контуру из OpenStreetMap, Z вдоль.
const COURT := Vector2(401.75, 359.85)
const COURT_HALF := Vector2(7.2, 15.75)
const LIFT := 0.045
const LINE := 0.06  # толщина линий, нужно для видимости издалека: 2 x 6 см
const RING := 13.37  # кольца от середины площадки

const BARS := Vector2(419.5, 341.5)
## Снаряд: имя, модель, X и Z от середины, поворот в градусах, радиус вытоптанного пятна.
const ITEMS := [
	["ШведскаяСтенка", "wall_bars", 6.6, -5.0, 90, 2.0],
	["Брусья", "parallel_bars", 5.6, 1.2, 90, 1.9],
	["ТурникиЖёлтоЗелёные", "bars_aframe", 1.8, -4.8, 90, 2.6],
	["ТурникиСиние", "bars_steps", 1.2, 2.4, 90, 2.5],
	["ТурникиРядами", "bars_cluster", -3.6, -4.4, 90, 3.0],
	["ЛавкаДляПресса", "press_bench", -2.9, 2.4, 90, 1.4],
	["ЛавкаДляПресса2", "press_bench", -4.7, 2.4, 90, 1.4],
	["ТурничнаяЛесенка", "monkey_bars_long", -8.6, -1.6, 90, 2.9],
]

## Волейбольная сетка: середина и поворот по линии на снимке.
const NET := Vector2(397.6, 329.6)
const NET_YAW := -0.561

var _heights: Image


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(OUT)
	var root := Node3D.new()
	root.name = "SchoolSport"

	var court := _site(root, "БаскетбольнаяПлощадка", COURT, YAW)
	var asphalt := _mesh(root, court, _asphalt(court.transform), "court", "Асфальт")
	var body := StaticBody3D.new()
	_add(root, asphalt, body, "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(asphalt.mesh.create_trimesh_shape(), "court_shape")
	_add(root, body, shape, "Форма")
	_mesh(root, court, _lines(court.transform), "court_lines", "Разметка").visibility_range_end = 120.0

	var bars := _site(root, "Турники", BARS, YAW)
	var spots := ITEMS.map(func(i: Array) -> Vector3: return Vector3(i[2], i[3], i[5]))
	_mesh(root, bars, _dirt(bars.transform, Rect2(-13, -9, 23, 17), spots), "dirt_bars", "Земля")
	for item: Array in ITEMS:
		_put(root, bars, item[0], item[1], Vector2(item[2], item[3]), deg_to_rad(item[4]))

	var net := _site(root, "Волейбол", NET, NET_YAW)
	var worn: Array = [Vector3(-2.6, 1.9, 2.4), Vector3(0.2, 2.1, 2.5), Vector3(2.8, 1.9, 2.4), Vector3(-2.2, -0.9, 1.6), Vector3(0.5, -0.9, 1.7), Vector3(2.7, -0.9, 1.5)]
	_mesh(root, net, _dirt(net.transform, Rect2(-7, -3.5, 14, 9), worn), "dirt_net", "Земля")
	_put(root, net, "Сетка", "volleyball_net", Vector2.ZERO, 0.0)

	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_mow(court.transform)
	root.free()
	quit()


func _site(root: Node, title: String, at: Vector2, yaw: float) -> Node3D:
	var site := Node3D.new()
	site.position = Vector3(at.x, snappedf(_height(at.x, at.y), 0.001), at.y)
	site.rotation.y = yaw
	_add(root, root, site, title)
	return site


func _put(root: Node, site: Node3D, title: String, model: String, at: Vector2, yaw: float) -> void:
	var node: Node3D = (load("res://assets/models/playground/%s.glb" % model) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	node.position = _on_ground(site.transform, at, 0.0)
	node.rotation.y = yaw
	_add(root, site, node, title)


func _mesh(root: Node, site: Node3D, mesh: Mesh, file: String, title: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _save(mesh, file)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(root, site, node, title)
	return node


## Сетка по рельефу и опущенные края, чтобы асфальт не висел над землёй.
func _asphalt(place: Transform3D) -> Mesh:
	var tool := _tool("asphalt_worn")
	var n := Vector2i((COURT_HALF * 2.0 / 0.9).ceil())
	var at := func(i: int, j: int) -> Vector2:
		return Vector2(lerpf(-COURT_HALF.x, COURT_HALF.x, i / float(n.x)), lerpf(-COURT_HALF.y, COURT_HALF.y, j / float(n.y)))
	for i in n.x:
		for j in n.y:
			_quad(tool, place, [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)], [LIFT, LIFT, LIFT, LIFT])
	var out := 0.12
	var edge := func(a: Vector2, b: Vector2) -> void:
		var grow := func(p: Vector2) -> Vector2: return p + p.sign() * Vector2(out if absf(p.x) > COURT_HALF.x - 0.01 else 0.0, out if absf(p.y) > COURT_HALF.y - 0.01 else 0.0)
		_quad(tool, place, [a, grow.call(a), grow.call(b), b], [LIFT, -0.12, -0.12, LIFT])
	for i in n.x:
		edge.call(at.call(i + 1, 0), at.call(i, 0))
		edge.call(at.call(i, n.y), at.call(i + 1, n.y))
	for j in n.y:
		edge.call(at.call(0, j), at.call(0, j + 1))
		edge.call(at.call(n.x, j + 1), at.call(n.x, j))
	return _done(tool)


## Простая белая разметка: границы, центр, зоны под кольцами и дуги.
func _lines(place: Transform3D) -> Mesh:
	var tool := _tool("paint_worn")
	var w := 6.9
	var l := 15.3
	_stroke(tool, place, [Vector2(-w, -l), Vector2(w, -l), Vector2(w, l), Vector2(-w, l), Vector2(-w, -l)])
	_stroke(tool, place, [Vector2(-w, 0), Vector2(w, 0)])
	_stroke(tool, place, _arc(Vector2.ZERO, 1.8, 0.0, TAU))
	for s: int in [-1, 1]:
		var free := l - 5.8
		_stroke(tool, place, [Vector2(-2.45, s * l), Vector2(-2.45, s * free), Vector2(2.45, s * free), Vector2(2.45, s * l)])
		_stroke(tool, place, _arc(Vector2(0, s * free), 1.8, PI if s > 0 else 0.0, TAU if s > 0 else PI))
		var bow := _arc(Vector2(0, s * RING), 6.25, PI if s > 0 else 0.0, TAU if s > 0 else PI)
		var ends := [Vector2(bow[0].x, s * l), Vector2(bow[-1].x, s * l)]
		_stroke(tool, place, [ends[0]] + bow + [ends[1]])
	return _done(tool)


func _arc(middle: Vector2, r: float, from: float, to: float) -> Array:
	var n := ceili(absf(to - from) * r / 0.45)
	return range(n + 1).map(func(k: int) -> Vector2: return middle + Vector2.from_angle(lerpf(from, to, k / float(n))) * r)


## Линия лежит на самом асфальте: её точки берут высоту с той же сетки, зазор 6 мм.
func _stroke(tool: SurfaceTool, place: Transform3D, points: Array) -> void:
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var along := (b - a).normalized()
		var side := along.orthogonal() * LINE
		var corner := along * LINE if points.size() < 6 else along * 0.01
		a -= corner
		b += corner
		var n := ceili(a.distance_to(b) / 0.45)
		for k in n:
			var p := a.lerp(b, k / float(n))
			var q := a.lerp(b, (k + 1) / float(n))
			var up := LIFT + 0.012
			_quad(tool, place, [p + side, p - side, q - side, q + side], [up, up, up, up])


## Вытоптанная земля вокруг spots (X, Z, радиус): края тают через прозрачность вершин.
func _dirt(place: Transform3D, box: Rect2, spots: Array) -> Mesh:
	var noise := FastNoiseLite.new()
	noise.seed = 8
	noise.frequency = 0.22
	var tool := _tool("dirt_worn")
	var shade := func(p: Vector2) -> float:
		var n := noise.get_noise_2d(p.x, p.y)
		var worn := 0.0
		for s: Vector3 in spots:
			worn = maxf(worn, 0.9 * smoothstep(s.z * 1.3, s.z * 0.5, p.distance_to(Vector2(s.x, s.y)) + n))
		return worn
	for i in int(box.size.x / STEP):
		for j in int(box.size.y / STEP):
			var c := box.position + Vector2(i, j) * STEP
			var points := [c, c + Vector2(STEP, 0), c + Vector2(STEP, STEP), c + Vector2(0, STEP)]
			var alpha := points.map(shade)
			if alpha.max() > 0.01:
				_quad(tool, place, points, [0.025, 0.025, 0.025, 0.025], alpha)
	return _done(tool)


func _tool(material: String) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(load("res://assets/materials/%s.tres" % material))
	return tool


## Четырёхугольник на земле лицом вверх, где бы ни начинался обход. UV в метрах.
func _quad(tool: SurfaceTool, place: Transform3D, p: Array, up: Array, alpha := [1.0, 1.0, 1.0, 1.0]) -> void:
	var turn: float = (p[1] - p[0]).cross(p[2] - p[0])
	for k: int in [0, 1, 2, 0, 2, 3] if turn > 0.0 else [0, 2, 1, 0, 3, 2]:
		tool.set_color(Color(1, 1, 1, alpha[k]))
		tool.set_uv(p[k])
		tool.set_uv2(p[k])
		tool.add_vertex(_on_ground(place, p[k], up[k]))


func _done(tool: SurfaceTool) -> Mesh:
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


## Убирает кустики уличной травы с асфальта. Повторный запуск ничего не меняет.
func _mow(place: Transform3D) -> void:
	var scene: Node = (load(GRASS) as PackedScene).instantiate()
	var back := place.affine_inverse()
	for node: MultiMeshInstance3D in scene.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := node.multimesh
		if not multi.resource_path.ends_with(".res") or not ("grass" in node.name or "weeds" in node.name):
			continue
		var at := node.transform
		var up := node.get_parent()
		while up is Node3D:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		var keep: Array[Transform3D] = []
		for i in multi.instance_count:
			var t := multi.get_instance_transform(i)
			var p := back * (at * t).origin
			if absf(p.x) > COURT_HALF.x + 0.15 or absf(p.z) > COURT_HALF.y + 0.15:
				keep.append(t)
		if keep.size() == multi.instance_count:
			continue
		print("трава ", node.name, ": ", multi.instance_count, " -> ", keep.size())
		multi.instance_count = keep.size()
		for i in keep.size():
			multi.set_instance_transform(i, keep[i])
		ResourceSaver.save(multi, multi.resource_path, ResourceSaver.FLAG_COMPRESS)
	scene.free()


func _save(resource: Resource, file: String) -> Resource:
	var path := OUT + file + ".res"
	ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	resource.take_over_path(path)
	return resource


func _on_ground(place: Transform3D, at: Vector2, up: float) -> Vector3:
	var p := place * Vector3(at.x, 0, at.y)
	return Vector3(at.x, snappedf(_height(p.x, p.z) - place.origin.y + up, 0.001), at.y)


func _height(x: float, z: float) -> float:
	var i := floori(x)
	var j := floori(z)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, x - i)
	return lerpf(near, far, z - j)


func _add(root: Node, parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = root
