extends SceneTree
## Собирает world/open_lot.tscn: открытое пространство напротив школы №8, между магазином и длинным зданием.
## Укатанная земля, забор из горизонтального профлиста, двор с воротами, столбы и деревья за забором.
## Запуск из корня проекта: godot --script res://tools/build_open_lot.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф и улицу не меняет.

const SCENE := "res://world/open_lot.tscn"
const OUT := "res://world/open_lot/"
const REGION := "res://world/terrain/terrain3d_00_00.res"

const STREET := "res://assets/models/roads/street_surface.glb"

const ZINC := preload("res://assets/materials/sheet_zinc.tres")
const RUST := preload("res://assets/materials/metal_brown.tres")
const WOOD := preload("res://assets/materials/wood_dark.tres")
const SLAB := preload("res://assets/materials/concrete_old.tres")
const WIRE := preload("res://assets/materials/paint_black.tres")

## Контур земли, X и Z на карте. По часовой стрелке от парковки магазина у улицы.
const GROUND := [[344.1, 315.3], [318.5, 323.5], [312.4, 305.6], [300.6, 310.3], [305.6, 321.8], [307.5, 328.3], [308.9, 332.3],
	[281.5, 341.3], [283.0, 348.0], [281.4, 367.5], [295.0, 372.5], [314.6, 367.6], [316.6, 376.6], [335.8, 371.9], [333.6, 362.6],
	[333.0, 358.0], [343.5, 354.4], [353.6, 350.9], [352.9, 342.7], [349.0, 331.0]]
const LANE := [[356.02, 320.69], [289.93, 342.47], [286.0, 369.47]]  # середина старого проезда
const FENCE := [[307.15, 328.5], [308.45, 332.7], [281.6, 341.6], [280.3, 337.8]]  # от гаража вдоль проезда к сараю
const WICKET := Vector2(18.5, 22.5)  # м вдоль длинной стороны забора, где ворота из двух створок
const YARD := [[295.9, 371.3], [293.6, 360.9], [302.6, 357.9]]  # забор двора слева от ворот
const GATE := Vector2(308.5, 355.6)  # столб ворот справа
const YARD_END := Vector2(314.1, 366.7)  # угол длинного здания
const POLES := [[268.0, 348.5], [280.0, 343.6], [296.3, 326.6]]
const TREES := [["tree_walnut", 285.6, 325.2, 1.2], ["tree_acacia", 280.9, 330.6, 1.05], ["tree_walnut", 291.5, 322.6, 1.05], ["tree_apricot", 294.6, 329.4, 0.8]]

