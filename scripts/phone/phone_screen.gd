class_name PhoneScreen
extends Control
## Экран телефона: заставка с часами и значками, лента, контакты и фотографии.

const SIZE := Vector2(356, 740)
const STATUS := 34.0
const APPS: Array[Array] = [["fence", "Сартаграм"], ["camera", "Камера"], ["contacts", "Контакты"], ["photos", "Фото"]]
const COLUMNS := 3  # фотографий в ряду

var network: SocialNetwork
var feed := PhoneFeed.new()
var app := ""  # пусто: заставка
var selected := 0  # значок на заставке
var photo := 0  # снимок в альбоме
var unread := 0

var _home := Control.new()
var _contacts := Control.new()
var _photos := Control.new()
var _wallpaper := TextureRect.new()
var _clock := label("", 64, Color.WHITE)
var _date := label("", 19, Color.WHITE)
var _small_clock := label("", 15, Color.WHITE)
var _status := Control.new()
var _ring := Panel.new()
var _badge := label("", 14, Color.WHITE)
var _grid := Control.new()
var _big := TextureRect.new()
var _note := label("", 15, Color(0.35, 0.36, 0.42), SIZE.x - 40.0)


static func label(text: String, font_size: int, color: Color, width := 0.0) -> Label:
	var out := Label.new()
	out.text = text
	out.mouse_filter = MOUSE_FILTER_IGNORE
	out.add_theme_font_size_override("font_size", font_size)
	out.add_theme_color_override("font_color", color)
	if width > 0.0:
		out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		out.custom_minimum_size.x = width
	return out


func setup(from: SocialNetwork) -> void:
	network = from
	size = SIZE
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	back.color = Color(0.96, 0.96, 0.97)
	back.size = SIZE
	back.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(back)
	_build_home()
	feed.position.y = STATUS
	feed.size = SIZE - Vector2(0, STATUS)
	add_child(feed)
	feed.setup(network)
	_build_contacts()
	_build_photos()
	_build_status()
	network.posted.connect(func(_post: SocialPost) -> void: _count_unread())
	open("")


func open(title: String) -> void:
	app = title
	_home.visible = title == ""
	feed.visible = title == "fence"
	_contacts.visible = title == "contacts"
	_photos.visible = title == "photos"
	_status.modulate = Color.WHITE if title == "" else Color(0.1, 0.1, 0.13)
	if title == "fence":
		unread = 0
		feed.to_top()
	elif title == "photos":
		photo = 0
		_show_photos()
	refresh()


## Часы, дата и счётчик. Вызывается раз в секунду, пока телефон виден.
func refresh() -> void:
	var day := get_tree().get_first_node_in_group(&"day_cycle") as DayCycle
	if day:
		_clock.text = day.clock()
		_small_clock.text = day.clock()
		_date.text = day.weekday_name()
	if network.wallpaper:
		_wallpaper.texture = network.wallpaper
	_badge.text = str(mini(unread, 99))
	_badge.get_parent().visible = unread > 0
	if feed.visible:
		feed.update_times()


func move(step: Vector2i) -> void:
	match app:
		"":
			selected = posmod(selected + step.x + step.y, APPS.size())
			_ring.position = _icon_place(selected) - Vector2(5, 5)
		"fence":
			feed.move(step.y)
		"photos":
			if network.album.is_empty():
				return
			photo = clampi(photo + step.x + step.y * COLUMNS, 0, network.album.size() - 1) if absi(step.y) + absi(step.x) == 1 else photo
			_show_photos()


## Что нажали мышью: точка в координатах экрана. Возвращает, есть ли там что-нибудь.
func pick(at: Vector2) -> bool:
	if at.y > SIZE.y - 22.0 or not Rect2(Vector2.ZERO, SIZE).has_point(at):
		return false
	if app == "":
		for i in APPS.size():
			if Rect2(_icon_place(i), Vector2(66, 90)).has_point(at):
				selected = i
				_ring.position = _icon_place(i) - Vector2(5, 5)
				return true
		return false
	if app == "photos":
		for i in _grid.get_child_count():
			if (_grid.get_child(i) as Control).get_rect().has_point(at - _grid.position):
				photo = i
				_show_photos()
				return false  # первый щелчок выбирает
	return true


func note(text: String) -> void:
	_note.text = text


func _count_unread() -> void:
	if not feed.is_visible_in_tree():
		unread += 1


func _icon_place(i: int) -> Vector2:
	return Vector2(22 + i * 82, SIZE.y - 142)


