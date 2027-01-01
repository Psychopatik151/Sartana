extends SceneTree
## Собирает world/stadium.tscn: старый асфальт с бордюром на беговой дорожке у школы №8 и рваные сетки на её больших воротах.
## Запуск из корня проекта после tools/models/make_track_textures.py, tools/models/build_football_pitch.py и импорта:
##     godot --script res://tools/build_stadium.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф и сами ворота не меняет.

const SCENE := "res://world/stadium.tscn"
const OUT := "res://world/stadium/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # всё поле лежит в этом куске
const WEAR := "res://assets/textures/track_wear.png"
const AREA := Rect2(426, 316, 76, 57)  # как X0, Z0, W, H в tools/models/make_track_textures.py
const STEP := 0.4
const LIFT := 0.06  # асфальт над землёй
const PIT := 0.015  # дно ямы над землёй
const CELL := 38.0  # ячейка MultiMesh в метрах
## Низкий старый бордюр по обоим краям дорожки.
const VECTORS := "res://tools/street_vectors.json"
const WIDTH := 5.0  # ширина дорожки, как в make_track_textures.py
const STONE := 0.95
const KERB := Vector2(0.12, 0.11)  # толщина и высота над землёй
const KERB_LOW := 0.065  # вровень с асфальтом там, где на дорожку выходит щебень
const CROSSING := Vector2(447.2, 327.4)
const NETS := ["net_torn_a", "net_torn_b"]

var _heights: Image
var _wear: Image
var _root: Node3D


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	_wear = Image.load_from_file(ProjectSettings.globalize_path(WEAR))
	DirAccess.make_dir_recursive_absolute(OUT)
	_root = Node3D.new()
	_root.name = "Stadium"
	var track := MeshInstance3D.new()
	track.mesh = _save(_track(), "track")
	track.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_root, track, "БеговаяДорожка")
	var body := _add(track, StaticBody3D.new(), "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(track.mesh.create_trimesh_shape(), "track_shape")
	_add(body, shape, "Форма")
	var kerb := MeshInstance3D.new()
	kerb.mesh = _save(_kerb(), "kerb")
	kerb.visibility_range_end = 120.0
	kerb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_root, kerb, "Бордюр")
	_scatter()

	var street: Node3D = (load("res://world/street_kurkchi.tscn") as PackedScene).instantiate()
	var goals := street.find_children("football_goal*", "Node3D", true, false).filter(
			func(node: Node) -> bool: return node.scene_file_path.ends_with("football_goal.glb"))
	for i in goals.size():
		var net: Node3D = (load("res://assets/models/pitch/%s.glb" % NETS[i % 2]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		net.transform = goals[i].transform
		_add(_root, net, "РванаяСетка")
	street.free()
	var scene := PackedScene.new()
	scene.pack(_root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_root.free()
	quit()


## Сетка по рельефу, в ямах опущена к земле. Рваный край дорисовывает материал.
func _track() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ceili(AREA.size.x / STEP):
		for j in ceili(AREA.size.y / STEP):
			var corners := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)].map(
					func(c: Vector2) -> Vector2: return AREA.position + c * STEP)
			if corners.map(func(p: Vector2) -> float: return _distance(p).x).max() < -0.1:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = corners[k]
				var near := _distance(p)
				var up := lerpf(LIFT, PIT, smoothstep(-0.12, 0.15, near.y)) * smoothstep(-0.25, 0.12, near.x)
				tool.set_uv(p)
				tool.add_vertex(Vector3(p.x, _height(p) + maxf(up, 0.005), p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/asphalt_broken.tres"))
	return tool.commit()


func _kerb() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var outer := PackedVector2Array()
	for area: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(VECTORS)).areas:
		if area["class"] == "track":
			for p: Array in area.points:
				if outer.is_empty() or outer[-1].distance_to(Vector2(p[0], p[1])) > 0.05:
					outer.append(Vector2(p[0], p[1]))
	if outer[0].distance_to(outer[-1]) < 0.05:
		outer.remove_at(outer.size() - 1)
	var inner: PackedVector2Array = Geometry2D.offset_polygon(outer, -WIDTH, Geometry2D.JOIN_ROUND)[0]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	tool.set_material(load("res://assets/materials/kerb_grey.tres"))
	for shape: PackedVector2Array in [outer, inner]:
		# камни идут по кривой подряд, а не заново на каждом отрезке
		var line := Curve2D.new()
		line.bake_interval = 0.2
		for p in shape:
			line.add_point(p)
		line.add_point(shape[0])
		var length := line.get_baked_length()
		var count := roundi(length / STONE)
		for i in count:
			var a := line.sample_baked(length * i / count)
			var b := line.sample_baked(length * (i + 1) / count)
			var ahead := (b - a).normalized()
			var h := KERB.y + rng.randf_range(-0.014, 0.006)
			if ((a + b) / 2.0).distance_to(CROSSING) < 3.2:
				h = KERB_LOW
			_stone(tool, a + ahead * 0.008, b - ahead * 0.008, h, rng.randf_range(0.0, 4.0))
	tool.generate_normals()
	return tool.commit()


func _stone(tool: SurfaceTool, a: Vector2, b: Vector2, h: float, v: float) -> void:
	var out := (b - a).normalized().orthogonal() * KERB.x / 2.0
	var rings: Array = []
	for p: Vector2 in [a, b]:
		var y := _height(p)
		rings.append([[-1.0, -0.15], [-0.85, h], [0.85, h], [1.0, -0.15]].map(
				func(q: Array) -> Vector3: return Vector3(p.x + out.x * q[0], y + q[1], p.y + out.y * q[0])))
	var w := [0.0, 0.26, 0.37, 0.63]
	var n := a.distance_to(b)
	var middle: Vector3 = (rings[0][0] + rings[1][3]) / 2.0
	for k in 3:
		_face(tool, [rings[0][k], rings[0][k + 1], rings[1][k + 1], rings[1][k]], [Vector2(v, w[k]), Vector2(v, w[k + 1]), Vector2(v + n, w[k + 1]), Vector2(v + n, w[k])], middle)
	for ring: Array in rings:
		_face(tool, ring, [Vector2(v, 0), Vector2(v, 0.26), Vector2(v + 0.1, 0.26), Vector2(v + 0.1, 0)], middle)


## Четырёхугольник лицом наружу от middle.
func _face(tool: SurfaceTool, at: Array, uv: Array, middle: Vector3) -> void:
	var out: Vector3 = (at[0] + at[1] + at[2] + at[3]) / 4.0 - middle
	for k: int in [0, 1, 2, 0, 2, 3] if (at[1] - at[0]).cross(at[2] - at[0]).dot(out) < 0.0 else [0, 2, 1, 0, 3, 2]:
		tool.set_uv(uv[k])
		tool.add_vertex(at[k])


## Немного травы в трещинах и по краям, у выбоин обломки асфальта.
func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var grass := {}
	var crumbs := {}
	for n in 60000:
		var p := AREA.position + Vector2(rng.randf(), rng.randf()) * AREA.size
		var near := _distance(p)
		if near.x < -0.3 or n % 2 == 0 and near.x < 0.0:
			continue
		var lush := _at(p).a
		if n % 2 == 0:
			var want := lush * lush * (0.3 if near.x < 0.5 else 0.05)
			if near.y < -0.1 and rng.randf() < want:
				var s := rng.randf_range(0.25, 0.6)
				_put(grass, p, 0.03, Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.7, 1.1), s)))
		elif rng.randf() < (0.35 if absf(near.y) < 0.25 else 0.02 if near.x < 0.12 else 0.002):
			var s := rng.randf_range(0.018, 0.05)
			var turn := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
			_put(crumbs, p, 0.02 if near.y > 0.0 or near.x < 0.0 else LIFT, turn.scaled(Vector3(s * 1.3, s * 0.6, s)))
	_multi(grass, load("res://world/street/mesh_grass_clump.res"), null, "grass", "Трава", 50.0)
	_multi(crumbs, load("res://world/school_road/mesh_stone.res"), load("res://assets/materials/asphalt_crumb.tres"), "crumbs", "Обломки", 30.0)


