## Школьная ограда у музея: перед фасадом её нет, с двух сторон она доходит до углов здания и упирается в стену.
## Меняет данные из tools/street_layout.json, вызывается из tools/build_street.gd.

const MUSEUM := "houses/w956564021"
const LINE := 8.49  # линия ограды в осях музея, м
const WALL := 6.26  # фасад
const SIDE := 12.1  # чуть ближе боковых стен, чтобы пролёт входил в угол без щели
const RIGHT := 21.6  # здесь ограда начинается у ворот
const LEFT := -17.62  # а здесь продолжаются старые пролёты
const TALL := 1.9


static func on_tiles(at: Vector3) -> bool:
	return absf(at.x) < 12.3 and at.z > 6.0 and at.z < 8.75


static func apply(layout: Dictionary) -> void:
	var place := Transform3D()
	for t: Array in layout.items:
		if t[1] == MUSEUM:
			place = Transform3D(Basis(Vector3.UP, t[5]), Vector3(t[2], t[3], t[4]))
	var local := func(x: float, z: float) -> Vector3:
		return place.affine_inverse() * Vector3(x, place.origin.y, z)
	var old: Array = layout.multi["props/fence_school"]
	var keep := []
	var line := []  # высота земли вдоль ограды
	for t: Array in old:
		var at: Vector3 = local.call(t[0], t[2])
		if absf(at.z - LINE) < 0.1 and at.x < RIGHT + 0.1 and at.x > LEFT - 0.1:
			line.append(Vector2(at.x, t[1]))
			if at.x > LEFT + 0.1:
				continue
		keep.append(t)
	line.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var ground := func(x: float) -> float:
		for i in range(1, line.size()):
			if x <= line[i].x:
				return lerpf(line[i - 1].y, line[i].y, (x - line[i - 1].x) / (line[i].x - line[i - 1].x))
		return line[-1].y
	layout.walls = layout.walls.filter(func(t: Array) -> bool:
		var at: Vector3 = local.call(t[0], t[2])
		return absf(at.z - LINE) > 0.1 or at.x > RIGHT or at.x < LEFT)
	for run: Array in [[Vector2(RIGHT, LINE), Vector2(SIDE, LINE)], [Vector2(-SIDE, LINE), Vector2(LEFT, LINE)],
			[Vector2(SIDE, LINE), Vector2(SIDE, WALL - 0.06)], [Vector2(-SIDE, WALL - 0.06), Vector2(-SIDE, LINE)]]:
		var from := place * Vector3(run[0].x, 0, run[0].y)
		var to := place * Vector3(run[1].x, 0, run[1].y)
		var length: float = run[0].distance_to(run[1])
		var yaw := atan2(from.z - to.z, to.x - from.x)
		var count := maxi(1, roundi(length / 2.0))
		for i in count:
			var at := from.lerp(to, float(i) / count)
			var a: float = ground.call(lerpf(run[0].x, run[1].x, float(i) / count))
			var b: float = ground.call(lerpf(run[0].x, run[1].x, float(i + 1) / count))
			keep.append([at.x, a, at.z, yaw, length / count / 2.0, 1.0, (b - a) / 2.0])
		var middle := (from + to) / 2.0
		layout.walls.append([middle.x, ground.call((run[0].x + run[1].x) / 2.0) + TALL / 2.0 - 0.3, middle.z, yaw, length, TALL + 0.6])
	layout.multi["props/fence_school"] = keep
	# вдоль фасада лежит плитка из модели музея, трава сквозь неё не растёт
	for model: String in layout.multi:
		if model.begins_with("vegetation/"):
			layout.multi[model] = layout.multi[model].filter(func(t: Array) -> bool:
				return not on_tiles(local.call(t[0], t[2])))
	# столбы: два ближних к музею встают на углы, те, что были перед фасадом, не нужны
	layout.items = layout.items.filter(func(t: Array) -> bool:
		if t[1] != "props/pillar_school":
			return true
		var at: Vector3 = local.call(t[2], t[4])
		if absf(at.z - LINE) > 0.1 or absf(at.x) > 14.0:
			return true
		if absf(at.x) < 8.0:
			return false
		var side := signf(at.x) * SIDE
		var spot := place * Vector3(side, 0, LINE)
		t[2] = spot.x
		t[3] = ground.call(side)
		t[4] = spot.z
		return true)
