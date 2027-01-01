extends SceneTree
## Собирает world/tractor_yard.tscn: старые тракторы во дворе за школой №8 и бетонный забор с воротами.
## Запуск из корня проекта после tools/models/build_tractor_yard.py и импорта моделей:
##     godot --headless --script res://tools/build_tractor_yard.gd
## Внимание: перезаписывает сцену, ручные правки в ней пропадут.

const SCENE := "res://world/tractor_yard.tscn"
const YARD := "res://assets/models/yard/%s.glb"
const WEEDS := "res://assets/models/vegetation/weeds_tall.glb"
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
