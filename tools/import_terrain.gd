extends SceneTree
## Импортирует raw_data/height.r16 и raw_data/color.png в регионы Terrain3D.
## Запуск из корня проекта: godot --headless --script res://tools/import_terrain.gd
## Внимание: перезаписывает world/terrain, ручные правки рельефа пропадут.

const SIZE := 4096
const HEIGHT_RANGE := Vector2(-50.0, 150.0)
const OUTPUT := "res://world/terrain"


func _initialize() -> void:
	_import.call_deferred()


func _import() -> void:
	var terrain := Terrain3D.new()
	root.add_child(terrain)
	terrain.region_size = Terrain3D.SIZE_512
	var images: Array[Image] = []
	images.resize(Terrain3DRegion.TYPE_MAX)
	images[Terrain3DRegion.TYPE_HEIGHT] = Terrain3DUtil.load_image(
			ProjectSettings.globalize_path("res://raw_data/height.r16"),
			ResourceLoader.CACHE_MODE_IGNORE, HEIGHT_RANGE, Vector2i(SIZE, SIZE))
	images[Terrain3DRegion.TYPE_COLOR] = Terrain3DUtil.load_image(
			ProjectSettings.globalize_path("res://raw_data/color.png"), ResourceLoader.CACHE_MODE_IGNORE)
	terrain.data.import_images(images, Vector3(-SIZE / 2.0, 0.0, -SIZE / 2.0))
	terrain.data.save_directory(OUTPUT)
	if FileAccess.file_exists("res://tools/relief/applied.txt"):
		DirAccess.remove_absolute("res://tools/relief/applied.txt")  # земля снова без мелкого рельефа
	print("Регионов: %d, высота в (0, 0): %.2f м" % [
			terrain.data.get_region_count(), terrain.data.get_height(Vector3.ZERO)])
	terrain.queue_free()
	quit()
