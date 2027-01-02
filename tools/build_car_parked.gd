extends SceneTree
## Собирает лёгкую модель стоящей машины из ВАЗ-2103: одна сетка, три материала, в несколько раз меньше треугольников.
## Запуск из корня проекта: godot --headless --script res://tools/build_car_parked.gd

const CAR := "res://assets/models/car_2103/car_2103.glb"
const OUT := "res://assets/models/car_2103/car_parked.res"
const SCENE := "res://scenes/car_parked.tscn"
const SKIP := ["SteeringWheel"]
## Какая доля треугольников остаётся. Кузов не упрощается, иначе рвутся панели. Чего нет в списке, режется сильно.
const KEEP := {"car_paint": 1.0, "car_chrome": 0.5, "car_glass": 1.0, "car_tail": 1.0, "car_plate": 1.0, "car_tire": 0.4, "car_rim": 0.4}
const INSIDE := 0.12


func _initialize() -> void:
	var paint: Material = load("res://assets/materials/car_paint.tres")
	var glass: Material = load("res://assets/materials/car_glass.tres")
	var rest: Material = load("res://assets/materials/car_parked.tres")
	var tools := {}
	for material: Material in [paint, rest, glass]:
		tools[material] = SurfaceTool.new()
		tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[material].set_material(material)
	var car: Node3D = (load(CAR) as PackedScene).instantiate()
	for node: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if node.name in SKIP:
			continue
		for i in node.mesh.get_surface_count():
			var source: BaseMaterial3D = node.mesh.surface_get_material(i)
			var arrays := node.mesh.surface_get_arrays(i)
			var into: Material = paint if source == paint else (glass if source == glass else rest)
			var tool: SurfaceTool = tools[into]
			for k: int in _light(arrays, KEEP.get(source.resource_path.get_file().get_basename(), INSIDE)):
				tool.set_color(source.albedo_color if into == rest else Color.WHITE)
				tool.set_normal((node.transform.basis * arrays[Mesh.ARRAY_NORMAL][k]).normalized())
				tool.add_vertex(node.transform * arrays[Mesh.ARRAY_VERTEX][k])
	car.free()
	var final := ImporterMesh.new()
	for material: Material in tools:
		tools[material].index()
		final.add_surface(Mesh.PRIMITIVE_TRIANGLES, tools[material].commit_to_arrays(), [], {}, material)
	final.generate_lods(25.0, 60.0, [])
	var mesh := final.get_mesh()
	print("треугольников: ", mesh.get_faces().size() / 3)
	ResourceSaver.save(mesh, OUT, ResourceSaver.FLAG_COMPRESS)
	mesh.take_over_path(OUT)
	var root := StaticBody3D.new()
	root.name = "CarParked"
	root.set_script(load("res://scripts/parked_car.gd"))
	var body := MeshInstance3D.new()
	body.mesh = mesh
	_add(root, body, "Кузов")
	for part: Array in [[Vector3(0, 0.58, -0.2), Vector3(1.6, 0.72, 4.0)], [Vector3(0, 1.1, -0.43), Vector3(1.35, 0.5, 2.1)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[1]
		shape.position = part[0]
		_add(root, shape, "Форма")
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


## Индексы упрощённой поверхности.
func _light(arrays: Array, keep: float) -> PackedInt32Array:
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if keep >= 1.0:
		return full
	var mesh := ImporterMesh.new()
	var bare := []
	bare.resize(Mesh.ARRAY_MAX)
	bare[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	bare[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	bare[Mesh.ARRAY_INDEX] = full
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, bare)
	mesh.generate_lods(25.0, 60.0, [])
	var best := full
	for i in mesh.get_surface_lod_count(0):
		var list := mesh.get_surface_lod_indices(0, i)
		if list.size() >= full.size() * keep:
			best = list
	return best


func _add(root: Node, node: Node, title: String) -> void:
	node.name = title
	root.add_child(node, true)
	node.owner = root
