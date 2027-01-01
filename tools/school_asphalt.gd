extends RefCounted
## Асфальт у школы №8 для tools/build_gravel_road.gd: дорога за школой, дорожка вдоль стен и бордюры.
## Фигуры в метрах карты: x это X, y это Z.

## Оси школы, как в tools/models/build_school.py: первая вдоль фасада на юг, вторая от здания к улице Куркчі.
const CENTRE := Vector2(407.2, 278.17)
const YAW := -1.2501
## Корпуса школы: x0, x1, z0, z1.
const BLOCKS := [[-30.70, 29.98, 11.09, 22.83], [-24.62, 24.65, -11.82, 11.19], [-30.66, 30.04, -22.83, -11.72], [-33.65, -24.0, -6.95, 6.65], [24.0, 33.65, -6.95, 6.65]]
## Крыльца задних дверей: вокруг них дорожка шире. У боковых дверей плиты короче дорожки.
const PORCHES := [[17.76, 22.08, -25.09, -22.0], [-22.70, -18.38, -25.09, -22.0]]
const WIDTH := 6.0  # от стены до наружного края, у входа сохраняем плитку
const ROUND_PORCH := 1.0
const NICHE := 0.5  # узкие углы между корпусами заасфальтированы целиком
## Площадь перед школой и плитка у входа, в метрах от входа: вдоль фасада на юг и к улице.
const SQUARE := [-17.5, 18.0, 2.0, 30.0]
const ENTRANCE := [-6.0, 6.0, -1.0, 3.0]
const DOOR := Vector2(385.4, 285.0)
const ALONG := Vector2(0.3163, 0.9487)

const ROAD_HALF := 2.05  # проходит между столбами ворот
const ROAD_END := 299.5  # Z восточного конца асфальта, дальше щебень
const GATE := Vector2(424.2, 216.7)
const LIFT := 0.07
const LIFT_SQUARE := 0.04  # вровень с плиткой
const CELL := 1.0
const KERB_HALF := 0.06
const KERB_ROAD := 0.16  # верх бордюра над землёй
const KERB_WALK := 0.125
const KERB_LOW := 0.075  # утопленный: у ворот и на съездах
const STONE := 0.95
const RAMP := 3.0  # за сколько метров щебень поднимается к асфальту на съездах

var road: PackedVector2Array
var walk: PackedVector2Array  # внешний край дорожки у стен
var school: PackedVector2Array
var square: PackedVector2Array
var entrance: PackedVector2Array
var _height: Callable
var _old: Callable  # высота старой отмостки
var _rng := RandomNumberGenerator.new()


func _init(height: Callable, old: Callable, road_line: PackedVector2Array) -> void:
	_height = height
	_old = old
	_rng.seed = 37
	for b: Array in BLOCKS:
		school = _join(school, _rect(b))
	walk = Geometry2D.offset_polygon(school, WIDTH + NICHE, Geometry2D.JOIN_MITER)[0]
	walk = Geometry2D.offset_polygon(walk, -NICHE, Geometry2D.JOIN_MITER)[0]
	for p: Array in PORCHES:
		walk = _join(walk, Geometry2D.offset_polygon(_rect(p), ROUND_PORCH, Geometry2D.JOIN_MITER)[0])
	square = _yard(SQUARE)
	entrance = _yard(ENTRANCE)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in road_line.size():
		if road_line[i].y > ROAD_END + 0.01:
			break
		var side := (road_line[mini(i + 1, road_line.size() - 1)] - road_line[maxi(i - 1, 0)]).normalized().orthogonal() * ROAD_HALF
		left.append(road_line[i] + side)
		right.append(road_line[i] - side)
	# Заполняем двор до ближнего края проезда, включая оба крыльца.
	var along := Vector2(cos(YAW), -sin(YAW))
	var across := Vector2(-along.y, along.x)
	var start := float(BLOCKS[2][0]) - WIDTH
	var end := float(BLOCKS[2][1]) + WIDTH
	var yard := PackedVector2Array([CENTRE + along * start - across * 25.0])
	for i in range(1, right.size()):
		var offset := (right[i] - CENTRE).dot(along)
		if offset < start:
			continue
		if yard.size() == 1:
			var prev := (right[i - 1] - CENTRE).dot(along)
			yard.append(right[i - 1].lerp(right[i], inverse_lerp(prev, offset, start)))
		yard.append(right[i])
	yard.append(CENTRE + along * end - across * (22.83 + WIDTH))
	yard.append(CENTRE + along * end - across * 25.0)
	walk = _join(walk, yard)
	right.reverse()
	road = left + right


## Сколько метров от точки до асфальта, внутри него меньше нуля.
func distance(at: Vector2) -> float:
	var d := _signed(at, road)
	return minf(d, maxf(_signed(at, walk), -_signed(at, school)))


