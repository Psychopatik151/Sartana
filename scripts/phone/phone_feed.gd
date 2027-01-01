class_name PhoneFeed
extends Control
## Лента «Сартаграма» на экране телефона: записи одна под другой, выбранная встаёт под шапку.

const HEADER := 52.0
const INK := Color(0.13, 0.13, 0.16)
const GREY := Color(0.5, 0.5, 0.55)
const RED := Color(0.93, 0.2, 0.3)
const GAP := 8.0
const SHOWN := 3  # сколько последних комментариев видно

var network: SocialNetwork
var selected := 0

var _list := VBoxContainer.new()
var _cards := {}  # запись: её карточка
var _tween: Tween


func _init() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE


func setup(from: SocialNetwork) -> void:
	network = from
	var back := ColorRect.new()
	back.color = Color(0.91, 0.91, 0.93)
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.set_anchors_preset(PRESET_FULL_RECT)
	add_child(back)
	_list.add_theme_constant_override("separation", int(GAP))
	_list.position.y = HEADER
	_list.size.x = size.x
	add_child(_list)
	_add_header()
	for post in network.posts:
		_list.add_child(_make_card(post))
	network.posted.connect(_on_posted)
	network.changed.connect(_on_changed)
	network.removed.connect(_on_removed)


func move(step: int) -> void:
	selected = clampi(selected + step, 0, maxi(network.posts.size() - 1, 0))
	_scroll(0.22)


func to_top() -> void:
	selected = 0
	_scroll(0.0)


func like() -> void:
	if selected < network.posts.size():
		network.toggle_like(network.posts[selected])


func _add_header() -> void:
	var bar := ColorRect.new()
	bar.color = Color.WHITE
	bar.size = Vector2(size.x, HEADER - 2.0)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bar)
	var icon := PhoneIcon.make("fence", 32.0)
	icon.position = Vector2(14, 8)
	bar.add_child(icon)
	var title := PhoneScreen.label("Сартаграм", 23, INK)
	title.position = Vector2(54, 8)
	bar.add_child(title)
	var motto := PhoneScreen.label("всё, что пишут соседи", 13, GREY)
	motto.position = Vector2(190, 17)
	bar.add_child(motto)


func _make_card(post: SocialPost) -> Control:
	var card := PanelContainer.new()
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.custom_minimum_size.x = size.x
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	card.add_child(rows)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	rows.add_child(_inset(head))
	head.add_child(_avatar(post))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -3)
	names.add_child(PhoneScreen.label(post.author, 17, INK))
	var under := PhoneScreen.label("", 13, GREY)
	under.name = "Under"
	names.add_child(under)
	head.add_child(names)

	if post.photo:
		var photo := TextureRect.new()
		photo.texture = post.photo
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		photo.custom_minimum_size = Vector2(size.x, size.x * 0.75)
		photo.mouse_filter = MOUSE_FILTER_IGNORE
		rows.add_child(photo)
	rows.add_child(_inset(PhoneScreen.label(post.text, 16 if post.photo else 19, INK, size.x - 28.0)))
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", 6)
	rows.add_child(_inset(foot))
	var talk := VBoxContainer.new()
	talk.add_theme_constant_override("separation", 2)
	rows.add_child(_inset(talk))
	_cards[post] = {"card": card, "under": under, "foot": foot, "talk": talk, "said": -1}
	_refresh(post)
	return card


func _refresh(post: SocialPost) -> void:
	var parts: Dictionary = _cards[post]
	var foot: HBoxContainer = parts.foot
	for child in foot.get_children():
		child.free()
	foot.add_child(PhoneIcon.make("heart" if post.liked else "heart_empty", 22.0, RED if post.liked else INK))
	foot.add_child(PhoneScreen.label(str(post.likes), 15, INK))
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	foot.add_child(gap)
	foot.add_child(PhoneIcon.make("comment", 21.0, INK))
	foot.add_child(PhoneScreen.label(str(post.comments.size()), 15, INK))
	if parts.said != post.comments.size():
		parts.said = post.comments.size()
		for child in parts.talk.get_children():
			child.free()
		for comment in post.comments.slice(-SHOWN):
			var line := RichTextLabel.new()
			line.bbcode_enabled = false
			line.fit_content = true
			line.scroll_active = false
			line.mouse_filter = MOUSE_FILTER_IGNORE
			line.custom_minimum_size.x = size.x - 28.0
			line.add_theme_font_size_override("normal_font_size", 14)
			line.push_color(SocialNetwork.color_of(comment.author).darkened(0.25))
			line.add_text(comment.author + "  ")
			line.pop()
			line.push_color(INK)
			line.add_text(comment.text)
			line.pop()
			parts.talk.add_child(line)
	_update_time(post)


func update_times() -> void:
	for post: SocialPost in _cards:
		_update_time(post)


func _update_time(post: SocialPost) -> void:
	(_cards[post].under as Label).text = "@%s · %s" % [post.handle.left(22), ago(network.minutes() - post.stamp)]


static func ago(minutes: float) -> String:
	if minutes < 2.0:
		return "только что"
	if minutes < 60.0:
		return "%d мин назад" % int(minutes)
	if minutes < 1440.0:
		return "%d ч назад" % int(minutes / 60.0)
	return "%d дн назад" % int(minutes / 1440.0)


func _avatar(post: SocialPost) -> Control:
	var circle := Panel.new()
	circle.mouse_filter = MOUSE_FILTER_IGNORE
	circle.custom_minimum_size = Vector2(40, 40)
	var style := StyleBoxFlat.new()
	style.bg_color = post.color
	style.set_corner_radius_all(20)
	circle.add_theme_stylebox_override("panel", style)
	var letter := PhoneScreen.label(post.author.left(1), 21, Color.WHITE)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.set_anchors_preset(PRESET_FULL_RECT)
	circle.add_child(letter)
	return circle


func _inset(inner: Control) -> MarginContainer:
	var box := MarginContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("margin_left", 14)
	box.add_theme_constant_override("margin_right", 14)
	box.add_child(inner)
	return box


func _on_posted(post: SocialPost) -> void:
	var card := _make_card(post)
	_list.add_child(card)
	_list.move_child(card, 0)
	if selected > 0 or is_visible_in_tree():
		selected += 1  # то, что читают, остаётся на месте
	_scroll(0.0)


func _on_changed(post: SocialPost) -> void:
	if _cards.has(post):
		_refresh(post)


func _on_removed(post: SocialPost) -> void:
	_cards[post].card.queue_free()
	_cards.erase(post)
	selected = clampi(selected, 0, maxi(network.posts.size() - 1, 0))
	_scroll(0.0)


func _scroll(time: float) -> void:
	await get_tree().process_frame  # карточки ещё раскладываются
	if selected >= network.posts.size():
		return
	var card: Control = _cards[network.posts[selected]].card
	var goal := HEADER - card.position.y
	if _tween:
		_tween.kill()
	if time <= 0.0:
		_list.position.y = goal
		return
	_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(_list, "position:y", goal, time)
