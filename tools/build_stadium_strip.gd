extends SceneTree
## Собирает world/stadium_strip.tscn: выломанная дыра в южной ограде стадиона и полоса деревьев, кустов
## и травы между этой оградой и тротуаром.
## Запуск из корня проекта после импорта моделей:
##     godot --script res://tools/build_stadium_strip.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.
## Проём в стене и две убранные секции ограды задаёт HOLE в tools/build_street.py.

const SCENE := "res://world/stadium_strip.tscn"
const OUT := "res://world/stadium_strip/"
const STREET := "res://world/street/%s_9_7.res"  # копии ограды и травы у дыры
const STREET_MIDDLE := Vector2(9.5, 7.5) * 48.0
const CELL := 32.0  # ячейка MultiMesh в метрах

## Ограда: S метров с востока на запад, U метров от неё к улице.
const FENCE := [Vector2(535.43, 355.53), Vector2(396.655, 385.054)]
const TO := 139.0
const WALK := 6.3  # здесь начинается тротуар
const BED := 4.5  # здесь начинаются клумбы
const BEDS := [[-0.8, 8.2], [10.1, 20.6], [26.2, 45.1], [48.6, 54.9], [74.7, 86.2], [101.2, 132.6]]  # где они есть, S
## Дыра: начало сломанных секций и середина проёма. От неё к тротуару вытоптана тропа.
const BROKEN := Vector3(467.02, 13.176, 370.084)
const HOLE := 71.94

## Деревья: модель, S, U, размер.
const TREES := [
	["tree_apricot", 4.5, 2.6, 1.0], ["tree_cherry", 13.0, 2.3, 1.1], ["tree_acacia", 22.5, 2.9, 0.8],
	["tree_apricot", 32.0, 2.4, 0.9], ["tree_walnut", 42.2, 3.0, 0.65], ["tree_cherry", 51.5, 2.5, 1.0],
	["tree_acacia", 59.5, 3.0, 0.75], ["tree_apricot", 66.3, 2.6, 1.05], ["tree_cherry", 77.3, 2.7, 1.15],
	["tree_apricot", 85.5, 3.1, 0.95], ["tree_acacia", 94.5, 2.7, 0.8], ["tree_cherry", 104.5, 2.4, 1.05],
	["tree_walnut", 114.5, 2.9, 0.6], ["tree_apricot", 125.0, 2.5, 1.0], ["tree_cherry", 134.5, 2.8, 1.1],
]
## Кусты: модель, S, U, размер.
const BUSHES := [
	["bush_a", 8.5, 1.5, 0.85], ["bush_lilac", 18.0, 2.0, 0.65], ["bush_a", 27.5, 1.6, 0.9], ["bush_a", 37.0, 2.6, 0.75],
	["bush_lilac", 47.0, 1.8, 0.7], ["bush_a", 55.5, 1.5, 0.9], ["bush_a", 63.0, 1.5, 0.8], ["bush_lilac", 80.8, 1.9, 0.7],
	["bush_a", 90.0, 1.7, 0.9], ["bush_a", 99.5, 2.3, 0.8], ["bush_lilac", 109.5, 1.8, 0.65], ["bush_a", 119.5, 1.5, 0.9],
	["bush_a", 130.0, 1.7, 0.8],
]

var _regions: Array[Image] = []
var _along: Vector2
var _out: Vector2
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for file: String in ["terrain3d_00_00", "terrain3d_01_00"]:
		_regions.append((load("res://world/terrain/%s.res" % file) as Terrain3DRegion).height_map)
	DirAccess.make_dir_recursive_absolute(OUT)
	_along = (FENCE[1] - FENCE[0]).normalized()
	_out = Vector2(-_along.y, -_along.x).abs()
	_noise.seed = 9
	_noise.frequency = 0.12
	_rng.seed = 33
	_clear_street()
	var root := Node3D.new()
	root.name = "StadiumStrip"
	var broken := _instance("props/fence_school_broken")
	broken.position = BROKEN
	broken.rotation = Vector3(0, -2.932, -0.009)  # наклон по уклону, как у целых секций
	_add(root, root, broken, "ВыломаннаяСекция")
	var lawn := MeshInstance3D.new()
	lawn.mesh = _lawn()
	lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(root, root, lawn, "Газон")
	_plant(root, TREES, "Деревья", "Дерево")
	_plant(root, BUSHES, "Кусты", "Куст")
	_grass(root)
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


## Убирает из улицы две целые секции на месте дыры и траву, которая росла в проёме.
func _clear_street() -> void:
	for model: String in ["fence_school", "grass_clump"]:
		var path := STREET % model
		var old: MultiMesh = load(path)
		var keep: Array[Transform3D] = []
		for i in old.instance_count:
			var at := old.get_instance_transform(i)
			var p := Vector2(at.origin.x, at.origin.z) + STREET_MIDDLE
			if model == "fence_school":
				p += Vector2(at.basis.x.x, at.basis.x.z)  # середина секции
			var spot := _spot(p)
			if absf(spot.y) > 1.5 or absf(spot.x - HOLE) > (1.3 if model == "fence_school" else 0.9):
				keep.append(at)
		print(model, " убрано ", old.instance_count - keep.size())
		if keep.size() == old.instance_count:
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = old.mesh
		multi.instance_count = keep.size()
		for i in keep.size():
			multi.set_instance_transform(i, keep[i])
		ResourceSaver.save(multi, path, ResourceSaver.FLAG_COMPRESS)


