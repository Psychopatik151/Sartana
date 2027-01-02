extends SceneTree
## Собирает world/memorial.tscn: братская могила гражданской войны на развилке Куркчі и Еллінської и улица вокруг неё.
## Что где стоит, берёт из tools/memorial_layout.json (его пишет tools/build_memorial_layout.py), высоту с рельефа.
## После правки рельефа достаточно запустить заново: godot --script res://tools/build_memorial.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф и старую улицу не меняет.

const Pile := preload("res://tools/mesh_pile.gd")
const LAYOUT := "res://tools/memorial_layout.json"
const SCENE := "res://world/memorial.tscn"
const OUT := "res://world/memorial/"
const TERRAIN := "res://world/terrain/terrain3d%s%s.res"
const REGION := 512
const FLOWER := preload("res://assets/materials/flowers_memorial.tres")
## Цветы: цвет, высота, радиус кустика, сколько венчиков, радиус венчика, сердцевина.
const FLOWERS := {
	"petunia_white": [Color(0.86, 0.85, 0.82), 0.22, 0.2, 10, 0.05, Color(0.75, 0.72, 0.35)],
	"petunia_pink": [Color(0.8, 0.16, 0.42), 0.23, 0.21, 10, 0.052, Color(0.9, 0.75, 0.8)],
	"petunia_violet": [Color(0.32, 0.1, 0.52), 0.22, 0.21, 10, 0.052, Color(0.16, 0.05, 0.28)],
	"marigold": [Color(0.9, 0.34, 0.03), 0.25, 0.19, 9, 0.048, Color(0.62, 0.16, 0.02)],
	"marigold_yellow": [Color(0.92, 0.66, 0.06), 0.27, 0.21, 9, 0.052, Color(0.85, 0.42, 0.03)],
	"salvia": [Color(0.74, 0.03, 0.04), 0.36, 0.17, 9, 0.0, Color.WHITE],
	"rose": [Color(0.66, 0.03, 0.08), 0.68, 0.34, 12, 0.07, Color(0.42, 0.01, 0.04)],
}
const CELL := 48.0  # м, ячейка MultiMesh

const KERB := preload("res://assets/materials/kerb_white.tres")
const WIRE := preload("res://assets/materials/metal_dark.tres")
const BULB := preload("res://assets/materials/facade_lamp.tres")

## Покрытия: материал, подъём над землёй, есть ли опора, глубина боковины.
const SURFACES := {
	"asphalt": ["asphalt_dark", 0.04, true, 0.3],
	"patches": ["asphalt_patch", 0.047, false, 0.0],
	"gravel": ["gravel", 0.034, true, 0.0],
	"walk": ["asphalt_walk", 0.06, true, 0.25],
	"dirt": ["dirt_verge", 0.025, false, 0.0],
	"bed": ["soil", 0.11, true, 0.0],
	"slab": ["concrete_old_grey", 0.17, true, 0.3],
	"tile": ["paving_grey", 0.16, true, 0.3],
}

var _heights := {}
var _layout: Dictionary
var _pile := Pile.new()
var _root := Node3D.new()
var _body := StaticBody3D.new()


