extends SceneTree
## Собирает world/school_road.tscn: щебёночная дорога с травой вокруг школы №8.
## Запуск из корня проекта после tools/models/make_gravel.py и импорта текстур:
##     godot --script res://tools/build_gravel_road.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.

const SCENE := "res://world/school_road.tscn"
const OUT := "res://world/school_road/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # вся дорога лежит в этом куске
const DRIVE := "res://assets/models/roads/street_surface.glb"
const STEP := 0.5
const HALF := 2.35  # половина ширины, как half_width в материале
const REACH := 3.6  # докуда тянется сетка: край дороги неровный
const CELL := 32.0  # ячейка MultiMesh в метрах

## Середина дороги, X и Z на карте. Идёт от Жовтневой по старому проезду, вокруг школы к баскетбольной площадке.
const MAIN := [[421.1, 206.0], [426.8, 225.0], [432.9, 245.0], [440.4, 270.0], [446.4, 290.0], [449.2, 299.5], [449.0, 306.0], [445.5, 311.8],
	[439.0, 315.4], [430.0, 318.0], [418.0, 321.2], [408.0, 324.2], [401.0, 326.8]]
## Ответвление вдоль северной стены школы, между ней и детской площадкой.
const SIDE := [[429.2, 233.0], [422.5, 233.9], [414.0, 236.3], [404.5, 240.1], [396.5, 242.3], [389.0, 245.3], [381.0, 248.6], [373.0, 250.2]]

var _heights: Image
var _lines: Array[PackedVector2Array] = []
var _old := {}  # треугольники старого проезда по клеткам 4 x 4 м


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(OUT)
	_lines = [_smooth(MAIN), _smooth(SIDE)]
	_read_old_drive()
	var root := Node3D.new()
	root.name = "SchoolRoad"
	var surface := MeshInstance3D.new()
	surface.mesh = _save(_surface(), "surface")
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(root, root, surface, "Щебень")
	var body := StaticBody3D.new()  # чтобы ноги и колёса не тонули в насыпи
	_add(root, root, body, "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(surface.mesh.create_trimesh_shape(), "surface_shape")
	_add(root, body, shape, "Форма")
	_scatter(root)
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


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


## Расстояние до середины дороги (x) и до ближайшего конца вдоль неё (y). У развилки углы скругляются.
func _road(at: Vector2) -> Vector2:
	var far := [1e3, 1e3]
	var end := 1e3
	for l in 2:
		var line := _lines[l]
		for i in line.size():
			far[l] = minf(far[l], at.distance_to(line[i]))
		end = minf(end, at.distance_to(line[-1]))
	end = minf(end, at.distance_to(_lines[0][0]) + 5.0)
	var h := clampf(0.5 + 0.5 * (far[1] - far[0]) / 3.0, 0.0, 1.0)
	return Vector2(maxf(lerpf(far[1], far[0], h) - 3.0 * h * (1.0 - h), 0.0), end)


func _surface() -> Mesh:
	var box := Rect2(_lines[0][0], Vector2.ZERO)
	for line in _lines:
		for p in line:
			box = box.expand(p)
	box = box.grow(REACH + 1.0)
	var size := Vector2i((box.size / STEP).ceil())
	var start := (box.position / STEP).floor() * STEP
	var grid := {}
	for i in size.x + 1:
		for j in size.y + 1:
			grid[Vector2i(i, j)] = _road(start + Vector2(i, j) * STEP)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in size.x:
		for j in size.y:
			var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			if corners.map(func(c: Vector2i) -> float: return grid[c].x).min() > REACH:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p := start + Vector2(corners[k]) * STEP
				var r: Vector2 = grid[corners[k]]
				tool.set_color(Color(1, 1, 1, clampf((r.y - 1.0) / 6.0, 0.0, 1.0)))
				tool.set_uv(p)
				tool.set_uv2(Vector2(r.x, 0))
				# насыпь: посередине выше, к краям сходит на нет, колеи чуть продавлены
				var lift := lerpf(0.09, 0.025, smoothstep(1.6, HALF + 0.4, r.x)) - 0.02 * smoothstep(0.5, 0.1, absf(r.x - 0.85))
				tool.add_vertex(Vector3(p.x, _height(p.x, p.y) + lift, p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/gravel_grass.tres"))
	return tool.commit()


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
				if r.y < 1.5 or r.x > 3.3:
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
func _read_old_drive() -> void:
	var scene: Node = (load(DRIVE) as PackedScene).instantiate()
	for node: MeshInstance3D in scene.find_children("drive_gravel*", "MeshInstance3D", true, false):
		var faces := node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var t := [node.transform * faces[i], node.transform * faces[i + 1], node.transform * faces[i + 2]]
			var box := Rect2(t[0].x, t[0].z, 0, 0).expand(Vector2(t[1].x, t[1].z)).expand(Vector2(t[2].x, t[2].z))
			for a in range(floori(box.position.x / 4), floori(box.end.x / 4) + 1):
				for b in range(floori(box.position.y / 4), floori(box.end.y / 4) + 1):
					_old.get_or_add(Vector2i(a, b), []).append(t)
	print("старый проезд, клеток: ", _old.size())
	scene.free()


func _height(x: float, z: float) -> float:
	var top := _ground(x, z)
	for t: Array in _old.get(Vector2i(floori(x / 4), floori(z / 4)), []):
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
