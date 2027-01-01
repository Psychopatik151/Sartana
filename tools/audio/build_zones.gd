extends SceneTree
## Собирает assets/audio/zones.png: где посёлок (красный канал), где деревья (зелёный), 16 м на пиксель.
## Берёт раскраску рельефа, цвета те же, что в tools/build_maps.py.
## Запуск: godot --headless --script res://tools/audio/build_zones.gd

const CELLS := 64  # ячейка 64 м, потом карта плавно увеличивается до 256
const VILLAGE: Array[Color] = [Color8(146, 140, 104), Color8(92, 92, 94)]
const BUILDING: Array[Color] = [Color8(196, 176, 156)]
const TREES: Array[Color] = [Color8(72, 96, 54), Color8(88, 116, 62)]
const STREET := Rect2(160, 0, 430, 540)  # у школы земля раскрашена по снимкам, там всегда посёлок

var _regions := {}


func _init() -> void:
	var village := Image.create(CELLS, CELLS, false, Image.FORMAT_RF)
	var trees := village.duplicate() as Image
	for x in CELLS:
		for z in CELLS:
			var colors := _region(x / 8 - 4, z / 8 - 4)
			var home := 0.0
			var wood := 0.0
			for i in 256:
				var color := colors.get_pixel((x % 8) * 64 + i % 16 * 4, (z % 8) * 64 + i / 16 * 4)
				# На дачах земля не закрашена как посёлок, их выдают дома: хватает 5% площади
				home += 20.0 if _near(color, BUILDING) else 1.0 if _near(color, VILLAGE) else 0.0
				wood += 1.0 if _near(color, TREES) else 0.0
			var inside := STREET.has_point(Vector2(x, z) * 64.0 - Vector2(2016, 2016))
			village.set_pixel(x, z, Color(1.0 if inside else minf(home / 256.0, 1.0), 0, 0))
			trees.set_pixel(x, z, Color(minf(wood / 128.0, 1.0), 0, 0))  # лесополосы уже ячейки
	# Закрываем дыры внутри посёлка: парк, стадион, пруд
	village = _spread(_spread(_spread(_spread(village, true), true), false), false)
	var zones := Image.create(CELLS, CELLS, false, Image.FORMAT_RGB8)
	for x in CELLS:
		for z in CELLS:
			zones.set_pixel(x, z, Color(village.get_pixel(x, z).r, trees.get_pixel(x, z).r, 0.0))
	zones.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	zones.save_png("res://assets/audio/zones.png")
	quit()


func _region(x: int, z: int) -> Image:
	var path := "res://world/terrain/terrain3d%s%s.res" % [_part(x), _part(z)]
	if not _regions.has(path):
		var colors: Image = load(path).get("color_map").duplicate()
		if colors.is_compressed():
			colors.decompress()
		_regions[path] = colors
	return _regions[path]


## Каждая ячейка берёт наибольшее или наименьшее значение из соседних.
func _spread(from: Image, grow: bool) -> Image:
	var to := from.duplicate() as Image
	for x in CELLS:
		for z in CELLS:
			var value := from.get_pixel(x, z).r
			for i in 9:
				var at := Vector2i(x + i % 3 - 1, z + i / 3 - 1).clampi(0, CELLS - 1)
				value = maxf(value, from.get_pixelv(at).r) if grow else minf(value, from.get_pixelv(at).r)
			to.set_pixel(x, z, Color(value, 0, 0))
	return to


func _part(index: int) -> String:
	return "_%02d" % index if index >= 0 else "-%02d" % -index


func _near(color: Color, palette: Array[Color]) -> bool:
	return palette.any(func(item: Color) -> bool:
		return maxf(absf(color.r - item.r), maxf(absf(color.g - item.g), absf(color.b - item.b))) < 0.03)
