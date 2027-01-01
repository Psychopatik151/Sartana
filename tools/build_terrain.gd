extends SceneTree
## Переносит высоты и цвет из raw_data/roads в рельеф Terrain3D. Запуск из корня проекта
## после tools/build_roads.py build:
##     godot --headless --script res://tools/build_terrain.gd
## Внимание: ручные правки рельефа в изменённых кусках пропадут.

const SIZE := 4096
const REGION := 512


func _initialize() -> void:
	var heights := FileAccess.get_file_as_bytes("res://raw_data/roads/height.f32")
	var colors := FileAccess.get_file_as_bytes("res://raw_data/roads/color.rgb")
	var whole_height := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights)
	var whole_color := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, colors)
	whole_color.convert(Image.FORMAT_RGBA8)
	var saved := 0
	for rx in range(-4, 4):
		for rz in range(-4, 4):
			var path := "res://world/terrain/terrain3d%s%s.res" % [_part(rx), _part(rz)]
			var region: Terrain3DRegion = load(path)
			var area := Rect2i(rx * REGION + SIZE / 2, rz * REGION + SIZE / 2, REGION, REGION)
			var height_map := whole_height.get_region(area)
			var color_map := whole_color.get_region(area)
			for z in REGION:  # в прозрачности хранится шероховатость
				for x in REGION:
					var c := color_map.get_pixel(x, z)
					color_map.set_pixel(x, z, Color(c, 128.0 / 255.0))
			if region.height_map.get_data() == height_map.get_data():
				continue
			color_map.generate_mipmaps()
			region.height_map = height_map
			region.color_map = color_map
			region.calc_height_range()
			if ResourceSaver.save(region, path, ResourceSaver.FLAG_COMPRESS) != OK:
				push_error("не сохранился " + path)
			saved += 1
	print("кусков рельефа изменено: ", saved)
	quit()


func _part(i: int) -> String:
	return "-%02d" % -i if i < 0 else "_%02d" % i
