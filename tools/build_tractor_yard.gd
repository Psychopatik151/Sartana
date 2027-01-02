extends SceneTree
## Собирает world/tractor_yard.tscn: старые тракторы во дворе за школой №8 и бетонный забор с воротами.
## Запуск из корня проекта после tools/models/build_tractor_yard.py и импорта моделей:
##     godot --script res://tools/build_tractor_yard.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут.

const SCENE := "res://world/tractor_yard.tscn"
const YARD := "res://assets/models/yard/%s.glb"
const WEEDS := "res://assets/models/vegetation/weeds_tall.glb"
const OUT := "res://world/tractor_yard/"
const PANEL := 4.0   # длина плиты в модели
const POST := 0.15   # половина столба ворот
const LEAF := 2.9    # створка вместе с зазором

## Начало двора: угол северного корпуса. Первая координата вдоль корпусов на юг, вторая на восток.
const ORIGIN := Vector2(480.8, 215.6)
const ALONG := Vector2(0.2425, 0.9701)
const ACROSS := Vector2(0.9701, -0.2425)

## Модель, место во дворе (юг, восток), поворот в градусах: 0 лицом на восток, 90 на север.
const TRACTORS := [
	["mtz80_blue", 27.0, 1.5, 4], ["mtz80_rusty", 31.2, 1.0, -3], ["mtz80_blue", 35.3, 1.8, 2],
	["mtz80_faded", 39.8, 0.9, -5], ["mtz80_blue", 44.0, 1.6, 1], ["mtz80_rusty", 48.5, 1.9, 7],
	["mtz80_faded", 53.0, 1.2, -2],
	["mtz80_rusty", 29.5, 21.0, 178], ["mtz80_blue", 33.8, 21.6, 184], ["mtz80_blue", 38.0, 20.8, 181],
	["mtz80_faded", 42.6, 21.5, 175], ["mtz80_blue", 47.0, 20.9, 183],
	["mtz80_blue", 8.5, 14.0, -62], ["mtz80_rusty", 61.0, 11.5, 38], ["mtz80_faded", 31.0, 46.0, 100],
]

## Сплошной забор со стороны школы, по месту снесённого длинного корпуса. Обычная плита вдоль улицы, дальше высокая.
## У стадиона он заменяет кованую ограду. На стыках бетонные упоры.
const STREET_WALL := [Vector2(462.3, 206.6), Vector2(450.9, 209.6)]
const SCHOOL_WALL := [Vector2(450.9, 209.6), Vector2(475.03, 300.61)]
const STADIUM_WALL := [Vector2(506.56, 298.96), Vector2(520.9, 295.2), Vector2(530.4, 333.43), Vector2(535.43, 355.53)]
## Старая постройка по фото с футбольного поля: её стена продолжает забор. Передние углы, западный и восточный.
const SHED := [Vector2(476.67, 306.8), Vector2(520.9, 295.2)]
## За постройкой: модель, метров вдоль неё и вглубь двора, размер.
const BEHIND_SHED := [["vegetation/tree_walnut", 5.0, 11.5, 1.1], ["vegetation/tree_acacia", 14.0, 11.5, 0.95], ["vegetation/tree_walnut", 23.0, 12.5, 1.2]]
## Кусты и бурьян у её стены: модель, метров вдоль, от стены, размер.
const BY_SHED := [["vegetation/bush_a", 0.9, 0.9, 0.8], ["vegetation/bush_a", 2.1, 0.8, 0.55], ["vegetation/weeds_tall", 7.5, 0.5, 0.6], ["vegetation/weeds_tall", 12.0, 0.6, 0.75],
	["vegetation/weeds_tall", 13.1, 0.5, 0.5], ["vegetation/weeds_tall", 19.0, 0.6, 0.7], ["vegetation/weeds_tall", 26.0, 0.5, 0.65], ["vegetation/bush_a", 29.0, 0.9, 0.6]]
## Большое дерево у забора со стороны школы: место и размер.
const BIG_TREE := [Vector2(452.45, 229.9), 1.35]
const CHUNK := 6  # плит в одном куске: кусок рисуется за один вызов
## Где стоял корпус: там растёт редкая трава.
const OLD_HOUSE := [Vector2(462.3, 206.6), Vector2(450.9, 209.6), Vector2(476.8, 307.3), Vector2(506.7, 299.4), Vector2(503.5, 287.3),
	Vector2(485.0, 292.2), Vector2(478.3, 266.9), Vector2(485.3, 265.1), Vector2(482.0, 252.9), Vector2(475.0, 254.7)]

