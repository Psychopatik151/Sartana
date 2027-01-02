class_name StreetDetails
extends Node3D
## Расставляет мелочи по улицам: камни, траву, мусор, доски, трубы и тарелки на домах, деревья вокруг дальних домов.
## Место решает земля под ногами: трава растёт на земле и вдоль заборов, мусор копится у стен и бордюров,
## середина дороги чистая. Размер, поворот и оттенок у каждого предмета свой. Случай один и тот же при каждом запуске.

const AREA := Rect2(215, 215, 260, 230)
const TREES_AREA := Rect2(60, -60, 640, 640)
const CELL := 24.0
const STEP := 0.95
const GROUND_KINDS := {&"grass": 1, &"soil": 2, &"gravel": 3, &"asphalt": 4}
const TREES := ["tree_cherry", "tree_apricot", "tree_walnut", "tree_acacia", "tree_poplar", "bush_a", "bush_lilac"]
const MODELS := {"clump": "grass_clump", "tall": "weeds_tall", "shrub": "bush_a"}  # трава и кусты, что уже есть в игре
const FAR := {"clump": 60.0, "tall": 75.0, "shrub": 220.0, "pebbles": 22.0, "butts": 12.0, "leaves": 34.0, "bottle": 30.0, "can": 26.0, "paper": 38.0, "packet": 22.0, "twig": 30.0, "brick": 45.0, "stone_0": 55.0, "stone_1": 55.0, "stone_2": 55.0,
		"tuft": 42.0, "dandelion": 32.0, "weed": 60.0, "stalks": 70.0, "plank": 80.0, "bucket": 70.0, "crate": 80.0, "tyre": 90.0, "pallet": 100.0, "pipe": 120.0, "dish": 130.0, "cooler": 130.0, "meter": 70.0}
const STONE := [Color(0.9, 0.88, 0.84), Color(1.15, 1.1, 1.0), Color(0.75, 0.74, 0.74), Color(1.0, 0.9, 0.76)]
const GREEN := [Color(1, 1, 1), Color(1.15, 1.02, 0.8), Color(0.82, 0.95, 0.85), Color(1.2, 1.05, 0.8)]
const LAWN := [Color(1, 1, 1), Color(0.86, 0.92, 0.84), Color(1.12, 1.04, 0.82), Color(1.2, 1.05, 0.7)]
const BRIGHT := [Color(0.6, 0.08, 0.06), Color(0.08, 0.16, 0.4), Color(0.75, 0.72, 0.66), Color(0.1, 0.3, 0.14), Color(0.7, 0.5, 0.08)]
const PIPES := [Color(0.5, 0.5, 0.48), Color(0.28, 0.16, 0.1), Color(0.68, 0.67, 0.62), Color(0.18, 0.24, 0.2)]

var terrain: Terrain3D
var street: Node3D
var placed := 0
var budget := 6000  # мкс за кадр на расстановку, чтобы игра не замирала при запуске
var ready_all := false

var _rng := RandomNumberGenerator.new()
var _patches := FastNoiseLite.new()
var _heaps := {}  # "сетка|ячейка" -> [места, цвета]
var _space: PhysicsDirectSpaceState3D


func _ready() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rng.seed = 2008
	_patches.seed = 5
	_patches.frequency = 0.11
	_space = get_world_3d().direct_space_state
	await _scatter_ground()
	_dress_houses()
	_paint_repeats()
	_build(DetailKit.new().build())
	_plant_far_trees()
	ready_all = true


# --- Земля -----------------------------------------------------------------------------------------------------

func _scatter_ground() -> void:
	var x := AREA.position.x
	var started := Time.get_ticks_usec()
	while x < AREA.end.x:
		var z := AREA.position.y
		while z < AREA.end.y:
			_settle(Vector2(x + _rng.randf_range(-0.5, 0.5), z + _rng.randf_range(-0.5, 0.5)) * 1.0)
			z += STEP
			if Time.get_ticks_usec() - started > budget:
				await get_tree().physics_frame
				started = Time.get_ticks_usec()
		x += STEP


