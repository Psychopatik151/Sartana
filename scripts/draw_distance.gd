class_name DrawDistance
## Прячет мелкие предметы вдали и убирает тени у тонких: на экране их не видно, а видеокарта на них тратится.
## Работает сам для всего, что стоит на карте. Если у предмета дальность уже задана в инспекторе, она главнее.

## Размер предмета в метрах и с какого расстояния он пропадает. Крупнее последнего видно всегда.
const RANGES := [[0.35, 45.0], [0.8, 80.0], [1.6, 130.0], [3.0, 200.0]]
const THIN := 0.07  # м, у прутьев и реек тоньше этого своей тени нет


static func apply(world: Node) -> void:
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		# люди, машины и светящиеся лампы должны быть видны издалека
		if not node.mesh or node.skin or node.find_parent("Столбы") or _moves(node) or _glows(node):
			continue
		var box := (node.global_basis.get_scale().abs() * node.mesh.get_aabb().size)
		var sides := [box.x, box.y, box.z]
		sides.sort()
		if sides[1] < THIN:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.visibility_range_end > 0.0:
			continue
		for step: Array in RANGES:
			if sides[2] < step[0]:
				node.visibility_range_end = step[1]
				break


static func _moves(node: Node) -> bool:
	while node:
		if node is RigidBody3D or node is CharacterBody3D or node is VehicleBody3D:
			return true
		node = node.get_parent()
	return false


static func _glows(node: MeshInstance3D) -> bool:
	for i in node.mesh.get_surface_count():
		var material := node.get_active_material(i) as BaseMaterial3D
		if material and material.emission_enabled:
			return true
	return false
