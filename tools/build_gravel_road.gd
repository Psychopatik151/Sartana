extends SceneTree
## Собирает world/school_road.tscn: дороги у школы №8. За школой асфальт с бордюром,
## вдоль стен асфальтовая дорожка (см. school_asphalt.gd), дальше щебень с травой, у музея дорожки из плитки.
## Запуск из корня проекта после tools/models/make_gravel.py и импорта текстур:
##     godot --script res://tools/build_gravel_road.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Убирает траву улицы с асфальта: меняет world/street/grass_*.res и weeds_*.res.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.

const SCENE := "res://world/school_road.tscn"
const OUT := "res://world/school_road/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # вся дорога лежит в этом куске
const Asphalt := preload("res://tools/school_asphalt.gd")
const DRIVE := "res://assets/models/roads/street_surface.glb"
const STEP := 0.5
const HALF := 2.35  # половина ширины, как half_width в материале
const REACH := 3.6  # докуда тянется сетка: край дороги неровный
const CELL := 32.0  # ячейка MultiMesh в метрах

## Середина дороги, X и Z на карте. Идёт от Жовтневой по старому проезду, вокруг школы к баскетбольной площадке.
const MAIN := [[421.1, 206.0], [426.8, 225.0], [432.9, 245.0], [440.4, 270.0], [446.4, 290.0], [449.2, 299.5], [449.0, 306.0], [445.5, 311.8],
	[439.0, 315.4], [430.0, 318.0], [418.0, 321.2], [408.0, 324.2], [401.0, 326.8]]
## Ответвление вдоль северной стены школы, между ней и детской площадкой.
const SIDE := [[429.2, 233.0], [422.5, 233.7], [414.2, 235.7], [404.6, 238.6], [396.0, 241.3], [388.5, 244.1], [381.8, 247.7], [373.7, 250.2], [366.8, 251.8]]
## Ветка к беговой дорожке, восточнее скамейки у её края.
const BRANCH := [[448.9, 306.5], [448.9, 313.0], [448.7, 319.0], [447.2, 327.4]]

## Дорожки из плитки, середина в метрах от входа в школу: вдоль фасада на юг и от фасада к улице.
const DOOR := Vector2(385.4, 285.0)
const ALONG := Vector2(0.3163, 0.9487)
const PATHS := [
	{"name": "ДорожкаУМузея", "file": "path_museum", "width": 1.7, "line": [[-17.2, 7.0], [-24.0, 7.0], [-27.5, 8.0], [-31.0, 9.6], [-36.0, 10.4], [-43.0, 10.4]]},
	{"name": "ДорожкаУгол", "file": "path_corner", "width": 1.5, "line": [[-32.2, 0.6], [-33.6, -0.6], [-35.0, -2.3]]},
]
const PATH_LIFT := 0.06

var _heights: Image
var _lines: Array[PackedVector2Array] = []
var _asphalt: Asphalt
var _old := {}  # треугольники старого проезда по клеткам 4 x 4 м
var _old_walk := {}  # так же старая отмостка школы, новый асфальт ложится поверх неё


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(OUT)
	_lines = [_smooth(MAIN), _smooth(SIDE), _smooth(BRANCH)]
	_read_street("drive_gravel*", _old)
	_read_street("yard_asphalt*", _old_walk)
	_asphalt = Asphalt.new(_height, _top.bind(_old_walk), _lines[0])
	var root := Node3D.new()
	root.name = "SchoolRoad"
	_ground_mesh(root, "Щебень", _surface(), "surface")
	_ground_mesh(root, "АсфальтЗаШколой", _asphalt.road_mesh(), "asphalt_road")
	_ground_mesh(root, "АсфальтУСтен", _asphalt.walk_mesh(), "asphalt_walk")
	var paths: Array = []
	for path: Dictionary in PATHS:
		_ground_mesh(root, path.name, _paved(path), path.file)
		paths.append([_path_line(path), path.width])
	var kerb := MeshInstance3D.new()
	kerb.mesh = _save(_asphalt.kerb_mesh(paths, [_lines[1]]), "kerb")
	kerb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(root, root, kerb, "Бордюр")
	_scatter(root)
	_clear_street()
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


