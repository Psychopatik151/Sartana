extends SceneTree
## Собирает world/football_pitch.tscn: футбольная площадка с искусственным газоном у беговой дорожки школы №8.
## Вокруг асфальтовая дорожка с бордюром, за воротами два больших дерева и трава.
## Запуск из корня проекта после tools/models/build_football_pitch.py и импорта моделей:
##     godot --script res://tools/build_football_pitch.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Ещё убирает траву улицы (world/street), которая торчит сквозь дорожку, поэтому запускать и после tools/build_street.gd.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф не меняет.

const SCENE := "res://world/football_pitch.tscn"
const FOLDER := "res://world/football_pitch/"
const MODEL := "res://assets/models/pitch/%s.glb"

## Место по контуру поля из OpenStreetMap. X площадки идёт поперёк поля, Z вдоль.
const CENTER := Vector2(512.7, 335.15)
const YAW := 0.2106
const FENCE := Vector2(11.25, 21.25)  # половины сторон забора, кратны половине секции
const BAY := 2.5
const GOAL_LINE := 20.0
const WICKETS := [2, 14]  # секции с калитками на стороне беговой дорожки, считая от южного угла
const LIFT := 0.04  # газон над землёй
const KERB := 0.14

## Дорожка вокруг забора, как у стен школы: ширина, высота асфальта и бордюрный камень.
const WALK := 2.0
const WALK_EAST := 1.45  # с востока мешают тополя
const WALK_LIFT := 0.07
const STONE := Vector2(0.12, 0.125)  # ширина и высота над землёй
const STONE_LENGTH := 0.95
const ASPHALT := "res://assets/materials/asphalt_walk.tres"
const STONES := "res://assets/materials/kerb_grey.tres"

## Деревья на траве за северными воротами: модель, место на площадке (X, Z), размер.
const TREES := [["tree_walnut", Vector2(-5.9, -28.6), 1.1], ["tree_acacia", Vector2(5.0, -30.3), 1.15]]
const LAWN := Rect2(-1.0, -29.6, 12.5, 6.2)  # середина и полуоси травы

