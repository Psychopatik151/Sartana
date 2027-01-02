@tool
class_name ParkedCar
extends StaticBody3D
## Стоящая машина для обстановки: ездить на ней нельзя, зато она намного легче настоящей. Цвет в поле paint.

@export var paint := Color("842c35"):
	set(value):
		paint = value
		if is_node_ready():
			_repaint()


func _ready() -> void:
	_repaint()


func _repaint() -> void:
	var body: MeshInstance3D = $Кузов
	var coat := body.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	coat.albedo_color = paint
	body.set_surface_override_material(0, coat)
