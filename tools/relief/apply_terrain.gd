extends SceneTree
## Шаг 4 рельефа: пишет новую землю в world/terrain, изгибает по ней меши и траву из world/*/*.res
## и собирает поверхность воды world/water.tscn.
## Запуск: godot --headless --script res://tools/relief/apply_terrain.gd  (после apply_scenes.py)
## Траву и заборы правит второй запуск без --headless: в том режиме Godot не хранит положения копий.
##     godot --script res://tools/relief/apply_terrain.gd -- copies

const IN := "res://raw_data/relief/"
const REGION := 512
const HALF := 2048
const WATER := "res://world/water/"
const SKIP := ["Дорога", "ДомаНаФоне", "Terrain3D", "Water", "Memorial"]
const EPS := 0.002

var _delta: PackedFloat32Array
var _done := {}
var _copies := false


func _initialize() -> void:
	_copies = "copies" in OS.get_cmdline_user_args()
	_delta = FileAccess.get_file_as_bytes(IN + "delta.f32").to_float32_array()
	if not _copies:
		_write_terrain()
		_write_water()
	var main: Node = load("res://world/main.tscn").instantiate()
	_walk(main, Transform3D.IDENTITY, true)
	main.free()
	print("исправлено ресурсов: ", _done.size())
	if _copies:
		var mark := FileAccess.open("res://tools/relief/applied.txt", FileAccess.WRITE)
		mark.store_string("Рельеф из tools/relief уже наложен на карту. Файл удаляет tools/import_terrain.gd.\n")
	quit()


func _write_terrain() -> void:
	var height := Image.create_from_data(HALF * 2, HALF * 2, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes(IN + "after.f32"))
	var color := Image.load_from_file(ProjectSettings.globalize_path(IN + "after.png"))
	color.convert(Image.FORMAT_RGBA8)
	for x in range(-4, 4):
		for z in range(-4, 4):
			var path := "res://world/terrain/terrain3d%s%s.res" % [_part(x), _part(z)]
			var region: Terrain3DRegion = load(path)
			var at := Rect2i((x + 4) * REGION, (z + 4) * REGION, REGION, REGION)
			region.height_map = height.get_region(at)
			var tint := color.get_region(at)
			tint.generate_mipmaps()
			region.color_map = tint
			region.calc_height_range()
			if ResourceSaver.save(region, path, ResourceSaver.FLAG_COMPRESS) != OK:
				push_error("не сохранился " + path)


func _part(i: int) -> String:
	return "-%02d" % -i if i < 0 else "_%02d" % i


