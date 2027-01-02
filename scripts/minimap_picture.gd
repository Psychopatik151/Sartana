class_name MinimapPicture
extends SubViewport
## Снимок посёлка сверху для мини-карты. Землю берёт с рельефа, дороги, дома и деревья из самой сцены,
## поэтому всё, что добавили или передвинули на карте, появляется здесь само.
## Рисуется один раз и заново только когда герой далеко ушёл, так что в обычном кадре ничего не стоит.

const ROAD := Color("e9dfc6")
const WALK := Color("c3b594")
const DIRT := Color("b29a70")
const TURF := Color("5f8a45")
const PAINT := Color("fffdf5")
const BUILDING := Color("8d8278")
const TREE := Color("55753c")
const SHADE := Color("57533f")
const OUTSIDE := Color("3c4438")

enum Layer { GROUND, SURFACE, WALK, ROAD, PAINT, SHADE, BUILDING, TREE }

## Чем становится материал на мини-карте: начало имени файла, слой, цвет. Побеждает первое совпадение.
const RULES := [
	["asphalt_walk", Layer.WALK, WALK],
	["asphalt", Layer.ROAD, ROAD],
	["paving", Layer.WALK, WALK],
	["tile_", Layer.WALK, WALK],
	["kerb", Layer.WALK, WALK],
	["concrete_old", Layer.SURFACE, DIRT],
	["gravel", Layer.SURFACE, DIRT],
	["dirt", Layer.SURFACE, DIRT],
	["sand", Layer.SURFACE, DIRT],
	["turf", Layer.SURFACE, TURF],
	["pitch", Layer.SURFACE, TURF],
	["lawn", Layer.SURFACE, TURF],
	["paint_worn", Layer.PAINT, PAINT],
	["roof_metal_red", Layer.BUILDING, Color("a85f49")],
	["roof_metal_green", Layer.BUILDING, Color("64796a")],
	["roof_metal_brown", Layer.BUILDING, Color("87604a")],
	["roof", Layer.BUILDING, Color("77726c")],
	["slate", Layer.BUILDING, Color("8b8379")],
	["school_slate", Layer.BUILDING, Color("a06a50")],
	["school_roof", Layer.BUILDING, Color("a06a50")],
	["museum_roof", Layer.BUILDING, Color("6e3034")],
	["museum_metal", Layer.BUILDING, Color("6e3034")],
	["whitewash", Layer.BUILDING, Color("a9a294")],
	["leaves", Layer.TREE, TREE],
]
const SKIP := ["wires", "gas_pipe"]  # провода и трубы сверху не рисуются
const HOUSE_SIZE := Vector3(4.0, 2.2, 4.0)  # крупнее этого предмет с незнакомым материалом считается домом
const STREET_SIZE := 60.0  # м, а если он длиннее во все стороны, это не дом, а кусок целой улицы
const SHADE_SHIFT := Vector2(1.3, 1.6)  # м

const FLAT := preload("res://assets/shaders/minimap_flat.gdshader")

var centre := Vector2.INF  # середина снимка в мире, x и z
var span := 512.0  # сторона снимка, м

var _materials := {}
var _piles := {}  # слой и цвет, к ним SurfaceTool
var _crowns: Array[Transform3D] = []
var _things := Node3D.new()

@onready var _camera: Camera3D = $Camera3D
@onready var _ground: MeshInstance3D = $Ground


## Собирает снимок по сцене world. Если карта изменилась прямо во время игры, вызовите ещё раз.
func build(world: Node, terrain: Terrain3D) -> void:
	_use_terrain(terrain)
	_things.queue_free()
	_things = Node3D.new()
	_crowns.clear()
	_collect(world)
	_lay_out()
	_plant_crowns()
	add_child(_things)
	centre = Vector2.INF


