extends SceneTree
## Собирает world/football_pitch.tscn: футбольная площадка с искусственным газоном у беговой дорожки школы №8.
## Запуск из корня проекта после tools/models/build_football_pitch.py и импорта моделей:
##     godot --headless --script res://tools/build_football_pitch.gd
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
const WICKETS := [3, 13]  # секции с калитками на стороне беговой дорожки, считая от южного угла
const LIFT := 0.04  # газон над землёй
const KERB := 0.14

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
			_put(lamps, "lamp_mast", Vector2(x * (w + 0.35), z * 11.25), -x * PI / 2, "Фонарь")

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
			_put(fence, "wicket_leaf", p + dir * 0.04, yaw + deg_to_rad(105), "Створка", level)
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
			var profile := [[-r, LIFT - 0.05], [-r, LIFT + 0.015], [r, LIFT + 0.015], [r, -0.25]]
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