func _put(cells: Dictionary, p: Vector2, up: float, basis: Basis) -> void:
	cells.get_or_add(Vector2i(((p - AREA.position) / CELL).floor()), []).append(Transform3D(basis, Vector3(p.x, _height(p) + up, p.y)))


func _multi(cells: Dictionary, mesh: Mesh, material: Material, file: String, title: String, sight: float) -> void:
	var group := _add(_root, Node3D.new(), title)
	var total := 0
	for key: Vector2i in cells:
		var list: Array = cells[key]
		total += list.size()
		var center := AREA.position + (Vector2(key) + Vector2(0.5, 0.5)) * CELL
		var middle := Vector3(center.x, list[0].origin.y, center.y)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, Transform3D(list[i].basis, list[i].origin - middle))
		var node := MultiMeshInstance3D.new()
		node.multimesh = _save(multi, "%s_%d_%d" % [file, key.x, key.y])
		node.material_override = material
		node.position = middle
		node.visibility_range_end = sight
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(group, node, "%s_%d_%d" % [title, key.x, key.y])
	print(title, " ", total)


func _at(p: Vector2) -> Color:
	var pixel := Vector2i((p - AREA.position) / AREA.size * Vector2(_wear.get_size()))
	return _wear.get_pixelv(pixel.clamp(Vector2i.ZERO, _wear.get_size() - Vector2i.ONE))


## Метры вглубь от края асфальта (x) и вглубь ямы (y), снаружи меньше нуля.
func _distance(p: Vector2) -> Vector2:
	var c := _at(p)
	return Vector2(c.r - 0.5, c.g - 0.5) * 2.0


func _height(p: Vector2) -> float:
	var i := floori(p.x)
	var j := floori(p.y)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, p.x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, p.x - i)
	return lerpf(near, far, p.y - j)


func _save(resource: Resource, title: String) -> Resource:
	var path := OUT + title + ".res"
	ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	return load(path)


func _add(parent: Node, node: Node, title: String) -> Node:
	node.name = title
	parent.add_child(node, true)
	node.owner = _root
	return node