var _heights := {}
var _site: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_site = Node3D.new()
	_site.name = "FootballPitch"
	_site.position = Vector3(CENTER.x, snappedf(_height(CENTER), 0.001), CENTER.y)
	_site.rotation.y = YAW

	var turf := MeshInstance3D.new()
	turf.mesh = _save(_turf(), "turf")
	turf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_site, turf, "Газон")
	var body := _add(turf, StaticBody3D.new(), "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(turf.mesh.create_trimesh_shape(), "turf_shape")
	_add(body, shape, "Форма")
	var kerb := MeshInstance3D.new()
	kerb.mesh = _save(_kerb(), "kerb")
	_add(_site, kerb, "Бордюр")

	for side: int in [-1, 1]:
		_put(_site, "goal_mini", Vector2(0, side * GOAL_LINE), PI if side > 0 else 0.0, "Ворота", LIFT)
	var fence := _add(_site, Node3D.new(), "Забор")
	var w := FENCE.x
	var l := FENCE.y
	_run(fence, Vector2(-w, -l), Vector2(w, -l), "fence_panel_high", [])
	_run(fence, Vector2(w, -l), Vector2(w, l), "fence_panel", [])
	_run(fence, Vector2(w, l), Vector2(-w, l), "fence_panel_high", [])
	_run(fence, Vector2(-w, l), Vector2(-w, -l), "fence_panel", WICKETS)
	var lamps := _add(_site, Node3D.new(), "Фонари")
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			_put(lamps, "lamp_mast", Vector2(x * (w + (WALK_EAST if x > 0 else WALK) + 0.35), z * 11.25), -x * PI / 2, "Фонарь")

	_walkway()
	_green()
	_clear_street_grass()

	var scene := PackedScene.new()
	scene.pack(_site)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_site.free()
	quit()


## Сторона забора от a до b: угловой столб, секции, калитки.
func _run(fence: Node, a: Vector2, b: Vector2, model: String, wickets: Array) -> void:
	var dir := (b - a).normalized()
	var yaw := atan2(-dir.y, dir.x)
	_put(fence, "fence_corner", a, yaw, "Угол")
	for i in roundi(a.distance_to(b) / BAY):
		var p := a + dir * BAY * i
		var level := (_local_height(p) + _local_height(p + dir * BAY)) / 2 - _local_height(p)
		if i in wickets:
			_put(fence, "fence_wicket", p, yaw, "Калитка", level)
			_put(fence, "wicket_leaf", p + dir * 0.04, yaw + deg_to_rad(172), "Створка", level)  # прижата к забору, дорожка свободна
		else:
			_put(fence, model, p, yaw, "Секция", level)


func _turf() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs := _steps(FENCE.x)
	var zs := _steps(FENCE.y)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var p := Vector2(xs[i + c.x], zs[j + c.y])
				tool.set_uv(p)
				tool.add_vertex(_on_ground(p, LIFT))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/turf.tres"))
	return tool.commit()


## Бетонный бордюр под забором: верх и две боковины.
func _kerb() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var r := KERB / 2
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for side in 4:
		var s0: Vector2 = corners[side]
		var s1: Vector2 = corners[(side + 1) % 4]
		var count := roundi((FENCE * s0).distance_to(FENCE * s1) / BAY) * 2
		for i in count:
			var at := func(k: int, out: float) -> Vector2:
				return (s0 * (FENCE + Vector2(out, out))).lerp(s1 * (FENCE + Vector2(out, out)), float(k) / count)
			# Профиль от газона наружу: боковина, верх, боковина
			var profile := [[-r, LIFT - 0.05], [-r, LIFT + 0.05], [r, LIFT + 0.05], [r, -0.25]]
			for e in 3:
				var o: Array = profile[e]
				var q: Array = profile[e + 1]
				var quad := [
					_on_ground(at.call(i, o[0]), o[1]), _on_ground(at.call(i, q[0]), q[1]),
					_on_ground(at.call(i + 1, q[0]), q[1]), _on_ground(at.call(i + 1, o[0]), o[1])]
				var long := (quad[3] as Vector3).distance_to(quad[0])
				var wide := (quad[1] as Vector3).distance_to(quad[0])
				var uv := [Vector2(0, i * long), Vector2(wide, i * long), Vector2(wide, (i + 1) * long), Vector2(0, (i + 1) * long)]
				for k: int in [0, 1, 2, 0, 2, 3]:
					tool.set_uv(uv[k])
					tool.add_vertex(quad[k])
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/concrete.tres"))
	return tool.commit()


func _walkway() -> void:
	var walk := MeshInstance3D.new()
	walk.mesh = _save(_walk_mesh(), "walk")
	walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_site, walk, "Дорожка")
	var body := _add(walk, StaticBody3D.new(), "Опора")
	var shape := CollisionShape3D.new()
	shape.shape = _save(walk.mesh.create_trimesh_shape(), "walk_shape")
	_add(body, shape, "Форма")
	var stones := MeshInstance3D.new()
	stones.mesh = _save(_stones(), "walk_kerb")
	stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(_site, stones, "БордюрДорожки")


## Асфальт кольцом от забора наружу. Снаружи край опущен в землю.
func _walk_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := FENCE + Vector2.ONE * KERB * 0.4
	var outer := FENCE + Vector2.ONE * WALK
	var xs := _ring_steps(inner.x, outer.x, FENCE.x + WALK_EAST)
	var zs := _ring_steps(inner.y, outer.y, outer.y)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			if absf(xs[i] + xs[i + 1]) / 2 < inner.x and absf(zs[j] + zs[j + 1]) / 2 < inner.y:
				continue
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var p := Vector2(xs[i + c.x], zs[j + c.y])
				var edge := p.x < -outer.x - 0.01 or p.x > FENCE.x + WALK_EAST + 0.01 or absf(p.y) > outer.y + 0.01
				var on_map := CENTER + p.rotated(-YAW)
				tool.set_uv(on_map)
				tool.set_uv2(on_map)
				tool.add_vertex(_on_ground(p, -0.1 if edge else WALK_LIFT))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load(ASPHALT))
	return tool.commit()