func _map(s: float, u: float) -> Vector2:
	return FENCE[0] + _along * s + _out * u


func _spot(p: Vector2) -> Vector2:
	return Vector2((p - FENCE[0]).dot(_along), (p - FENCE[0]).dot(_out))


func _bed(s: float) -> bool:
	return BEDS.any(func(b: Array) -> bool: return s > b[0] - 0.5 and s < b[1] + 0.5)


## Тропа от дыры к тротуару: 0 на ней, 1 в стороне.
func _worn(p: Vector2) -> float:
	var spot := _spot(p)
	var middle := HOLE - 1.5 * smoothstep(1.0, 6.0, spot.y) if spot.y > 0.0 else HOLE
	return smoothstep(0.35, 1.15, absf(spot.x - middle) + _noise.get_noise_2dv(p * 2.0) * 0.4)


func _lawn() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := [0.1, 0.9, 1.8, 2.7, 3.6, 4.5, 5.4, WALK]
	var s := 0.0
	while s < TO:
		var next := s + (0.5 if absf(s - HOLE) < 4.0 else 1.0)
		for j in steps.size() - 1:
			var corners := [_map(s, steps[j]), _map(s, steps[j + 1]), _map(next, steps[j + 1]), _map(next, steps[j])]
			for k: int in [0, 2, 1, 0, 3, 2]:
				var p: Vector2 = corners[k]
				tool.set_color(Color(1, 1, 1, _worn(p) * clampf(0.9 + _noise.get_noise_2dv(p) * 0.6, 0.0, 1.0)))
				tool.set_uv(p)
				tool.add_vertex(Vector3(p.x, _height(p) + 0.02, p.y))
		s = next
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/lawn.tres"))
	return _save(tool.commit(), "lawn")


func _plant(root: Node, rows: Array, title: String, each: String) -> void:
	var group := Node3D.new()
	_add(root, root, group, title)
	for row: Array in rows:
		var p := _map(row[1], row[2])
		var node := _instance("vegetation/" + row[0])
		node.position = Vector3(p.x, snappedf(_height(p), 0.001), p.y)
		node.rotation.y = snappedf(_rng.randf() * TAU, 0.001)
		node.scale = Vector3.ONE * row[3]
		_add(root, group, node, each)


func _grass(root: Node) -> void:
	var clumps := {}
	var weeds := {}
	for s in int(TO):
		for u in int(WALK):
			for n in 4:
				var spot := Vector2(s + _rng.randf(), 0.25 + u + _rng.randf())
				var p := _map(spot.x, spot.y)
				if spot.y > (BED - 0.15 if _bed(spot.x) else WALK - 0.45) or _worn(p) < 0.7:
					continue
				if _rng.randf() > 0.72 + _noise.get_noise_2dv(p * 1.7) * 0.9:
					continue
				var size := _rng.randf_range(0.65, 1.2)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.8, 1.25), size))
				_put(clumps, p, basis)
				if spot.y < 1.6 and _rng.randf() < 0.13:
					_put(weeds, p, basis.scaled(Vector3.ONE * 0.65))
	_multi(root, clumps, "grass_clump", "Трава", 50.0)
	_multi(root, weeds, "weeds_tall", "Бурьян", 60.0)


func _put(cells: Dictionary, p: Vector2, basis: Basis) -> void:
	cells.get_or_add(Vector2i((p / CELL).floor()), []).append(Transform3D(basis, Vector3(p.x, _height(p), p.y)))


func _multi(root: Node, cells: Dictionary, model: String, title: String, sight: float) -> void:
	var group := Node3D.new()
	_add(root, root, group, title)
	var total := 0
	for key: Vector2i in cells:
		var list: Array = cells[key]
		total += list.size()
		var middle := Vector3((key.x + 0.5) * CELL, list[0].origin.y, (key.y + 0.5) * CELL)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = load("res://world/street/mesh_%s.res" % model)
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, Transform3D(list[i].basis, list[i].origin - middle))
		var node := MultiMeshInstance3D.new()
		node.multimesh = _save(multi, "%s_%d_%d" % [model, key.x, key.y])
		node.position = middle
		node.visibility_range_end = sight
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(root, group, node, "%s_%d_%d" % [title, key.x, key.y])
	print(title, " ", total)


func _save(resource: Resource, file: String) -> Resource:
	var path := OUT + file + ".res"
	ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	resource.take_over_path(path)
	return resource


func _pixel(x: int, z: int) -> float:
	return _regions[x / 512].get_pixel(x % 512, z).r


func _height(p: Vector2) -> float:
	var i := floori(p.x)
	var j := floori(p.y)
	var near := lerpf(_pixel(i, j), _pixel(i + 1, j), p.x - i)
	var far := lerpf(_pixel(i, j + 1), _pixel(i + 1, j + 1), p.x - i)
	return lerpf(near, far, p.y - j)


func _instance(model: String) -> Node3D:
	return (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)


func _add(root: Node, parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = root
