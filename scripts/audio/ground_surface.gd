class_name GroundSurface
## Узнаёт, что под ногами или под колёсами: asphalt, gravel, grass или soil.
##
## Поверхность видна по материалу сетки под ногами, например asphalt_worn или gravel, а если по нему
## не понять, то по имени узла. Новые дороги с такими материалами зазвучат сами.
## На рельефе смотрим на раскраску: серая полоса это асфальт дороги, зелёная земля трава, остальная грунт.
## Любая другая опора твёрдая.

const NAMES := {"asphalt": &"asphalt", "paving": &"asphalt", "gravel": &"gravel", "grass": &"grass", "soil": &"soil",
		"sand": &"soil", "turf": &"grass", "dirt": &"soil"}
const ROAD_BRIGHTNESS := 0.45  # дороги на карте цвета тёмно-серые


static func under(body: CollisionObject3D, height := 0.5, depth := 1.0) -> StringName:
	var from := body.global_position + Vector3.UP * height
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (height + depth), 1, [body.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return &"soil"
	if hit.collider is Terrain3D:
		var color: Color = hit.collider.data.get_color(hit.position)
		if color.v < ROAD_BRIGHTNESS and color.s < 0.1:
			return &"asphalt"
		return &"grass" if color.g > color.r else &"soil"
	var node := hit.collider as Node
	var titles := [_material_name(node)]
	while node and titles.size() < 4:
		titles.append(String(node.name))
		node = node.get_parent()
	for title: String in titles:
		for key: String in NAMES:
			if key in title.to_lower():
				return NAMES[key]
	return &"asphalt"


## Имя материала сетки, к которой относится опора: сетка это родитель или единственная соседка опоры.
static func _material_name(support: Node) -> String:
	var parent := support.get_parent()
	var meshes := [parent] if parent is MeshInstance3D else parent.get_children().filter(
			func(child: Node) -> bool: return child is MeshInstance3D)
	if meshes.size() != 1 or meshes[0].mesh == null or meshes[0].mesh.get_surface_count() != 1:
		return ""
	var material: Material = meshes[0].get_active_material(0)
	return material.resource_path.get_file() if material else ""