func _ring_steps(inner: float, before: float, after: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([-before - 0.06, -before, -(inner + before) / 2, -inner])
	var count := ceili(inner * 2)
	for i in range(1, count):
		out.append(lerpf(-inner, inner, float(i) / count))
	out.append_array([inner, (inner + after) / 2, after, after + 0.06])
	return out


## Бордюрные камни по наружному краю, против калиток разрыв для прохода.
func _stones() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := STONE.x / 2
	var line := FENCE + Vector2.ONE * (WALK + half)
	var east := FENCE.x + WALK_EAST + half
	var corners := [Vector2(-line.x, -line.y), Vector2(east, -line.y), Vector2(east, line.y), Vector2(-line.x, line.y)]
	for side in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		var dir := (b - a).normalized()
		var out := Vector2(dir.y, -dir.x)
		var parts := [[-half, a.distance_to(b) - half]]  # встык на углах
		if side == 3:
			for k: int in WICKETS:
				var gap := line.y - FENCE.y + BAY * k + 0.65  # середина проёма
				var last: Array = parts.pop_back()
				parts.append([last[0], gap - 0.9])
				parts.append([gap + 0.9, last[1]])
		for part: Array in parts:
			var count := maxi(1, roundi((part[1] - part[0]) / STONE_LENGTH))
			var size: float = (part[1] - part[0]) / count
			for i in count:
				var s: float = part[0] + size * i + 0.01
				var e := s + size - 0.02
				var slip := rng.randf_range(-0.012, 0.012)
				var rise := rng.randf_range(-0.015, 0.008)
				var ends := []
				for q: float in [s, e]:
					var lean := rng.randf_range(-0.006, 0.006)
					var ring := []
					for o: Array in [[-half, -0.15], [-half + 0.01, STONE.y + rise + lean], [half - 0.01, STONE.y + rise + lean], [half, -0.15]]:
						ring.append(_on_ground(a + dir * q + out * (o[0] + slip), o[1]))
					ends.append(ring)
				var v := rng.randf_range(0, 4)
				var wide := [0.0, 0.25, 0.25 + STONE.x, 0.5 + STONE.x]
				for k in 3:
					_quad(tool, [ends[0][k], ends[0][k + 1], ends[1][k + 1], ends[1][k]],
							[Vector2(v, wide[k]), Vector2(v, wide[k + 1]), Vector2(v + size, wide[k + 1]), Vector2(v + size, wide[k])])
				var cap := [Vector2(0, 0), Vector2(0, 0.25), Vector2(STONE.x, 0.25), Vector2(STONE.x, 0)]
				_quad(tool, [ends[0][3], ends[0][2], ends[0][1], ends[0][0]], cap)
				_quad(tool, ends[1], cap)
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load(STONES))
	return tool.commit()


func _quad(tool: SurfaceTool, points: Array, uv: Array) -> void:
	tool.set_smooth_group(-1)
	for k: int in [0, 1, 2, 0, 2, 3]:
		tool.set_uv(uv[k])
		tool.add_vertex(points[k])


