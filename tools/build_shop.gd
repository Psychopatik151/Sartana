extends SceneTree
## Собирает world/shop.tscn: магазин через дорогу от главных ворот школы №8, напротив перехода.
## Запуск из корня проекта после tools/models/build_shop.py и импорта моделей:
##     godot --headless --script res://tools/build_shop.gd
## Участок под магазин в сцене улицы освобождает tools/build_street.py.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут, в том числе текст вывески.

const SCENE := "res://world/shop.tscn"
const MODEL := "res://assets/models/shop/shop.glb"
const REGION := "res://world/terrain/terrain3d_00_00.res"
const CROSSING := Vector2(348, 297)  # середина перехода на старой оси дороги, X и Z
const TO_SHOP := Vector2(-0.949, 0.316)
const BACK := 10.0  # м от оси до фасада
const SIGN := [["Название", "Продукти", 0.26, 4.03], ["Подпись", "магазин", 0.11, 3.77]]  # узел, текст, высота букв, место

var _heights: Image


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	var at := CROSSING + TO_SHOP * BACK
	var shop := Node3D.new()
	shop.name = "Shop"
	shop.set_script(load("res://scripts/shop.gd"))
	shop.set("window", load("res://assets/materials/shop_window.tres"))
	shop.rotation.y = snappedf(atan2(-TO_SHOP.x, -TO_SHOP.y), 0.001)
	var level := -INF  # пол ровный, поэтому по самой высокой точке земли перед фасадом
	for x: float in [-4.5, -2.25, 0.0, 2.25, 4.5]:
		for z: float in [0.0, 1.0, 2.0, 3.0]:
			var p := at + _turn(Vector2(x, z), shop.rotation.y)
			var h := _height(p)
			if z == 3.0 or z == 0.0:
				print("земля ", x, " ", z, " ", h)
			level = maxf(level, h)
	shop.position = Vector3(at.x, snappedf(level, 0.001), at.y)
	var model := (load(MODEL) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	_add(shop, model, "Здание")
	for row: Array in SIGN:
		var text := TextMesh.new()
		text.text = row[1]
		text.font_size = 64
		text.pixel_size = row[2] / 46.0
		text.depth = 0.0
		text.material = load("res://assets/materials/metal_dark.tres")
		var node := MeshInstance3D.new()
		node.mesh = text
		node.position = Vector3(-2.76, row[3], 0.066)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 90.0
		_add(shop, node, row[0])
	var light := OmniLight3D.new()
	light.position = Vector3(2.6, 2.3, 1.1)
	light.light_color = Color(0.88, 0.95, 1.0)
	light.light_energy = 1.6
	light.omni_range = 6.5
	light.visible = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	_add(shop, light, "СветВитрины")
	var scene := PackedScene.new()
	scene.pack(shop)
	print(SCENE, " ", shop.position, " ", error_string(ResourceSaver.save(scene, SCENE)))
	shop.free()
	quit()


func _turn(p: Vector2, yaw: float) -> Vector2:
	return Vector2(p.x * cos(yaw) + p.y * sin(yaw), -p.x * sin(yaw) + p.y * cos(yaw))


func _add(shop: Node, node: Node, title: String) -> void:
	node.name = title
	shop.add_child(node, true)
	node.owner = shop


func _height(p: Vector2) -> float:
	var i := floori(p.x)
	var j := floori(p.y)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, p.x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, p.x - i)
	return lerpf(near, far, p.y - j)