func _settle(at: Vector2) -> void:
	var patch := _patches.get_noise_2dv(at)
	var weedy := patch > 0.12  # трава и мусор лежат кучками, между ними голая земля
	if _rng.randf() > (0.95 if weedy else 0.16):
		return
	var ground := terrain.data.get_height(Vector3(at.x, 0, at.y))
	if not is_finite(ground):
		return
	var hit := _ray(Vector3(at.x, ground + 9.0, at.y), Vector3(at.x, ground - 1.0, at.y))
	var spot := Vector3(at.x, ground, at.y)
	var up := Vector3.UP
	var kind := &""
	if not hit.is_empty() and not hit.collider is Terrain3D:
		if hit.position.y > ground + 0.45 or hit.normal.y < 0.9:
			return  # крыша, забор, машина
		spot = hit.position
		up = hit.normal
		kind = _kind_of(hit.collider)
	else:
		up = terrain.data.get_normal(spot)
		if not up.is_finite():
			up = Vector3.UP
		var tone := terrain.data.get_color(spot)
		kind = &"asphalt" if tone.v < 0.45 and tone.s < 0.1 else (&"grass" if tone.g > tone.r else &"soil")
	var wall := _wall_near(spot)
	var luck := _rng.randf()
	match kind:
		&"asphalt":
			# на асфальте мелочи только с краю: у стены, забора или бордюра
			if wall.x > 1.3 and not _edge_near(spot):
				return
			if luck < 0.3: _drop("leaves", spot, up, 0.7, 1.4, [Color(1, 1, 1), Color(1.2, 1.05, 0.8), Color(0.75, 0.75, 0.75)])
			elif luck < 0.55: _drop("pebbles", spot, up, 0.7, 1.5, STONE)
			elif luck < 0.67: _drop("tuft", spot, up, 0.4, 0.8, GREEN)
			elif luck < 0.74: _drop("butts", spot, up, 0.9, 1.1, [Color.WHITE])
			elif luck < 0.765: _drop("paper", spot, up, 0.7, 1.3, [Color.WHITE, Color(0.9, 0.82, 0.66)])
			elif luck < 0.785: _drop("can", spot, up, 1, 1, BRIGHT)
			elif luck < 0.8: _drop("bottle", spot, up, 1, 1.15, [Color.WHITE, Color(1.8, 1.0, 0.6), Color(2.2, 2.2, 2.2)])
			elif luck < 0.82: _drop("packet", spot, up, 1, 1, BRIGHT)
		_:
			var near := wall.x < 1.1
			if kind != &"gravel" and weedy and luck < 0.3: _drop("clump", spot, up, 0.8, 1.7, LAWN)
			elif kind != &"gravel" and (weedy and luck < 0.44 or near and luck < 0.4): _drop("tall", spot, up, 0.45, 1.0, LAWN)
			elif weedy and patch > 0.3 and not near and luck < 0.452 and _open_land(spot): _drop("shrub", spot, up, 0.35, 0.8, LAWN)
			elif luck < 0.6: _drop("tuft", spot, up, 0.8, 1.7, GREEN)
			elif luck < 0.64: _drop("weed", spot, up, 0.5, 1.0, GREEN)
			elif luck < 0.68: _drop("stalks", spot, up, 0.5, 1.0, [Color.WHITE, Color(0.85, 0.95, 0.75), Color(1.1, 0.95, 0.8)])
			elif luck < 0.71 and kind == &"grass": _drop("dandelion", spot, up, 0.8, 1.3, [Color.WHITE])
			elif luck < 0.8: _drop("pebbles", spot, up, 0.8, 1.8, STONE)
			elif luck < 0.865: _drop("stone_%d" % _rng.randi_range(0, 2), spot, up, 0.07, 0.3, STONE, 0.1)
			elif luck < 0.91: _drop("leaves", spot, up, 0.8, 1.5, [Color.WHITE, Color(1.15, 1.0, 0.8)])
			elif luck < 0.93: _drop("twig", spot, up, 0.6, 1.4, [Color.WHITE, Color(1.3, 1.25, 1.2)])
			elif luck < 0.94: _drop("brick", spot, up, 0.8, 1.05, [Color.WHITE, Color(1.3, 1.5, 1.6), Color(0.8, 0.8, 0.8)])
			elif luck < 0.946: _drop("bottle", spot, up, 1, 1.15, [Color.WHITE, Color(1.8, 1.0, 0.6)])
			elif (near or weedy) and luck < 0.956: _drop("plank", spot, up, 0.6, 1.3, [Color.WHITE, Color(0.75, 0.75, 0.78), Color(1.2, 1.1, 0.9)])
			elif (near or weedy) and luck < 0.96: _drop("tyre", spot, up, 0.9, 1.1, [Color.WHITE, Color(1.7, 1.6, 1.5)])
			elif (near or weedy) and luck < 0.963: _drop("bucket", spot, up, 0.9, 1.1, BRIGHT)
			elif (near or weedy) and luck < 0.966: _drop("pallet", spot, up, 1, 1, [Color.WHITE, Color(0.7, 0.7, 0.72)])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## Насколько близко стена или забор и в какую сторону (угол).