## Высота щебня y у съездов с асфальта: плавно подходит к его краю, чтобы машина не билась о ступеньку.
func ramp(at: Vector2, y: float, crossing: PackedVector2Array) -> float:
	var d := _signed(at, road)
	if d < -0.6 or d > RAMP:
		return y
	var wide := smoothstep(3.4, 2.5, _to_line(at, crossing))
	if at.y > ROAD_END - 1.0:
		wide = 1.0
	var edge := at
	for i in road.size():
		var q := Geometry2D.get_closest_point_to_segment(at, road[i], road[(i + 1) % road.size()])
		if i == 0 or q.distance_to(at) < edge.distance_to(at):
			edge = q
	return lerpf(y, _top(edge).y - (0.02 if d < 0.0 else 0.0), wide * smoothstep(RAMP, 0.1, d))


func road_mesh() -> Mesh:
	return _drape(road, [], "asphalt_worn")


func walk_mesh() -> Mesh:
	return _drape(walk, [school, entrance, square], "asphalt_walk")


## Бордюр дороги и дорожки. Дорожки из плитки у стыка проходят без камней, съезды на щебень утоплены.
func kerb_mesh(paths: Array, crossings: Array) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in road.size():
		var a := road[i]
		var b := road[(i + 1) % road.size()]
		if i == road.size() - 1:  # со стороны Жовтневой асфальт переходит в асфальт
			continue
		_edge(tool, a, b, road, func(p: Vector2) -> float:
			if _signed(p, walk) < 0.15:
				return 0.0
			if p.distance_to(GATE) < 4.2 or p.y < GATE.y or p.y > ROAD_END - 0.6:
				return KERB_LOW
			for line: PackedVector2Array in crossings:
				if _to_line(p, line) < 2.6:
					return KERB_LOW
			return KERB_ROAD)
	for i in walk.size():
		_edge(tool, walk[i], walk[(i + 1) % walk.size()], walk, func(p: Vector2) -> float:
			if _signed(p, square) < 0.25 or _signed(p, road) < 0.15:
				return 0.0
			for path: Array in paths:
				if _to_line(p, path[0]) < path[1] / 2.0 + 0.3:
					return 0.0
			return KERB_WALK)
	tool.generate_normals()
	tool.set_material(load("res://assets/materials/kerb_white.tres"))
	return tool.commit()


## Ряд камней вдоль стороны фигуры, снаружи от неё. Камни чуть разной длины и высоты.
func _edge(tool: SurfaceTool, a: Vector2, b: Vector2, shape: PackedVector2Array, top: Callable) -> void:
	var length := a.distance_to(b)
	var ahead := (b - a) / length
	var out := ahead.orthogonal()
	if Geometry2D.is_point_in_polygon((a + b) / 2.0 + out * 0.03, shape):
		out = -out
	var count := maxi(roundi(length / STONE), 1)
	for i in count:
		var from := a.lerp(b, i / float(count)) + ahead * 0.008 + out * KERB_HALF
		var to := a.lerp(b, (i + 1) / float(count)) - ahead * 0.008 + out * KERB_HALF
		if count > 1 or length > STONE * 0.8:  # на прямых углы закрыты целым камнем
			from -= ahead * (KERB_HALF * 2.0 if i == 0 else 0.0)
			to += ahead * (KERB_HALF * 2.0 if i == count - 1 else 0.0)
		var h: float = top.call((from + to) / 2.0)
		if h <= 0.0:
			continue
		h += _rng.randf_range(-0.012, 0.008)
		var slip := out * _rng.randf_range(-0.008, 0.008)
		var v := _rng.randf_range(0.0, 4.0)
		var n := from.distance_to(to)
		var rings: Array = []
		for p: Vector2 in [from + slip, to + slip]:
			var y := maxf(_height.call(p.x, p.y), _top(p - out * KERB_HALF).y - LIFT)
			var ring: Array[Vector3] = []
			for q: Vector2 in [Vector2(-KERB_HALF, -0.15), Vector2(-KERB_HALF + 0.01, h), Vector2(KERB_HALF - 0.01, h), Vector2(KERB_HALF, -0.15)]:
				var at := p + out * q.x
				ring.append(Vector3(at.x, y + q.y, at.y))
			rings.append(ring)
		for k in 3:
			var w: float = [0.0, 0.3, 0.42][k]
			var w1: float = [0.3, 0.42, 0.72][k]
			_quad(tool, [rings[0][k], rings[0][k + 1], rings[1][k + 1], rings[1][k]], [Vector2(v, w), Vector2(v, w1), Vector2(v + n, w1), Vector2(v + n, w)],
					[Vector3(-out.x, 0, -out.y), Vector3.UP, Vector3(out.x, 0, out.y)][k])
		for k in 2:
			_quad(tool, rings[k], [Vector2(v, 0), Vector2(v, 0.3), Vector2(v + 0.12, 0.3), Vector2(v + 0.12, 0)], Vector3(ahead.x, 0, ahead.y) * (k * 2 - 1))


