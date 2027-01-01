class_name GroundSurface
## Узнаёт, что под ногами или под колёсами: asphalt, gravel, grass или soil.
##
## У дорог и тротуаров поверхность видна по имени сетки: в нём есть asphalt, paving или gravel.
## На рельефе смотрим на раскраску: серая полоса это асфальт дороги, зелёная земля трава, остальная грунт.
## Любая другая опора твёрдая.

const NAMES := {"asphalt": &"asphalt", "paving": &"asphalt", "gravel": &"gravel", "grass": &"grass", "soil": &"soil",
		"sand": &"soil"}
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
	for i in 3:
		if node == null:
			break
		var title := String(node.name).to_lower()
		for key: String in NAMES:
			if key in title:
				return NAMES[key]
		node = node.get_parent()
	return &"asphalt"