func _wall_near(spot: Vector3) -> Vector2:
	var best := Vector2(99, 0)
	for i in 4:
		var way := Vector3(cos(i * PI / 2), 0, sin(i * PI / 2))
		var hit := _ray(spot + Vector3.UP * 0.35, spot + Vector3.UP * 0.35 + way * 1.5)
		if not hit.is_empty() and absf(hit.normal.y) < 0.4:
			var far: float = spot.distance_to(hit.position)
			if far < best.x:
				best = Vector2(far, i * PI / 2)
	return best


## Край дороги: рядом другая поверхность или перепад высоты.
func _edge_near(spot: Vector3) -> bool:
	for i in 4:
		var at := spot + Vector3(cos(i * PI / 2), 0, sin(i * PI / 2)) * 0.6
		var hit := _ray(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.5)
		if hit.is_empty() or hit.collider is Terrain3D or absf(hit.position.y - spot.y) > 0.05:
			return true
	return false


## Вокруг на полтора метра голая земля, ни дороги, ни бордюра.
func _open_land(spot: Vector3) -> bool:
	for i in 6:
		var at := spot + Vector3(cos(i * PI / 3), 0, sin(i * PI / 3)) * 1.5
		var hit := _ray(at + Vector3.UP * 3.0, at + Vector3.DOWN)
		if hit.is_empty() or not hit.collider is Terrain3D:
			return false
	return true


func _kind_of(support: Node) -> StringName:
	var title := GroundSurface._material_name(support)
	var node := support
	for i in 3:
		if node:
			title += " " + String(node.name)
			node = node.get_parent()
	for key: String in GroundSurface.NAMES:
		if key in title.to_lower():
			return GroundSurface.NAMES[key]
	return &"asphalt"


func _drop(title: String, at: Vector3, up: Vector3, small: float, big: float, tones: Array, sink := 0.0) -> void:
	var size := _rng.randf_range(small, big)
	var b := Basis(Quaternion(Vector3.UP, up.normalized())) * Basis(Vector3.UP, _rng.randf() * TAU)
	b = b.scaled_local(Vector3(size * _rng.randf_range(0.88, 1.12), size * _rng.randf_range(0.85, 1.15), size))
	_put(title, Transform3D(b, at - up * size * sink), tones)


func _put(title: String, at: Transform3D, tones: Array) -> void:
	var cell := Vector2i(floori(at.origin.x / CELL), floori(at.origin.z / CELL))
	var key := [title, cell]
	if not _heaps.has(key):
		_heaps[key] = [[], []]
	_heaps[key][0].append(at)
	var tone: Color = tones[_rng.randi() % tones.size()]
	var shift := _rng.randf_range(0.82, 1.15)
	_heaps[key][1].append(Color(tone.r * shift, tone.g * shift, tone.b * shift * _rng.randf_range(0.93, 1.05)))
	placed += 1


# --- Дома ------------------------------------------------------------------------------------------------------

## Трубы по углам, тарелки, кондиционеры и щитки. Стену находит луч, поэтому ничего не висит в воздухе.
func _dress_houses() -> void:
	for house: Node3D in street.get_node("Дома").get_children():
		var mesh := house as MeshInstance3D
		if not mesh:
			var inside := house.find_children("*", "MeshInstance3D", true, false)
			if inside.is_empty():
				continue
			mesh = inside[0]
		var box := mesh.get_aabb()
		if box.size.y < 2.5 or box.size.x < 4.0:
			continue
		_rng.seed = hash(String(house.get_path()))
		var pipe_tone: Array = [PIPES[_rng.randi() % PIPES.size()]]
		for side in 4:
			_dress_wall(house, mesh, box, side, pipe_tone)