## Кладёт фигуру на землю: режет на клетки и берёт высоту в каждой вершине. По краю бока до земли.
func _drape(shape: PackedVector2Array, holes: Array, material: String) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		box = box.expand(p)
	for i in range(floori(box.position.x / CELL), ceili(box.end.x / CELL)):
		for j in range(floori(box.position.y / CELL), ceili(box.end.y / CELL)):
			var cell := PackedVector2Array([Vector2(i, j) * CELL, Vector2(i + 1, j) * CELL, Vector2(i + 1, j + 1) * CELL, Vector2(i, j + 1) * CELL])
			var parts: Array = Geometry2D.intersect_polygons(shape, cell)
			for hole: PackedVector2Array in holes:
				var rest: Array = []
				for part: PackedVector2Array in parts:
					rest.append_array(Geometry2D.clip_polygons(part, hole))
				parts = rest
			for part: PackedVector2Array in parts:
				var index := Geometry2D.triangulate_polygon(part)
				for k in range(0, index.size(), 3):
					var t := [part[index[k]], part[index[k + 1]], part[index[k + 2]]]
					if (t[1] - t[0]).cross(t[2] - t[0]) < 0.0:  # лицом вверх
						t.reverse()
					for p: Vector2 in t:
						_vertex(tool, p, _top(p))
	for i in shape.size():
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		var out := (b - a).normalized().orthogonal()
		if Geometry2D.is_point_in_polygon((a + b) / 2.0 + out * 0.03, shape):
			out = -out
		var count := maxi(ceili(a.distance_to(b) / CELL), 1)
		for k in count:
			var p := a.lerp(b, k / float(count))
			var q := a.lerp(b, (k + 1) / float(count))
			var quad := [_top(p), _top(q), _top(q) + Vector3.DOWN * 0.2, _top(p) + Vector3.DOWN * 0.2]
			_quad(tool, quad, [p, q, q + out * 0.2, p + out * 0.2], Vector3(out.x, 0, out.y), true)
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(load("res://assets/materials/%s.tres" % material))
	return tool.commit()


func _top(p: Vector2) -> Vector3:
	var lift := lerpf(LIFT_SQUARE, LIFT, smoothstep(0.2, 2.0, minf(_signed(p, square), _signed(p, entrance))))
	var y: float = _height.call(p.x, p.y)
	for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:  # неровности старого щебня остаются под асфальтом
		var q := p + side * CELL / 2.0
		y = maxf(y, _height.call(q.x, q.y) - 0.02)
	return Vector3(p.x, maxf(y + lift, _old.call(p.x, p.y) + 0.02), p.y)


func _vertex(tool: SurfaceTool, uv: Vector2, at: Vector3) -> void:
	tool.set_uv(uv)
	tool.set_uv2(uv)  # второй слой: мелкое зерно асфальта
	tool.add_vertex(at)


## Четырёхугольник лицом к normal.
func _quad(tool: SurfaceTool, at: Array, uv: Array, normal: Vector3, flat := false) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if (at[1] - at[0]).cross(at[2] - at[0]).dot(normal) > 0.0:  # лицевая сторона обходится по часовой стрелке
		order = [0, 2, 1, 0, 3, 2]
	for k: int in order:
		if flat:
			tool.set_smooth_group(-1)
		_vertex(tool, uv[k], at[k])
	if flat:
		tool.set_smooth_group(0)


func _signed(p: Vector2, shape: PackedVector2Array) -> float:
	var d := 1e9
	for i in shape.size():
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, shape[i], shape[(i + 1) % shape.size()])))
	return -d if Geometry2D.is_point_in_polygon(p, shape) else d


func _to_line(p: Vector2, line: PackedVector2Array) -> float:
	var d := 1e9
	for i in line.size() - 1:
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return d


func _join(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	if a.is_empty():
		return b
	var all := Geometry2D.merge_polygons(a, b)
	assert(all.size() == 1, "фигуры не соединились или остался просвет")
	return all[0]


func _rect(b: Array) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(b[0], b[2]), Vector2(b[1], b[2]), Vector2(b[1], b[3]), Vector2(b[0], b[3])]:
		shape.append(CENTRE + Vector2(p.x * cos(YAW) + p.y * sin(YAW), -p.x * sin(YAW) + p.y * cos(YAW)))
	return shape


func _yard(b: Array) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(b[0], b[2]), Vector2(b[1], b[2]), Vector2(b[1], b[3]), Vector2(b[0], b[3])]:
		shape.append(DOOR + ALONG * p.x - Vector2(ALONG.y, -ALONG.x) * p.y)
	return shape
