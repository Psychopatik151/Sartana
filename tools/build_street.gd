extends SceneTree
## Собирает world/street_kurkchi.tscn по tools/street_layout.json.
## Запуск из корня проекта после tools/build_street.py и импорта моделей:
##     godot --script res://tools/build_street.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Внимание: перезаписывает сцену улицы, ручные правки в ней пропадут.

const LAYOUT := "res://tools/street_layout.json"
const SCENE := "res://world/street_kurkchi.tscn"
const MULTI := "res://world/street/"
const CELL := 48.0  # ячейка MultiMesh в метрах, чтобы не рисовать всё сразу
const SIGHT := {"grass_clump": 55.0, "weeds_tall": 80.0}


func _initialize() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	_build_scene(layout)
	quit()


func _build_scene(layout: Dictionary) -> void:
	var street := Node3D.new()
	street.name = "StreetKurkchi"
	_add(street, street, _instance("res://assets/models/roads/street_surface.glb"), "Дорога")
	var background := _instance("res://assets/models/houses/background.glb")
	background.position = Vector3(350, 0, 250)
	_add(street, street, background, "ДомаНаФоне")
	var groups := {}
	for item: Array in layout.items:
		if not groups.has(item[0]):
			groups[item[0]] = _add(street, street, Node3D.new(), item[0])
		var node := _instance("res://assets/models/%s.glb" % item[1])
		node.position = Vector3(item[2], item[3], item[4])
		node.rotation.y = item[5]
		node.scale = Vector3.ONE * item[6]
		_add(street, groups[item[0]], node, item[1].get_file())
	DirAccess.make_dir_recursive_absolute(MULTI)
	var repeats := _add(street, street, Node3D.new(), "Повторы")
	for model: String in layout.multi:
		_add_multimesh(street, repeats, model, layout.multi[model])
	var body := _add(street, street, StaticBody3D.new(), "СтеныЗаборов")
	for wall: Array in layout.walls:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(wall[4], wall[5], 0.16)
		shape.position = Vector3(wall[0], wall[1], wall[2])
		shape.rotation.y = wall[3]
		_add(street, body, shape, "Забор")
	var scene := PackedScene.new()
	scene.pack(street)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	street.free()


func _add_multimesh(street: Node, parent: Node, model: String, rows: Array) -> void:
	var source := _instance("res://assets/models/%s.glb" % model)
	var mesh_node: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	var title := model.get_file()
	var mesh_path := MULTI + "mesh_%s.res" % title  # один меш на все ячейки
	ResourceSaver.save(mesh_node.mesh, mesh_path, ResourceSaver.FLAG_COMPRESS)
	var mesh: Mesh = ResourceLoader.load(mesh_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	var cells := {}
	for row: Array in rows:
		var key := Vector2i(floori(row[0] / CELL), floori(row[2] / CELL))
		cells.get_or_add(key, []).append(row)
	for key: Vector2i in cells:
		var list: Array = cells[key]
		var middle := Vector3((key.x + 0.5) * CELL, list[0][1], (key.y + 0.5) * CELL)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for i in list.size():
			var row: Array = list[i]
			var basis := Basis(Vector3.UP, row[3]) * Basis.from_scale(Vector3(row[4], row[5], row[5]))
			basis.x.y += row[6]  # скос по уклону
			multi.set_instance_transform(i, Transform3D(basis, Vector3(row[0], row[1], row[2]) - middle) * mesh_node.transform)
		var path := MULTI + "%s_%d_%d.res" % [title, key.x, key.y]
		ResourceSaver.save(multi, path, ResourceSaver.FLAG_COMPRESS)
		multi.take_over_path(path)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.position = middle
		if SIGHT.has(title):
			node.visibility_range_end = SIGHT[title]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(street, parent, node, "%s_%d_%d" % [title, key.x, key.y])
	source.free()


func _instance(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)


func _add(street: Node, parent: Node, node: Node, title: String) -> Node:
	node.name = title
	parent.add_child(node, true)
	node.owner = street
	return node
