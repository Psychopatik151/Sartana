extends RefCounted
## Собирает узел с настенными фонариками для build_sparta.gd и build_school_lights.gd.

const Pile := preload("res://tools/mesh_pile.gd")
const BULB := preload("res://assets/materials/facade_lamp.tres")
const DARK := preload("res://assets/materials/sparta_graphite.tres")
const HALO := preload("res://assets/materials/sparta_halo.tres")
const WARM := Color(1.0, 0.62, 0.28)

var _pile := Pile.new()
var _glow := Pile.new()
var _lamps: Array[OmniLight3D] = []


## Фонарик светит вверх и вниз. t: стена, Z наружу. up и down: длина лучей в метрах.
func add(t: Transform3D, up := 3.4, down := 2.6, tone := WARM) -> void:
	_pile.box(DARK, t, Vector3(0, 0, 0.05), Vector3(0.12, 0.2, 0.1))
	_pile.box(DARK, t, Vector3(0, 0, 0.15), Vector3(0.17, 0.3, 0.15))
	for side: float in [-1.0, 1.0]:
		_pile.box(BULB, t, Vector3(0, side * 0.165, 0.15), Vector3(0.13, 0.04, 0.12))
		# широкое слабое пятно и узкий яркий луч у самого фонарика
		var long := up if side > 0.0 else down
		_glow.halo(HALO, t, Vector3(0, side * long * 0.42, 0.2), Vector2(long * 0.75, long), tone * 0.5)
		_glow.halo(HALO, t, Vector3(0, side * long * 0.24, 0.21), Vector2(0.55, long * 0.62), tone * 0.8)


## Настоящая лампа без теней: освещает землю и людей.
func lamp(at: Vector3, reach: float, energy: float, tone := Color(1.0, 0.76, 0.48)) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tone
	light.light_energy = energy
	light.omni_range = reach
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 25.0
	light.visible = false
	_lamps.append(light)


## folder: куда сохранить сетки. owner назначает вызывающий через put(родитель, узел, имя).
func build(root: Node3D, folder: String, put: Callable) -> void:
	for row: Array in [[_pile, "Фонарики", "lamps"], [_glow, "Сияние", "lamps_glow"]]:
		var node := MeshInstance3D.new()
		var mesh: ArrayMesh = row[0].commit()
		var path: String = folder + row[2] + ".res"
		ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		mesh.take_over_path(path)
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = row[2] == "lamps"
		node.visibility_range_end = 90.0 if row[2] == "lamps" else 0.0
		put.call(root, node, row[1])
	var group := Node3D.new()
	put.call(root, group, "Лампы")
	for light in _lamps:
		put.call(group, light, "Лампа")