var _heights: Image
var _outline := PackedVector2Array()
var _old: Array[Array] = []  # треугольники старого проезда
var _tools := {}
var _body := StaticBody3D.new()
var _root := Node3D.new()
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 21
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(OUT)
	for p: Array in GROUND:
		_outline.append(Vector2(p[0], p[1]))
	_root.name = "OpenLot"
	_root.set_script(load("res://scripts/clear_ground.gd"))
	_root.set("outline", _outline)
	_read_drive()
	_ground_mesh()
	_add(_root, _body, "Опоры")
	_fences()
	_commit("Забор")
	_yard()
	_commit("Ворота")
	_shed()
	_commit("Сарай")
	_slab()
	_commit("БетонУСтены")
	_poles()
	_commit("Столбы")
	_weeds()
	for i in TREES.size():
		var t: Array = TREES[i]
		var tree: Node3D = (load("res://assets/models/vegetation/%s.glb" % t[0]) as PackedScene).instantiate()
		tree.transform = Transform3D(Basis(Vector3.UP, i * 1.9).scaled(Vector3.ONE * t[3]), _at(Vector2(t[1], t[2])))
		_add(_root, tree, "Дерево%d" % (i + 1))
	var scene := PackedScene.new()
	scene.pack(_root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_root.free()
	quit()


## Сетка по метру точно повторяет рельеф, поэтому земля нигде не проступает.
func _ground_mesh() -> void:
	var box := Rect2(_outline[0], Vector2.ZERO)
	for p in _outline:
		box = box.expand(p)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(load("res://assets/materials/dirt_yard.tres"))
	for x in range(floori(box.position.x), ceili(box.end.x)):
		for z in range(floori(box.position.y), ceili(box.end.y)):
			var corners := [Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)]
			if corners.map(_edge).max() <= 0.0:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = corners[k]
				var lane := _distance(p, LANE)
				# ближе к улице травы вдоль проезда меньше
				tool.set_color(Color(clampf(_edge(p) / 4.0, 0.0, 1.0), smoothstep(338.0, 322.0, p.x), 0.0))
				tool.set_uv2(Vector2(lane, _distance(p, FENCE)))
				tool.set_uv(p)
				var lift := lerpf(0.02, 0.05, smoothstep(0.5, 2.0, _edge(p)))
				tool.add_vertex(Vector3(p.x, maxf(_ground(p) + lift, _drive(p) + 0.025), p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	var mesh := tool.commit()
	var node := MeshInstance3D.new()
	node.mesh = _save(mesh, "ground")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_root, node, "Земля")
	var body := StaticBody3D.new()
	_add(node, body, "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(mesh.create_trimesh_shape(), "ground_shape")
	_add(body, shape, "Форма")
	print("Земля, треугольников: ", mesh.get_faces().size() / 3)


## Старый проезд из сетки улицы остаётся под землёй площадки. Здесь его наибольшая высота рядом с точкой.
func _read_drive() -> void:
	var scene: Node = (load(STREET) as PackedScene).instantiate()
	for node: MeshInstance3D in scene.find_children("drive_gravel*", "MeshInstance3D", true, false):
		var faces := node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var t := [node.transform * faces[i], node.transform * faces[i + 1], node.transform * faces[i + 2]]
			if _edge(Vector2(t[0].x, t[0].z)) > -4.0:
				_old.append(t)
	scene.free()


func _drive(p: Vector2) -> float:
	var top := -1e9
	for t: Array in _old:
		for step: Vector2 in [Vector2.ZERO, Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, -0.5)]:
			var q := p + step
			# с допуском: вершины обеих сеток часто лежат на одних и тех же целых метрах
			var w := Geometry3D.get_triangle_barycentric_coords(Vector3(q.x, 0, q.y), Vector3(t[0].x, 0, t[0].z), Vector3(t[1].x, 0, t[1].z), Vector3(t[2].x, 0, t[2].z))
			if w.is_finite() and w[w.min_axis_index()] >= -0.001:
				top = maxf(top, w.x * t[0].y + w.y * t[1].y + w.z * t[2].y)
	return top


func _bump(d: float, middle: float, half: float) -> float:
	return 1.0 - smoothstep(half * 0.3, half, absf(d - middle))


## Метры до края площадки, внутри больше нуля.
func _edge(p: Vector2) -> float:
	var near := 1e3
	for i in _outline.size():
		near = minf(near, p.distance_to(Geometry2D.get_closest_point_to_segment(p, _outline[i], _outline[(i + 1) % _outline.size()])))
	return near if Geometry2D.is_point_in_polygon(p, _outline) else -near


func _distance(p: Vector2, line: Array) -> float:
	var near := 1e3
	for i in line.size() - 1:
		near = minf(near, p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(line[i][0], line[i][1]), Vector2(line[i + 1][0], line[i + 1][1]))))
	return near


func _fences() -> void:
	for i in FENCE.size() - 1:
		var a := Vector2(FENCE[i][0], FENCE[i][1])
		var b := Vector2(FENCE[i + 1][0], FENCE[i + 1][1])
		if i == 1:
			var way := (b - a).normalized()
			_sheets(a, a + way * WICKET.x, 1.95, 2.4, true)
			_sheets(a + way * (WICKET.x + 0.06), a + way * (WICKET.y - 0.06), 2.06, 1.95, true)
			_sheets(a + way * WICKET.y, b, 1.92, 2.4, true)
			for s in [WICKET.x, WICKET.y]:
				_post(a + way * s, 2.2)
		else:
			_sheets(a, b, 1.95 if i else 2.25, 2.4, i != 0)
	for p: Array in [FENCE[1], FENCE[2]]:
		_post(Vector2(p[0], p[1]), 2.1)


