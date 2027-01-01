extends SceneTree
## Собирает world/school_green.tscn: деревья, кусты и трава между щебёночной дорогой и бетонным забором
## за школой №8 и деревья у скамеек возле беговой дорожки.
## Запуск из корня проекта после импорта моделей:
##     godot --script res://tools/build_school_green.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.

const SCENE := "res://world/school_green.tscn"
const OUT := "res://world/school_green/"
const REGION := "res://world/terrain/terrain3d_00_00.res"  # оба места лежат в этом куске
const STEP := 1.0  # шаг сетки газона
const CELL := 32.0  # ячейка MultiMesh в метрах

## Бетонный забор по линии снесённого корпуса, вдоль него всё и размечено: S метров вдоль стены с севера на юг, U метров от стены к дороге.
const WALL := [Vector2(450.9, 209.6), Vector2(476.8, 307.3)]
## Середина щебёночной дороги, как в tools/build_gravel_road.gd.
const ROAD := [Vector2(421.1, 206.0), Vector2(426.8, 225.0), Vector2(432.9, 245.0), Vector2(440.4, 270.0), Vector2(446.4, 290.0), Vector2(449.2, 299.5)]
const FROM := 7.0  # газон вдоль стены: от школьной ограды до турников
const TO := 86.0

## Деревья газона: модель, S, U, размер.
const TREES := [
	["tree_acacia", 11.6, 12.7, 1.0], ["tree_apricot", 12.0, 8.5, 1.0], ["tree_cherry", 26.5, 11.5, 1.1],
	["tree_walnut", 32.5, 11.0, 0.85], ["tree_apricot", 41.0, 17.5, 1.1], ["tree_cherry", 43.0, 8.0, 1.0],
	["tree_acacia", 51.5, 14.0, 0.9], ["tree_apricot", 58.5, 8.5, 0.95], ["tree_walnut", 63.5, 16.0, 0.8],
	["tree_cherry", 69.0, 9.0, 1.15], ["tree_acacia", 75.5, 16.0, 0.85],
]
## Большие деревья у бетонного блока за туалетом: вместе с первой акацией накрывают его тенью.
const SMOKE_TREES := [["tree_walnut", 6.8, 14.3, 0.95]]
## Туалет и блок из tools/build_school_toilet.gd: там трава вытоптана. Середина S, U и половина размера.
const TOILET := [Vector2(10.7, 22.0), Vector2(5.6, 2.1)]
const BLOCK := Vector2(10.8, 17.6)
## Группы кустов: S, U, сколько.
const BUSHES := [[16.0, 13.0, 3], [27.0, 7.0, 4], [35.5, 18.0, 3], [38.0, 7.0, 3], [47.0, 18.0, 3], [51.0, 7.0, 4], [57.0, 15.5, 3], [64.5, 7.0, 3], [70.0, 17.0, 3], [75.0, 7.0, 3]]
## Деревья у скамеек: модель, X, Z, размер.
const BENCH_TREES := [["tree_walnut", 466.3, 318.9, 0.75], ["tree_acacia", 456.9, 319.6, 0.8], ["tree_apricot", 439.2, 324.4, 1.05]]
## Ещё деревья вдоль беговой дорожки, по обе стороны щебёночной ветки: X, Z, размер как выше. Ставятся последними, чтобы не сдвинуть остальное.
const TRACK_TREES := [
	["tree_cherry", 454.9, 304.3, 1.1], ["tree_walnut", 460.6, 306.0, 0.75], ["tree_acacia", 467.6, 304.6, 0.85], ["tree_acacia", 455.0, 312.0, 0.75],
	["tree_apricot", 461.4, 313.2, 1.05], ["tree_cherry", 467.2, 311.3, 1.15], ["tree_acacia", 473.0, 311.6, 0.9], ["tree_cherry", 471.9, 317.0, 1.0],
	["tree_cherry", 433.3, 326.2, 1.15], ["tree_acacia", 427.0, 324.8, 0.85], ["tree_apricot", 427.4, 331.6, 1.0],
	["tree_walnut", 420.8, 328.9, 0.75], ["tree_apricot", 414.4, 327.6, 1.1], ["tree_acacia", 409.6, 332.0, 0.9],
]

