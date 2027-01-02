class_name SocialNetwork
extends Node
## Соцсеть «Сартаграм»: жители сами пишут о своём и о том, что натворил герой. Всё сочиняется в игре, без интернета.
##
## О новом происшествии можно сообщить откуда угодно:
## get_tree().call_group("social", "report", &"crash", место, узел)
## Виды: hit, crash, flip, drift, speed, dodge, bike, fence_crash (Яблочко въехал в забор, узел это его машина),
## fight, fight_won, fight_lost (герой подрался, узел это его соперник). Незнакомый вид пропускается. Тексты лежат в social_phrases.gd.

signal posted(post: SocialPost)
signal changed(post: SocialPost)
signal removed(post: SocialPost)

@export var every := Vector2(45.0, 100.0)  # с между обычными записями
@export_range(0.0, 1.0) var photo_share := 0.45  # какая часть обычных записей с фотографией
@export var max_posts := 40
@export var max_photos := 16  # каждая фотография занимает около 1 МБ

const ALBUM := 12  # сколько своих снимков помнит телефон
const QUIET := {"hit": 5.0, "crash": 14.0, "flip": 40.0, "drift": 75.0, "speed": 120.0, "dodge": 60.0, "bike": 20.0, "fence_crash": 20.0, "fight": 15.0, "fight_won": 5.0, "fight_lost": 5.0}
const DELAY := {"hit": 0.45, "crash": 0.25, "flip": 0.3, "drift": 0.0, "speed": 0.0, "dodge": 0.1, "bike": 0.5, "fence_crash": 0.3, "fight": 0.15, "fight_won": 0.5, "fight_lost": 0.6}
const TYPING := Vector2(3.0, 7.0)  # с от снимка до записи
const LINES := {
	"hit": SocialPhrases.HIT, "crash": SocialPhrases.CRASH, "flip": SocialPhrases.FLIP, "drift": SocialPhrases.DRIFT,
	"speed": SocialPhrases.SPEED, "dodge": SocialPhrases.DODGE, "bike": SocialPhrases.BIKE, "fence_crash": SocialPhrases.YABLOCHKO,
	"fight": SocialPhrases.FIGHT, "fight_won": SocialPhrases.FIGHT_WON, "fight_lost": SocialPhrases.FIGHT_LOST,
	"selfie": SocialPhrases.SELFIE, "portrait": SocialPhrases.PORTRAIT, "hero": SocialPhrases.HERO,
	"car": SocialPhrases.CAR, "view": SocialPhrases.VIEW, "mine": SocialPhrases.MINE,
}
const WITNESS := 45.0  # м, дальше свидетель ничего не разглядит
const ADULT := 1.55  # м, ниже это дети: их не фотографируют
const PLACES: Array[Array] = [
	["у школы", 407, 278, 45], ["у остановки", 341, 254, 18], ["у турников", 488, 312, 22], ["у беседки", 373, 303, 10],
	["у аграрного лицея", 265, -81, 80], ["у детсада", 774, 86, 60], ["у храма", 479, 883, 70],
	["на перекрёстке с Челюскинцев", 484, 722, 60], ["на въезде в посёлок", -1951, 664, 90],
]

var posts: Array[SocialPost] = []  # новые в начале
var album: Array[Texture2D] = []  # снимки героя, новые в начале
var wallpaper: Texture2D  # вид с улицы для заставки телефона
var photographer := SocialPhotographer.new()

var _writer := SocialWriter.new()
var _crowds: Array[NpcCrowd] = []  # у школы, у «Спарты», ночные прохожие
var _player: Player
var _day: DayCycle
var _next := 12.0
var _tick := 0.0
var _quiet := {}  # вид: когда о таком снова можно писать, с
var _counts := {}  # вид: сколько раз за сегодня
var _counted_day := 0
var _loaded := false  # лента пришла из сохранения
var _later: Array[Dictionary] = []  # комментарии, которые ещё не написаны: at, post, comment


func _ready() -> void:
	add_to_group(&"social")
	add_child(photographer)
	_start.call_deferred()


func _start() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	_day = get_tree().get_first_node_in_group(&"day_cycle")
	for node in get_parent().get_parent().find_children("*", "NpcCrowd", true, false):
		_crowds.append(node)
	for i in 0 if _loaded else 6:
		var post := _compose_plain()
		post.stamp -= 40.0 * (6 - i) + randf() * 30.0
		post.likes = randi_range(4, 60)
		_discuss(post, "any", {}, randi_range(0, 2), true)
		_publish(post)
	# первый снимок заодно готовит видеокарту, дальше камера срабатывает без задержки
	await get_tree().create_timer(2.5).timeout
	_shoot_view(_player.global_position if _player else Vector3.ZERO, func(photo: Texture2D) -> void: wallpaper = photo)