func _initialize() -> void:
	_layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	DirAccess.make_dir_recursive_absolute(OUT)
	_root.name = "Memorial"
	_root.set_script(load("res://scripts/facade_lights.gd"))
	for title: String in SURFACES:
		_surface(title)
	_add(_root, _body, "Опоры")
	_kerbs()
	_monument()
	_houses()
	_fences()
	_poles()
	_green()
	_car()
	var scene := PackedScene.new()
	scene.pack(_root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_root.free()
	quit()


# --- земля ---

func _surface(title: String) -> void:
	var rule: Array = SURFACES[title]
	var source: Dictionary = _layout.surfaces[title]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(load("res://assets/materials/%s.tres" % rule[0]))
	var points: Array = source.tri
	for i in range(0, points.size(), 6):
		var p: Array[Vector2] = []
		for k in 3:
			p.append(Vector2(points[i + k * 2], points[i + k * 2 + 1]))
		if (p[1] - p[0]).cross(p[2] - p[0]) < 0.0:
			p = [p[0], p[2], p[1]]
		for q in p:
			_vertex(tool, q, rule[1], source.rim if title == "dirt" else [], false)
	if rule[3] > 0.0:
		for ring: Array in source.rim:
			for i in ring.size() - 1:
				var a := Vector2(ring[i][0], ring[i][1])
				var b := Vector2(ring[i + 1][0], ring[i + 1][1])
				for step: Array in [[a, 0], [b, 0], [b, 1], [a, 0], [b, 1], [a, 1], [b, 0], [a, 0], [b, 1], [b, 1], [a, 0], [a, 1]]:
					_vertex(tool, step[0], rule[1] - step[1] * rule[3], [], true)
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	var mesh := tool.commit()
	var node := MeshInstance3D.new()
	node.mesh = _save(mesh, title)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_root, node, {"asphalt": "Асфальт", "patches": "Заплаты", "gravel": "Щебень", "walk": "Тротуар", "dirt": "Обочина", "bed": "Клумба", "slab": "Плиты", "tile": "Плитка"}[title])
	if rule[2]:
		var body := StaticBody3D.new()
		_add(node, body, "Опора")
		var shape := CollisionShape3D.new()
		var hull := mesh.create_trimesh_shape()
		hull.backface_collision = true
		shape.shape = _save(hull, title + "_shape")
		_add(body, shape, "Форма")


func _vertex(tool: SurfaceTool, q: Vector2, lift: float, rim: Array, side: bool) -> void:
	tool.set_smooth_group(-1 if side else 0)
	if rim:  # шейдер обочины сам рвёт край, ему нужно расстояние до края
		var near := 1e3
		for ring: Array in rim:
			for i in ring.size() - 1:
				var a := Vector2(ring[i][0], ring[i][1])
				near = minf(near, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, Vector2(ring[i + 1][0], ring[i + 1][1]))))
		tool.set_color(Color(clampf(near / 4.0 + 0.1, 0.0, 1.0), 0.5, 0.0))
		tool.set_uv2(Vector2(1.8, 20.0))
	else:
		tool.set_uv2(q)
	tool.set_uv(q)
	tool.add_vertex(_at(q, lift))


## Белёный бордюр из камней по метру, между ними щели, камни чуть гуляют.
func _kerbs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for path: Array in _layout.kerbs:
		for i in path.size() - 1:
			var a := Vector2(path[i][0], path[i][1])
			var b := Vector2(path[i + 1][0], path[i + 1][1])
			var count := maxi(1, roundi(a.distance_to(b)))
			for k in count:
				var p := _at(a.lerp(b, k / float(count)), rng.randf_range(0.14, 0.165))
				var q := _at(a.lerp(b, (k + 1) / float(count)), rng.randf_range(0.14, 0.165))
				var along := (q - p).normalized()
				var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP).normalized())
				_pile.box(KERB, Transform3D(turn, (p + q) * 0.5), Vector3(0, -0.13, 0), Vector3(p.distance_to(q) - 0.02, 0.26, 0.16), Color.WHITE, [Vector3.DOWN])
	_mesh("Бордюр", "kerb", true)


# --- памятник ---

func _monument() -> void:
	var centre := Vector2(_layout.centre[0], _layout.centre[1])
	var turn := Basis(Vector3.UP, PI / 2 + _layout.face)
	var low := 1e9
	for side: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		low = minf(low, _ground(centre + side * 1.3))
	var node := _instance("res://assets/models/memorial/memorial.glb")
	node.transform = Transform3D(turn, Vector3(centre.x, low + 0.17, centre.y))
	_add(_root, node, "Памятник")
	for part: Array in [[Vector3(2.54, 0.5, 2.54), -0.05], [Vector3(2.16, 1.6, 2.16), 0.95], [Vector3(1.5, 1.0, 1.4), 2.2], [Vector3(1.2, 3.4, 0.9), 4.3]]:
		var box := BoxShape3D.new()
		box.size = part[0]
		_solid(box, node.transform.translated_local(Vector3(0, part[1], 0)))