var _heights: Image
var _along: Vector2
var _out: Vector2
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(OUT)
	_along = (WALL[1] - WALL[0]).normalized()
	_out = Vector2(-_along.y, _along.x)
	_noise.seed = 4
	_noise.frequency = 0.12
	_rng.seed = 21
	var root := Node3D.new()
	root.name = "SchoolGreen"
	var lawn := MeshInstance3D.new()
	lawn.mesh = _lawn()
	lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(root, root, lawn, "Газон")
	var trees := Node3D.new()
	_add(root, root, trees, "Деревья")
	for t: Array in TREES:
		_plant(root, trees, t[0], _map(t[1], t[2]), t[3], "Дерево")
	var smoke := Node3D.new()
	_add(root, root, smoke, "ДеревьяУКурилки")
	for t: Array in SMOKE_TREES:
		_plant(root, smoke, t[0], _map(t[1], t[2]), t[3], "Дерево")
	var shade := Node3D.new()
	_add(root, root, shade, "ДеревьяУСкамеек")
	for t: Array in BENCH_TREES:
		_plant(root, shade, t[0], Vector2(t[1], t[2]), t[3], "Дерево")
	var bushes := Node3D.new()
	_add(root, root, bushes, "Кусты")
	for b: Array in BUSHES:
		var turn := _rng.randf() * TAU
		for i: int in b[2]:
			var p := _map(b[0], b[1]) + Vector2.from_angle(turn + i * TAU / b[2]) * _rng.randf_range(0.7, 1.2)
			var lilac := i == 0
			_plant(root, bushes, "bush_lilac" if lilac else "bush_a", p, _rng.randf_range(0.6, 0.8) if lilac else _rng.randf_range(0.7, 1.05), "Куст")
	_grass(root)
	for t: Array in TRACK_TREES:
		_plant(root, shade, t[0], Vector2(t[1], t[2]), t[3], "Дерево")
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


func _map(s: float, u: float) -> Vector2:
	return WALL[0] + _along * s + _out * u


func _plant(root: Node, parent: Node, model: String, p: Vector2, size: float, title: String) -> void:
	var node: Node3D = (load("res://assets/models/vegetation/%s.glb" % model) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	node.position = Vector3(p.x, snappedf(_height(p.x, p.y), 0.001), p.y)
	node.rotation.y = snappedf(_rng.randf() * TAU, 0.001)
	node.scale = Vector3.ONE * snappedf(size, 0.01)
	_add(root, parent, node, title)


## Насколько густо растёт трава: 1 посреди газона, 0 за краем. К дороге и к стене сходит на нет.
func _lush(p: Vector2) -> float:
	var from := p - WALL[0]
	var s := from.dot(_along)
	var u := from.dot(_out)
	var road := 1e3
	for i in ROAD.size() - 1:
		var near := Geometry2D.get_closest_point_to_segment(p, ROAD[i], ROAD[i + 1])
		if p.distance_to(near) < absf(road):
			road = p.distance_to(near) * signf(p.x - near.x)  # за дорогой, у школы, меньше нуля
	var edge := minf(minf(s - FROM, TO - s), minf(u - 1.5, road - 2.6))
	var spot := Vector2(s, u)
	var off: Vector2 = ((spot - TOILET[0]).abs() - TOILET[1]).max(Vector2.ZERO)
	var worn := smoothstep(0.1, 0.9, off.length())
	worn *= smoothstep(2.1, 3.6, spot.distance_to(BLOCK) + _noise.get_noise_2dv(p) * 0.8)
	var round_corner := Geometry2D.get_closest_point_to_segment(spot, Vector2(12.0, 18.9), Vector2(18.4, 19.6))  # обходят туалет
	worn *= smoothstep(0.25, 0.9, spot.distance_to(round_corner) + _noise.get_noise_2dv(p) * 0.4)
	return smoothstep(0.0, 2.5, edge + _noise.get_noise_2dv(p) * 1.5) * worn


func _lawn() -> Mesh:
	var box := Rect2(_map(FROM, 0), Vector2.ZERO).expand(_map(TO, 0)).expand(_map(FROM, 28)).expand(_map(TO, 28))
	var start := box.position.floor()
	var size := Vector2i((box.size / STEP).ceil()) + Vector2i.ONE
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in size.x:
		for j in size.y:
			var corners := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)].map(func(c: Vector2) -> Vector2: return start + c * STEP)
			var alpha := corners.map(_lush)
			if alpha.max() < 0.01:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = corners[k]
				tool.set_color(Color(1, 1, 1, alpha[k]))
				tool.set_uv(p)
				tool.add_vertex(Vector3(p.x, _height(p.x, p.y) + 0.02, p.y))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/lawn.tres"))
	return _save(tool.commit(), "lawn")


func _grass(root: Node) -> void:
	var clumps := {}
	var weeds := {}
	for s in range(int(FROM), int(TO)):
		for u in range(1, 28):
			for n in 3:
				var p := _map(s + _rng.randf(), u + _rng.randf())
				var lush := _lush(p)
				var want := lush * (0.72 + _noise.get_noise_2dv(p * 1.7) * 0.9)
				if lush < 0.3 or _rng.randf() > want:
					continue
				var size := _rng.randf_range(0.6, 1.15)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.8, 1.2), size))
				_put(clumps, p, basis)
				if want > 0.85 and _rng.randf() < 0.05:
					_put(weeds, p, basis.scaled(Vector3.ONE * 0.6))
	_multi(root, clumps, "grass_clump", "Трава", 50.0)
	_multi(root, weeds, "weeds_tall", "Бурьян", 60.0)


func _put(cells: Dictionary, p: Vector2, basis: Basis) -> void:
	cells.get_or_add(Vector2i((p / CELL).floor()), []).append(Transform3D(basis, Vector3(p.x, _height(p.x, p.y), p.y)))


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
