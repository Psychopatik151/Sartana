extends SceneTree
## Собирает world/school_gate.tscn: ворота на щебёночной дороге у школы №8, днём открыты, ночью закрыты.
## Запуск из корня проекта после tools/models/build_props.py и импорта моделей:
##     godot --headless --script res://tools/build_school_gate.gd
## Внимание: перезаписывает сцену, ручные правки в ней пропадут.

const SCENE := "res://world/school_gate.tscn"
const MESH := "res://world/school_gate/leaf.res"
const LEAF := "res://assets/models/props/wicket_school.glb"  # та же ковка, что у главного входа
const PILLAR := "res://assets/models/props/pillar_school.glb"
const REGION := "res://world/terrain/terrain3d_00_00.res"
const FROM := Vector2(421.997, 217.326)  # край ограды слева от дороги, X и Z на карте
const TO := Vector2(426.637, 216.089)  # середина кирпичного столба справа
const PILLAR_HALF := 0.26
const GAP := 0.03  # зазор у столба и между створками
const MODEL_LENGTH := 1.95
const HEIGHT := 1.95


func _initialize() -> void:
	var heights := (load(REGION) as Terrain3DRegion).height_map
	var along := (TO - FROM).normalized()
	var left := FROM - along * PILLAR_HALF  # новый столб закрывает конец ограды
	var start := FROM
	var end := TO - along * PILLAR_HALF
	var middle := (start + end) / 2.0
	var level := -INF  # створки висят ровно, по самой высокой точке их пути
	for x in range(-2, 3):
		for z in range(0, 3):
			var p := middle + along * x + Vector2(-along.y, along.x) * z
			level = maxf(level, heights.get_pixelv(Vector2i(p.round())).r)
	var gate := Node3D.new()
	gate.name = "SchoolGate"
	gate.set_script(load("res://scripts/school_gate.gd"))
	gate.position = Vector3(middle.x, level, middle.y)
	gate.rotation.y = atan2(-along.y, along.x)
	var half := start.distance_to(end) / 2.0
	var pillar := (load(PILLAR) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	pillar.position = Vector3(-half - PILLAR_HALF, heights.get_pixelv(Vector2i(left.round())).r - level, 0.0)
	_add(gate, gate, pillar, "Столб")
	var source := (load(LEAF) as PackedScene).instantiate()
	DirAccess.make_dir_recursive_absolute(MESH.get_base_dir())
	var model: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	ResourceSaver.save(model.mesh, MESH, ResourceSaver.FLAG_COMPRESS)
	source.free()
	var length := half - GAP * 1.5
	gate.set("left", _leaf(gate, "СтворкаЛевая", Vector3(-half + GAP, 0.0, 0.0), 0.0, length))
	gate.set("right", _leaf(gate, "СтворкаПравая", Vector3(half - GAP, 0.0, 0.0), PI, length))
	var scene := PackedScene.new()
	scene.pack(gate)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)), ", створка ", length)
	gate.free()
	quit()


func _leaf(gate: Node, title: String, at: Vector3, yaw: float, length: float) -> AnimatableBody3D:
	var leaf := AnimatableBody3D.new()
	leaf.position = at
	leaf.rotation.y = yaw
	_add(gate, gate, leaf, title)
	var mesh := MeshInstance3D.new()
	mesh.mesh = load(MESH)
	mesh.scale.x = length / MODEL_LENGTH
	_add(gate, leaf, mesh, "Ковка")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(length, HEIGHT - 0.1, 0.1)
	shape.position = Vector3(length / 2.0, (HEIGHT + 0.1) / 2.0, 0.0)
	_add(gate, leaf, shape, "Форма")
	return leaf


func _add(owner: Node, parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = owner
