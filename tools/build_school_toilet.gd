extends SceneTree
## Собирает world/school_toilet.tscn: старый туалет на замке за школой №8, за ним бетонный блок и рюкзаки.
## Запуск из корня проекта после tools/models/build_toilet.py и импорта моделей:
##     godot --script res://tools/build_school_toilet.gd
## Без --headless: в этом режиме Godot не хранит положения копий MultiMesh.
## Ещё убирает траву улицы, которая росла бы сквозь порог и под ногами: меняет world/street/*.res.
## Печатает места школьников для world/npc_kurkchi.tscn. Деревья и вытоптанную траву делает build_school_green.gd.
## Внимание: перезаписывает сцену, ручные правки в ней пропадут.

const SCENE := "res://world/school_toilet.tscn"
const REGION := "res://world/terrain/terrain3d_00_00.res"
const MODEL := "res://assets/models/toilet/%s.glb"
## Как в build_school_green.gd: S метров вдоль стены корпуса с севера на юг, U метров от стены к дороге.
const WALL := [Vector2(450.9, 209.6), Vector2(476.8, 307.3)]
## Имя, модель, S, U, поворот в градусах: 0 лицом на юг, к школе.
const ITEMS := [
	["Туалет", "toilet_old", 15.7, 17.0, 0.0], ["БетонныйБлок", "concrete_block", 10.8, 17.3, 3.0],
	["Рюкзак", "school_bag_blue", 11.25, 18.45, 12.0], ["Рюкзак", "school_bag_black", 10.9, 16.25, 200.0],
]
## Сцена жителя, место относительно блока (на юг, к дороге), поворот, сидит ли.
const SENIORS := [
	["SeniorWhite", 0.75, 0.36, 0.0, true], ["SeniorTee", 0.75, -0.38, 0.0, true],
	["SeniorTrack", 2.0, 0.85, 205.0, false], ["SeniorGirl", 1.95, -0.75, 155.0, false],
]

var _heights: Image


func _initialize() -> void:
	_heights = (load(REGION) as Terrain3DRegion).height_map
	var along: Vector2 = (WALL[1] - WALL[0]).normalized()
	var out := Vector2(-along.y, along.x)
	var south := atan2(along.x, along.y)
	var root := Node3D.new()
	root.name = "SchoolToilet"
	var block: Node3D
	for item: Array in ITEMS:
		var p: Vector2 = WALL[0] + along * item[2] + out * item[3]
		var node: Node3D = (load(MODEL % item[1]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		node.position = Vector3(snappedf(p.x, 0.001), snappedf(_height(p), 0.001), snappedf(p.y, 0.001))
		node.rotation.y = snappedf(south + deg_to_rad(item[4]), 0.001)
		node.name = item[0]
		root.add_child(node, true)
		node.owner = root
		if item[1] == "concrete_block":
			block = node
	for person: Array in SENIORS:
		# в модели блока юг это +Z, а сторона дороги это -X
		var at := block.transform * Vector3(-person[2], 0, person[1])
		if not person[4]:
			at.y = _height(Vector2(at.x, at.z))
		print("%s position = Vector3(%.3f, %.3f, %.3f) rotation = Vector3(0, %.3f, 0)" % [person[0], at.x, at.y, at.z, wrapf(block.rotation.y + deg_to_rad(person[3]), -PI, PI)])
	_clear_street(along, out)
	var scene := PackedScene.new()
	scene.pack(root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	root.free()
	quit()


## Трава и бурьян из сцены улицы на месте туалета, блока и школьников.
func _clear_street(along: Vector2, out: Vector2) -> void:
	var street: Node3D = (load("res://world/street_kurkchi.tscn") as PackedScene).instantiate()
	for node: MultiMeshInstance3D in street.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := node.multimesh
		var file := multi.resource_path.get_file()
		if not (file.begins_with("grass") or file.begins_with("weeds")):
			continue
		var keep: Array[Transform3D] = []
		for i in multi.instance_count:
			var at := node.position + multi.get_instance_transform(i).origin
			var from := Vector2(at.x, at.z) - WALL[0]
			var spot := Vector2(from.dot(along), from.dot(out))
			var toilet := Rect2(14.0, 14.9, 4.2, 4.2).has_point(spot)
			if not toilet and spot.distance_to(Vector2(11.4, 17.3)) > 2.5:
				keep.append(multi.get_instance_transform(i))
		if keep.size() == multi.instance_count:
			continue
		print(file, " убрано ", multi.instance_count - keep.size())
		multi.instance_count = keep.size()
		for i in keep.size():
			multi.set_instance_transform(i, keep[i])
		ResourceSaver.save(multi, multi.resource_path, ResourceSaver.FLAG_COMPRESS)
	street.free()


func _height(p: Vector2) -> float:
	var i := floori(p.x)
	var j := floori(p.y)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, p.x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, p.x - i)
	return lerpf(near, far, p.y - j)