func _green() -> void:
	var group := _add(_site, Node3D.new(), "Зелень")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for t: Array in TREES:
		var tree: Node3D = (load("res://assets/models/vegetation/%s.glb" % t[0]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		tree.position = _on_ground(t[1])
		tree.rotation.y = snappedf(rng.randf() * TAU, 0.001)
		tree.scale = Vector3.ONE * t[2]
		_add(group, tree, "Дерево")

	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.12
	var lush := func(p: Vector2) -> float:
		var edge := 1.0 - ((p - LAWN.position) / LAWN.size).length() + noise.get_noise_2dv(p) * 0.35
		return smoothstep(0.0, 0.3, edge) * smoothstep(0.1, 0.7, -p.y - FENCE.y - WALK)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := Vector2i((LAWN.position - LAWN.size * 1.3).floor())
	var to := Vector2i((LAWN.position + LAWN.size * 1.3).ceil())
	var list: Array[Transform3D] = []
	for i in range(from.x, to.x):
		for j in range(from.y, to.y):
			var corners := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]
			var alpha := corners.map(lush)
			if alpha.max() < 0.01:
				continue
			for k: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(Color(1, 1, 1, alpha[k]))
				tool.set_uv(corners[k])
				tool.add_vertex(_on_ground(corners[k], 0.02))
			for n in 3:
				var p := Vector2(i + rng.randf(), j + rng.randf())
				var thick: float = lush.call(p)
				if thick < 0.3 or rng.randf() > thick * (0.7 + noise.get_noise_2dv(p * 1.7) * 0.9):
					continue
				var size := rng.randf_range(0.6, 1.15)
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.8, 1.2), size))
				list.append(Transform3D(basis, _on_ground(p)))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/lawn.tres"))
	var lawn := MeshInstance3D.new()
	lawn.mesh = _save(tool.commit(), "lawn")
	lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(group, lawn, "Газон")

	var middle := _on_ground(LAWN.position)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = load("res://world/street/mesh_grass_clump.res")
	multi.instance_count = list.size()
	for i in list.size():
		multi.set_instance_transform(i, list[i].translated(-middle))
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = _save(multi, "grass")
	grass.position = middle
	grass.visibility_range_end = 50.0
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(group, grass, "Трава")
	print("Трава ", list.size())


## Трава и бурьян улицы растут и там, где теперь асфальт.
func _clear_street_grass() -> void:
	var street: Node3D = (load("res://world/street_kurkchi.tscn") as PackedScene).instantiate()
	var to_site := _site.transform.affine_inverse()
	var edge := FENCE + Vector2.ONE * (WALK + STONE.x + 0.12)
	for node: MultiMeshInstance3D in street.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := node.multimesh
		var file := multi.resource_path
		if not ("grass_clump" in file or "weeds_tall" in file):
			continue
		var keep: Array[Transform3D] = []
		for i in multi.instance_count:
			var at := multi.get_instance_transform(i)
			var p := to_site * (node.position + at.origin)
			if p.x < -edge.x or p.x > edge.x - WALK + WALK_EAST or absf(p.z) > edge.y:
				keep.append(at)
		if keep.size() == multi.instance_count:
			continue
		print(file, " убрано ", multi.instance_count - keep.size())
		multi.instance_count = keep.size()
		for i in keep.size():
			multi.set_instance_transform(i, keep[i])
		ResourceSaver.save(multi, file, ResourceSaver.FLAG_COMPRESS)
	street.free()


func _steps(half: float) -> PackedFloat32Array:
	var count := ceili(half * 2)
	var out := PackedFloat32Array()
	for i in count + 1:
		out.append(lerpf(-half, half, float(i) / count))
	return out


func _save(res: Resource, title: String) -> Resource:
	var path := FOLDER + title + ".res"
	ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)
	return load(path)


func _on_ground(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, _local_height(p) + up, p.y)


func _local_height(p: Vector2) -> float:
	var at := CENTER + p.rotated(-YAW)
	return _height(at) - _site.position.y


func _height(p: Vector2) -> float:
	var base := Vector2i(p.floor())
	var f := p - p.floor()
	var top := lerpf(_pixel(base), _pixel(base + Vector2i(1, 0)), f.x)
	return lerpf(top, lerpf(_pixel(base + Vector2i(0, 1)), _pixel(base + Vector2i(1, 1)), f.x), f.y)


func _pixel(p: Vector2i) -> float:
	var cell := Vector2i(floori(p.x / 512.0), floori(p.y / 512.0))
	if not _heights.has(cell):
		_heights[cell] = (load("res://world/terrain/terrain3d_%02d_%02d.res" % [cell.x, cell.y]) as Terrain3DRegion).height_map
	return _heights[cell].get_pixelv(p - cell * 512).r


func _put(parent: Node, model: String, p: Vector2, yaw: float, title: String, up := 0.0) -> void:
	var node: Node3D = (load(MODEL % model) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	var at := _on_ground(p, up)
	node.position = Vector3(at.x, snappedf(at.y, 0.001), at.z)
	node.rotation.y = yaw
	_add(parent, node, title)


func _add(parent: Node, node: Node, title: String) -> Node:
	node.name = title
	parent.add_child(node, true)
	if node != _site:
		node.owner = _site
	return node