# --- дома ---

func _houses() -> void:
	var group := Node3D.new()
	_add(_root, group, "Дома")
	for row: Array in _layout.near:
		var title := "m_" + RegEx.create_from_string("[^a-z0-9_]").sub(String(row[0]).to_lower(), "_", true)
		var node := _instance("res://assets/models/houses/%s.glb" % title)
		node.position = Vector3(row[1], _floor(row[4]), row[2])
		node.rotation.y = row[3]
		_add(group, node, title)
	# дальние дома сливаются в одну сетку по материалам
	var source := _instance("res://assets/models/memorial/houses_far.glb")
	var piles := {}
	for row: Array in _layout.far:
		var title := "f_" + RegEx.create_from_string("[^a-z0-9_]").sub(String(row[0]).to_lower(), "_", true)
		var house: MeshInstance3D = source.find_child(title, true, false)
		for i in house.mesh.get_surface_count():
			var material := house.mesh.surface_get_material(i)
			if not piles.has(material):
				piles[material] = SurfaceTool.new()
			(piles[material] as SurfaceTool).append_from(house.mesh, i, Transform3D(Basis.IDENTITY, Vector3(row[1], _floor(row[3]), row[2])))
	source.free()
	var mesh: ArrayMesh = null
	for material: Material in piles:
		var tool: SurfaceTool = piles[material]
		tool.set_material(material)
		mesh = tool.commit(mesh)
	var far := MeshInstance3D.new()
	far.mesh = _save(mesh, "houses_far")
	_add(_root, far, "ДомаДальше")


## Пол дома по среднему уровню земли под стенами, но не ниже самого высокого угла минус цоколь.
func _floor(corners: Array) -> float:
	var sum := 0.0
	var top := -1e9
	for c: Array in corners:
		var y := _ground(Vector2(c[0], c[1]))
		sum += y
		top = maxf(top, y)
	return maxf(sum / corners.size(), top - 0.3)


# --- заборы ---

func _fences() -> void:
	var group := Node3D.new()
	_add(_root, group, "Ворота")
	var rows := {}
	for item: Array in _layout.fences:
		var model: String = item[0]
		var gate: Variant = item[3]
		var gone := 0.0
		for i in item[1].size() - 1:
			var a := Vector2(item[1][i][0], item[1][i][1])
			var b := Vector2(item[1][i + 1][0], item[1][i + 1][1])
			var length := a.distance_to(b)
			var parts := [[0.0, length]]
			if gate and gate[0] < gone + length and gate[0] + 4.5 > gone:
				parts = [[0.0, gate[0] - gone], [gate[0] + 4.5 - gone, length]]
			for part: Array in parts:
				if part[1] - part[0] > 0.3:
					_run(rows, model, a.lerp(b, part[0] / length), a.lerp(b, part[1] / length), item[2])
			gone += length
		if gate:
			var p := Vector2(gate[2], gate[3])
			var q := Vector2(gate[4], gate[5])
			var way := (q - p).normalized()
			var level := maxf(_ground(p), _ground(q))
			for leaf: Array in [["gate", 0.0], ["wicket", 3.5]]:
				var node := _instance("res://assets/models/props/%s_%s.glb" % [leaf[0], gate[1]])
				var spot: Vector2 = p + way * leaf[1]
				node.position = Vector3(spot.x, level, spot.y)
				node.rotation.y = -way.angle()
				_add(group, node, leaf[0])
	for model: String in rows:
		_multi(rows[model], "res://assets/models/props/%s.glb" % model, model, 0.0, null, true)


