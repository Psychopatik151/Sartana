extends SceneTree
## Шаг 1 рельефа: записывает, где на карте стоят предметы и какого они размера.
## Запуск: godot --headless --script res://tools/relief/scan_objects.gd
## Результат raw_data/relief/objects.json читает tools/relief/build_relief.py.

const OUT := "res://raw_data/relief/objects.json"
const WARPED := ["Дорога", "ДомаНаФоне"]  # эти меши изгибаются вместе с землёй
const SKIP := ["Player", "FlyCamera", "Sun", "Water", "Memorial"]  # памятник собирает build_memorial.gd после рельефа

var _pads := []  # жёсткие предметы: четыре угла на земле
var _points := []  # всё остальное
var _surfaces := []  # вершины мешей, которые лежат на земле


func _initialize() -> void:
	var main: Node = load("res://world/main.tscn").instantiate()
	_walk(main, Transform3D.IDENTITY)
	DirAccess.make_dir_recursive_absolute("res://raw_data/relief")
	FileAccess.open("res://raw_data/.gdignore", FileAccess.WRITE)
	FileAccess.open(OUT, FileAccess.WRITE).store_string(JSON.stringify({"pads": _pads, "points": _points, "surfaces": _surfaces}))
	print("жёстких предметов %d, точек %d, вершин покрытий %d" % [_pads.size(), _points.size(), _surfaces.size() / 2])
	main.free()
	quit()


func _walk(node: Node, parent: Transform3D) -> void:
	var at := parent
	if node is Node3D:
		at = parent * node.transform
	if node.name in SKIP or node is CanvasLayer:
		return
	var file := node.scene_file_path
	if node.name in WARPED:
		_surface(node, at)
		return
	if node is MultiMeshInstance3D and node.multimesh:
		for i in node.multimesh.instance_count:
			var p: Vector3 = at * node.multimesh.get_instance_transform(i).origin
			_points.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01)])
		return
	if file.begins_with("res://assets/models/vegetation"):
		_points.append([snappedf(at.origin.x, 0.01), snappedf(at.origin.z, 0.01)])
		return
	if node is MeshInstance3D and node.mesh and node.mesh.resource_path.begins_with("res://world/") and not file:
		_surface(node, at)
	elif file and not file.begins_with("res://world/") or node is Node3D and not node is CollisionObject3D \
			and not file and node.get_child_count() > 0 and not node.transform.is_equal_approx(Transform3D.IDENTITY):
		_pad(node, at)
		return
	for child in node.get_children():
		_walk(child, at)


func _pad(node: Node, at: Transform3D) -> void:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh:
			continue
		var local := Transform3D.IDENTITY
		var up: Node = mesh
		while up != node:
			if up is Node3D:
				local = up.transform * local
			up = up.get_parent()
		var part := local * mesh.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	if first:
		return
	if maxf(box.size.x, box.size.z) < 1.2:
		_points.append([at.origin.x, at.origin.z])
		return
	var ring := []
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var p := at * (box.position + Vector3(box.size.x * c.x, 0, box.size.z * c.y))
		ring.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01)])
	_pads.append({"name": str(node.name), "ring": ring})


func _surface(node: Node, at: Transform3D) -> void:
	if node.name == "ДомаНаФоне":
		return
	for mesh: MeshInstance3D in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
		if mesh.name in ["wires", "gas_pipe"]:
			continue
		for s in mesh.mesh.get_surface_count():
			for v: Vector3 in mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := at * v
				_surfaces.append(roundi(p.x))
				_surfaces.append(roundi(p.z))