# --- сохранение игры ---

func _enter_tree() -> void:
	add_to_group(&"saved")


func save_key() -> String:
	return "phone"


func save_state() -> Dictionary:
	var saved := posts.map(func(post: SocialPost) -> Dictionary: return {
		"author": post.author, "handle": post.handle, "color": post.color.to_html(), "text": post.text, "stamp": post.stamp,
		"likes": post.likes, "liked": post.liked, "photo": SocialPhotographer.code_of(post.photo),
		"comments": post.comments.map(func(comment: Dictionary) -> Dictionary: return {"author": comment.author, "text": comment.text}),
	})
	return {"posts": saved, "album": album.map(SocialPhotographer.code_of)}


func load_state(state: Dictionary) -> void:
	_loaded = true
	for post: SocialPost in posts.duplicate():
		posts.erase(post)
		removed.emit(post)
	var saved: Array = state.get("posts", [])
	for i in range(saved.size() - 1, -1, -1):
		var row: Dictionary = saved[i]
		var post := SocialPost.new()
		post.author = row.get("author", "")
		post.handle = row.get("handle", "")
		post.color = Color.from_string(row.get("color", ""), Color.GRAY)
		post.text = row.get("text", "")
		post.stamp = row.get("stamp", 0.0)
		post.likes = row.get("likes", 0)
		post.liked = row.get("liked", false)
		post.photo = SocialPhotographer.from_code(row.get("photo", ""))
		post.comments.assign(row.get("comments", []))
		_publish(post)
	album.assign(state.get("album", []).map(SocialPhotographer.from_code).filter(func(photo: Texture2D) -> bool: return photo != null))


func minutes() -> float:
	return _day.total_minutes() if _day else Time.get_ticks_msec() / 1000.0


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 1.0:
		return
	_next -= _tick
	_tick = 0.0
	_grow()
	if _next <= 0.0:
		_next = randf_range(every.x, every.y)
		_post_something()


# --- происшествия ---

## Кто-то из жителей заметил происшествие у точки place. node это пострадавший или то, во что врезались.
func report(kind: StringName, place: Vector3, node: Node3D = null, details := {}) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not LINES.has(str(kind)) or now < _quiet.get(kind, 0.0):
		return
	_quiet[kind] = now + QUIET.get(str(kind), 20.0)
	if kind == &"fence_crash":
		details = details.merged({"car": node, "speed": node.linear_velocity.length() if node is VehicleBody3D else 0.0})
	var facts := _facts(place, details)
	facts["счёт"] = _count(kind)
	var skip: Array[RID] = []
	if node is Npc:
		_name_person(node, facts)
		skip.append(node.get_rid())
	for car in cars():
		skip.append(car.get_rid())
	if _player:
		skip.append(_player.get_rid())
	if kind == &"crash" and node:
		facts.merge(describe_obstacle(node), true)
	elif kind == &"crash":
		facts.merge(_obstacle(["", "препятствие", "в препятствие", "ремонт", "о"]), true)
	var witness := _find_witness(place, node)
	if witness:
		skip.append(witness.get_rid())
	if DELAY[str(kind)] > 0.0:
		await get_tree().create_timer(DELAY[str(kind)]).timeout
	if is_instance_valid(node) and node is Npc:
		place = node.global_position  # за это время отлетел
	var size := 1.9 if node is Npc else 2.6
	var car: Node3D = details.get("car")
	var focus := place + Vector3.UP * 0.6
	if is_instance_valid(car):
		focus = focus.lerp(car.global_position + Vector3.UP * 0.6, 0.4 if kind == &"hit" else 0.6)
		size = clampf(car.global_position.distance_to(place) * 0.5 + 1.7, size, 5.0)
	var view := photographer.find_view(focus, size, witness, skip)
	if view.is_empty():
		_tell(kind, facts, witness, node, null)
	else:
		photographer.shoot(view.at, view.fov, func(photo: Texture2D) -> void: _tell(kind, facts, witness, node, photo))