## Ряд листов от a до b. flat: рёбра лежат вдоль земли, иначе стоят.
func _sheets(a: Vector2, b: Vector2, tall: float, wide: float, flat: bool) -> void:
	var count := maxi(1, roundi(a.distance_to(b) / wide))
	for i in count:
		var p := a.lerp(b, i / float(count))
		var q := a.lerp(b, (i + 1) / float(count))
		var dent := _rng.randf_range(-0.05, 0.03)
		var tone := _rng.randf_range(0.7, 1.08)
		_sheet(_at(p) + Vector3.UP * 0.06, _at(q) + Vector3.UP * 0.06, tall + dent, flat, Color(tone, tone, tone * 1.01))
		if i:
			_post(p, tall - 0.1, 0.05)
	_wall(a, b, tall)


func _sheet(p: Vector3, q: Vector3, tall: float, flat: bool, tone: Color) -> void:
	var tool := _tool(ZINC)
	var up := Vector3.UP * tall
	var length := p.distance_to(q)
	var shift := _rng.randf()
	var normal := (q - p).cross(up).normalized()
	for side: float in [1.0, -1.0]:
		var off := normal * 0.012 * side
		var corners := [p + off, q + off, q + up + off, p + up + off]
		var spots := [Vector2(0, 0), Vector2(length, 0), Vector2(length, tall), Vector2(0, tall)]
		for k: int in ([0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]):
			var uv: Vector2 = spots[k]
			tool.set_color(tone)
			tool.set_normal(normal * side)
			tool.set_uv(Vector2(uv.y * 1.05, uv.x * 0.5 + shift) if flat else Vector2(uv.x * 1.05, uv.y * 0.5 + shift))
			tool.add_vertex(corners[k])