## Сетка с опорой, чтобы ноги и колёса не тонули. По материалу сетки игра узнаёт, какие тут шаги.
func _ground_mesh(root: Node, title: String, mesh: Mesh, file: String) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _save(mesh, file)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(root, root, node, title)
	var body := StaticBody3D.new()
	_add(root, node, body, "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(mesh.create_trimesh_shape(), file + "_shape")
	_add(root, body, shape, "Форма")


## Плавная линия через точки, шаг около 0.5 м.
func _smooth(points: Array) -> PackedVector2Array:
	var p: Array = points.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))
	var line := PackedVector2Array()
	for i in p.size() - 1:
		var steps := ceili(p[i].distance_to(p[i + 1]) / 0.5)
		for k in steps:
			line.append(p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], k / float(steps)))
	line.append(p[-1])
	return line


## Развилка: 1 там, где рядом две дороги. Колеи и полоса травы между ними здесь пропадают.
func _fork(at: Vector2) -> float:
	var near: Array[float] = []
	for line in _lines:
		var d := 1e3
		for p in line:
			d = minf(d, at.distance_to(p))
		near.append(d)
	near.sort()
	return smoothstep(4.2, 2.6, near[1])


## Расстояние до середины дороги (x) и до ближайшего конца вдоль неё (y). У развилки углы скругляются.
func _road(at: Vector2) -> Vector2:
	var d := 1e3
	for line in _lines:
		var near := 1e3
		for p in line:
			near = minf(near, at.distance_to(p))
		var h := clampf(0.5 + 0.5 * (near - d) / 3.0, 0.0, 1.0)
		d = lerpf(near, d, h) - 3.0 * h * (1.0 - h)
	# у площадки щебень сходит на нет, на остальных концах обрывается сразу
	var end := at.distance_to(_lines[0][0])
	for line: PackedVector2Array in _lines.slice(1):
		end = minf(end, at.distance_to(line[-1]))
	return Vector2(maxf(d, 0.0), minf(at.distance_to(_lines[0][-1]), end + 5.0))


func _surface() -> Mesh:
	var box := Rect2(_lines[0][0], Vector2.ZERO)
	for line in _lines:
		for p in line:
			box = box.expand(p)
	box = box.grow(REACH + 1.0)
	var size := Vector2i((box.size / STEP).ceil())
	var start := (box.position / STEP).floor() * STEP
	var grid := {}
	var forks := {}
	for i in size.x + 1:
		for j in size.y + 1:
			grid[Vector2i(i, j)] = _road(start + Vector2(i, j) * STEP)
			forks[Vector2i(i, j)] = _fork(start + Vector2(i, j) * STEP)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in size.x:
		for j in size.y:
			var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			if corners.map(func(c: Vector2i) -> float: return grid[c].x).min() > REACH:
				continue
			if corners.map(func(c: Vector2i) -> float: return _asphalt.distance(start + Vector2(c) * STEP)).max() < -0.1:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p := start + Vector2(corners[k]) * STEP
				var r: Vector2 = grid[corners[k]]
				tool.set_color(Color(1, 1, 1, clampf((r.y - 1.0) / 6.0, 0.0, 1.0)))
				tool.set_uv(p)
				tool.set_uv2(Vector2(r.x, forks[corners[k]]))
				# насыпь: посередине выше, к краям сходит на нет, колеи чуть продавлены
				var lift := lerpf(0.09, 0.025, smoothstep(1.6, HALF + 0.4, r.x)) - 0.02 * smoothstep(0.5, 0.1, absf(r.x - 0.85))
				lift = lerpf(0.025, lift, smoothstep(2.4, 6.0, p.distance_to(_lines[1][-1])))  # вровень с плиткой
				lift = lerpf(-0.05, lift, smoothstep(-0.2, 0.9, _asphalt.distance(p)))  # под асфальт
				tool.add_vertex(Vector3(p.x, _asphalt.ramp(p, _height(p.x, p.y) + lift, _lines[1]), p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/gravel_grass.tres"))
	return tool.commit()


func _path_line(path: Dictionary) -> PackedVector2Array:
	return _smooth(path.line.map(func(q: Array) -> Array:
		var p: Vector2 = DOOR + ALONG * q[0] - Vector2(ALONG.y, -ALONG.x) * q[1]
		return [p.x, p.y]))


## Плитка лентой по рельефу, с боками, чтобы не висела над землёй.
func _paved(path: Dictionary) -> Mesh:
	var line := _path_line(path)
	var rows: Array = []
	for i in line.size():
		var ahead := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side: Vector2 = Vector2(-ahead.y, ahead.x) * path.width * 0.5
		var row: Array[Vector3] = []
		for k in 5:
			var p: Vector2 = line[i] + side * (k * 0.5 - 1.0)
			row.append(Vector3(p.x, _height(p.x, p.y) + PATH_LIFT, p.y))
		row.push_front(row[0] + Vector3.DOWN * 0.25)
		row.append(row[-1] + Vector3.DOWN * 0.25)
		rows.append(row)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in rows.size() - 1:
		for k in 6:
			_quad(tool, rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k])
	for row: Array in [rows[0], rows[-1]]:  # торцы
		for k in range(1, 5):
			var down := Vector3.DOWN * 0.25
			if row == rows[0]:
				_quad(tool, row[k] + down, row[k + 1] + down, row[k + 1], row[k])
			else:
				_quad(tool, row[k], row[k + 1], row[k + 1] + down, row[k] + down)
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/paving.tres"))
	return tool.commit()


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, c, b, a, d, c]:
		tool.set_uv(Vector2(p.x, p.z + p.y))
		tool.add_vertex(p)


