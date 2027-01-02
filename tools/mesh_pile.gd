extends RefCounted
## Копит треугольники по материалам и отдаёт одну сетку: так большая постройка рисуется за несколько вызовов.
## Оси: X вправо, Y вверх, Z наружу от стены.

var _tools := {}


func tool(material: Material) -> SurfaceTool:
	if not _tools.has(material):
		var made := SurfaceTool.new()
		made.begin(Mesh.PRIMITIVE_TRIANGLES)
		made.set_material(material)
		_tools[material] = made
	return _tools[material]


## Треугольник, видимый с той стороны, куда смотрит normal.
func tri(material: Material, points: Array, normals: Array, uvs: Array, tone := Color.WHITE) -> void:
	var order := [0, 1, 2]
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(normals[0] + normals[1] + normals[2]) > 0.0:
		order = [0, 2, 1]
	var made := tool(material)
	for i: int in order:
		made.set_color(tone)
		made.set_normal(normals[i])
		made.set_uv(uvs[i])
		made.add_vertex(points[i])


func quad(material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, tone := Color.WHITE, uvs := []) -> void:
	var spots := uvs if uvs else [_uv(a, normal), _uv(b, normal), _uv(c, normal), _uv(d, normal)]
	tri(material, [a, b, c], [normal, normal, normal], [spots[0], spots[1], spots[2]], tone)
	tri(material, [a, c, d], [normal, normal, normal], [spots[0], spots[2], spots[3]], tone)


func _uv(p: Vector3, n: Vector3) -> Vector2:
	if absf(n.y) > 0.7:
		return Vector2(p.x, p.z)
	return Vector2(p.z, -p.y) if absf(n.x) > 0.7 else Vector2(p.x, -p.y)


## Коробка: at это середина, skip убирает грани, которых не видно (направления осей коробки).
func box(material: Material, t: Transform3D, at: Vector3, size: Vector3, tone := Color.WHITE, skip: Array[Vector3] = []) -> void:
	var h := size * 0.5
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		if n in skip:
			continue
		var u := Vector3(n.y, n.z, n.x).abs()
		var v := Vector3(n.z, n.x, n.y).abs()
		var c := at + n * h
		var corners := [c - u * h - v * h, c + u * h - v * h, c + u * h + v * h, c - u * h + v * h]
		quad(material, t * corners[0], t * corners[1], t * corners[2], t * corners[3], (t.basis * n).normalized(), tone)


## Тело вращения вокруг Y. profile: точки (радиус, высота) снизу вверх, видно снаружи. Угол 0 это +X, PI/2 это +Z.
func lathe(material: Material, t: Transform3D, profile: PackedVector2Array, sides: int, from := 0.0, to := TAU, tone := Color.WHITE) -> void:
	for k in profile.size() - 1:
		var p := profile[k]
		var q := profile[k + 1]
		if p.is_equal_approx(q):
			continue
		var out := Vector2(q.y - p.y, p.x - q.x).normalized()
		for i in sides:
			var a := lerpf(from, to, i / float(sides))
			var b := lerpf(from, to, (i + 1) / float(sides))
			var da := Vector3(cos(a), 0, sin(a))
			var db := Vector3(cos(b), 0, sin(b))
			var na := (t.basis * (da * out.x + Vector3.UP * out.y)).normalized()
			var nb := (t.basis * (db * out.x + Vector3.UP * out.y)).normalized()
			var r := maxf(p.x, q.x)
			var v := [t * (da * p.x + Vector3.UP * p.y), t * (db * p.x + Vector3.UP * p.y), t * (db * q.x + Vector3.UP * q.y), t * (da * q.x + Vector3.UP * q.y)]
			var uv := [Vector2(a * r, -p.y), Vector2(b * r, -p.y), Vector2(b * r, -q.y), Vector2(a * r, -q.y)]
			if p.x > 0.001:
				tri(material, [v[0], v[1], v[2]], [na, nb, nb], [uv[0], uv[1], uv[2]], tone)
			if q.x > 0.001:
				tri(material, [v[0], v[2], v[3]], [na, nb, na], [uv[0], uv[2], uv[3]], tone)


## Плоская фигура, вытянутая по Z от back до front. Задней стороны нет.
func extrude(material: Material, t: Transform3D, shape: PackedVector2Array, back: float, front: float, tone := Color.WHITE) -> void:
	var out := (t.basis * Vector3.BACK).normalized()
	var list := Geometry2D.triangulate_polygon(shape)
	for i in range(0, list.size(), 3):
		var p: Array = [shape[list[i]], shape[list[i + 1]], shape[list[i + 2]]]
		tri(material, p.map(func(v: Vector2) -> Vector3: return t * Vector3(v.x, v.y, front)), [out, out, out], p.map(func(v: Vector2) -> Vector2: return Vector2(v.x, -v.y)), tone)
	var turn := -1.0 if Geometry2D.is_polygon_clockwise(shape) else 1.0
	for i in shape.size():
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized() * turn
		quad(material, t * Vector3(a.x, a.y, back), t * Vector3(b.x, b.y, back), t * Vector3(b.x, b.y, front), t * Vector3(a.x, a.y, front), (t.basis * Vector3(n.x, n.y, 0)).normalized(), tone)


## Труба по точкам.
func tube(material: Material, t: Transform3D, points: Array, radius: float, sides := 6, tone := Color.WHITE) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var y := (b - a).normalized()
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).normalized()
		lathe(material, t * Transform3D(Basis(x, y, x.cross(y)), a), PackedVector2Array([Vector2(radius, 0), Vector2(radius, a.distance_to(b))]), sides, 0.0, TAU, tone)


## Объёмные буквы, середина строки в начале координат.
func text(material: Material, t: Transform3D, line: String, tall: float, depth: float, wide := 1.0) -> void:
	var mesh := TextMesh.new()
	mesh.text = line
	mesh.font = ThemeDB.fallback_font
	mesh.font_size = 32
	mesh.curve_step = 2.0
	mesh.pixel_size = tall / 23.0
	mesh.depth = depth
	var arrays := mesh.surface_get_arrays(0)
	var made := tool(material)
	var box := mesh.get_aabb()
	var shift := Vector3(-box.get_center().x, -box.get_center().y, 0)
	var order: Variant = arrays[Mesh.ARRAY_INDEX]
	var count: int = order.size() if order else arrays[Mesh.ARRAY_VERTEX].size()
	for i in count:
		var k: int = order[i] if order else i
		made.set_color(Color.WHITE)
		made.set_normal((t.basis * arrays[Mesh.ARRAY_NORMAL][k]).normalized())
		made.set_uv(Vector2.ZERO)
		made.add_vertex(t * ((arrays[Mesh.ARRAY_VERTEX][k] + shift) * Vector3(wide, 1, 1)))


## Пятно света на стене: складывается с тем, что под ним.
func halo(material: Material, t: Transform3D, at: Vector3, size: Vector2, tone: Color) -> void:
	var h := size * 0.5
	quad(material, t * (at + Vector3(-h.x, -h.y, 0)), t * (at + Vector3(h.x, -h.y, 0)), t * (at + Vector3(h.x, h.y, 0)), t * (at + Vector3(-h.x, h.y, 0)),
		t.basis.z, tone, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])


func commit() -> ArrayMesh:
	var mesh: ArrayMesh = null
	for material: Material in _tools:
		var made: SurfaceTool = _tools[material]
		made.index()
		if material is BaseMaterial3D and material.normal_enabled:
			made.generate_tangents()
		mesh = made.commit(mesh)
	_tools.clear()
	return mesh
