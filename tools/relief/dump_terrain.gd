extends SceneTree
## Шаг 0 рельефа: выгружает нынешнюю землю в raw_data/relief/before.f32 и before.png.
## Запуск: godot --headless --script res://tools/relief/dump_terrain.gd

const OUT := "res://raw_data/relief/"
const REGION := 512


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var height := Image.create_empty(REGION * 8, REGION * 8, false, Image.FORMAT_RF)
	var color := Image.create_empty(REGION * 8, REGION * 8, false, Image.FORMAT_RGBA8)
	for x in range(-4, 4):
		for z in range(-4, 4):
			var region: Terrain3DRegion = load("res://world/terrain/terrain3d%s%s.res" % [_part(x), _part(z)])
			var at := Vector2i(x + 4, z + 4) * REGION
			height.blit_rect(region.height_map, Rect2i(0, 0, REGION, REGION), at)
			var part: Image = region.color_map.duplicate()
			part.clear_mipmaps()
			color.blit_rect(part, Rect2i(0, 0, REGION, REGION), at)
	FileAccess.open(OUT + "before.f32", FileAccess.WRITE).store_buffer(height.get_data())
	color.save_png(OUT + "before.png")
	quit()


func _part(i: int) -> String:
	return "-%02d" % -i if i < 0 else "_%02d" % i