## Отдельные камни и кустики травы: трава посередине и по краям, камни больше по краям.
func _scatter(root: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var patch := FastNoiseLite.new()
	patch.seed = 3
	patch.frequency = 0.18
	var rows := {"grass": {}, "stones": {}}
	for line in _lines:
		for i in range(0, line.size() - 1):
			var along := (line[i + 1] - line[i]).normalized()
			for n in 20:
				var p := line[i] + along * rng.randf() * 0.5 + along.orthogonal() * rng.randf_range(-3.3, 3.3)
				var r := _road(p)
				var ragged := rng.randf()
				if r.y < 1.5 or r.x > 3.3 or _asphalt.distance(p) < 0.3:
					continue
				var rut := absf(r.x - 0.85) < 0.4
				if n < 9:
					var want := 0.25 + patch.get_noise_2dv(p) * 0.9 + 0.3 * smoothstep(1.4, 2.6, r.x) + (0.2 if r.x < 0.4 else 0.0)
					if not rut and ragged < want:
						var s := rng.randf_range(0.45, 0.9) * (0.75 if r.x < 1.3 else 1.0)
						_put(rows.grass, p, 0.03, Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.7, 1.0), s)))
				elif ragged < (0.35 if rut else 0.8):
					var s := rng.randf_range(0.02, 0.045)
					var turn := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
					var lift := lerpf(0.085, 0.01, smoothstep(1.6, HALF + 0.4, r.x))
					_put(rows.stones, p, lift, turn.scaled(Vector3(s, s * 0.7, s)))
	var stone := _save(_stone(), "mesh_stone")
	var grass: Mesh = load("res://world/street/mesh_grass_clump.res")
	_multi(root, rows.grass, grass, "grass", "Трава", 60.0)
	_multi(root, rows.stones, stone, "stones", "Камни", 35.0)


## Трава и бурьян из сцены улицы, которые росли бы сквозь асфальт.
func _clear_street() -> void:
	var street: Node3D = (load("res://world/street_kurkchi.tscn") as PackedScene).instantiate()
	for node: MultiMeshInstance3D in street.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := node.multimesh
		var file := multi.resource_path.get_file()
		if not (file.begins_with("grass") or file.begins_with("weeds")):
			continue
		var keep: Array[Transform3D] = []
		for i in multi.instance_count:
			var at := node.position + multi.get_instance_transform(i).origin
			if _asphalt.distance(Vector2(at.x, at.z)) > 0.35:
				keep.append(multi.get_instance_transform(i))
		if keep.size() == multi.instance_count:
			continue
		print(file, " убрано ", multi.instance_count - keep.size())
		multi.instance_count = keep.size()
		for i in keep.size():
			multi.set_instance_transform(i, keep[i])
		ResourceSaver.save(multi, multi.resource_path, ResourceSaver.FLAG_COMPRESS)
	street.free()


