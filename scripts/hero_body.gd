class_name HeroBody
extends Node3D
## Фигура модели героя: пузо и мышцы. Показатели берёт у BodyShape, формы Fat и Muscle лежат в hero.glb.

@export var free_arms := false  # руки ничего не держат, их можно отвести от широкого тела

var belly_room := 1.0  # сколько места пузу: за рулём оно прижато, CarDriver ставит меньше 1

var _meshes: Array[MeshInstance3D] = []

@onready var _bag: HeroBag = $Rig/Skeleton3D/BagSway
@onready var _arms: HeroArms = $Rig/Skeleton3D/ArmSpread


func _ready() -> void:
	add_to_group(&"hero_model")
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.get_blend_shape_count() > 0:
			_meshes.append(mesh)
	var body := get_tree().get_first_node_in_group(&"body") as BodyShape
	if body:
		show_body(body.figure.x, body.figure.y)


## fat и muscle от 0 до 1.
func show_body(fat: float, muscle: float) -> void:
	fat *= belly_room
	for mesh in _meshes:
		mesh.set_blend_shape_value(mesh.find_blend_shape_by_name(&"Fat"), fat)
		mesh.set_blend_shape_value(mesh.find_blend_shape_by_name(&"Muscle"), muscle)
	_bag.fat = fat
	_arms.fat = fat if free_arms else 0.0
	_arms.muscle = muscle if free_arms else 0.0
