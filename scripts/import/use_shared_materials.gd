@tool
extends EditorScenePostImport
## При импорте .glb заменяет материалы на общие из res://assets/materials с тем же именем.

const FOLDER := "res://assets/materials/%s.tres"


func _post_import(scene: Node) -> Object:
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if node.name in ["wires", "paint"]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in node.mesh.get_surface_count():
			var old := node.mesh.surface_get_material(i)
			if old == null or old.resource_path.begins_with("res://assets/materials"):  # сетка общая, уже готово
				continue
			var title := old.resource_name.get_slice(".", 0)
			if title == "slate" and "fence" in get_source_file():
				title = "slate_plain"  # у забора волна шифера есть в самой модели
			if ResourceLoader.exists(FOLDER % title):
				node.mesh.surface_set_material(i, load(FOLDER % title))
			else:
				push_warning("Нет общего материала %s для %s" % [title, get_source_file()])
	return scene