## Секции по два метра, скошенные по уклону, и опора под ними.
func _run(rows: Dictionary, model: String, a: Vector2, b: Vector2, tall: float) -> void:
	var count := maxi(1, roundi(a.distance_to(b) / 2.0))
	var list: Array = rows.get_or_add(model, [])
	for i in count:
		var p := _at(a.lerp(b, i / float(count)))
		var q := _at(a.lerp(b, (i + 1) / float(count)))
		var basis := Basis(Vector3.UP, -(b - a).angle()) * Basis.from_scale(Vector3(a.distance_to(b) / count / 2.0, 1, 1))
		basis.x.y += (q.y - p.y) / 2.0
		list.append(Transform3D(basis, p))
		var box := BoxShape3D.new()
		box.size = Vector3(p.distance_to(q), tall + 0.6, 0.16)
		_solid(box, Transform3D(Basis(Vector3.UP, -(b - a).angle()), (p + q) * 0.5 + Vector3.UP * (tall * 0.5 - 0.3)))


# --- столбы и свет ---

func _poles() -> void:
	var group := Node3D.new()
	_add(_root, group, "Столбы")
	var lamps := Node3D.new()
	_add(_root, lamps, "Лампы")
	var facing := {}
	for item: Array in _layout.poles:
		var spot := Vector2(item[1], item[2])
		var node := _instance("res://assets/models/props/%s.glb" % item[0])
		node.transform = Transform3D(Basis(Vector3.UP, item[3]), _at(spot))
		_add(group, node, item[0])
		facing[spot] = node.transform
		if item[0] == "pole_lamp":
			_pile.box(BULB, node.transform, Vector3(0, 7.53, 1.77), Vector3(0.18, 0.05, 0.43))
			var light := OmniLight3D.new()
			light.position = node.transform * Vector3(0, 6.9, 1.8)
			light.light_color = Color(1.0, 0.73, 0.4)
			light.light_energy = 5.0
			light.omni_range = 17.0
			light.omni_attenuation = 0.9
			light.distance_fade_enabled = true
			light.distance_fade_begin = 75.0
			light.distance_fade_length = 30.0
			_add(lamps, light, "Фонарь")
	_mesh("Сияние", "lamps", false)
	for path: Array in _layout.wires:
		for i in path.size() - 1:
			var ends: Array[Vector3] = []
			for p: Array in [path[i], path[i + 1]]:
				ends.append(_at(Vector2(p[0], p[1]), 8.16))
			var way := (ends[1] - ends[0]).normalized().cross(Vector3.UP)
			for side: float in [-0.75, -0.3, 0.3, 0.75]:
				var points := []
				for k in 7:
					var t := k / 6.0
					points.append(ends[0].lerp(ends[1], t) + way * side + Vector3.DOWN * 2.6 * t * (1.0 - t))
				_pile.tube(WIRE, Transform3D.IDENTITY, points, 0.012, 3)
	_mesh("wires", "wires", false)


# --- зелень ---