func _dress_wall(house: Node3D, mesh: MeshInstance3D, box: AABB, side: int, pipe_tone: Array) -> void:
	var turn := Basis(Vector3.UP, side * PI / 2)
	var out := turn * Vector3.BACK
	var along := turn * Vector3.RIGHT
	var middle := box.get_center()
	var deep := absf(out.dot(box.size)) * 0.5 + 0.6
	var wide := absf(along.dot(box.size)) * 0.5
	var spots: Array = []
	var near := INF
	var t := -wide
	while t <= wide:
		var from := mesh.to_global(Vector3(middle.x, 1.9, middle.z) + along * t + out * deep)
		var to := mesh.to_global(Vector3(middle.x, 1.9, middle.z) + along * t)
		var hit := _ray(from, to)
		if not hit.is_empty() and house.is_ancestor_of(hit.collider):
			var far := from.distance_to(hit.position)
			near = minf(near, far)
			spots.append([t, far, hit.position, hit.normal])
		t += 0.25
	spots = spots.filter(func(s: Array) -> bool: return s[1] < near + 0.9)
	if spots.size() < 8:
		return
	for edge: Array in [spots[1], spots[-2]]:
		if _rng.randf() < 0.55:
			_hang_pipe(edge[2], edge[3], pipe_tone)
	if _rng.randf() < 0.3:
		_hang("dish", spots[_rng.randi_range(1, 3)], 1.0, [Color(0.85, 0.85, 0.83), Color(0.7, 0.7, 0.68), Color(0.62, 0.56, 0.48)], _rng.randf_range(0.8, 1.15))
	if _rng.randf() < 0.22:
		_hang("cooler", spots[-_rng.randi_range(3, 5)], 0.75, [Color.WHITE, Color(0.9, 0.87, 0.8)], 1.0)
	if side % 2 == 0 and _rng.randf() < 0.4:
		_hang("meter", spots[_rng.randi_range(3, 5)], -0.35, [Color(0.5, 0.52, 0.52), Color(0.3, 0.36, 0.42), Color(0.62, 0.58, 0.45)], 1.0)


func _facing(normal: Vector3) -> Basis:
	var out := Vector3(normal.x, 0, normal.z).normalized()
	return Basis(Vector3.UP.cross(out), Vector3.UP, out)


func _hang_pipe(at: Vector3, normal: Vector3, tone: Array) -> void:
	if absf(normal.y) > 0.3:
		return
	var b := _facing(normal)
	var foot := at + b.z * 0.09
	# труба идёт до карниза, а где карниза нет, до верха стены
	var top := 0.2
	while top < 5.0 and not _ray(foot + b.z * 0.3 + Vector3.UP * top, foot - b.z * 0.3 + Vector3.UP * top).is_empty():
		top += 0.15
	var eave := _ray(foot, foot + Vector3.UP * top)
	var head: float = eave.position.y if not eave.is_empty() else at.y + top - 0.12
	if head - at.y < 0.4:
		return
	var low := _ray(foot, foot + Vector3.DOWN * 4.0)
	var bottom: float = (low.position.y if not low.is_empty() else at.y - 1.9) + 0.12
	_put("pipe", Transform3D(b.scaled_local(Vector3(1, head - bottom, 1)), Vector3(foot.x, bottom, foot.z)), tone)


func _hang(title: String, spot: Array, lift: float, tones: Array, size: float) -> void:
	var normal: Vector3 = spot[3]
	if absf(normal.y) > 0.3:
		return
	var b := _facing(normal)
	# на этой высоте должна быть та же стена, а не окно в нише и не пустота
	for dx in [-0.3, 0.3]:
		var from: Vector3 = spot[2] + Vector3.UP * lift + b.x * dx + b.z * 0.5
		var hit := _ray(from, from - b.z * 0.54)
		if hit.is_empty():
			return
	_put(title, Transform3D(b.scaled_local(Vector3.ONE * size), spot[2] + Vector3.UP * lift), tones)