var _heights := {}


func _initialize() -> void:
	var yard := Node3D.new()
	yard.name = "TractorYard"
	var tractors := _add(yard, yard, Node3D.new(), "Тракторы")
	var weeds := _add(yard, yard, Node3D.new(), "Бурьян")
	var rng := RandomNumberGenerator.new()
	rng.seed = 80
	for row: Array in TRACTORS:
		var at: Vector2 = ORIGIN + ALONG * row[1] + ACROSS * row[2]
		var yaw := atan2(ACROSS.x, ACROSS.y) + deg_to_rad(row[3])
		var node := _instance(YARD % row[0])
		node.transform = _on_ground(at, yaw)
		_add(yard, tractors, node, "Трактор")
		for i in 5:  # трава вокруг давно стоящих машин
			var side := 1.0 if i % 2 == 0 else -1.0
			var p := node.transform * Vector3(side * rng.randf_range(1.0, 1.35), 0, rng.randf_range(-1.9, 1.7))
			var weed := _instance(WEEDS)
			weed.position = Vector3(p.x, _height(Vector2(p.x, p.z)) - 0.03, p.z)
			weed.rotation.y = rng.randf_range(0, TAU)
			weed.scale = Vector3.ONE * rng.randf_range(0.35, 0.75)
			_add(yard, weeds, weed, "Бурьян")
	# Въезд с Жовтневой: от угла до угла корпусов, дорога идёт посередине
	_fence(yard, "ЗаборСевер", Vector2(462.3, 206.6), Vector2(477.7, 202.8), Vector2(469.97, 204.72), [78.0, 74.0], true)
	# От торца восточного корпуса до школьной ограды, ворота напротив дороги двора
	_fence(yard, "ЗаборЮг", Vector2(529.9, 333.55), Vector2(566.0, 324.6), Vector2(547.9, 329.1), [0.0, 28.0], false)
	DirAccess.make_dir_recursive_absolute(OUT)
	var wall := _add(yard, yard, Node3D.new(), "ЗаборУШколы")
	var body := _add(yard, wall, StaticBody3D.new(), "Стена")
	_wall(yard, wall, body, STREET_WALL, "fence_concrete", 2.5, "street")
	_wall(yard, wall, body, SCHOOL_WALL, "fence_concrete_high", 2.95, "school")
	_wall(yard, wall, body, STADIUM_WALL, "fence_concrete_high", 2.95, "stadium")
	_shed(yard)
	_grass(yard)
	var tree := _instance("res://assets/models/vegetation/tree_walnut.glb")
	tree.position = _ground(BIG_TREE[0])
	tree.rotation.y = 0.7
	tree.scale = Vector3.ONE * BIG_TREE[1]
	_add(yard, yard, tree, "БольшоеДерево")
	var scene := PackedScene.new()
	scene.pack(yard)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	yard.free()
	quit()


## Забор от a до b с воротами в точке gate. open: на сколько градусов открыты левая и правая створки внутрь двора.
func _fence(yard: Node, title: String, a: Vector2, b: Vector2, gate: Vector2, open: Array, yard_on_south: bool) -> void:
	var group := _add(yard, yard, Node3D.new(), title)
	var dir := (b - a).normalized()
	var yaw := atan2(-dir.y, dir.x)          # ось X моделей вдоль забора, на восток
	var middle := (gate - a).dot(dir)
	var half := LEAF + POST
	_run(yard, group, a, dir, 0.0, middle - half - POST, yaw)
	_run(yard, group, a, dir, middle + half + POST, a.distance_to(b), yaw)
	var level := -INF
	for i in range(-3, 4):
		level = maxf(level, _height(gate + dir * i))
	for side: float in [-1.0, 1.0]:
		var p := a + dir * (middle + side * half)
		var post := _instance(YARD % "gate_yard_post")
		post.position = Vector3(p.x, _height(p), p.y)
		post.rotation.y = yaw
		_add(yard, group, post, "СтолбВорот")
		var hinge := p - dir * side * (POST + 0.02)
		var leaf := _instance(YARD % "gate_yard_leaf")
		leaf.position = Vector3(hinge.x, level - 0.03, hinge.y)
		var swing := deg_to_rad(open[0 if side < 0 else 1]) * (-1.0 if yard_on_south else 1.0)
		leaf.rotation.y = yaw + swing if side < 0 else yaw + PI - swing
		_add(yard, group, leaf, "Створка")