func _green() -> void:
	var list: Array[Transform3D] = []
	for p: Array in _layout.yucca:
		list.append(Transform3D(Basis(Vector3.UP, p[2]).scaled(Vector3.ONE * p[3]), _at(Vector2(p[0], p[1]), 0.1)))
	_multi(list, "res://assets/models/memorial/yucca.glb", "Юкка", 140.0, null, true)
	list = []
	for p: Array in _layout.hedge:
		list.append(Transform3D(Basis(Vector3.UP, p[2]).scaled(Vector3(p[3], p[3] * 1.18, p[3])), _at(Vector2(p[0], p[1]), 0.05)))
	_multi(list, "res://assets/models/vegetation/bush_a.glb", "Изгородь", 0.0, load("res://assets/materials/leaves_hedge.tres"), true)
	var hedge: Array = _layout.hedge
	for i in range(0, hedge.size() - 6, 6):
		var a := _at(Vector2(hedge[i][0], hedge[i][1]))
		var b := _at(Vector2(hedge[i + 6][0], hedge[i + 6][1]))
		var box := BoxShape3D.new()
		box.size = Vector3(a.distance_to(b), 2.0, 0.9)
		_solid(box, Transform3D(Basis(Vector3.UP, -Vector2(b.x - a.x, b.z - a.z).angle()), (a + b) * 0.5 + Vector3.UP * 0.8))
	for kind: String in _layout.flowers:
		list = []
		for p: Array in _layout.flowers[kind]:
			list.append(Transform3D(Basis(Vector3.UP, p[2]).scaled(Vector3.ONE * p[3]), _at(Vector2(p[0], p[1]), 0.1)))
		_flower(kind)
		_multi(list, OUT + "mesh_%s.res" % kind, kind, 110.0, null, false)
	for kind: Array in [["grass", "Трава", null], ["dry", "СухаяТрава", load("res://assets/materials/grass_dry.tres")]]:
		list = []
		for p: Array in _layout[kind[0]]:
			list.append(Transform3D(Basis(Vector3.UP, p[0] * 7.0).scaled(Vector3(p[2], p[2] * 0.85, p[2])), _at(Vector2(p[0], p[1]), 0.0)))
		_multi(list, "res://world/street/mesh_grass_clump.res", kind[1], 60.0, kind[2], false)
	var group := Node3D.new()
	_add(_root, group, "Деревья")
	for i in _layout.trees.size():
		var t: Array = _layout.trees[i]
		var node := _instance("res://assets/models/vegetation/%s.glb" % t[0])
		node.transform = Transform3D(Basis(Vector3.UP, i * 1.9).scaled(Vector3.ONE * t[3]), _at(Vector2(t[1], t[2])))
		_add(group, node, t[0])


## Кустик цветов: розетка листьев и венчики из нескольких граней, цвет в вершинах.
func _flower(kind: String) -> void:
	var rule: Array = FLOWERS[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var tall: float = rule[1]
	var wide: float = rule[2]
	for i in 11:
		var a := i * 2.4 + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * wide * 0.42
		var level := tall * (0.25 + 0.5 * (i % 3) / 2.0)
		var tone := Color(0.13, 0.27, 0.07).lerp(Color(0.25, 0.42, 0.13), rng.randf())
		var root := out * wide * 0.12
		var middle := out * wide * 0.62 + Vector3.UP * level
		var tip := out * wide * rng.randf_range(0.95, 1.15) + Vector3.UP * level * 0.75
		var up := (Vector3.UP + out * 0.4).normalized()
		_pile.quad(FLOWER, root, middle - side, tip, middle + side, up, tone)
	for i: int in rule[3]:
		var far := sqrt((i + 0.5) / rule[3]) * wide * 0.9
		var a := i * 2.4 + 0.6
		var spot := Vector3(cos(a) * far, tall * (1.0 - 0.45 * pow(far / wide, 2.0)) * rng.randf_range(0.9, 1.08), sin(a) * far)
		var tone: Color = (rule[0] as Color).lerp(Color.WHITE, rng.randf_range(0.0, 0.14)).darkened(rng.randf_range(0.0, 0.12))
		if kind == "salvia":  # свеча из мелких цветков
			_spike(spot * Vector3(1, 0.55, 1), tall * rng.randf_range(0.5, 0.65), 0.035, tone)
			continue
		var tilt := (Vector3.UP + Vector3(cos(a), 0, sin(a)) * far / wide * 0.9).normalized()
		_corolla(spot, tilt, rule[4], tone, rule[5], rng.randf() * TAU)
	_save(_pile.commit(), "mesh_" + kind)


func _spike(foot: Vector3, height: float, radius: float, tone: Color) -> void:
	for k in 4:
		var n := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
		var a: Vector3 = n[k] * radius
		var b: Vector3 = n[(k + 1) % 4] * radius
		var normal: Vector3 = (n[k] + n[(k + 1) % 4] + Vector3.UP * 0.5).normalized()
		_pile.tri(FLOWER, [foot + a, foot + b, foot + Vector3.UP * height], [normal, normal, normal], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], tone.darkened(0.12 * (k % 2)))