## Соседние дома больше не одного оттенка: у каждого свои рамы, двери и штукатурка.
func _paint_repeats() -> void:
	var tints := {}
	for house: Node3D in street.get_node("Дома").get_children():
		_rng.seed = hash(String(house.name) + "краска")
		var choice := _rng.randi_range(0, 3)
		if choice == 0:
			continue
		for node: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false) + ([house] if house is MeshInstance3D else []):
			for i in node.mesh.get_surface_count():
				var m := node.get_active_material(i) as StandardMaterial3D
				if not m:
					continue
				var title := m.resource_path.get_file().get_basename()
				if not (title.begins_with("plaster_") or title.begins_with("brick_") or title.begins_with("slate")):
					continue
				var key := [m, choice]
				if not tints.has(key):
					var tone: Color = [Color.WHITE, Color(0.9, 0.87, 0.8), Color(1.0, 0.95, 0.86), Color(0.84, 0.87, 0.9)][choice]
					var copy := m.duplicate() as StandardMaterial3D
					copy.albedo_color = m.albedo_color * tone
					tints[key] = copy
				_swaps.append([node, i, tints[key]])
	_apply_swaps()


var _swaps: Array = []


func _apply_swaps() -> void:
	for s: Array in _swaps:
		s[0].set_surface_override_material(s[1], s[2] if visible else null)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_apply_swaps()


# --- Сборка ----------------------------------------------------------------------------------------------------

func _build(kit: Dictionary) -> void:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.82
	paint.metallic_specular = 0.35
	var green := paint.duplicate() as StandardMaterial3D
	green.cull_mode = BaseMaterial3D.CULL_BACK
	for title: String in MODELS:
		kit[title] = _model(MODELS[title])
	for key: Array in _heaps:
		var own: bool = MODELS.has(key[0])
		_spread(kit[key[0]], _heaps[key][0], _heaps[key][1], FAR[key[0]], null if own else (green if key[0] in ["tuft", "weed", "stalks", "dandelion"] else paint), key[0] in ["pipe", "dish", "cooler", "tyre", "pallet", "crate", "bucket", "shrub"])
	_heaps.clear()


func _spread(mesh: Mesh, spots: Array, tones: Array, far: float, material: Material, shade: bool) -> void:
	var middle := Vector3.ZERO
	for spot: Transform3D in spots:
		middle += spot.origin / spots.size()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = not tones.is_empty()
	many.mesh = mesh
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(spots[i].basis, spots[i].origin - middle))
		if many.use_colors:
			many.set_instance_color(i, tones[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.position = middle
	node.visibility_range_end = far + CELL * 0.6
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shade else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


# --- Деревья вокруг дальних домов ------------------------------------------------------------------------------

func _plant_far_trees() -> void:
	_rng.seed = 77
	var busy := {}
	for group: String in ["Дома", "Деревья", "Дорога", "Школа", "Музей"]:
		for child: Node3D in street.get_node(group).get_children():
			busy[_plot(child.global_position)] = true
	# дальние дома слиты в большие куски, их места видны только по вершинам
	var yards := {}
	for piece: MeshInstance3D in street.get_node("ДомаНаФоне").get_children():
		for point in piece.mesh.get_faces():
			yards[_plot(piece.to_global(point))] = true
	busy.merge(yards)
	var groups := {}
	for yard: Vector2i in yards:
		for i in 1:
			var a := _rng.randf() * TAU
			var at := Vector3(yard.x, 0, yard.y) * 7.0 + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(8.0, 14.0)
			if not TREES_AREA.has_point(Vector2(at.x, at.z)) or busy.has(_plot(at)):
				continue
			busy[_plot(at)] = true
			at.y = terrain.data.get_height(at)
			if not is_finite(at.y):
				continue
			var tone := terrain.data.get_color(at)
			if tone.v < 0.45 and tone.s < 0.1:
				continue  # дорога
			var hit := _ray(at + Vector3.UP * 12.0, at + Vector3.DOWN)
			if not hit.is_empty() and not hit.collider is Terrain3D:
				continue
			var key := [TREES[_rng.randi() % TREES.size()], Vector2i(floori(at.x / 60.0), floori(at.z / 60.0))]
			if not groups.has(key):
				groups[key] = []
			var size := _rng.randf_range(0.7, 1.2)
			groups[key].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.88, 1.15), size)), at - Vector3.UP * 0.1))
	for key: Array in groups:
		_spread(_model(key[0]), groups[key], [], 420.0, null, false)
		placed += groups[key].size()


func _plot(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x / 7.0), roundi(at.z / 7.0))


func _model(title: String) -> Mesh:
	var scene: Node = (load("res://assets/models/vegetation/%s.glb" % title) as PackedScene).instantiate()
	var source: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := source.mesh
	scene.free()
	return mesh