## Следит, чтобы круг радиусом reach вокруг at помещался в снимок. true, если снимок обновился.
func cover(at: Vector2, reach: float) -> bool:
	var wanted := maxf(512.0, reach * 3.2)
	if is_equal_approx(span, wanted) and centre != Vector2.INF \
			and maxf(absf(at.x - centre.x), absf(at.y - centre.y)) + reach < span * 0.5:
		return false
	centre = at
	span = wanted
	_camera.size = span
	_camera.position = Vector3(at.x, 1500.0, at.y)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func _use_terrain(terrain: Terrain3D) -> void:
	var material: ShaderMaterial = _ground.material_override
	var id := material.get_rid()
	var data := terrain.data
	material.set_shader_parameter("region_size", float(terrain.region_size) * terrain.vertex_spacing)
	material.set_shader_parameter("region_map", data.get_region_map())
	material.set_shader_parameter("road", ROAD)
	material.set_shader_parameter("building", BUILDING)
	material.set_shader_parameter("outside", OUTSIDE)
	material.set_shader_parameter("shade", SHADE)
	RenderingServer.material_set_param(id, "colors", data.get_color_maps_rid())


func _collect(node: Node) -> void:
	if node is CanvasLayer or node is Viewport or node is VehicleBody3D or node is CharacterBody3D \
			or node is Npc or node is Transport or node is Terrain3D or node == _things:
		return
	if node is Node3D and not node.visible:
		return
	if node is MeshInstance3D and node.mesh and not SKIP.any(func(part: String) -> bool: return node.name.begins_with(part)):
		_add(node)
	for child in node.get_children():
		_collect(child)


func _add(source: MeshInstance3D) -> void:
	var mesh := source.mesh
	var rules: Array = []
	var best: Array = []
	for i in mesh.get_surface_count():
		var rule := _rule(source.get_active_material(i))
		rules.append(rule)
		if rule and (best.is_empty() or rule[1] > best[1]):
			best = rule
	var box := source.global_transform * source.get_aabb()
	if best.is_empty():
		if box.size.x < HOUSE_SIZE.x or box.size.y < HOUSE_SIZE.y or box.size.z < HOUSE_SIZE.z \
				or minf(box.size.x, box.size.z) > STREET_SIZE:
			return
		best = ["", Layer.BUILDING, BUILDING]
	if best[1] == Layer.TREE:
		# листья вблизи это плоские карточки, сверху дерево проще показать кругом
		_crowns.append(Transform3D(Basis.from_scale(Vector3(box.size.x, 1.0, box.size.z) * 0.85), box.get_center()))
		return
	for i in rules.size():
		# под крышей стен не видно, поэтому у дома хватает крыши
		var rule: Array = rules[i] if rules[i] else (best if best[0] == "" else [])
		if rule:
			_merge(source, i, rule[1], rule[2])


## Складывает всё одного цвета в одну сетку: снимок рисуется за пару десятков вызовов вместо двух тысяч.
func _merge(source: MeshInstance3D, surface: int, layer: Layer, color: Color) -> void:
	var key := [layer, color]
	if not _piles.has(key):
		_piles[key] = SurfaceTool.new()
	(_piles[key] as SurfaceTool).append_from(source.mesh, surface, source.global_transform)


func _lay_out() -> void:
	for key: Array in _piles:
		var mesh: ArrayMesh = (_piles[key] as SurfaceTool).commit()
		_show(mesh, _material(key[0], key[1]))
		if key[0] == Layer.BUILDING:
			_show(mesh, _material(Layer.SHADE, SHADE))
	_piles.clear()


func _show(mesh: Mesh, material: Material) -> void:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	_things.add_child(view)


func _rule(material: Material) -> Array:
	if material:
		var title := material.resource_path.get_file()
		for rule: Array in RULES:
			if title.begins_with(rule[0]):
				return rule
	return []


func _material(layer: Layer, color: Color) -> ShaderMaterial:
	var key := [layer, color]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = FLAT
		material.set_shader_parameter("color", color)
		material.set_shader_parameter("layer", float(layer))
		material.set_shader_parameter("shift", SHADE_SHIFT if layer == Layer.SHADE else Vector2.ZERO)
		material.set_shader_parameter("relief", 0.9 if layer == Layer.BUILDING else (0.5 if layer == Layer.TREE else 0.0))
		_materials[key] = material
	return _materials[key]


func _plant_crowns() -> void:
	if _crowns.is_empty():
		return
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 12
	ball.rings = 4
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.mesh = ball
	crowns.instance_count = _crowns.size()
	for i in _crowns.size():
		crowns.set_instance_transform(i, _crowns[i])
	var view := MultiMeshInstance3D.new()
	view.multimesh = crowns
	view.material_override = _material(Layer.TREE, TREE)
	_things.add_child(view)