## Вода плоская и непрозрачная: одна сетка на кусок карты, видеокарте почти ничего не стоит.
func _write_water() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + "water.json"))
	var step: float = data.cell
	DirAccess.make_dir_recursive_absolute(WATER)
	for old in DirAccess.get_files_at(WATER):
		DirAccess.remove_absolute(WATER + old)
	var root_node := Node3D.new()
	root_node.name = "Water"
	for key: String in data.tiles:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t: Array in data.tiles[key]:
			var p := [Vector3(t[0], t[2], t[1]), Vector3(t[0] + step, t[3], t[1]),
				Vector3(t[0] + step, t[4], t[1] + step), Vector3(t[0], t[5], t[1] + step)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				tool.set_normal(Vector3.UP)
				tool.add_vertex(p[i])
		tool.index()
		tool.set_material(load("res://assets/materials/water.tres"))
		var path := WATER + "water_%s.res" % key
		ResourceSaver.save(tool.commit(), path, ResourceSaver.FLAG_COMPRESS)
		var node := MeshInstance3D.new()
		node.name = "Вода_" + key
		node.mesh = load(path)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_node.add_child(node)
		node.owner = root_node
	var scene := PackedScene.new()
	scene.pack(root_node)
	ResourceSaver.save(scene, "res://world/water.tscn")
	root_node.free()


func _walk(node: Node, parent: Transform3D, top := false) -> void:
	if node.name in SKIP or node is CanvasLayer:
		return
	var at := parent
	var own := false
	if node is Node3D:
		at = parent * node.transform
		own = not node.transform.is_equal_approx(Transform3D.IDENTITY)
	if node is MultiMeshInstance3D:
		if _copies and node.multimesh:
			_lift_copies(node.multimesh, at)
		return
	if _copies:
		if own or (node.scene_file_path and not node.scene_file_path.begins_with("res://world/")):
			return
	else:
		if node is MeshInstance3D and node.mesh is ArrayMesh and _ours(node.mesh):
			_bend_mesh(node.mesh, at, _lift(at.origin) if own else 0.0)
		elif node is CollisionShape3D and node.shape is ConcavePolygonShape3D and _ours(node.shape):
			_bend_shape(node.shape, at)
		if own or (node.scene_file_path and not node.scene_file_path.begins_with("res://world/")):
			return  # предмет сдвинут целиком
	for child in node.get_children():
		_walk(child, at)


func _ours(resource: Resource) -> bool:
	var path := resource.resource_path
	return path.begins_with("res://world/") and path.ends_with(".res") and not _done.has(path)


func _save(resource: Resource) -> void:
	_done[resource.resource_path] = true
	if ResourceSaver.save(resource, resource.resource_path, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("не сохранился " + resource.resource_path)


func _bend_mesh(mesh: ArrayMesh, at: Transform3D, moved: float) -> void:
	var parts := []
	var most := 0.0
	var back := at.basis.inverse()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] else PackedVector3Array()
		for i in points.size():
			var p := at * points[i]
			var rise := _lift(p) - moved
			most = maxf(most, absf(rise))
			p.y += rise
			points[i] = at.affine_inverse() * p
			if normals:
				var n := at.basis * normals[i]
				n.x -= (_lift(p + Vector3(0.5, 0, 0)) - _lift(p - Vector3(0.5, 0, 0))) * n.y
				n.z -= (_lift(p + Vector3(0, 0, 0.5)) - _lift(p - Vector3(0, 0, 0.5))) * n.y
				normals[i] = (back * n).normalized()
		arrays[Mesh.ARRAY_VERTEX] = points
		if normals:
			arrays[Mesh.ARRAY_NORMAL] = normals
		parts.append([arrays, mesh.surface_get_primitive_type(s), mesh.surface_get_material(s), mesh.surface_get_name(s), mesh.surface_get_format(s)])
	if most < EPS:
		return
	mesh.clear_surfaces()
	for part: Array in parts:
		var flags: int = part[4] & ~((1 << Mesh.ARRAY_FORMAT_CUSTOM_BASE) - 1)
		mesh.add_surface_from_arrays(part[1], part[0], [], {}, flags & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part[2])
		mesh.surface_set_name(mesh.get_surface_count() - 1, part[3])
	_save(mesh)


func _bend_shape(shape: ConcavePolygonShape3D, at: Transform3D) -> void:
	var faces := shape.get_faces()
	var most := 0.0
	for i in faces.size():
		var rise := _lift(at * faces[i])
		most = maxf(most, absf(rise))
		faces[i].y += rise
	if most < EPS:
		return
	shape.set_faces(faces)
	_save(shape)


func _lift_copies(multi: MultiMesh, at: Transform3D) -> void:
	if not _ours(multi):
		return
	var fence := multi.resource_path.get_file().begins_with("fence_")
	var most := 0.0
	for i in multi.instance_count:
		var t := multi.get_instance_transform(i)
		var p := at * t.origin
		var rise := _lift(p)
		if fence:  # секция наклоняется по новому уклону, столбы остаются прямыми
			var end := _lift(p + at.basis * t.basis.x * 2.0)
			t.basis.x.y += (end - rise) / 2.0
			most = maxf(most, absf(end))
		most = maxf(most, absf(rise))
		t.origin.y += rise
		multi.set_instance_transform(i, t)
	if most >= EPS:
		_save(multi)


func _lift(p: Vector3) -> float:
	var x := clampf(p.x + HALF, 0.0, HALF * 2 - 1.001)
	var z := clampf(p.z + HALF, 0.0, HALF * 2 - 1.001)
	var i := int(x)
	var j := int(z)
	var k := j * HALF * 2 + i
	return lerpf(lerpf(_delta[k], _delta[k + 1], x - i), lerpf(_delta[k + HALF * 2], _delta[k + HALF * 2 + 1], x - i), z - j)