## Плиты от from до to метров вдоль dir. Длина подгоняется, чтобы не было щелей.
func _run(yard: Node, group: Node, a: Vector2, dir: Vector2, from: float, to: float, yaw: float) -> void:
	var count := maxi(1, roundi((to - from) / PANEL))
	var step := (to - from) / count
	for i in count:
		var p := a + dir * (from + step * i)
		var q := p + dir * step
		var node := _instance(YARD % "fence_concrete")
		node.position = Vector3(p.x, (_height(p) + _height(q)) / 2, p.y)
		node.rotation.y = yaw
		node.scale = Vector3(step / PANEL, 1, 1)
		_add(yard, group, node, "Плита")
	for i in count + 1:
		var s := clampf(from + step * i, from + 0.55, to - 0.55)
		var p := a + dir * s
		var node := _instance(YARD % "fence_concrete_foot")
		node.position = Vector3(p.x, _height(p), p.y)
		node.rotation.y = yaw
		_add(yard, group, node, "Фундамент")


## Сплошной забор по точкам. Плиты, фундаменты и столбы сливаются в куски по CHUNK плит, столкновения это простые коробки.
func _wall(yard: Node, group: Node, body: Node, points: Array, model: String, top: float, file: String) -> void:
	var panel := _mesh(model)
	var base := _mesh("fence_concrete_foot")
	var post := _mesh("fence_concrete_post")
	var buttress := _mesh("fence_buttress")
	var coping := _mesh("fence_coping")
	var fit := Basis.from_scale(Vector3(1, top / 2.95, 1))  # детали сделаны под высокую плиту
	var lower := Vector3(0, top - 2.95, 0)
	for k in points.size() - 1:
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var dir := (b - a).normalized()
		var turn := Basis(Vector3.UP, atan2(-dir.y, dir.x))
		var count := roundi(a.distance_to(b) / PANEL)
		var step := a.distance_to(b) / count
		for first in range(0, count, CHUNK):
			var tool := SurfaceTool.new()
			var origin := _ground(a + dir * step * first)
			var put := func(mesh: Mesh, at: Vector3, basis: Basis) -> void:
				tool.append_from(mesh, 0, Transform3D(basis, at - origin))
			for i in range(first, mini(first + CHUNK, count)):
				var p := _ground(a + dir * step * i)
				var q := _ground(a + dir * step * (i + 1))
				var level := (p.y + q.y) / 2
				put.call(panel, Vector3(p.x, level, p.z), turn * Basis.from_scale(Vector3(step / PANEL, 1, 1)))
				put.call(coping, Vector3(p.x, level, p.z) + lower, turn * Basis.from_scale(Vector3(step / PANEL, 1, 1)))
				if i > 0:
					put.call(buttress, p, turn * fit)
					var stop := CollisionShape3D.new()
					stop.shape = BoxShape3D.new()
					stop.shape.size = Vector3(0.4, top + 0.5, 0.6)
					stop.position = p + turn * Vector3(0, top / 2 - 0.25, 0.35)
					stop.basis = turn
					_add(yard, body, stop, "Упор")
				if i > 0:
					put.call(base, p, turn)
				elif top > 2.6:
					put.call(post, p, turn)
				var shape := CollisionShape3D.new()
				shape.shape = BoxShape3D.new()
				shape.shape.size = Vector3(step + 0.1, top + 0.6, 0.17)
				shape.position = Vector3((p.x + q.x) / 2, level + top / 2 - 0.3, (p.z + q.z) / 2)
				shape.basis = turn
				_add(yard, body, shape, "Плита")
			if k == points.size() - 2 and first + CHUNK >= count and top > 2.6:
				put.call(post, _ground(b), turn)
			tool.set_material(panel.surface_get_material(0))
			var path := OUT + "wall_%s_%d_%d.res" % [file, k, first / CHUNK]
			var mesh := tool.commit()
			ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
			mesh.take_over_path(path)
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.position = origin
			_add(yard, group, node, "Забор")