func _wall(a: Vector2, b: Vector2, tall: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(a.distance_to(b), tall + 0.5, 0.12)
	_solid(shape, Transform3D(_along(a, b), (_at(a) + _at(b)) * 0.5 + Vector3.UP * (tall * 0.5 - 0.1)))


func _along(a: Vector2, b: Vector2) -> Basis:
	return Basis(Vector3.UP, -(b - a).angle())


func _post(p: Vector2, tall: float, thick := 0.08) -> void:
	_box(RUST, Transform3D(Basis.IDENTITY, _at(p) + Vector3.UP * (tall * 0.5 - 0.15)), Vector3(thick, tall + 0.3, thick))


## Двор слева: забор из стоячего листа и распахнутые ворота.
func _yard() -> void:
	for i in YARD.size() - 1:
		_sheets(Vector2(YARD[i][0], YARD[i][1]), Vector2(YARD[i + 1][0], YARD[i + 1][1]), 2.2, 2.4, false)
	_sheets(GATE, YARD_END, 2.2, 2.4, false)
	var left := Vector2(YARD[2][0], YARD[2][1])
	_post(GATE, 2.5, 0.12)
	_post(left, 2.5, 0.12)
	_post(Vector2(YARD[1][0], YARD[1][1]), 2.25)
	# правая створка лежит вдоль забора, левая открыта внутрь двора
	var along := (YARD_END - GATE).normalized()
	_leaf(GATE + along.orthogonal() * -0.28 + along * 0.1, along)
	_leaf(left + Vector2(0.12, 0.1), Vector2(0.12, 1.0).normalized())


func _leaf(hinge: Vector2, way: Vector2) -> void:
	var end := hinge + way * 2.85
	var p := _at(hinge) + Vector3.UP * 0.14
	var q := _at(end)
	q.y = p.y
	_sheet(p, q, 2.15, false, Color.WHITE)
	var turn := _along(hinge, end)
	for y in [0.0, 1.5, 2.15]:
		_box(RUST, Transform3D(turn, (p + q) * 0.5 + Vector3.UP * y), Vector3(2.9, 0.06, 0.06))
	for end_point: Vector3 in [p, q]:
		_box(RUST, Transform3D(turn, end_point + Vector3.UP * 1.07), Vector3(0.06, 2.2, 0.06))
	_wall(hinge, end, 2.2)


## Низкий сарай за забором, между гаражом и домиком.
func _shed() -> void:
	var turn := _along(Vector2(FENCE[1][0], FENCE[1][1]), Vector2(FENCE[2][0], FENCE[2][1]))
	var t := Transform3D(turn, _at(Vector2(294.6, 333.6)))
	var size := Vector3(4.2, 2.3, 2.4)
	_box(load("res://assets/materials/wood_blue.tres"), t.translated_local(Vector3.UP * 1.05), size)
	_box(load("res://assets/materials/slate.tres"), t.translated_local(Vector3(0, 2.3, 0)).rotated_local(Vector3.RIGHT, 0.1), Vector3(4.7, 0.07, 3.0))
	var shape := BoxShape3D.new()
	shape.size = size
	_solid(shape, t.translated_local(Vector3.UP * 1.05))


## Старая бетонная отмостка в углублении длинного здания.
func _slab() -> void:
	var a := Vector2(314.4, 363.6)
	var b := Vector2(333.1, 358.9)
	var way := (b - a).normalized()
	var deep := way.orthogonal()  # к зданию
	if deep.y < 0.0:
		deep = -deep
	var top := 0.0
	for s in [0.0, 9.5, 19.0]:
		for d in [0.0, 6.0, 12.5]:
			top = maxf(top, _ground(a + way * s + deep * d))
	top += 0.1
	for i in 6:
		for j in 4:
			var middle := a + way * (19.3 / 6.0) * (i + 0.5) + deep * 3.2 * (j + 0.5)
			var height := top + _rng.randf_range(-0.012, 0.012)
			_box(SLAB, Transform3D(_along(a, b), Vector3(middle.x, height - 0.35, middle.y)), Vector3(19.3 / 6.0 - 0.03, 0.7, 3.17))
	var shape := BoxShape3D.new()
	shape.size = Vector3(19.3, 0.7, 12.8)
	var centre := a + way * 9.65 + deep * 6.4
	_solid(shape, Transform3D(_along(a, b), Vector3(centre.x, top - 0.35, centre.y)))


func _poles() -> void:
	var tops: Array[Vector3] = []
	for i in POLES.size():
		var at := _at(Vector2(POLES[i][0], POLES[i][1]))
		var lean := Basis.from_euler(Vector3(0.02, 0.4, [0.02, 0.055, -0.015][i]))
		var t := Transform3D(lean, at)
		_stick(WOOD, t * Vector3(0, -0.4, 0), t * Vector3(0, 8.2, 0), 0.14, 0.1, 8)
		_box(WOOD, t.translated_local(Vector3(0, 7.7, 0)), Vector3(1.3, 0.09, 0.09))
		tops.append(t * Vector3(0, 7.85, 0))
		var shape := CylinderShape3D.new()
		shape.radius = 0.16
		shape.height = 8.0
		_solid(shape, t.translated_local(Vector3.UP * 4.0))
	tops.append(Vector3(300.6, _ground(Vector2(300.6, 310.0)) + 4.6, 309.6))  # ввод на стену склада магазина
	for i in tops.size() - 1:
		for side: float in ([-0.5, 0.5] if i < 2 else [0.0]):
			var shift := Vector3(side * 0.9, 0, side * 0.4)
			var last := tops[i] + shift
			for k in range(1, 9):
				var f := k / 8.0
				var next := tops[i].lerp(tops[i + 1], f) + shift + Vector3.DOWN * 4.0 * f * (1.0 - f) * 0.45
				_stick(WIRE, last, next, 0.011, 0.011, 3)
				last = next


func _stick(material: Material, a: Vector3, b: Vector3, r1: float, r2: float, sides: int) -> void:
	var tool := _tool(material)
	var up := (b - a).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := up.cross(x)
	for i in sides:
		var n0 := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		var n1 := x * cos(TAU * (i + 1) / sides) + y * sin(TAU * (i + 1) / sides)
		var quad := [[a + n0 * r1, n0, 0, 0], [a + n1 * r1, n1, 1, 0], [b + n1 * r2, n1, 1, 1], [b + n0 * r2, n0, 0, 1]]
		for k: int in [0, 2, 1, 0, 3, 2]:
			tool.set_color(Color.WHITE)
			tool.set_normal(quad[k][1])
			tool.set_uv(Vector2((i + quad[k][2]) * 0.1, quad[k][3] * a.distance_to(b) * 0.5))
			tool.add_vertex(quad[k][0])


## Сухая трава под забором и зелёные кустики на полосах вдоль проезда.
func _weeds() -> void:
	var dry: Array[Transform3D] = []
	var green: Array[Transform3D] = []
	var a := Vector2(FENCE[1][0], FENCE[1][1])
	var b := Vector2(FENCE[2][0], FENCE[2][1])
	var out := (b - a).normalized().orthogonal()
	if out.y < 0.0:
		out = -out
	for i in 150:
		var f := _rng.randf()
		if absf(f * a.distance_to(b) - 20.5) < 1.6 or sin(f * 23.0) + _rng.randf() < 0.1:
			continue
		dry.append(_tuft(a.lerp(b, f) + out * absf(_rng.randfn(0.0, 0.3)), 0.5, 1.0))
	for i in 1400:
		var p := Vector2(_rng.randf_range(284, 334), _rng.randf_range(320, 352))
		var lane := _distance(p, LANE)
		if _edge(p) > 0.5 and p.y > 322.0 and _bump(lane, 4.6, 0.9) * _rng.randf() > 0.55 and _distance(p, FENCE) > 1.5:
			green.append(_tuft(p, 0.25, 0.5))
	_multi(dry, "dry", "СухаяТрава", load("res://assets/materials/grass_dry.tres"))
	_multi(green, "green", "Трава", null)


func _tuft(p: Vector2, low: float, high: float) -> Transform3D:
	var s := _rng.randf_range(low, high)
	return Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.7, 1.1), s)), _at(p) + Vector3.UP * 0.03)


