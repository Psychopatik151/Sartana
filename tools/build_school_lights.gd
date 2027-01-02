extends SceneTree
## Собирает world/school_lights.tscn: фонарики на стенах школы №8.
## Запуск из корня проекта: godot --headless --script res://tools/build_school_lights.gd
## Оси: X вдоль фасада на юг, Z наружу от главного фасада. Размеры стен взяты из tools/models/build_school.py.

const SCENE := "res://world/school_lights.tscn"
const OUT := "res://world/school_lights/"
const HIGH := 4.9  # между окнами первого и второго этажа

var _root := Node3D.new()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_root.name = "SchoolLights"
	_root.position = Vector3(407.2, 14.266, 278.17)
	_root.rotation.y = -1.2501
	_root.set_script(load("res://scripts/facade_lights.gd"))
	var kit: RefCounted = load("res://tools/facade_lamps.gd").new()
	# главный фасад: простенки между окнами
	for x: float in [5.85, 12.05, 18.15, 24.0, 29.85]:
		for side: float in [-1.0, 1.0]:
			kit.add(Transform3D(Basis.IDENTITY, Vector3(-0.36 + side * x, HIGH, 22.83)), 5.0, 3.4)
	# торцы двух корпусов
	for z: float in [18.84, 15.08, -15.72, -19.0]:
		kit.add(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(30.02, HIGH, z)), 4.4, 3.2)
		kit.add(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-30.7, HIGH, z)), 4.4, 3.2)
	# сторона двора: через два окна
	for i in range(1, 21, 3):
		kit.add(Transform3D(Basis(Vector3.UP, PI), Vector3(-30.66 + i * 60.7 / 21.0, HIGH, -22.83)), 4.4, 3.2)
	kit.lamp(Vector3(-0.36, 3.5, 20.6), 9.0, 2.6)
	kit.lamp(Vector3(-15.0, 3.6, 26.0), 10.0, 1.8)
	kit.lamp(Vector3(15.0, 3.6, 26.0), 10.0, 1.8)
	kit.build(_root, OUT, _add)
	var scene := PackedScene.new()
	scene.pack(_root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_root.free()
	quit()


func _add(parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = _root