## Постройка, деревья за ней, бурьян у стены.
func _shed(yard: Node) -> void:
	var group := _add(yard, yard, Node3D.new(), "СтараяПостройка")
	var dir: Vector2 = (SHED[1] - SHED[0]).normalized()
	var out := Vector2(-dir.y, dir.x)
	var yaw := atan2(-dir.y, dir.x)
	var level := 0.0  # по середине фасада: цоколь уходит в землю с запасом
	for i in 7:
		level += _height(SHED[0] + dir * i * 5.0) / 7
	var shed := _instance(YARD % "old_shed")
	shed.position = Vector3(SHED[0].x, level, SHED[0].y)
	shed.rotation.y = yaw
	_add(yard, group, shed, "Постройка")
	for row: Array in BEHIND_SHED + BY_SHED:
		var side := -1.0 if row in BEHIND_SHED else 1.0
		var node := _instance("res://assets/models/%s.glb" % row[0])
		node.position = _ground(SHED[0] + dir * row[1] + out * row[2] * side)
		node.rotation.y = row[1] * 2.3
		node.scale = Vector3.ONE * row[3]
		_add(yard, group, node, "ЗаСтеной" if side < 0 else "УСтены")


## Редкая трава и бурьян на месте корпуса.
func _grass(yard: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var area := PackedVector2Array(OLD_HOUSE)
	var box := Rect2(area[0], Vector2.ZERO)
	for p in area:
		box = box.expand(p)
	var inside := Geometry2D.offset_polygon(area, -0.5)[0]
	var cells := {}
	for i in 2600:
		var p := box.position + Vector2(rng.randf(), rng.randf()) * box.size
		if not Geometry2D.is_point_in_polygon(p, inside):
			continue
		var near := (p - SCHOOL_WALL[0]).dot(Vector2(0.9666, -0.2563))  # у забора гуще, к тракторам редеет
		if rng.randf() > lerpf(0.85, 0.2, clampf(near / 10.0, 0.0, 1.0)):
			continue
		var tall := rng.randf() < 0.07
		var size := rng.randf_range(0.4, 0.75) if tall else rng.randf_range(0.6, 1.15)
		var key := ["weeds_tall" if tall else "grass_clump", floori(p.y / 36.0)]
		cells.get_or_add(key, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), _ground(p)))
	var group := _add(yard, yard, Node3D.new(), "ТраваНаМестеКорпуса")
	for key: Array in cells:
		var list: Array = cells[key]
		var middle: Vector3 = list.reduce(func(sum: Vector3, t: Transform3D) -> Vector3: return sum + t.origin, Vector3.ZERO) / list.size()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = load("res://world/street/mesh_%s.res" % key[0])
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, Transform3D(list[i].basis, list[i].origin - middle))
		var path := OUT + "%s_%d.res" % key
		ResourceSaver.save(multi, path, ResourceSaver.FLAG_COMPRESS)
		multi.take_over_path(path)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.position = middle
		node.visibility_range_end = 50.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(yard, group, node, "Трава")


func _mesh(model: String) -> Mesh:
	var source := _instance(YARD % model)
	var node: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := node.mesh
	source.free()
	return mesh


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _height(p), p.y)


## Ставит модель на землю всеми колёсами: наклоняет её по склону.
func _on_ground(at: Vector2, yaw: float) -> Transform3D:
	var ahead := Vector2(sin(yaw), cos(yaw))
	var left := Vector2(cos(yaw), -sin(yaw))
	var front := _height(at + ahead * 1.42)
	var back := _height(at - ahead * 0.95)
	var l := _height(at + left * 0.7)
	var r := _height(at - left * 0.7)
	var z := Vector3(ahead.x * 2.37, front - back, ahead.y * 2.37).normalized()
	var x := Vector3(left.x * 1.4, l - r, left.y * 1.4)
	var y := z.cross(x).normalized()
	return Transform3D(Basis(y.cross(z), y, z), Vector3(at.x, lerpf(back, front, 0.4) - 0.02, at.y))


func _height(p: Vector2) -> float:
	var base := Vector2i(p.floor())
	var f := p - p.floor()
	var top := lerpf(_pixel(base), _pixel(base + Vector2i(1, 0)), f.x)
	return lerpf(top, lerpf(_pixel(base + Vector2i(0, 1)), _pixel(base + Vector2i(1, 1)), f.x), f.y)


func _pixel(p: Vector2i) -> float:
	var cell := Vector2i(floori(p.x / 512.0), floori(p.y / 512.0))
	if not _heights.has(cell):
		var region: Terrain3DRegion = load("res://world/terrain/terrain3d%s%s.res" % [_part(cell.x), _part(cell.y)])
		_heights[cell] = region.height_map
	return _heights[cell].get_pixelv(p - cell * 512).r


func _part(i: int) -> String:
	return "-%02d" % -i if i < 0 else "_%02d" % i


func _instance(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)


func _add(owner: Node, parent: Node, node: Node, title: String) -> Node:
	node.name = title
	parent.add_child(node, true)
	node.owner = owner
	return node