func _multi(list: Array[Transform3D], file: String, title: String, material: Material) -> void:
	var middle := list[0].origin
	for t in list:
		middle = middle.lerp(t.origin, 1.0 / list.size())
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = load("res://world/street/mesh_grass_clump.res")
	multi.instance_count = list.size()
	for i in list.size():
		multi.set_instance_transform(i, Transform3D(list[i].basis, list[i].origin - middle))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _save(multi, file)
	node.material_override = material
	node.position = middle
	node.visibility_range_end = 75.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_root, node, title)
	print(title, " ", list.size())


func _tool(material: Material) -> SurfaceTool:
	if not _tools.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(material)
		_tools[material] = tool
	return _tools[material]


## Всё накопленное в одну сетку, по поверхности на материал.
func _commit(title: String) -> void:
	var mesh: ArrayMesh = null
	for material: Material in _tools:
		var tool: SurfaceTool = _tools[material]
		tool.index()
		tool.generate_tangents()
		mesh = tool.commit(mesh)
	_tools.clear()
	var node := MeshInstance3D.new()
	node.mesh = _save(mesh, {"Забор": "fence", "Ворота": "gate", "Сарай": "shed", "БетонУСтены": "slab", "Столбы": "poles"}[title])
	_add(_root, node, title)


func _box(material: Material, t: Transform3D, size: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	var arrays := box.surface_get_arrays(0)
	var tool := _tool(material)
	for k: int in arrays[Mesh.ARRAY_INDEX]:
		var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
		var n: Vector3 = arrays[Mesh.ARRAY_NORMAL][k]
		tool.set_color(Color.WHITE)
		tool.set_normal(t.basis * n)
		tool.set_uv(Vector2(v.z, -v.y) if absf(n.x) > 0.5 else (Vector2(v.x, v.z) if absf(n.y) > 0.5 else Vector2(v.x, -v.y)))
		tool.add_vertex(t * v)


func _solid(shape: Shape3D, t: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = t
	_add(_body, node, "Форма")


func _save(resource: Resource, file: String) -> Resource:
	var path := OUT + file + ".res"
	ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	resource.take_over_path(path)
	return resource


func _at(p: Vector2) -> Vector3:
	return Vector3(p.x, _ground(p), p.y)


func _ground(p: Vector2) -> float:
	var i := floori(p.x)
	var j := floori(p.y)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, p.x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, p.x - i)
	return lerpf(near, far, p.y - j)


func _add(parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = _root
