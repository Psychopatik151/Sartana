class_name FenceDamage
extends Node3D
## Сломанные заборы. break_at(место) валит секции рядом с этим местом, на следующее утро они снова
## целые. Файлы карты не меняются: правится только копия в памяти игры. Коллизия забора остаётся.
##
## Починить раньше, например за задание: repair(id), где id вернул break_at. Список сломанного в broken.

signal fence_broken(id: int, place: Vector3)
signal fence_repaired(id: int, place: Vector3)

const REPAIR_HOUR := 7.0  # во сколько утра забор снова целый
const WIDTH := 1.6  # м в каждую сторону от удара
const TITLE := "fence"  # так начинаются имена узлов с секциями забора

var broken := {}  # id, к нему place, until и sections

var _next := 1
var _check := 0.0
var _day: DayCycle


func _ready() -> void:
	_day = get_tree().get_first_node_in_group(&"day_cycle")


## Ломает забор рядом с place. Возвращает номер поломки или 0, если секций забора там нет.
func break_at(place: Vector3) -> int:
	var sections: Array = []
	for node: MultiMeshInstance3D in get_parent().find_children(TITLE + "*", "MultiMeshInstance3D", true, false):
		var near := node.global_transform.affine_inverse() * place
		if not node.multimesh or not node.multimesh.get_aabb().grow(WIDTH).has_point(Vector3(near.x, node.multimesh.get_aabb().get_center().y, near.z)):
			continue
		for i in node.multimesh.instance_count:
			var rest := node.multimesh.get_instance_transform(i)
			var middle := rest * node.multimesh.mesh.get_aabb().get_center()
			if Vector2(middle.x - near.x, middle.z - near.z).length() < WIDTH and not _is_broken(node, i):
				sections.append([node, i, rest])
	if sections.is_empty():
		return 0
	for row: Array in sections:
		_knock_over(row[0], row[1], row[2])
	var id := _next
	_next += 1
	broken[id] = {"place": place, "until": _next_morning(), "sections": sections}
	fence_broken.emit(id, place)
	return id


func repair(id: int) -> void:
	if not broken.has(id):
		return
	var damage: Dictionary = broken[id]
	broken.erase(id)
	for row: Array in damage.sections:
		if is_instance_valid(row[0]):
			row[0].multimesh.set_instance_transform(row[1], row[2])
	fence_repaired.emit(id, damage.place)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0 or broken.is_empty() or not _day:
		return
	_check = 1.0
	for id: int in broken.keys():
		if _day.total_minutes() >= broken[id].until:
			repair(id)


func _next_morning() -> float:
	var now := _day.total_minutes() if _day else 0.0
	return now + fposmod(REPAIR_HOUR - (_day.hour if _day else 0.0), 24.0) * 60.0


func _is_broken(node: Node, index: int) -> bool:
	return broken.values().any(func(damage: Dictionary) -> bool:
		return damage.sections.any(func(row: Array) -> bool: return row[0] == node and row[1] == index))


## Секция заваливается вокруг своего низа, каждая по-своему.
func _knock_over(node: MultiMeshInstance3D, index: int, rest: Transform3D) -> void:
	if not node.multimesh.resource_local_to_scene:  # ячейка общая с файлом карты, правим копию
		node.multimesh = node.multimesh.duplicate()
		node.multimesh.resource_local_to_scene = true
	var along := rest.basis.x.normalized()
	var tilt := Basis(along, deg_to_rad(randf_range(35.0, 80.0)) * (1.0 if randf() < 0.5 else -1.0))
	node.multimesh.set_instance_transform(index, Transform3D(
			tilt * Basis(Vector3.UP, randf_range(-0.25, 0.25)) * rest.basis, rest.origin + Vector3.UP * 0.05))
