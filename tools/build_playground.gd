extends SceneTree
## Собирает world/school_playground.tscn: турники у беговой дорожки детскую площадку у северного забора школы и скамейки.
## Запуск из корня проекта после tools/models/build_playground.py и импорта моделей:
##     godot --headless --script res://tools/build_playground.gd
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.

const SCENE := "res://world/school_playground.tscn"
const DIRT := "res://world/playground/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # обе площадки лежат в этом куске
const STEP := 0.5  # шаг сетки вытоптанной земли

## Место: середина на карте (X, Z), поворот и полуоси пятна земли.
## Предмет: имя, модель, X и Z от середины площадки, поворот в градусах, радиус вытоптанного пятна.
const SITES := [
	{
		"name": "Турники", "file": "dirt_bars", "at": Vector2(462.5, 307.5), "yaw": -1.312, "size": Vector2(10.5, 8.2), "middle": Vector2(-0.8, -1.0),
		"items": [
			["ТурникиЖёлтоЗелёные", "playground/bars_aframe", -5.6, -5.8, 0, 2.6],
			["ШведскаяСтенка", "playground/wall_bars", 3.0, -6.6, 0, 2.2],
			["ТурникиСинеЖёлтые", "playground/bars_cluster", -4.6, -1.0, 0, 3.0],
			["Рукоход", "playground/monkey_bars", 4.2, -1.6, 0, 2.2],
			["ТурникиСиние", "playground/bars_steps", -6.0, 3.6, 0, 2.4],
			["Брусья", "playground/parallel_bars", -0.6, 3.4, 0, 1.9],
			["ЛавкаДляПресса1", "playground/press_bench", 3.9, 2.6, 0, 1.3],
			["ЛавкаДляПресса2", "playground/press_bench", 3.9, 4.2, 0, 1.3],
			["Урна", "props/trash_bin", 7.2, 3.2, 0, 0.0],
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
	[461.2, 317.3, 0.26], [443.8, 322.5, 0.267],  # у беговой дорожки
	[390.7, 351.2, -1.262], [394.5, 364.0, -1.262], [396.8, 372.9, -1.262],  # между тополями и баскетбольной площадкой
]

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
		var bench: Node3D = (load("res://assets/models/playground/bench_worn_%s.glb" % "ab"[i % 2]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		bench.position = _on_ground(Transform3D.IDENTITY, BENCHES[i][0], BENCHES[i][1])
		bench.rotation.y = BENCHES[i][2]
		_add(root, benches, bench, "Скамейка%d" % (i + 1))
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
