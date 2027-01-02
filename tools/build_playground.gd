extends SceneTree
## Собирает world/school_playground.tscn: турники у бетонного забора рядом с беговой дорожкой,
## детскую площадку у северного забора школы и скамейки.
## Запуск из корня проекта после tools/models/build_playground.py и импорта моделей:
##     godot --script res://tools/build_playground.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.

const SCENE := "res://world/school_playground.tscn"
const DIRT := "res://world/playground/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # обе площадки лежат в этом куске
const STEP := 0.5  # шаг сетки вытоптанной земли

## Место: середина на карте (X, Z), поворот и полуоси пятна земли.
## Предмет: имя, модель, X и Z от середины площадки, поворот в градусах, радиус вытоптанного пятна.
const SITES := [
	{
		"name": "Турники", "file": "dirt_bars", "at": Vector2(487.5, 312.8), "yaw": 0.258, "size": Vector2(8.6, 4.8), "middle": Vector2(-2.0, -0.4),
		"items": [
			["ШведскаяСтенка", "playground/wall_bars", -6.6, -2.3, 0, 2.2],
			["ТурникиСиние", "playground/bars_steps", -0.6, -2.5, 0, 2.5],
			["Брусья", "playground/parallel_bars", -4.0, 2.2, 0, 1.9],
			["ЛавкаДляПресса", "playground/press_bench", 1.4, 2.2, 0, 1.4],
		],
	},
	{
		"name": "ДетскаяПлощадка", "file": "dirt_kids", "at": Vector2(382, 238), "yaw": 0.263, "size": Vector2(12.5, 6.6), "middle": Vector2(0.5, 0.0),
		"items": [
			["Горка", "playground/slide", -8.4, -2.0, 0, 2.2],
			["Качели", "playground/swing", 0.0, -3.0, 0, 2.3],
			["Радуга", "playground/climbing_arch", 6.0, -3.2, 0, 1.9],
			["Песочница", "playground/sandbox", 4.6, 2.2, 0, 2.2],
			["Карусель", "playground/carousel", -1.0, 2.2, 0, 2.0],
			["Качалка", "playground/seesaw", 10.2, 0.2, 90, 1.7],
			["Урна", "props/trash_bin", 0.2, 6.3, 0, 0.0],
		],
	},
]

## Скамейки: X и Z на карте, поворот в радианах.
const BENCHES := [
	[404.4, 235.5, 0.403], [382.1, 244.4, 0.373],  # у северной стены школы
	[390.7, 351.2, -1.262], [394.5, 364.0, -1.262], [396.8, 372.9, -1.262],  # между тополями и баскетбольной площадкой
]
## Ряд длинных скамеек на траве вдоль наружного края беговой дорожки. X каждой, между 441 и 459 проходит дорога.
const ROW := [441.2, 459.0, 467.2, 475.4, 483.6]
const TRACK_EDGE := [Vector2(441.1, 328.38), Vector2(485.54, 318.92)]
const ROW_GAP := 1.3  # от края дорожки до середины скамейки
const ROW_BIN := 463.1  # X урны в этом же ряду
## Трава там, где турники стояли раньше: середина и полуоси. Не заходит на щебень и под скамейку.
const GRASS := Rect2(463.0, 306.5, 9.5, 9.5)

