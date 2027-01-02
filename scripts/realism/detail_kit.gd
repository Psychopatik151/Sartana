class_name DetailKit
## Мелкие предметы, собранные кодом: камни, мусор, трава, доски, трубы. Цвет лежит в вершинах, материал на всех один.
## Каждая сетка делается один раз, а на улице её рисует MultiMesh сотнями копий.

const SCALE_COLOR := Color(1, 1, 1)

var _tool := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func build() -> Dictionary:
	_rng.seed = 8
	var kit := {}
	for i in 3:
		kit["stone_%d" % i] = _make(_stone.bind(i))
	kit["pebbles"] = _make(_pebbles)
	kit["leaves"] = _make(_leaves)
	kit["butts"] = _make(_butts)
	kit["bottle"] = _make(_bottle)
	kit["can"] = _make(_can)
	kit["paper"] = _make(_paper)
	kit["packet"] = _make(_packet)
	kit["brick"] = _make(_brick)
	kit["plank"] = _make(_plank)
	kit["twig"] = _make(_twig)
	kit["tyre"] = _make(_tyre)
	kit["pallet"] = _make(_pallet)
	kit["crate"] = _make(_crate)
	kit["bucket"] = _make(_bucket)
	kit["tuft"] = _make(_tuft.bind(30, 0.17, 0.13, 0.004), true)
	kit["weed"] = _make(_tuft.bind(30, 0.42, 0.17, 0.006), true)
	kit["dandelion"] = _make(_dandelion)
	kit["stalks"] = _make(_stalks, true)
	kit["pipe"] = _make(_pipe)
	kit["dish"] = _make(_dish)
	kit["cooler"] = _make(_cooler)
	kit["meter"] = _make(_meter)
	return kit


func _make(shape: Callable, soft := false) -> ArrayMesh:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	shape.call()
	if not soft:
		_tool.generate_normals()
	return _tool.commit()


# --- Простые формы ---------------------------------------------------------------------------------------------

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_tool.set_smooth_group(-1)
	for p: Vector3 in [a, b, c]:
		_tool.set_color(color)
		_tool.add_vertex(p)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(a, c, d, color)


func _box(at: Transform3D, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for i in 8:
		p.append(at * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	_quad(p[2], p[3], p[7], p[6], color)
	_quad(p[0], p[4], p[5], p[1], color.darkened(0.25))
	_quad(p[0], p[1], p[3], p[2], color)
	_quad(p[4], p[6], p[7], p[5], color)
	_quad(p[0], p[2], p[6], p[4], color)
	_quad(p[1], p[5], p[7], p[3], color)


## Тело вращения: profile это радиус и высота снизу вверх, colors по числу поясов.
func _turned(at: Transform3D, profile: PackedVector2Array, sides: int, colors: Array) -> void:
	for i in profile.size() - 1:
		for s in sides:
			var a := TAU * s / sides
			var b := TAU * (s + 1) / sides
			var lo := profile[i]
			var hi := profile[i + 1]
			_quad(at * Vector3(cos(a) * lo.x, lo.y, sin(a) * lo.x), at * Vector3(cos(a) * hi.x, hi.y, sin(a) * hi.x),
					at * Vector3(cos(b) * hi.x, hi.y, sin(b) * hi.x), at * Vector3(cos(b) * lo.x, lo.y, sin(b) * lo.x), colors[mini(i, colors.size() - 1)])


func _lying(y: float, turn := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI / 2), Vector3(0, y, 0))


# --- Предметы --------------------------------------------------------------------------------------------------

func _stone(number: int) -> void:
	_lump(Vector3.ZERO, [Vector3(1, 0.62, 0.8), Vector3(0.8, 0.8, 0.7), Vector3(1.1, 0.42, 0.75)][number] * 0.5, 7, 5, 0.24)


func _lump(at: Vector3, size: Vector3, around: int, rows: int, rough: float) -> void:
	var grid: Array = []
	for r in rows + 1:
		var line: Array[Vector3] = []
		var polar := PI * r / rows
		for s in around:
			var a := TAU * s / around
			var push := 1.0 + _rng.randf_range(-rough, rough)
			line.append(at + Vector3(cos(a) * sin(polar), cos(polar), sin(a) * sin(polar)) * size * push)
		if r == 0 or r == rows:
			line.fill(line[0])
		grid.append(line)
	for r in rows:
		for s in around:
			var n := (s + 1) % around
			var color := Color(0.5, 0.48, 0.44) * _rng.randf_range(0.8, 1.12)
			color.a = 1.0
			_quad(grid[r][s], grid[r][n], grid[r + 1][n], grid[r + 1][s], color)


func _pebbles() -> void:
	for i in 16:
		var far := sqrt(_rng.randf()) * 0.5
		var a := _rng.randf() * TAU
		var s := _rng.randf_range(0.008, 0.026)
		_lump(Vector3(cos(a) * far, s * 0.3, sin(a) * far), Vector3(s, s * 0.7, s), 5, 3, 0.2)


func _leaves() -> void:
	var tones := [Color(0.42, 0.27, 0.09), Color(0.5, 0.38, 0.12), Color(0.3, 0.19, 0.08), Color(0.36, 0.36, 0.12)]
	for i in 18:
		var far := sqrt(_rng.randf()) * 0.6
		var a := _rng.randf() * TAU
		var long := _rng.randf_range(0.025, 0.05)
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.3, 0.3)), Vector3(cos(a) * far, _rng.randf_range(0.006, 0.02), sin(a) * far))
		var color: Color = tones[i % 4]
		_quad(t * Vector3(-long, 0, 0), t * Vector3(0, 0.006, -long * 0.55), t * Vector3(long, 0, 0), t * Vector3(0, 0.006, long * 0.55), color)


