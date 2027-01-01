extends SceneTree
## Собирает assets/audio/zones.png: где посёлок (красный канал), где деревья (зелёный), 16 м на пиксель.
## Берёт раскраску рельефа, цвета те же, что в tools/build_maps.py.
## Запуск: godot --headless --script res://tools/audio/build_zones.gd

const SIZE := 1024  # 4 м на пиксель, потом уменьшается до 256
const VILLAGE: Array[Color] = [Color8(146, 140, 104), Color8(196, 176, 156), Color8(92, 92, 94)]
const TREES: Array[Color] = [Color8(72, 96, 54), Color8(88, 116, 62)]
const STREET := Rect2(230, 40, 330, 480)  # у школы земля раскрашена по снимкам, там всегда посёлок


func _init() -> void:
	var zones := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for x in 8:
		for z in 8:
			var region: Resource = load("res://world/terrain/terrain3d%s%s.res" % [_part(x - 4), _part(z - 4)])
			var colors: Image = region.get("color_map").duplicate()
			if colors.is_compressed():
				colors.decompress()
			for i in 128:
				for j in 128:
					var at := Vector2i(x * 128 + i, z * 128 + j)
					var color := colors.get_pixel(i * 4, j * 4)
					var inside := STREET.has_point(Vector2(at) * 4.0 - Vector2(2048, 2048))
					zones.set_pixelv(at, Color(1.0 if inside or _near(color, VILLAGE) else 0.0,
							1.0 if _near(color, TREES) else 0.0, 0.0))
	zones.resize(64, 64, Image.INTERPOLATE_TRILINEAR if zones.generate_mipmaps() == OK else Image.INTERPOLATE_BILINEAR)
	zones.resize(256, 256, Image.INTERPOLATE_CUBIC)
	zones.clear_mipmaps()
	zones.save_png("res://assets/audio/zones.png")
	quit()


func _part(index: int) -> String:
	return "_%02d" % index if index >= 0 else "-%02d" % -index


func _near(color: Color, palette: Array[Color]) -> bool:
	return palette.any(func(item: Color) -> bool:
		return maxf(absf(color.r - item.r), maxf(absf(color.g - item.g), absf(color.b - item.b))) < 0.03)