## Готовый текст от имени жителя или случайного подписчика. Для событий из других механик, без снимка:
## get_tree().call_group("social", "tell", "Видел[|а] такое!", npc)
## В тексте работают пометки из social_phrases.gd. Пауза нужна, чтобы житель успел напечатать.
func tell(text: String, npc: Npc = null) -> void:
	await get_tree().create_timer(randf_range(TYPING.x, TYPING.y)).timeout
	var post := _sign(npc if is_instance_valid(npc) else null)
	post.text = _writer.fill(text, post.get_meta(&"gender"), _facts(npc.global_position if is_instance_valid(npc) else Vector3.INF))
	post.fame = randf_range(1.5, 3.0)
	post.news = true
	_discuss(post, "any", {}, randi_range(1, 3))
	_publish(post)


func _tell(kind: StringName, facts: Dictionary, witness: Npc, node: Node3D, photo: Texture2D) -> void:
	await get_tree().create_timer(randf_range(TYPING.x, TYPING.y)).timeout
	var post := _sign(witness if randf() < 0.4 and is_instance_valid(witness) else null)
	if kind == &"dodge" and is_instance_valid(node) and node is Npc:
		post = _sign(node)
	post.text = _writer.write(LINES[str(kind)], post.get_meta(&"gender"), facts)
	var again: Array = {&"hit": SocialPhrases.HIT_AGAIN, &"crash": SocialPhrases.CRASH_AGAIN}.get(kind, [])
	if facts["счёт"] > 1 and not again.is_empty() and randf() < 0.6:
		post.text += " " + _writer.write(again, post.get_meta(&"gender"), facts)
	post.photo = photo
	post.fame = randf_range(2.0, 4.0)
	post.news = true
	_discuss(post, str(kind), facts, randi_range(2, 3))
	_publish(post)
	_next = maxf(_next, 20.0)
	if kind == &"hit" and is_instance_valid(node) and node is Npc and randf() < 0.55:
		await get_tree().create_timer(randf_range(25.0, 50.0)).timeout
		var answer := _sign(node)
		answer.text = _writer.write(SocialPhrases.VICTIM, answer.get_meta(&"gender"), facts)
		answer.fame = 2.0
		answer.news = true
		_discuss(answer, "any", facts, randi_range(1, 2))
		_publish(answer)


func _count(kind: StringName) -> int:
	if _day and _day.days != _counted_day:
		_counted_day = _day.days
		_counts.clear()
	_counts[kind] = _counts.get(kind, 0) + 1
	return _counts[kind]


## Во что врезались, по имени узла в сцене или его родителей.
static func describe_obstacle(node: Node) -> Dictionary:
	var at := node
	while at and at.name != &"Main":
		for row in SocialPhrases.OBSTACLES:
			if str(at.name).contains(row[0]):
				return _obstacle(row)
		at = at.get_parent()
	return _obstacle(["", "препятствие", "в препятствие", "ремонт", "о"])


static func _obstacle(row: Array) -> Dictionary:
	return {"что": row[1], "во_что": row[2], "что_вин": row[3], "о_что": row[4]}


func _facts(place := Vector3.INF, details := {}) -> Dictionary:
	var facts := {
		"чем": "синяя «трёшка»", "чем_вин": "синюю «трёшку»", "о_чем": "а",
		"скорость": maxi(roundi(details.get("speed", 0.0) * 3.6), 5),
		"время": _day.clock() if _day else "16:00",
		"день": _day.weekday_name().to_lower() if _day else "пятница",
		"место_события": "на нашей улице",
	}
	var car: Node = details.get("car")
	if car and car.is_in_group(&"yablochko"):
		facts.merge({"чем": "«четырка» Яблочка", "чем_вин": "«четырку» Яблочка"}, true)
	var at := Vector2(place.x, place.z)
	var best := 1.0
	for row in PLACES:
		var near: float = at.distance_to(Vector2(row[1], row[2])) / row[3]
		if near < best:
			best = near
			facts["место_события"] = row[0]
	facts["охал_с_большой"] = SocialWriter.capital(_writer.take(SocialPhrases.SLOTS["охал"]))
	return facts


# --- обычная жизнь ---

func _post_something() -> void:
	if randf() < photo_share and not photographer.is_busy() and _post_photo():
		return
	_publish_plain()


func _publish_plain() -> void:
	var post := _compose_plain()
	_discuss(post, "any", {}, randi_range(0, 2))
	_publish(post)