func _butts() -> void:
	for i in 5:
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(_rng.randf_range(-0.3, 0.3), 0.005, _rng.randf_range(-0.3, 0.3)))
		_box(t, Vector3(0.02, 0.008, 0.008), Color(0.75, 0.73, 0.68))
		_box(t.translated_local(Vector3(0.016, 0, 0)), Vector3(0.014, 0.0085, 0.0085), Color(0.62, 0.36, 0.14))


func _bottle() -> void:
	_turned(_lying(0.033).translated_local(Vector3(0, -0.12, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.032, 0.004), Vector2(0.032, 0.15), Vector2(0.013, 0.19), Vector2(0.013, 0.235), Vector2(0, 0.236)]), 9,
			[Color(0.2, 0.3, 0.14), Color(0.2, 0.3, 0.14), Color(0.24, 0.35, 0.16), Color(0.2, 0.3, 0.14), Color(0.6, 0.58, 0.5)])


func _can() -> void:
	_turned(_lying(0.031), PackedVector2Array([Vector2(0, -0.058), Vector2(0.027, -0.058), Vector2(0.032, -0.05), Vector2(0.03, 0.0), Vector2(0.032, 0.048), Vector2(0.026, 0.058), Vector2(0, 0.056)]), 9,
			[Color(0.7, 0.7, 0.7), Color(0.7, 0.7, 0.7), SCALE_COLOR, SCALE_COLOR, Color(0.7, 0.7, 0.7)])


func _paper() -> void:
	var grid: Array = []
	for x in 4:
		for z in 4:
			grid.append(Vector3(x * 0.055 - 0.08, _rng.randf_range(0.004, 0.035), z * 0.07 - 0.1))
	for x in 3:
		for z in 3:
			_quad(grid[x * 4 + z], grid[x * 4 + z + 1], grid[x * 4 + z + 5], grid[x * 4 + z + 4], Color(0.78, 0.76, 0.7))


func _packet() -> void:
	_box(Transform3D(Basis(Vector3.FORWARD, 0.06), Vector3(0, 0.012, 0)), Vector3(0.088, 0.022, 0.055), SCALE_COLOR)


func _brick() -> void:
	_box(Transform3D(Basis(Vector3.FORWARD, 0.05), Vector3(0, 0.035, 0)), Vector3(0.19, 0.065, 0.12), Color(0.5, 0.2, 0.12))
	_lump(Vector3(0.11, 0.022, 0.02), Vector3(0.04, 0.03, 0.05), 5, 3, 0.25)


func _plank() -> void:
	_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.014, 0)), Vector3(1.5, 0.026, 0.12), Color(0.42, 0.36, 0.28))


