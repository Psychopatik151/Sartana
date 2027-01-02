class_name ClearGround
extends Node3D
## Убирает деревья, кусты и траву улицы с открытой площадки, чтобы не менять сцену самой улицы.
## Работает при запуске игры. Контур и отступ меняются в инспекторе.

@export var street: Node3D
## Контур площадки, X и Z на карте.
@export var outline: PackedVector2Array


func _ready() -> void:
	if not street:
		return
	for tree: Node3D in street.get_node("Деревья").get_children():
		if _inside(tree.global_position):
			tree.hide()
			tree.queue_free()
	for node: MultiMeshInstance3D in street.get_node("Повторы").get_children():
		if node.multimesh and not node.name.begins_with("fence"):
			_thin(node)


func _inside(at: Vector3) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), outline)


func _thin(node: MultiMeshInstance3D) -> void:
	var multi := node.multimesh
	var keep: Array[Transform3D] = []
	for i in multi.instance_count:
		var t := multi.get_instance_transform(i)
		if not _inside(node.to_global(t.origin)):
			keep.append(t)
	if keep.size() == multi.instance_count:
		return
	if keep.is_empty():
		node.hide()
		return
	var clean := MultiMesh.new()
	clean.transform_format = MultiMesh.TRANSFORM_3D
	clean.mesh = multi.mesh
	clean.instance_count = keep.size()
	for i in keep.size():
		clean.set_instance_transform(i, keep[i])
	node.multimesh = clean