var _heights: Image


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(DIRT)
	var root := Node3D.new()
	root.name = "SchoolPlayground"
	for data: Dictionary in SITES:
		var site := Node3D.new()
		site.position = Vector3(data.at.x, snappedf(_height(data.at.x, data.at.y), 0.001), data.at.y)
		site.rotation.y = data.yaw
		_add(root, root, site, data.name)
		var ground := MeshInstance3D.new()
		ground.mesh = _dirt(data, site.transform)
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(root, site, ground, "Земля")
		for item: Array in data.items:
			var node: Node3D = (load("res://assets/models/%s.glb" % item[1]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
			node.position = _on_ground(site.transform, item[2], item[3])
			node.rotation.y = deg_to_rad(item[4])
			_add(root, site, node, item[0])
	var benches := Node3D.new()
	_add(root, root, benches, "Скамейки")
	for i in BENCHES.size():
		# У баскетбольной площадки лавка из трёх секций с собственными опорами.
		var sections := 3 if i >= 2 else 1
		var model := load("res://assets/models/playground/bench_worn_%s.glb" % "ab"[i % 2]) as PackedScene
		var bench: Node3D = Node3D.new() if sections == 3 else model.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		bench.position = _on_ground(Transform3D.IDENTITY, BENCHES[i][0], BENCHES[i][1])
		bench.rotation.y = BENCHES[i][2]
		_add(root, benches, bench, "Скамейка%d" % (i + 1))
		if sections == 3:
			var axis := Vector2(bench.basis.x.x, bench.basis.x.z)
			var center := Vector2(bench.position.x, bench.position.z)
			var slope := (_height(center.x + axis.x * 2.68, center.y + axis.y * 2.68) - _height(center.x - axis.x * 2.68, center.y - axis.y * 2.68)) / 5.36
			bench.rotate_object_local(Vector3.BACK, atan(slope))
			for j in sections:
				var part: Node3D = model.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
				part.position.x = (j - 1) * 2.0
				_add(root, bench, part, "Секция%d" % (j + 1))
	var side: Vector2 = TRACK_EDGE[1] - TRACK_EDGE[0]
	for i in ROW.size():
		var bench: Node3D = (load("res://assets/models/playground/bench_long_%s.glb" % "ab"[i % 2]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		bench.position = _in_row(ROW[i])
		var reach := side.normalized().x * 1.6
		var slope := atan2(_in_row(ROW[i] + reach).y - _in_row(ROW[i] - reach).y, 3.2)
		bench.basis = Basis(Vector3.UP, atan2(-side.y, side.x)) * Basis(Vector3.BACK, slope)  # лежит по уклону
		_add(root, benches, bench, "ДлиннаяСкамейка%d" % (i + 1))
	var bin: Node3D = (load("res://assets/models/props/trash_bin.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	bin.position = _in_row(ROW_BIN)
	_add(root, benches, bin, "Урна")
	_add(root, root, _grass(), "Трава")
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


## Вытоптанная земля: сетка по рельефу, края тают через прозрачность вершин.
func _dirt(data: Dictionary, place: Transform3D) -> Mesh:
	var noise := FastNoiseLite.new()
	noise.seed = 8
	noise.frequency = 0.22
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := Vector2i(((data.size as Vector2) / STEP).ceil()) + Vector2i(6, 6)
	var shade := func(i: int, j: int) -> float:
		var p := Vector2(i, j) * STEP
		var n := noise.get_noise_2d(p.x, p.y)
		var worn := smoothstep(1.08, 0.72, ((p - data.middle) / data.size).length() + n * 0.3) * (0.62 + n * 0.5)
		for item: Array in data.items:
			if item[5] > 0.0:
				worn = maxf(worn, 0.95 * smoothstep(item[5] * 1.25, item[5] * 0.5, p.distance_to(Vector2(item[2], item[3])) + n))
		return clampf(worn, 0.0, 1.0)
	for i in range(-half.x, half.x):
		for j in range(-half.y, half.y):
			var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var alpha := corners.map(func(c: Vector2i) -> float: return shade.call(c.x, c.y))
			if alpha.max() < 0.01:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				var c: Vector2 = Vector2(corners[k]) * STEP
				tool.set_color(Color(1, 1, 1, alpha[k]))
				tool.set_uv(c)
				tool.add_vertex(_on_ground(place, c.x, c.y) + Vector3(0, 0.025, 0))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/dirt_worn.tres"))
	var path: String = DIRT + data.file + ".res"
	ResourceSaver.save(tool.commit(), path, ResourceSaver.FLAG_COMPRESS)
	return load(path)


## Место в ряду у беговой дорожки по координате X.
func _in_row(x: float) -> Vector3:
	var side: Vector2 = TRACK_EDGE[1] - TRACK_EDGE[0]
	var p: Vector2 = TRACK_EDGE[0] + side * (x - TRACK_EDGE[0].x) / side.x + Vector2(side.y, -side.x).normalized() * ROW_GAP
	return _on_ground(Transform3D.IDENTITY, snappedf(p.x, 0.01), snappedf(p.y, 0.01))


func _grass() -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.15
	var middle := Vector3(GRASS.position.x, _height(GRASS.position.x, GRASS.position.y), GRASS.position.y)
	var list: Array[Transform3D] = []
	for i in 420:
		var shift := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf())
		var p := GRASS.position + shift * GRASS.size
		var size := rng.randf_range(0.55, 1.1)
		var turn := rng.randf() * TAU
		if rng.randf() > 0.45 + noise.get_noise_2dv(p) * 1.1:
			continue
		list.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(p.x, _height(p.x, p.y), p.y) - middle))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = load("res://world/street/mesh_grass_clump.res")
	multi.instance_count = list.size()
	for i in list.size():
		multi.set_instance_transform(i, list[i])
	ResourceSaver.save(multi, DIRT + "grass_old_bars.res", ResourceSaver.FLAG_COMPRESS)
	var node := MultiMeshInstance3D.new()
	node.multimesh = load(DIRT + "grass_old_bars.res")
	node.position = middle
	node.visibility_range_end = 55.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("Трава ", list.size())
	return node


func _on_ground(place: Transform3D, x: float, z: float) -> Vector3:
	var p := place * Vector3(x, 0, z)
	return Vector3(x, snappedf(_height(p.x, p.z) - place.origin.y, 0.001), z)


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