func _compose_plain() -> SocialPost:
	var post := _sign(_pick_person() if randf() < 0.35 else null)
	var hour := _day.hour if _day else 12.0
	var topics: Array = [SocialPhrases.ANY, SocialPhrases.ANY, SocialPhrases.ANY]
	if hour >= 22.0 or hour < 5.0:
		topics.append(SocialPhrases.NIGHT)
		topics.append(SocialPhrases.NIGHT)
	elif hour < 10.0:
		topics.append(SocialPhrases.MORNING)
	elif hour < 18.0:
		topics.append(SocialPhrases.HOT)
	else:
		topics.append(SocialPhrases.EVENING)
	match _day.weekday() if _day else -1:
		0: topics.append(SocialPhrases.MONDAY)
		4: topics.append(SocialPhrases.FRIDAY)
		5, 6: topics.append(SocialPhrases.WEEKEND)
	post.text = _writer.write(topics.pick_random(), post.get_meta(&"gender"), _facts())
	post.fame = randf_range(0.3, 1.2)
	return post


## Фотография из жизни: себя, соседа, героя, машины или просто улицы. false, если рядом некого снимать.
func _post_photo() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	var near := people().filter(func(npc: Npc) -> bool:
		return npc.tier == 0 and npc.height > ADULT and is_finite(npc.hit_speed) and npc.state < Npc.State.DODGE)
	if near.is_empty():
		return false
	near.shuffle()
	var author: Npc = near[0]
	var kinds: Array[String] = ["selfie", "portrait", "view", "hero", "car"]
	kinds.shuffle()
	for kind in kinds:
		if _shoot_life(kind, author, near):
			return true
	return false


func _shoot_life(kind: String, author: Npc, near: Array) -> bool:
	var facts := _facts(author.global_position)
	var done := func(photo: Texture2D) -> void: _publish_life(kind, author, facts, photo)
	match kind:
		"view":
			return _shoot_view(author.global_position, done, author)
		"selfie":
			return _shoot_face(author, author, 0.75, done)
		"portrait":
			if near.size() < 2:
				return false
			_name_person(near[1], facts)
			return _shoot_face(near[1], author, 1.9, done)
	var target: Node3D = _player
	if kind == "car":
		target = null
		for car in cars():
			if not car.get("occupied"):
				target = car
	elif not _player or not _player.visible:
		return false
	if not target or target.global_position.distance_to(author.global_position) > WITNESS:
		return false
	var skip: Array[RID] = [author.get_rid(), target.get_rid()]
	var view := photographer.find_view(target.global_position + Vector3.UP * 0.9, 1.3 if kind == "hero" else 2.6, author, skip)
	if view.is_empty():
		return false
	photographer.shoot(view.at, view.fov, done)
	return true


func _publish_life(kind: String, author: Npc, facts: Dictionary, photo: Texture2D) -> void:
	if not photo:
		return
	var post := _sign(author)
	post.text = _writer.write(LINES[kind], post.get_meta(&"gender"), facts)
	post.photo = photo
	_discuss(post, kind, facts, randi_range(1, 3))
	_publish(post)


func _shoot_face(npc: Npc, author: Npc, distance: float, done: Callable) -> bool:
	var head := npc.global_position + Vector3.UP * (1.15 if npc.seated else npc.height * 0.9)
	var ahead := npc.global_basis.z.rotated(Vector3.UP, randf_range(-0.35, 0.35))
	var from := head + ahead * distance + Vector3.UP * 0.12
	var ray := PhysicsRayQueryParameters3D.create(head, from + ahead * 0.3, 1, [npc.get_rid(), author.get_rid()])
	if not npc.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false
	photographer.shoot(photographer.look(from, head + Vector3.DOWN * 0.1), 52.0, done)
	return true


## Вид туда, где ничего не загораживает.
func _shoot_view(place: Vector3, done: Callable, author: Npc = null) -> bool:
	if not _player:
		return false
	var eye := place + Vector3.UP * 2.1
	var space := _player.get_world_3d().direct_space_state
	var best := 0.0
	var way := Vector3.ZERO
	var skip: Array[RID] = [_player.get_rid()]
	if author:
		skip.append(author.get_rid())
	for i in 12:
		var ahead := Vector3.BACK.rotated(Vector3.UP, TAU * (i + randf() * 0.8) / 12.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + ahead * 60.0, 1, skip))
		var open := eye.distance_to(hit.position) if not hit.is_empty() else 60.0
		if open * randf_range(0.8, 1.0) > best:
			best = open
			way = ahead
	if best < 12.0:
		return false
	photographer.shoot(photographer.look(eye + way * 0.5, eye + way * 10.0 + Vector3.UP * 0.3), 60.0, done)
	return true


# --- герой ---

func keep_photo(photo: Texture2D) -> void:
	album.push_front(photo)
	if album.size() > ALBUM:
		album.pop_back()


