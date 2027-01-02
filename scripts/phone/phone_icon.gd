class_name PhoneIcon
extends Control
## Значки телефона. Рисуются кодом, поэтому чёткие в любом размере и не требуют картинок.

@export var kind := ""
@export var tint := Color.WHITE


static func make(title: String, side: float, color := Color.WHITE) -> PhoneIcon:
	var icon := PhoneIcon.new()
	icon.kind = title
	icon.tint = color
	icon.custom_minimum_size = Vector2(side, side)
	icon.size = Vector2(side, side)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _draw() -> void:
	var s := minf(size.x, size.y)
	match kind:
		"fence":
			_tile(s, Color(1.0, 0.62, 0.2), Color(0.86, 0.2, 0.42))
			_fence(s)
		"camera":
			_tile(s, Color(0.42, 0.47, 0.55), Color(0.17, 0.19, 0.25))
			_box(Rect2(s * 0.2, s * 0.34, s * 0.6, s * 0.4), s * 0.07, Color.WHITE)
			_box(Rect2(s * 0.38, s * 0.25, s * 0.24, s * 0.14), s * 0.04, Color.WHITE)
			_dot(Vector2(s, s * 1.08) * 0.5, s * 0.14, Color(0.2, 0.23, 0.3))
			_dot(Vector2(s, s * 1.08) * 0.5, s * 0.08, Color(0.45, 0.75, 1.0))
		"contacts":
			_tile(s, Color(0.3, 0.8, 0.5), Color(0.08, 0.5, 0.4))
			_person(s, Color.WHITE)
		"person":
			_person(s, tint)
		"photos":
			_tile(s, Color(0.45, 0.72, 1.0), Color(0.3, 0.3, 0.85))
			_box(Rect2(s * 0.2, s * 0.24, s * 0.6, s * 0.52), s * 0.06, Color.WHITE)
			_dot(Vector2(s * 0.66, s * 0.38), s * 0.055, Color(1.0, 0.75, 0.2))
			draw_colored_polygon(PackedVector2Array([Vector2(0.24, 0.7) * s, Vector2(0.42, 0.44) * s,
					Vector2(0.54, 0.6) * s, Vector2(0.62, 0.52) * s, Vector2(0.76, 0.7) * s]), Color(0.25, 0.65, 0.45))
		"heart", "heart_empty":
			var points := PackedVector2Array()
			for i in 33:
				var t := TAU * i / 32.0
				points.append(Vector2(16.0 * pow(sin(t), 3.0),
						-(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) * s / 38.0 + Vector2(s, s) * 0.5)
			if kind == "heart":
				draw_colored_polygon(points.slice(0, 32), tint)
			draw_polyline(points, tint, s * 0.09, true)
		"comment":
			_ring(Vector2(s, s) * 0.5, s * 0.36, tint, s * 0.09)
			draw_colored_polygon(PackedVector2Array([Vector2(0.16, 0.86) * s, Vector2(0.2, 0.6) * s, Vector2(0.42, 0.82) * s]), tint)
		"battery":
			draw_rect(Rect2(s * 0.05, s * 0.3, s * 0.78, s * 0.42), tint, false, s * 0.07)
			draw_rect(Rect2(s * 0.13, s * 0.38, s * 0.5, s * 0.26), tint)
			draw_rect(Rect2(s * 0.86, s * 0.42, s * 0.08, s * 0.18), tint)
		"signal":
			for i in 4:
				var tall := s * (0.2 + 0.16 * i)
				draw_rect(Rect2(s * (0.08 + 0.22 * i), s * 0.82 - tall, s * 0.15, tall), tint)


func _tile(s: float, top: Color, bottom: Color) -> void:
	# скруглённый квадрат с переходом цвета сверху вниз
	var r := s * 0.24
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for corner: Array in [[Vector2(s - r, r), -PI / 2], [Vector2(s - r, s - r), 0.0], [Vector2(r, s - r), PI / 2], [Vector2(r, r), PI]]:
		for i in 9:
			var point: Vector2 = corner[0] + Vector2.from_angle(corner[1] + PI / 2 * i / 8.0) * r
			points.append(point)
			colors.append(top.lerp(bottom, point.y / s))
	draw_polygon(points, colors)
	points.append(points[0])
	colors.append(colors[0])
	draw_polyline_colors(points, colors, 1.5, true)


func _fence(s: float) -> void:
	var wood := Color(1.0, 0.97, 0.9)
	for y: float in [0.46, 0.66]:
		draw_rect(Rect2(s * 0.16, s * y, s * 0.68, s * 0.055), wood.darkened(0.12))
	for i in 4:
		var x := s * (0.2 + 0.165 * i)
		var w := s * 0.105
		var top := s * (0.27 if i != 2 else 0.33)  # одна доска покосилась
		draw_colored_polygon(PackedVector2Array([Vector2(x, s * 0.8), Vector2(x, top + w * 0.6),
				Vector2(x + w * 0.5, top), Vector2(x + w, top + w * 0.6), Vector2(x + w, s * 0.8)]), wood)


func _person(s: float, color: Color) -> void:
	_dot(Vector2(0.5, 0.38) * s, s * 0.135, color)
	var points := PackedVector2Array()
	for i in 17:
		points.append(Vector2(0.5, 0.78) * s + Vector2(cos(PI + PI * i / 16.0) * 0.25, sin(PI + PI * i / 16.0) * 0.21) * s)
	draw_colored_polygon(points, color)


func _dot(at: Vector2, radius: float, color: Color) -> void:
	draw_circle(at, radius, color, true, -1.0, true)


func _ring(at: Vector2, radius: float, color: Color, width: float) -> void:
	draw_circle(at, radius, color, false, width, true)


func _box(area: Rect2, radius: float, color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(roundi(radius))
	draw_style_box(style, area)