func _twig() -> void:
	var wood := Color(0.25, 0.18, 0.12)
	_box(Transform3D(Basis(Vector3.UP, 0.1), Vector3(0, 0.012, 0)), Vector3(0.6, 0.014, 0.014), wood)
	_box(Transform3D(Basis(Vector3.UP, 0.8), Vector3(0.1, 0.016, -0.08)), Vector3(0.26, 0.009, 0.009), wood)
	_box(Transform3D(Basis(Vector3.UP, -0.7), Vector3(-0.08, 0.016, 0.07)), Vector3(0.22, 0.008, 0.008), wood)


func _tyre() -> void:
	_turned(Transform3D(Basis.IDENTITY, Vector3(0, 0.085, 0)), PackedVector2Array([Vector2(0.17, -0.06), Vector2(0.24, -0.085), Vector2(0.295, -0.06), Vector2(0.305, 0.0), Vector2(0.295, 0.06), Vector2(0.24, 0.085), Vector2(0.17, 0.06), Vector2(0.18, 0.0), Vector2(0.17, -0.06)]), 18, [Color(0.055, 0.055, 0.055)])


func _pallet() -> void:
	var wood := Color(0.5, 0.4, 0.27)
	for i in 7:
		_box(Transform3D(Basis.IDENTITY, Vector3(-0.53 + i * 0.177, 0.133, 0)), Vector3(0.1, 0.022, 0.8), wood * (0.85 + 0.04 * (i * 3 % 5)))
	for z in [-0.35, 0.0, 0.35]:
		_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.07, z)), Vector3(1.18, 0.1, 0.09), wood.darkened(0.2))


func _crate() -> void:
	for side in 4:
		var t := Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3.ZERO)
		for row in 3:
			_box(t * Transform3D(Basis.IDENTITY, Vector3(0, 0.05 + row * 0.095, 0.19)), Vector3(0.4, 0.07, 0.012), SCALE_COLOR)
	_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0)), Vector3(0.38, 0.012, 0.38), SCALE_COLOR.darkened(0.3))


func _bucket() -> void:
	_turned(Transform3D.IDENTITY, PackedVector2Array([Vector2(0, 0.01), Vector2(0.1, 0.0), Vector2(0.145, 0.26), Vector2(0.15, 0.27), Vector2(0.138, 0.26), Vector2(0.096, 0.02), Vector2(0, 0.02)]), 14,
			[SCALE_COLOR, SCALE_COLOR, Color(0.8, 0.8, 0.8), Color(0.7, 0.7, 0.7), Color(0.45, 0.45, 0.45), Color(0.3, 0.3, 0.3)])


func _blade(root: Vector3, turn: float, long: float, wide: float, lean: float, low: Color, high: Color) -> void:
	var out := Vector3(cos(turn), 0, sin(turn))
	var side := Vector3(-out.z, 0, out.x) * wide
	var mid := root + Vector3.UP * long * 0.6 + out * long * lean * 0.35
	var tip := root + Vector3.UP * long * (1.0 - lean * 0.3) + out * long * lean
	_tool.set_smooth_group(0)
	_tool.set_normal((Vector3.UP + out * 0.3).normalized())  # трава светлая, как земля под ней
	var corners := [[root - side, low], [root + side, low], [mid + side * 0.8, high], [root - side, low], [mid + side * 0.8, high], [mid - side * 0.8, high], [mid - side * 0.8, high], [mid + side * 0.8, high], [tip, high.lightened(0.12)]]
	for i in 18:  # обе стороны по отдельности, чтобы изнанка не темнела
		var corner: Array = corners[i] if i < 9 else corners[17 - i]
		_tool.set_color(corner[1])
		_tool.add_vertex(corner[0])


func _tuft(count: int, long: float, spread: float, wide: float) -> void:
	for i in count:
		var a := _rng.randf() * TAU
		var far := sqrt(_rng.randf()) * spread
		_blade(Vector3(cos(a) * far, -0.01, sin(a) * far), a + _rng.randf_range(-0.9, 0.9), long * _rng.randf_range(0.5, 1.15), wide, _rng.randf_range(0.1, 0.75),
				Color(0.24, 0.29, 0.09), Color(0.45, 0.52, 0.17) * _rng.randf_range(0.8, 1.15))