## Герой выкладывает свой снимок.
func publish_mine(photo: Texture2D) -> void:
	var post := SocialPost.new()
	post.author = "Вы"
	post.handle = "tot_s_sumkoy"
	post.color = Color(0.16, 0.45, 0.85)
	post.stamp = minutes()
	post.photo = photo
	post.text = _writer.write(SocialPhrases.MINE, "м", _facts())
	post.fame = 1.5
	_discuss(post, "mine", {}, randi_range(2, 3))
	_publish(post)


func toggle_like(post: SocialPost) -> void:
	post.liked = not post.liked
	post.likes += 1 if post.liked else -1
	changed.emit(post)


# --- общее ---

func _publish(post: SocialPost) -> void:
	posts.push_front(post)
	posted.emit(post)
	var photos := 0
	for old: SocialPost in posts.duplicate():
		photos += 1 if old.photo else 0
		if posts.find(old) >= max_posts or (old.photo and photos > max_photos):
			posts.erase(old)
			removed.emit(old)


func _sign(npc: Npc) -> SocialPost:
	var post := SocialPost.new()
	var person: Array = [npc.dialogue.title, _gender(npc)] if npc and npc.dialogue else _writer_person()
	post.author = person[0]
	post.handle = SocialWriter.handle(person[0])
	post.color = color_of(person[0])
	post.stamp = minutes()
	post.set_meta(&"gender", person[1])
	return post


func _writer_person() -> Array:
	var names := SocialPhrases.AUTHORS.map(func(row: Array) -> String: return row[0])
	var title := _writer.take(names)
	return SocialPhrases.AUTHORS[names.find(title)]


static func color_of(title: String) -> Color:
	return Color.from_hsv(float(hash(title) % 360) / 360.0, 0.55, 0.72)


func _gender(npc: Npc) -> String:
	return "ж" if npc.dialogue.title in SocialPhrases.WOMEN else "м"


func _name_person(npc: Npc, facts: Dictionary) -> void:
	if not npc.dialogue:
		facts["жертва"] = "Кто-то"
		return
	facts["жертва"] = npc.dialogue.title
	facts["род"] = _gender(npc)


## Все жители на карте, у кого есть имя.
func people() -> Array[Npc]:
	var all: Array[Npc] = []
	for crowd in _crowds:
		for npc in crowd.people:
			if is_instance_valid(npc) and npc.dialogue:
				all.append(npc)
	return all


func _pick_person() -> Npc:
	var all := people().filter(func(npc: Npc) -> bool: return npc.height > ADULT)
	return all.pick_random() if not all.is_empty() else null


## Ближайший взрослый, который стоит на ногах и видит место.
func _find_witness(place: Vector3, node: Node3D) -> Npc:
	var found: Npc
	var best := WITNESS
	for npc in people():
		var distance := npc.global_position.distance_to(place)
		if npc != node and npc.height > ADULT and npc.state < Npc.State.FALL and distance > 3.0 and distance < best:
			best = distance
			found = npc
	return found


func cars() -> Array[VehicleBody3D]:
	var out: Array[VehicleBody3D] = []
	for crowd in _crowds:
		for car in crowd.cars:
			if car.body not in out:
				out.append(car.body)
	return out


func _discuss(post: SocialPost, kind: String, facts: Dictionary, count: int, at_once := false) -> void:
	var at := Time.get_ticks_msec() / 1000.0
	for i in count:
		var person := _writer_person()
		if person[0] == post.author:
			continue
		at += randf_range(5.0, 16.0)
		var lines: Array = SocialPhrases.COMMENTS[kind if randf() < 0.75 else "any"]
		var words := facts.duplicate()
		words["род"] = facts.get("род", post.get_meta(&"gender", "м"))
		var comment := {"author": person[0], "text": _writer.write(lines, person[1], words)}
		if at_once:
			post.comments.append(comment)
		else:
			_later.append({"at": at, "post": post, "comment": comment})


## Лайки капают, комментарии приходят не сразу.
func _grow() -> void:
	for post in posts:
		var age := minutes() - post.stamp
		if age < 180.0 and randf() < post.fame * 0.5 * (1.0 - age / 180.0):
			post.likes += randi_range(1, ceili(post.fame * 2.0))
			changed.emit(post)
	var now := Time.get_ticks_msec() / 1000.0
	for item: Dictionary in _later.filter(func(row: Dictionary) -> bool: return row.at <= now):
		_later.erase(item)
		var post: SocialPost = item.post
		if post in posts:
			post.comments.append(item.comment)
			changed.emit(post)