## Венчик: приподнятый край и сердцевина другого цвета.
func _corolla(at: Vector3, axis: Vector3, radius: float, tone: Color, heart: Color, turn: float) -> void:
	var x := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.BACK).normalized()
	var z := axis.cross(x)
	var ring: Array[Vector3] = []
	for k in 5:
		var a := turn + k * TAU / 5
		ring.append(at + (x * cos(a) + z * sin(a)) * radius)
	var base := at - axis * radius * 0.3
	for k in 5:
		_pile.tri(FLOWER, [base, ring[k], ring[(k + 1) % 5]], [axis, axis, axis], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], tone.darkened(0.09 * (k % 2)))
	var top := at + axis * radius * 0.03
	_pile.tri(FLOWER, [top + x * radius * 0.34, top + (z - x * 0.5) * radius * 0.34, top - (z + x * 0.5) * radius * 0.34], [axis, axis, axis], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], heart)


## Одинаковые предметы ячейками, чтобы невидимые не рисовались.
func _multi(list: Array, source: String, title: String, sight: float, material: Material, shadow: bool) -> void:
	var mesh: Mesh
	var inner := Transform3D.IDENTITY
	if source.ends_with(".glb"):
		var scene := _instance(source)
		var from: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		mesh = _save(from.mesh.duplicate(), "mesh_" + source.get_file().get_basename())
		inner = from.transform
		scene.free()
	else:
		mesh = load(source)
	var cells := {}
	for t: Transform3D in list:
		cells.get_or_add(Vector2i(floori(t.origin.x / CELL), floori(t.origin.z / CELL)), []).append(t)
	for key: Vector2i in cells:
		var part: Array = cells[key]
		var middle := Vector3((key.x + 0.5) * CELL, part[0].origin.y, (key.y + 0.5) * CELL)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = part.size()
		for i in part.size():
			multi.set_instance_transform(i, Transform3D(part[i].basis, part[i].origin - middle) * inner)
		var node := MultiMeshInstance3D.new()
		node.multimesh = _save(multi, "%s_%d_%d" % [{"Юкка": "yucca", "Изгородь": "hedge", "Розы": "roses", "Трава": "grass", "СухаяТрава": "dry"}.get(title, title), key.x, key.y])
		node.material_override = material
		node.position = middle
		node.visibility_range_end = sight
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(_root, node, title)


func _car() -> void:
	var node := _instance("res://scenes/car_parked.tscn")
	var turn := Basis(Vector3.UP, _layout.car[2])
	var spot := Vector2(_layout.car[0], _layout.car[1])
	var ahead := Vector2(turn.z.x, turn.z.z) * 1.2
	var side := Vector2(turn.x.x, turn.x.z) * 0.7
	var z := (_at(spot + ahead) - _at(spot - ahead)).normalized()
	var x := (_at(spot + side) - _at(spot - side)).normalized()
	node.transform = Transform3D(Basis(x, z.cross(x).normalized(), z).orthonormalized(), _at(spot, 0.045))
	node.set("paint", Color("4a6484"))
	_add(_root, node, "СиняяМашина")


# --- общее ---

func _mesh(title: String, file: String, shadow: bool, parent: Node = _root) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _save(_pile.commit(), file)
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(parent, node, title)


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


func _instance(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, _ground(p) + lift, p.y)


func _ground(p: Vector2) -> float:
	var i := floori(p.x)
	var j := floori(p.y)
	var near := lerpf(_pixel(i, j), _pixel(i + 1, j), p.x - i)
	var far := lerpf(_pixel(i, j + 1), _pixel(i + 1, j + 1), p.x - i)
	return lerpf(near, far, p.y - j)


func _pixel(x: int, z: int) -> float:
	var key := Vector2i(floori(x / float(REGION)), floori(z / float(REGION)))
	if not _heights.has(key):
		_heights[key] = (load(TERRAIN % [_part(key.x), _part(key.y)]) as Terrain3DRegion).height_map
	return (_heights[key] as Image).get_pixel(x - key.x * REGION, z - key.y * REGION).r


func _part(i: int) -> String:
	return "-%02d" % -i if i < 0 else "_%02d" % i


func _add(parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = _root
