class_name Breakables
extends Node3D
## Ворота и калитки, которые можно снести машиной. Замечает быструю машину за мгновение до удара,
## убирает целую створку и бросает вперёд её копию. Утром, когда рядом никого нет, ворота снова целые.
## Файлы карты не меняются, новые ворота подхватываются сами: по имени узла или файла модели.

signal broken(gate: Node3D, car: VehicleBody3D)

const NAMES := ["gate_", "wicket_", "калитка", "створка", "leaf"]
const NOT_GATES := ["столб", "post"]
const BREAK_SPEED := 5.0  # м/с, медленнее машина в ворота просто упрётся
const SLOW_BY := 0.16  # какую долю скорости отнимает створка
const REPAIR_HOUR := 7.0
const KEEP_AWAY := 25.0  # м, на глазах у героя ворота не чинятся

var _cars: Array[VehicleBody3D] = []
var _down: Array[Dictionary] = []
var _check := 0.0
var _day: DayCycle
var _sound := AudioStreamPlayer3D.new()


func _ready() -> void:
	_day = get_tree().get_first_node_in_group(&"day_cycle")
	_sound.stream = preload("res://assets/audio/car/gate.wav")
	_sound.unit_size = 12.0
	_sound.bus = &"Машина"
	add_child(_sound)
	for node: VehicleBody3D in get_parent().find_children("*", "VehicleBody3D", true, false):
		_cars.append(node)
	get_tree().node_added.connect(func(node: Node) -> void:
		if node is VehicleBody3D:
			_cars.append(node))


func _physics_process(delta: float) -> void:
	for car in _cars:
		if is_instance_valid(car) and not car.freeze and car.linear_velocity.length() > BREAK_SPEED:
			_look_ahead(car, delta)
	_check -= delta
	if _check <= 0.0 and not _down.is_empty():
		_check = 2.0
		_repair_old()


## Створка должна исчезнуть раньше, чем машина в неё упрётся, поэтому смотрим на два шага вперёд.
func _look_ahead(car: VehicleBody3D, delta: float) -> void:
	var motion := car.linear_velocity * delta * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.75, 1.0, 4.2)
	query.shape = box
	query.transform = Transform3D(car.global_basis, car.to_global(Vector3(0.0, 0.85, -0.2)) + motion)
	query.exclude = [car.get_rid()]
	query.collision_mask = 1
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 8):
		var body := hit.collider as PhysicsBody3D
		var gate := _gate_of(body)
		if gate:
			_knock_down(gate, body, car)


## Узел ворот, которому принадлежит тело, или null. Имя ищем у самого тела и у двух узлов над ним.
func _gate_of(body: PhysicsBody3D) -> Node3D:
	if not (body is StaticBody3D):  # сюда входят и подвижные створки AnimatableBody3D
		return null
	if body is Npc:
		return null
	var node: Node = body
	for i in 3:
		if not node is Node3D or node == get_parent():
			return null
		var title := (node.name + " " + node.scene_file_path.get_file()).to_lower()
		if NOT_GATES.any(func(word: String) -> bool: return title.contains(word)):
			return null
		if not _meshes(node).is_empty() and NAMES.any(func(word: String) -> bool: return title.contains(word)):
			# группа ворот целиком не падает, только то, в чём одна створка
			return node if node.find_children("*", "CollisionObject3D", true, false).size() <= 1 or node == body else null
		node = node.get_parent()
	return null


func _meshes(gate: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in [gate] + gate.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D and node.visible and node.mesh:
			meshes.append(node)
	return meshes


func _knock_down(gate: Node3D, body: PhysicsBody3D, car: VehicleBody3D) -> void:
	var meshes := _meshes(gate)
	var place := gate.global_transform
	var box := AABB()
	var panel := RigidBody3D.new()
	panel.mass = 45.0
	panel.collision_layer = 0
	panel.collision_mask = 1
	panel.continuous_cd = true
	for node in meshes:
		var copy := MeshInstance3D.new()
		copy.mesh = node.mesh
		copy.material_override = node.material_override
		for i in node.get_surface_override_material_count():
			copy.set_surface_override_material(i, node.get_surface_override_material(i))
		copy.transform = place.affine_inverse() * node.global_transform
		panel.add_child(copy)
		var part := copy.transform * node.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var bottom := maxf(box.position.y, 0.06)  # модели уходят под землю, упавшей створке это не нужно
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(maxf(box.size.x, 0.05), box.end.y - bottom, maxf(box.size.z, 0.05)) * 0.96
	shape.position = Vector3(box.get_center().x, (box.end.y + bottom) * 0.5, box.get_center().z)
	panel.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	panel.center_of_mass = shape.position
	panel.add_child(shape)
	panel.add_collision_exception_with(body)
	panel.add_collision_exception_with(car)
	add_child(panel)
	panel.global_transform = place
	panel.reset_physics_interpolation()
	var speed := car.linear_velocity
	var ahead := speed.normalized()
	# низ уходит вперёд быстрее верха: створку подсекает бампером
	panel.linear_velocity = speed * randf_range(0.75, 0.95) + Vector3.UP * minf(speed.length() * 0.14, 2.6)
	panel.angular_velocity = Vector3.UP.cross(ahead) * -minf(speed.length() * 0.25, 4.0) + Vector3.UP * randf_range(-1.5, 1.5)

	var layer := body.collision_layer
	body.collision_layer = 0
	gate.visible = false
	_down.append({"gate": gate, "body": body, "layer": layer, "panel": panel, "place": place.origin, "until": _next_morning()})
	_sound.global_position = panel.to_global(shape.position)
	_sound.pitch_scale = randf_range(0.9, 1.1)
	_sound.play()
	var loss := minf(speed.length() * SLOW_BY, 3.2)
	car.linear_velocity -= ahead * loss
	var damage: CarDamage = car.get("damage")
	if damage:
		var inward := car.global_basis.inverse() * -ahead
		var front := Vector3(clampf(car.to_local(_sound.global_position).x, -0.6, 0.6), 0.6, 1.75 if inward.z < 0.0 else -2.1)
		damage.hit(front, inward, loss + 1.0, 0.5)
	broken.emit(gate, car)


func _repair_old() -> void:
	var camera := get_viewport().get_camera_3d()
	for row in _down.duplicate():
		if _day and _day.total_minutes() < row.until:
			continue
		if camera and camera.global_position.distance_to(row.place) < KEEP_AWAY:
			continue
		repair(row)


func repair(row: Dictionary) -> void:
	_down.erase(row)
	if is_instance_valid(row.gate):
		row.gate.visible = true
		row.body.collision_layer = row.layer
	if is_instance_valid(row.panel):
		row.panel.queue_free()


func _next_morning() -> float:
	if not _day:
		return 0.0
	return _day.total_minutes() + fposmod(REPAIR_HOUR - _day.hour, 24.0) * 60.0