func _build_home() -> void:
	add_child(_home)
	var sky := Gradient.new()
	sky.set_color(0, Color(0.16, 0.3, 0.55))
	sky.set_color(1, Color(0.95, 0.62, 0.42))
	var fill := GradientTexture2D.new()
	fill.gradient = sky
	fill.fill_to = Vector2(0, 1)
	_wallpaper.texture = fill
	_wallpaper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wallpaper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_wallpaper.size = SIZE
	_wallpaper.mouse_filter = MOUSE_FILTER_IGNORE
	_home.add_child(_wallpaper)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.12, 0.28)
	shade.size = SIZE
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	_home.add_child(shade)
	for row: Array in [[_clock, 84.0], [_date, 166.0]]:
		var line: Label = row[0]
		line.position = Vector2(0, row[1])
		line.size.x = SIZE.x
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_theme_constant_override("shadow_offset_y", 2)
		line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
		_home.add_child(line)
	var ring_style := StyleBoxFlat.new()
	ring_style.draw_center = false
	ring_style.border_color = Color.WHITE
	ring_style.set_border_width_all(3)
	ring_style.set_corner_radius_all(20)
	_ring.add_theme_stylebox_override("panel", ring_style)
	_ring.size = Vector2(76, 76)
	_ring.position = _icon_place(0) - Vector2(5, 5)
	_ring.mouse_filter = MOUSE_FILTER_IGNORE
	_home.add_child(_ring)
	for i in APPS.size():
		var icon := PhoneIcon.make(APPS[i][0], 66.0)
		icon.position = _icon_place(i)
		_home.add_child(icon)
		var title := label(APPS[i][1], 14, Color.WHITE)
		title.position = _icon_place(i) + Vector2(-10, 74)
		title.size.x = 86
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_home.add_child(title)
	var bubble := Panel.new()
	var red := StyleBoxFlat.new()
	red.bg_color = Color(0.92, 0.18, 0.2)
	red.set_corner_radius_all(12)
	bubble.add_theme_stylebox_override("panel", red)
	bubble.size = Vector2(26, 24)
	bubble.position = _icon_place(0) + Vector2(50, -9)
	bubble.mouse_filter = MOUSE_FILTER_IGNORE
	_badge.size = bubble.size
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bubble.add_child(_badge)
	_home.add_child(bubble)


func _page(page: Control, title: String) -> void:
	page.position.y = STATUS
	page.size = SIZE - Vector2(0, STATUS)
	page.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(page)
	var head := label(title, 27, PhoneFeed.INK)
	head.position = Vector2(20, 10)
	page.add_child(head)


func _build_contacts() -> void:
	_page(_contacts, "Контакты")
	var icon := PhoneIcon.make("person", 150.0, Color(0.78, 0.79, 0.83))
	icon.position = Vector2((SIZE.x - 150.0) * 0.5, 190)
	_contacts.add_child(icon)
	var text := label("Пока никого нет.\nНомера новых знакомых появятся здесь.", 17, PhoneFeed.GREY, SIZE.x - 60.0)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.position = Vector2(30, 340)
	_contacts.add_child(text)


func _build_photos() -> void:
	_page(_photos, "Фото")
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_big.position = Vector2(0, 58)
	_big.size = Vector2(SIZE.x, SIZE.x * 0.75)
	_big.mouse_filter = MOUSE_FILTER_IGNORE
	_photos.add_child(_big)
	_note.position = Vector2(20, 336)
	_photos.add_child(_note)
	_grid.position = Vector2(4, 386)
	_grid.mouse_filter = MOUSE_FILTER_IGNORE
	_photos.add_child(_grid)


func _show_photos() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var album := network.album
	_big.texture = album[photo] if photo < album.size() else null
	_note.text = "Enter или левая кнопка: выложить в «Сартаграм»" if not album.is_empty() \
			else "Здесь пусто. Откройте камеру и снимите что-нибудь."
	var side := (SIZE.x - 8.0) / COLUMNS
	for i in album.size():
		var small := TextureRect.new()
		small.texture = album[i]
		small.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		small.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		small.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		small.position = Vector2(i % COLUMNS * side + 2.0, i / COLUMNS * side * 0.72)
		small.size = Vector2(side - 4.0, side * 0.72 - 4.0)
		small.modulate = Color.WHITE if i == photo else Color(0.62, 0.62, 0.66)
		small.mouse_filter = MOUSE_FILTER_IGNORE
		_grid.add_child(small)


func _build_status() -> void:
	_status.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_status)
	_small_clock.position = Vector2(26, 7)
	_status.add_child(_small_clock)
	var bars := PhoneIcon.make("signal", 18.0)
	bars.position = Vector2(SIZE.x - 76, 8)
	_status.add_child(bars)
	var battery := PhoneIcon.make("battery", 26.0)
	battery.position = Vector2(SIZE.x - 52, 4)
	_status.add_child(battery)
	var home := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(3)
	home.add_theme_stylebox_override("panel", style)
	home.position = Vector2(SIZE.x * 0.5 - 60, SIZE.y - 11)
	home.size = Vector2(120, 5)
	home.mouse_filter = MOUSE_FILTER_IGNORE
	_status.add_child(home)