func _put(cells: Dictionary, p: Vector2, lift: float, basis: Basis) -> void:
	var key := Vector2i((p / CELL).floor())
	cells.get_or_add(key, []).append(Transform3D(basis, Vector3(p.x, _height(p.x, p.y) + lift, p.y)))


func _multi(root: Node, cells: Dictionary, mesh: Mesh, file: String, title: String, sight: float) -> void:
	var group := Node3D.new()
	_add(root, root, group, title)
	var total := 0
	for key: Vector2i in cells:
		var list: Array = cells[key]
		total += list.size()
		var middle := Vector3((key.x + 0.5) * CELL, list[0].origin.y, (key.y + 0.5) * CELL)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, Transform3D(list[i].basis, list[i].origin - middle))
		var node := MultiMeshInstance3D.new()
		node.multimesh = _save(multi, "%s_%d_%d" % [file, key.x, key.y])
		node.position = middle
		node.visibility_range_end = sight
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(root, group, node, "%s_%d_%d" % [title, key.x, key.y])
	print(title, " ", total)


## Гранёный камень: смятый икосаэдр радиусом 1.
func _stone() -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var g := (1.0 + sqrt(5.0)) / 2.0
	var points: Array[Vector3] = []
	for v: Array in [[-1, g, 0], [1, g, 0], [-1, -g, 0], [1, -g, 0], [0, -1, g], [0, 1, g], [0, -1, -g], [0, 1, -g], [g, 0, -1], [g, 0, 1], [-g, 0, -1], [-g, 0, 1]]:
		points.append(Vector3(v[0], v[1], v[2]).normalized() * rng.randf_range(0.75, 1.2))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for f: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		tool.set_color(Color.from_hsv(0.1, rng.randf_range(0.0, 0.08), rng.randf_range(0.85, 1.0)))
		for k: int in [0, 2, 1]:  # в Godot лицевая сторона обходится по часовой стрелке
			tool.add_vertex(points[f[k]])
	tool.generate_normals()
	tool.set_material(load("res://assets/materials/gravel_stone.tres"))
	return tool.commit()


func _save(resource: Resource, file: String) -> Resource:
	var path := OUT + file + ".res"
	ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	resource.take_over_path(path)
	return resource


## Старый проезд лежит чуть выше рельефа. Новая дорога накрывает его, поэтому нужна и его высота.
func _read_street(pattern: String, to: Dictionary) -> void:
	var scene: Node = (load(DRIVE) as PackedScene).instantiate()
	for node: MeshInstance3D in scene.find_children(pattern, "MeshInstance3D", true, false):
		var faces := node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var t := [node.transform * faces[i], node.transform * faces[i + 1], node.transform * faces[i + 2]]
			var box := Rect2(t[0].x, t[0].z, 0, 0).expand(Vector2(t[1].x, t[1].z)).expand(Vector2(t[2].x, t[2].z))
			for a in range(floori(box.position.x / 4), floori(box.end.x / 4) + 1):
				for b in range(floori(box.position.y / 4), floori(box.end.y / 4) + 1):
					to.get_or_add(Vector2i(a, b), []).append(t)
	print(pattern, ", клеток: ", to.size())
	scene.free()


func _height(x: float, z: float) -> float:
	return maxf(_ground(x, z), _top(x, z, _old))


## Высота старой сетки улицы в этой точке, мимо неё очень низко.
func _top(x: float, z: float, triangles: Dictionary) -> float:
	var top := -1e9
	for t: Array in triangles.get(Vector2i(floori(x / 4), floori(z / 4)), []):
		var w := Geometry3D.get_triangle_barycentric_coords(Vector3(x, 0, z), Vector3(t[0].x, 0, t[0].z), Vector3(t[1].x, 0, t[1].z), Vector3(t[2].x, 0, t[2].z))
		if w.is_finite() and w.x >= -0.15 and w.y >= -0.15 and w.z >= -0.15:
			top = maxf(top, w.x * t[0].y + w.y * t[1].y + w.z * t[2].y)
	return top


func _ground(x: float, z: float) -> float:
	var i := floori(x)
	var j := floori(z)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, x - i)
	return lerpf(near, far, z - j)


func _add(root: Node, parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = root