func _dandelion() -> void:
	_tuft(12, 0.13, 0.05, 0.014)
	for i in 3:
		var at := Vector3(_rng.randf_range(-0.07, 0.07), _rng.randf_range(0.13, 0.2), _rng.randf_range(-0.07, 0.07))
		_box(Transform3D(Basis.IDENTITY, at * Vector3(1, 0.5, 1)), Vector3(0.004, at.y, 0.004), Color(0.3, 0.36, 0.14))
		_lump(at, Vector3(0.02, 0.009, 0.02), 7, 3, 0.1)
		for s in 7:
			var a := TAU * s / 7
			_tri(at + Vector3(0, 0.011, 0), at + Vector3(cos(a + 0.9), 0.1, sin(a + 0.9)) * 0.024, at + Vector3(cos(a), 0.1, sin(a)) * 0.024, Color(0.9, 0.66, 0.04))


func _stalks() -> void:
	for i in 9:
		var a := _rng.randf() * TAU
		var far := _rng.randf() * 0.2
		var root := Vector3(cos(a) * far, 0, sin(a) * far)
		var long := _rng.randf_range(0.5, 1.0)
		_blade(root, a, long, 0.006, 0.25, Color(0.3, 0.25, 0.12), Color(0.52, 0.43, 0.22))
		for k in 5:
			_blade(root + Vector3.UP * long * (0.45 + 0.1 * k) + Vector3(cos(a), 0, sin(a)) * long * 0.02 * k, a + k * 2.4, 0.09, 0.008, 0.8, Color(0.4, 0.34, 0.16), Color(0.56, 0.47, 0.26))


## Водосточная труба высотой 1 м, её тянут до карниза. Стена за спиной, по -Z.
func _pipe() -> void:
	_turned(Transform3D.IDENTITY, PackedVector2Array([Vector2(0.048, 0), Vector2(0.048, 1)]), 9, [SCALE_COLOR])
	for y in [0.12, 0.5, 0.88]:
		_box(Transform3D(Basis.IDENTITY, Vector3(0, y, -0.025)), Vector3(0.12, 0.009, 0.1), Color(0.55, 0.55, 0.55))


func _dish() -> void:
	var t := Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.5), Vector3(0, 0, 0.3))
	_turned(t, PackedVector2Array([Vector2(0, 0), Vector2(0.15, 0.015), Vector2(0.3, 0.065), Vector2(0.4, 0.12)]), 18, [SCALE_COLOR])
	_turned(t.translated_local(Vector3(0, -0.006, 0)), PackedVector2Array([Vector2(0.4, 0.12), Vector2(0.3, 0.065), Vector2(0.15, 0.015), Vector2(0, 0)]), 18, [Color(0.6, 0.6, 0.6)])
	_box(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0.14)), Vector3(0.035, 0.035, 0.3), Color(0.35, 0.35, 0.35))
	_box(t.translated_local(Vector3(0, 0.34, 0.05)), Vector3(0.05, 0.09, 0.05), Color(0.3, 0.3, 0.3))
	_box(t * Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, 0.2, 0.2)), Vector3(0.014, 0.014, 0.4), Color(0.4, 0.4, 0.4))


func _cooler() -> void:
	_box(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.22)), Vector3(0.78, 0.54, 0.28), Color(0.8, 0.79, 0.74))
	_turned(Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-0.1, 0, 0.365)), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.21, 0.0)]), 20, [Color(0.07, 0.07, 0.07)])
	for i in 7:
		_box(Transform3D(Basis.IDENTITY, Vector3(-0.1, -0.18 + i * 0.06, 0.37)), Vector3(0.42, 0.008, 0.008), Color(0.7, 0.7, 0.66))
	for x in [-0.28, 0.28]:
		_box(Transform3D(Basis.IDENTITY, Vector3(x, -0.29, 0.18)), Vector3(0.03, 0.03, 0.4), Color(0.3, 0.3, 0.3))


func _meter() -> void:
	_box(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.08)), Vector3(0.3, 0.42, 0.16), SCALE_COLOR)
	_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.08, 0.163)), Vector3(0.12, 0.09, 0.006), Color(0.08, 0.09, 0.1))
	_box(Transform3D(Basis.IDENTITY, Vector3(0.08, 0.55, 0.02)), Vector3(0.022, 0.75, 0.022), Color(0.25, 0.25, 0.25))
