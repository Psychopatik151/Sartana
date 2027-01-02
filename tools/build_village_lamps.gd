extends SceneTree
## Собирает world/village_lamps.tscn: по столбу с фонарём у перекрёстков, где его ещё нет.
## Запуск: godot --headless --script res://tools/build_village_lamps.gd
## Внимание: перезаписывает сцену, сдвинутые вручную фонари вернутся на место.

const SCENE := "res://world/village_lamps.tscn"
const POLE := preload("res://assets/models/props/pole_lamp.glb")
const REGION := 512
const ROAD_BRIGHTNESS := 0.45  # как в ground_surface.gd
## Перекрёстки по OpenStreetMap не ближе 150 м друг к другу, без квартала у школы.
const CROSSROADS: Array[Vector2] = [
	Vector2(1210.8, -1477.9), Vector2(-22.7, -654), Vector2(135, -244.6), Vector2(-136.6, -925.4), Vector2(440.3, 567),
	Vector2(571.5, 1067.5), Vector2(45.9, -464.4), Vector2(532.4, 909.3), Vector2(483.8, 722.4), Vector2(-531.6, 924.8),
	Vector2(1159.7, -433.8), Vector2(-938.7, 891.7), Vector2(1208.3, -1245.7), Vector2(1077.9, 593.4), Vector2(1215.9, -965.9),
	Vector2(-527.5, 1476.2), Vector2(-293, 1518.5), Vector2(-325.9, 891.8), Vector2(-104, 845.8), Vector2(881, 634.4),
	Vector2(-60, 146.7), Vector2(-425, 181.1), Vector2(-1106.1, 365.8), Vector2(1219.9, -211.6), Vector2(922.8, -169.4),
	Vector2(-235.6, 174.2), Vector2(660.4, -91.6), Vector2(560.5, -1568.4), Vector2(-244.6, -577.5), Vector2(307.9, -773.7),
	Vector2(-1199.6, 672.3), Vector2(-1716.6, 559.1), Vector2(-136.9, -180.7), Vector2(-19.7, 321), Vector2(-341.8, -852.9),
	Vector2(60.8, 647), Vector2(19.3, 478.8), Vector2(-180.3, -377.9), Vector2(138.6, 1000.1), Vector2(92.7, 804.9),
	Vector2(-502.1, 1126.8), Vector2(-401.6, -16.3), Vector2(542.6, -394.8), Vector2(859.6, -374.4), Vector2(968.3, 20.5),
	Vector2(-515.9, 440.9), Vector2(-216.5, 371.3), Vector2(736.9, 119.1), Vector2(-1067.8, 1077.1), Vector2(859.9, -1278.2),
	Vector2(1156.6, 864.8), Vector2(1014.5, 205.7), Vector2(1043.3, 437.5), Vector2(796.7, -593.7), Vector2(751.6, -765.3),
	Vector2(-141.7, 695.1), Vector2(-268.7, 1242.5), Vector2(-24.3, 1196.7), Vector2(467.3, -536.6), Vector2(-183, 530.4),
	Vector2(828.1, 317.3), Vector2(135.3, -810.1), Vector2(-292.4, 1086.2), Vector2(-59.6, 1041.2), Vector2(920.4, 830.3),
]

var _regions := {}


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var lamps := Node3D.new()
	lamps.name = "VillageLamps"
	lamps.set_script(load("res://scripts/village_lamps.gd"))
	var shape := CylinderShape3D.new()
	shape.radius = 0.14
	shape.height = 8.5
	for centre in CROSSROADS:
		var at := _roadside(centre)
		if at == Vector2.INF:
			print("нет места у ", centre)
			continue
		var pole: Node3D = POLE.instantiate()
		pole.name = "Фонарь%d" % (lamps.get_child_count() + 1)
		lamps.add_child(pole)
		pole.owner = lamps
		var to := centre - at
		pole.position = Vector3(at.x, _pixel(at, false).r, at.y).snappedf(0.01)
		pole.rotation.y = snappedf(atan2(to.x, to.y), 0.001)  # плафон смотрит на перекрёсток
		if pole.find_children("*", "CollisionShape3D", true, false).is_empty():
			var body := StaticBody3D.new()
			body.name = "Столб"
			var hit := CollisionShape3D.new()
			hit.name = "Форма"
			hit.shape = shape
			hit.position.y = 4.25
			body.add_child(hit)
			pole.add_child(body)
			body.owner = lamps
			hit.owner = lamps
	var packed := PackedScene.new()
	packed.pack(lamps)
	print(lamps.get_child_count(), " фонарей, ", error_string(ResourceSaver.save(packed, SCENE)))
	lamps.free()
	quit()


## Ближайшее к перекрёстку место на обочине, где дороги нет и на метр вокруг.
func _roadside(centre: Vector2) -> Vector2:
	for radius: float in [4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 12.0]:
		for i in 24:
			var at := centre + Vector2.from_angle(i * TAU / 24.0) * radius
			var free := not _is_road(at)
			for k in 6:
				free = free and not _is_road(at + Vector2.from_angle(k * TAU / 6.0))
			if free:
				return at
	return Vector2.INF


func _is_road(at: Vector2) -> bool:
	var color := _pixel(at, true)
	return color.v < ROAD_BRIGHTNESS and color.s < 0.1


## Цвет или высота рельефа. Куски карты читаются с диска, сам Terrain3D без сцены не работает.
func _pixel(at: Vector2, color: bool) -> Color:
	var cell := Vector2i((at / REGION).floor())
	if not _regions.has(cell):
		_regions[cell] = load("res://world/terrain/terrain3d%s%s.res" % [_part(cell.x), _part(cell.y)])
	var region: Terrain3DRegion = _regions[cell]
	return (region.color_map if color else region.height_map).get_pixelv(Vector2i(at.floor()) - cell * REGION)


func _part(i: int) -> String:
	return "-%02d" % -i if i < 0 else "_%02d" % i
