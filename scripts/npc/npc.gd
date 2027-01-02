class_name Npc
extends AnimatableBody3D
## Прохожий: ходит по своему пути, останавливается и чем-то занят, обходит людей, отскакивает от машин.
## Если машина всё же сбила, падает, лежит и встаёт. Драка описана в NpcBrawl.
## Лицо смотрит по +Z. Всеми управляет NpcCrowd.

enum State { WALK, BUSY, DODGE, CHAT, SHOCK, FIGHT, FLEE, FALL, LIE, RISE }
## Смелый даёт сдачи, робкий убегает. Детей и стариков герой не бьёт: дети убегают, старики ругаются.
## Спокойного драка не касается.
enum Temper { BRAVE, TIMID, CHILD, ELDER, CALM }

@export var height := 1.7  # рост без головного убора, м
@export var head_scale := 1.0  # у детей голова крупнее относительно тела
@export var dialogue: NpcDialogue  # что говорит игроку
@export_group("Драка")
@export var temper := Temper.TIMID
@export var toughness := 1.0  # во сколько раз крепче обычного
@export var punch := 14.0  # сколько здоровья отнимает удар, у героя 100
@export_group("Путь")
@export var route: Path3D  # без пути сидит или стоит на месте
@export var start := 0.0  # где на пути начинает, доля длины 0..1
@export var backwards := false  # идёт от конца пути к началу
@export var speed := 1.3  # м/с
@export var lane := 0.45  # держится правее середины пути, м
@export var side_limit := 0.9  # дальше от середины не отходит, м
@export var stop_at_points := false  # занятие в каждой точке пути, а не через расстояние
@export var walk_between := Vector2(25.0, 50.0)  # метров между остановками
@export var roams := 0.0  # м, кто живёт без пути, иногда отходит не дальше этого от своего места
@export_group("Занятия")
@export var busy_time := Vector2(4.0, 9.0)  # секунд на одно занятие
@export var busy_clips: Array[StringName] = [&"Stand"]
@export var seated := false
@export var friend: Npc  # с ним останавливается поговорить, проходя мимо
@export var talk_time := Vector2(12.0, 20.0)
@export var talk_clip := &"Talk"
@export var listen_clip := &""  # чем занят, пока говорит сосед. Пусто: просто стоит или сидит
@export_group("Анимация")
@export var walk_clip := &"Walk"
@export var walk_stride := 1.6  # метров за цикл шага у модели в полный рост
@export var turn_speed := 5.0
@export var upright: Node3D  # то, что висит в руке отвесно, например сумка
@export var carried: Node3D  # при ходьбе несёт прутьями вверх, например метлу
@export_group("Машины")
@export var hit_speed := 3.0  # м/с, с этой скорости машина сбивает
@export var falls_back := true  # в клипе падают на спину
@export var lie_time := Vector2(3.0, 5.0)
@export var female := false  # чьим голосом кричит

const SMOKING: Array[StringName] = [&"Smoke", &"Sit_Smoke"]  # в клипе две затяжки
const DRAG := Vector2(0.06, 0.56)  # доля затяжки, когда рука у рта и голову поворачивать нельзя
const LIBRARY := "res://assets/models/npc/npc_anims.res"
const FIGHT_LIBRARY := "res://assets/models/npc/fight_anims.res"
const MODEL_HEIGHT := 1.768  # рост моделей до масштаба
const RADIUS := 0.28
const PERSONAL := 0.75  # м между серединами тел при обходе
const LOOK_AHEAD := 5.0  # м, кого дальше, того ещё не замечает
const HORIZON := 2.4  # с, на столько вперёд прикидывает, где окажутся люди
const THINK_TIME := 0.15  # как часто выбирает, куда идти, с
const WAYS: Array[float] = [0.0, 0.3, -0.3, 0.6, -0.6, 0.95, -0.95, 1.4, -1.4, 1.8, -1.8]  # повороты от прямого пути, рад
const PLAYER_GAP := 0.68  # м, ближе к игроку сам не подходит: вместе их тела 0,58
const STEP_OUT := 0.7  # м, насколько ради обхода выходит за side_limit
const SLOW_STEP := 0.15  # как часто вдали двигается скелет, с
const DODGE_SPEED := 3.2
const DODGE_TIME := 1.3  # за столько секунд до наезда отскакивает
const CHAT_LEAVE := 4.0  # м, дальше разговор обрывается
const BUBBLE_GAP := 0.22  # м от макушки до реплики
const LEAP_SPEED := 9.0  # м/с, так отскакивает ребёнок, которого машина уже почти задела
const LEAP_FROM := 3.0  # м/с, медленнее машина никого не задевает всерьёз
const YELL_TIME := 3.2  # с, сколько видна фраза над головой
const PATIENCE := 6.0  # сколько ждёт, если дорогу загородили

var crowd: NpcCrowd
var state := State.WALK
var brawl: NpcBrawl  # появляется, когда жителя задели
var fall_cause := &""  # отчего упал в последний раз: &"car" или &"fight"
var slide := Vector2.ZERO  # м/с, куда скользит от толчка
var tier := 0  # 0 рядом, 1 вдали, 2 не видно

var _length := 0.0
var _along := 0.0
var _way := 1.0
var _to_stop := 0.0
var _timer := 0.0
var _blocked := 0.0
var _pace := 0.0
var velocity := Vector2.ZERO  # как идёт на самом деле, по ней его обходят другие
var _heading := 0.0  # на сколько свернул с прямого пути, обходя кого-то
var _halt := false  # пройти негде, пережидает
var _crowded := false  # рядом кто-то есть
var _plan_left := 0.0
var _squeeze := 0.0  # столько секунд не замечает других жителей, чтобы толпа не стояла в калитке
var _facing := 0.0
var _ground := 0.0
var _probed := Vector2.INF
var _goal := Vector2.ZERO
var _clip := &""
var _lag := 0.0
var _partner: Npc
var _talked := false
var _bubble: Label3D
var _voice: AudioStreamPlayer3D
var _silent := 0.0  # с, пока снова не ругается вслед машине
var _hop := 0.0  # м/с вверх, когда подбросило
var _lift := 0.0  # м над землёй
var _leaping := false
var _shout_left := 0.0
var _home := Vector2.ZERO  # место и поворот того, кто стоит без пути
var _home_facing := 0.0
var _post := Vector2.ZERO  # куда отошёл ненадолго, обычно это само место
var _post_facing := 0.0
var memory := {}  # что помнит о герое, заполняет NpcTalk
var _meeting := false  # сосед не постоянный, а встречный
var rested_from_talk := 0.0  # с, пока не хочет болтать с прохожими
var _points := PackedFloat32Array()
var _next_point := 0
var _ray := PhysicsRayQueryParameters3D.new()

@onready var _visual: Node3D = $Visual
@onready var _model: Node3D = $Visual/Model
@onready var _animation: AnimationPlayer = $AnimationPlayer
@onready var _screen: VisibleOnScreenNotifier3D = $Screen
@onready var _meshes: Array[Node] = _visual.find_children("*", "GeometryInstance3D", true, false)
var _head: NpcHead
var _carried_rest := Transform3D.IDENTITY


func _ready() -> void:
	if is_inf(hit_speed) and temper != Temper.CALM:  # кого не сбивает машина, те дети
		temper = Temper.CHILD
	_visual.scale = Vector3.ONE * (height / MODEL_HEIGHT)
	_facing = global_rotation.y
	if carried:
		_carried_rest = carried.transform
	_ground = global_position.y
	_head = NpcHead.new()
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.add_child(_head)
	skeleton.set_bone_pose_scale(skeleton.find_bone("DEF-head"), Vector3.ONE * head_scale)
	_animation.root_node = _animation.get_path_to(_model)
	if not _animation.has_animation_library(&"") and ResourceLoader.exists(LIBRARY):
		_animation.add_animation_library(&"", load(LIBRARY))
	_animation.add_animation_library(&"fight", load(FIGHT_LIBRARY))
	_ray.collision_mask = 1
	set_process(false)  # до setup не знает ни пути, ни соседей
	set_physics_process(false)


## Вызывает NpcCrowd, когда пути стоят на своих местах.
func setup() -> void:
	_ray.exclude = crowd.bodies
	set_process(tier < 2)
	set_physics_process(tier < 2)
	if route:
		_measure_route()
		_along = clampf(start, 0.0, 1.0) * _length
		_way = -1.0 if backwards else 1.0
		_next_point = _find_next_point()
		_to_stop = randf_range(walk_between.x, walk_between.y) * randf()
		var at := _on_route(_along, _lane_side())
		global_position = Vector3(at.x, global_position.y, at.y)
		_probe(true)
		global_position.y = _ground
		var ahead := _tangent()
		_facing = atan2(ahead.x, ahead.y)
		_play(walk_clip)
	else:
		if not seated:
			_probe(true)
			global_position.y = _ground
		_home = Vector2(global_position.x, global_position.z)
		_home_facing = _facing
		_post = _home
		_post_facing = _home_facing
		_start_busy()
	rotation = Vector3(0.0, _facing, 0.0)
	_animation.advance(randf() * 2.0)
	reset_physics_interpolation()


func _measure_route() -> void:
	_length = route.curve.get_baked_length()
	_points.clear()
	for i in route.curve.point_count:
		_points.append(route.curve.get_closest_offset(route.curve.get_point_position(i)))


## Новый путь. Идёт от его начала, place переносит туда сразу.
func take_route(path: Path3D, place: bool) -> void:
	route = path
	_measure_route()
	_way = 1.0
	_along = 0.0
	_next_point = _find_next_point()
	if place:
		var at := _on_route(0.0, _lane_side())
		global_position = Vector3(at.x, route.to_global(route.curve.get_point_position(0)).y, at.y)
		_probe(true)
		global_position.y = _ground
		var ahead := _tangent()
		_facing = atan2(ahead.x, ahead.y)
		rotation.y = _facing
		reset_physics_interpolation()


## Сколько метров осталось до конца пути.
func route_left() -> float:
	return _length - _along if _way > 0.0 else _along


## Чем дальше камера, тем меньше работы. Невидимые стоят.
func set_tier(distance: float) -> void:
	var value := 2 if school_away else 0 if distance < 60.0 else (1 if distance < 150.0 else 2)
	var shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if distance < 45.0 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if (_meshes[0] as GeometryInstance3D).cast_shadow != shadows:
		for mesh: GeometryInstance3D in _meshes:
			mesh.cast_shadow = shadows
	if value == tier:
		return
	tier = value
	visible = tier < 2
	set_process(tier < 2)
	set_physics_process(tier < 2)


func _process(delta: float) -> void:
	_lag += delta
	if _lag < SLOW_STEP and (tier == 1 or not _screen.is_on_screen()):
		return
	_animation.advance(_lag)
	_lag = 0.0
	if upright:
		upright.global_basis = Basis(Vector3.UP, _facing).scaled(_visual.scale)
	if carried:
		if state == State.BUSY or state >= State.FALL:
			carried.transform = _carried_rest
		else:
			carried.global_basis = (Basis(Vector3.UP, _facing) * Basis(Vector3.RIGHT, PI - 0.25)).scaled(_visual.scale)


func _physics_process(delta: float) -> void:
	if school_away or not school_exit.is_empty(): return
	_timer -= delta
	_silent -= delta
	rested_from_talk -= delta
	if _shout_left > 0.0:
		_shout_left -= delta
		if _shout_left <= 0.0:
			hush()
	var from := global_position
	match state:
		State.WALK:
			_walk(delta)
		State.BUSY:
			_busy(delta)
		State.DODGE:
			_dodge(delta)
		State.CHAT:
			_chat(delta)
		State.FIGHT, State.FLEE:
			brawl.step(delta)
		State.SHOCK:
			_shock(delta)
		State.FALL:
			_fall(delta)
		State.LIE:
			if _timer <= 0.0 and crowd.is_free(self, 1.2):
				state = State.RISE
				if _animation.has_animation(&"GetUp"):
					_play(&"GetUp", 0.2)
				_timer = _clip_length(&"GetUp")
		State.RISE:
			if _timer <= 0.0 and crowd.is_free(self, 0.1):
				collision_layer = 1
				if not (brawl and brawl.go_on(true)):
					_resume()
	velocity = Vector2(global_position.x - from.x, global_position.z - from.z) / delta
	if state < State.FALL:
		_watch_cars()
		_watch_player()


# --- ходьба ---

func _walk(delta: float) -> void:
	var at := Vector2(global_position.x, global_position.z)
	# точка впереди по пути: к ней идёт и после того, как отскочил в сторону
	# обходя кого-то, смотрит дальше, иначе точка окажется прямо под тем, кого обходит
	var far := 2.5 if _crowded and not stop_at_points else 0.9
	var target := _on_route(clampf(_along + _way * far, 0.0, _length), _lane_side())
	var ahead := _tangent()
	var next := _walk_to(at, target, speed, delta)
	var gone := (next - at).dot(ahead)
	_along = clampf(_along + _way * gone, 0.0, _length)
	_to_stop -= gone
	# не пропускают: разворачивается
	_blocked = _blocked + delta if gone < speed * delta * 0.25 else maxf(_blocked - delta, 0.0)
	if _blocked > PATIENCE:
		_blocked = 0.0
		_turn_back()
	_look_for_stop(next)


## Шаг к цели в обход людей и машин. Возвращает, куда пришёл.
func _walk_to(at: Vector2, target: Vector2, fast: float, delta: float) -> Vector2:
	var to := target - at
	_squeeze -= delta
	_plan_left -= delta
	if _plan_left <= 0.0:
		_plan_left = THINK_TIME
		_think(at, to, fast)
	_pace = move_toward(_pace, 0.0 if _halt else fast, (6.0 if _halt else 3.0) * delta)
	var step := to.limit_length(_pace * delta).rotated(_heading)
	var next := at + step
	if _crowded:
		next = _keep_off(at, next)
	if step.length() > 0.05 * delta:
		_turn(step, delta)
	_move_to(next, delta)
	_animate_walk()
	return next


## Выбирает, куда свернуть. Сравнивает несколько направлений: сколько лишнего идти и не столкнётся ли
## по дороге с кем-нибудь, если тот пойдёт как идёт. Если все хуже, чем постоять, стоит.
func _think(at: Vector2, to: Vector2, fast: float) -> void:
	var spots := PackedVector2Array()
	var moves := PackedVector2Array()
	var space := PackedFloat32Array()
	for i in crowd.obstacles.size():
		var who := crowd.owners[i]
		if who == self or (_squeeze > 0.0 and who is Npc):
			continue
		var spot := crowd.obstacles[i] - at
		var distance := spot.length()
		if distance > LOOK_AHEAD:
			continue
		spots.append(spot)
		moves.append(crowd.velocities[i])
		# кто уже вплотную, от того хватит просто не приближаться
		space.append(minf(PERSONAL if who is Npc else PERSONAL + 0.1, distance * 0.97))
	_crowded = not spots.is_empty()
	if not _crowded:
		_heading = 0.0
		_halt = false
		return
	var ahead := to.normalized()
	var reach := to.length() if not route or not school_exit.is_empty() else INF
	var best := 1.1 + _danger(Vector2.ZERO, spots, moves, space, INF)  # цена постоять
	var heading := 0.0
	_halt = true
	for turn in WAYS:
		var way := ahead.rotated(turn)
		var price := absf(turn) * 0.5 + absf(turn - _heading) * 0.15 + (0.03 if turn < 0.0 else 0.0)
		price += _danger(way * fast, spots, moves, space, reach)
		if price >= best:
			continue
		if turn != 0.0 and not _can_step(at, way):
			continue
		best = price
		heading = turn
		_halt = false
	if not _halt:
		_heading = heading


## Насколько тесно будет, если идти с такой скоростью: 0 свободно, больше 1 столкнётся.
func _danger(walk: Vector2, spots: PackedVector2Array, moves: PackedVector2Array,
		space: PackedFloat32Array, reach: float) -> float:
	var worst := 0.0
	var fast := walk.length()
	var horizon := HORIZON if fast == 0.0 else minf(HORIZON, reach / fast)
	for i in spots.size():
		var closing := walk - moves[i]
		var square := closing.length_squared()
		var when := clampf(spots[i].dot(closing) / square, 0.0, horizon) if square > 0.0001 else 0.0
		if when == 0.0:
			continue  # расходятся
		var gap := (spots[i] - closing * when).length()
		if gap < space[i]:
			worst = maxf(worst, (0.5 + 2.0 * (1.0 - gap / space[i])) * (1.0 - 0.6 * when / HORIZON))
	return worst


## Можно ли свернуть: не уходит далеко от своего пути и не упирается в забор.
func _can_step(at: Vector2, way: Vector2) -> bool:
	if route and school_exit.is_empty():
		var centre := _on_route(_along, 0.0)
		var ahead := _tangent()
		var across := Vector2(-ahead.y, ahead.x)
		var now := absf((at - centre).dot(across))
		var then := absf((at + way * 0.6 - centre).dot(across))
		if then > side_limit + STEP_OUT and then > now:
			return false
	return _is_open(way, 0.6)


## Последняя проверка перед шагом: к игроку вплотную не подходит, а скользит мимо, поэтому не толкает.
func _keep_off(at: Vector2, next: Vector2) -> Vector2:
	if crowd.player_head == Vector3.INF:
		return next
	var player := Vector2(crowd.player_head.x, crowd.player_head.z)
	if next.distance_to(player) >= PLAYER_GAP:
		return next
	var away := (at - player).normalized()
	var step := next - at
	step -= away * minf(step.dot(away), 0.0)
	return at + step


func _look_for_stop(at: Vector2) -> void:
	if friend:
		var near := at.distance_to(Vector2(friend.global_position.x, friend.global_position.z))
		if near > 6.0:
			_talked = false
		elif near < 2.3 and not _talked and friend.state == State.BUSY:
			_talked = true
			_partner = friend
			friend._partner = self
			state = State.BUSY
			_timer = randf_range(talk_time.x, talk_time.y)
			_play(talk_clip)
			return
	if stop_at_points:
		if (_points[_next_point] - _along) * _way <= 0.05:
			if _next_point == 0 or _next_point == _points.size() - 1:
				_way = 1.0 if _next_point == 0 else -1.0
			_next_point += int(_way)
			_start_busy()
	elif (_way > 0.0 and _along >= _length - 0.7) or (_way < 0.0 and _along <= 0.7):
		_way = -_way
		_start_busy()
	elif _to_stop <= 0.0:
		_start_busy()


func _start_busy() -> void:
	state = State.BUSY
	_pace = 0.0
	_timer = randf_range(busy_time.x, busy_time.y)
	_to_stop = randf_range(walk_between.x, walk_between.y)
	if not busy_clips.is_empty():
		_play(busy_clips[randi() % busy_clips.size()])


func _busy(delta: float) -> void:
	if _partner:
		if _partner.state != State.BUSY:
			_partner = null
			_timer = minf(_timer, 0.5)
		elif not seated:
			var to := _partner.global_position - global_position
			_turn(Vector2(to.x, to.z), delta)
	elif not route and not seated and _go_home(delta):
		return
	if _timer > 0.0:
		return
	if _partner and not seated:
		_partner._partner = null
		_partner = null
	if route:
		state = State.WALK
		_play(walk_clip)
	else:
		if roams > 0.0 and tier == 0 and randf() < 0.45:
			_choose_post()
		_start_busy()


## Отходит на несколько шагов: к соседу поболтать, просто пройтись или обратно на своё место.
func _choose_post() -> void:
	var at := Vector2(global_position.x, global_position.z)
	if at.distance_to(_post) > 0.15:
		return
	var goal := _home
	if _post == _home:
		goal = _home + Vector2.from_angle(randf() * TAU) * randf_range(1.5, roams)
		var near := crowd.people.filter(func(npc: Npc) -> bool:
			return npc != self and npc.tier == 0 and npc.is_adult() == is_adult() and npc.can_meet() \
					and npc.global_position.distance_to(Vector3(_home.x, global_position.y, _home.y)) < roams)
		if not near.is_empty() and randf() < 0.6:
			var spot: Vector3 = (near.pick_random() as Npc).global_position
			goal = Vector2(spot.x, spot.z)
			goal += (at - goal).normalized() * 1.2
	var way := goal - at
	if way.length() < 0.5 or crowd.is_taken(self, goal, PERSONAL) or not _is_open(way.normalized(), way.length() + 0.3):
		return
	_post = goal
	_post_facing = _home_facing if goal == _home else atan2(way.x, way.y)


## Кто стоит без пути, после разговора отворачивается обратно, а если отскочил от машины, возвращается.
func _go_home(delta: float) -> bool:
	var at := Vector2(global_position.x, global_position.z)
	var to := _post - at
	if to.length() < 0.1:
		_turn(Vector2(sin(_post_facing), cos(_post_facing)), delta)
		if _clip == walk_clip:
			_start_busy()
		return false
	if _clip != walk_clip and _timer > 0.0:
		return false
	if _clip != walk_clip:
		if crowd.is_taken(self, _post, PERSONAL * 0.8):  # место заняли, ждёт
			_start_busy()
			return false
		_play(walk_clip)
	_walk_to(at, _post, speed, delta)
	_blocked = _blocked + delta if _halt else 0.0
	if _blocked > PATIENCE:
		_blocked = 0.0
		_start_busy()
	return true


func _turn_back() -> void:
	_way = -_way
	_next_point = _find_next_point()


func _find_next_point() -> int:
	if _way > 0.0:
		for i in _points.size():
			if _points[i] > _along + 0.1:
				return i
		return _points.size() - 1
	for i in range(_points.size() - 1, -1, -1):
		if _points[i] < _along - 0.1:
			return i
	return 0


func _lane_side() -> float:
	return lane * _way


func _tangent() -> Vector2:
	var a := route.curve.sample_baked(maxf(_along - 0.3, 0.0))
	var b := route.curve.sample_baked(minf(_along + 0.3, _length))
	var ahead := route.global_basis * (b - a)
	return Vector2(ahead.x, ahead.z).normalized() * _way


func _on_route(offset: float, side: float) -> Vector2:
	var p := route.curve.sample_baked(offset)
	var q := route.curve.sample_baked(minf(offset + 0.3, _length)) - route.curve.sample_baked(maxf(offset - 0.3, 0.0))
	p = route.global_transform * (p + Vector3(-q.z, 0.0, q.x).normalized() * side)
	return Vector2(p.x, p.z)


# --- разговор ---

func can_talk() -> bool:
	return school_exit.is_empty() and not school_away and dialogue != null and tier == 0 and state <= State.BUSY


## Останавливается и поворачивается к игроку. Разговор ведёт NpcCrowd.
func start_chat() -> void:
	hush()
	if _partner:
		_partner._partner = null
		_partner = null
	state = State.CHAT
	_pace = 0.0
	_play(_chat_clip())


func end_chat() -> void:
	if state == State.CHAT:
		_resume()


func _chat(delta: float) -> void:
	if not seated and crowd.player_head != Vector3.INF:
		var to := crowd.player_head - global_position
		_turn(Vector2(to.x, to.z), delta)


func _chat_clip() -> StringName:
	return &"Sit_Talk" if seated else (&"Stand" if carried else talk_clip)


## Свободен ли для болтовни с соседом. Игрок важнее.
func can_chatter() -> bool:
	var away := 0.0 if route or seated else _home.distance_to(Vector2(global_position.x, global_position.z))
	return tier == 0 and state == State.BUSY and away < 0.15 and not (_partner and _meeting)  # отскочивший от машины сначала вернётся


## Может ли сейчас постоять и поговорить со встречным.
func can_meet() -> bool:
	return tier == 0 and is_around() and not _partner and rested_from_talk <= 0.0 \
			and (state == State.WALK or (state == State.BUSY and _clip != walk_clip))


## Идёт по улице или отошёл от своего места: сам может начать разговор.
func is_strolling() -> bool:
	return state == State.WALK or (not route and _post != _home)


## Останавливается рядом с other. Разговор ведёт NpcSmallTalk.
func meet(other: Npc) -> void:
	_partner = other
	_meeting = true
	state = State.BUSY
	_pace = 0.0
	_timer = 20.0
	_play(&"Sit" if seated else &"Stand")


func is_with(other: Npc) -> bool:
	return state == State.BUSY and _partner == other and tier == 0


## Договорил с соседом и возвращается к своим делам.
func part(pause := 0.0) -> void:
	hush()
	_partner = null
	_meeting = false
	rested_from_talk = pause
	if state == State.BUSY:
		_timer = randf_range(0.3, 2.0)


## Говорит соседу, реплика видна над головой. aloud = false: игрок далеко, видны только жесты.
func chatter(line: String, listener: Npc, aloud := true) -> void:
	_partner = listener
	listener._partner = self
	_timer = 20.0
	listener._timer = 20.0
	if _clip != _chat_clip():
		_play(_chat_clip())
	var pose := listener.listen_clip
	if pose == &"":
		pose = &"Sit" if listener.seated else &"Stand"
	listener._play(pose)
	if aloud:
		_show_bubble(line)


func _show_bubble(line: String) -> void:
	_shout_left = 0.0
	if not _bubble:
		_bubble = Label3D.new()
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.font_size = 64
		_bubble.layers = 2  # на снимках телефона реплик не видно
		_bubble.outline_size = 18
		_bubble.pixel_size = 0.0019
		_bubble.width = 900.0
		_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_bubble.position.y = height + BUBBLE_GAP
		add_child(_bubble)
	var parts := NpcDialogue.phrase(line)
	_bubble.text = parts[0] if parts[1].is_empty() else "%s\n(%s)" % [parts[0], parts[1]]
	_bubble.show()


## Короткий возглас над головой.
func say(line: String, time: float) -> void:
	_show_bubble(line)
	_shout_left = time


func hush() -> void:
	if _bubble and state != State.SHOCK:  # соседи по разговору не обрывают возмущение
		_bubble.hide()


# --- возмущение ---

## Детей и школьников машина не сбивает, так они и отличаются от взрослых.
func is_adult() -> bool:
	return is_finite(hit_speed)


func can_react() -> bool:
	return tier == 0 and state <= State.BUSY


## Видит ли точку at: она не за спиной и не за стеной.
func sees(at: Vector3) -> bool:
	if at == Vector3.INF:
		return false
	var eyes := global_position + Vector3.UP * height * 0.93
	var to := at - eyes
	var flat := Vector2(to.x, to.z)
	if flat.length() > 3.0 and flat.normalized().dot(Vector2(sin(_facing), cos(_facing))) < -0.2:
		return false
	var ray := PhysicsRayQueryParameters3D.create(eyes, at, 1, crowd.bodies)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Бросает дела, смотрит на героя и говорит ему line.
func react(line: String, time: float) -> void:
	_partner = null
	state = State.SHOCK
	_pace = 0.0
	_timer = time
	_play(_chat_clip())
	_show_bubble(line)


func _shock(delta: float) -> void:
	_chat(delta)
	if _timer <= 0.0:
		_resume()
		hush()


# --- машины ---

func _watch_cars() -> void:
	for car in crowd.cars:
		var motion := Vector2(car.body.linear_velocity.x, car.body.linear_velocity.z)
		var fast := motion.length()
		if fast < 2.0:
			continue
		var to := Vector2(global_position.x - car.body.global_position.x, global_position.z - car.body.global_position.z)
		if to.length() > 40.0:
			continue
		var ahead := motion / fast
		if fast > (hit_speed if is_adult() else LEAP_FROM) and car.touches(global_position, height, RADIUS + fast * 0.034):
			if not is_adult():
				_leap(car, motion)
			elif not seated:
				fall_cause = &"car"
				_knock_down(motion, car.body)
			return
		if state == State.DODGE or seated:
			continue
		var along := to.dot(ahead)
		var miss := to - ahead * along
		if along > 0.0 and along < car.reach + fast * DODGE_TIME and miss.length() < car.half_width + 0.7:
			_start_dodge(miss, ahead, car.half_width + 1.1)
			return


func _start_dodge(miss: Vector2, ahead: Vector2, clear: float) -> void:
	var away := miss.normalized() if miss.length() > 0.15 else Vector2(-ahead.y, ahead.x)
	var need := clear - miss.length()
	if not _is_open(away, need):
		away = -away
		need = clear + miss.length()
		if not _is_open(away, need):
			return
	_partner = null
	state = State.DODGE
	hush()
	_leaping = false
	if is_adult() and _silent <= 0.0 and randf() < 0.5:
		yell("near")
	_goal = Vector2(global_position.x, global_position.z) + away * need
	_timer = 1.2
	_play(walk_clip, 0.1)


func _dodge(delta: float) -> void:
	var at := Vector2(global_position.x, global_position.z)
	var to := _goal - at
	_pace = DODGE_SPEED
	if _leaping and to.length() > 0.05:
		at += to.limit_length(LEAP_SPEED * delta)
		_turn(to, delta * 3.0)
		_animate_walk()
	elif to.length() > 0.05:
		at = _keep_off(at, at + to.limit_length(DODGE_SPEED * delta))
		_turn(to, delta * 3.0)
		_animate_walk()
	elif _clip != &"Stand":
		_play(&"Stand")
	_move_to(at, delta)
	if _timer <= 0.0 and _leaping:
		_leaping = false
		collision_layer = 1
	if _timer <= 0.0 and not (brawl and brawl.go_on(false)):
		_resume()


## Ребёнок выпрыгивает из-под самой машины вбок.
func _leap(car: NpcCrowd.Vehicle, motion: Vector2) -> void:
	if _leaping:
		return
	var ahead := motion.normalized()
	var to := Vector2(global_position.x - car.body.global_position.x, global_position.z - car.body.global_position.z)
	var miss := to - ahead * to.dot(ahead)
	var away := miss.normalized() if miss.length() > 0.05 else Vector2(-ahead.y, ahead.x)
	if not _is_open(away, car.half_width + 1.0):
		away = -away
	_partner = null
	hush()
	_leaping = true
	collision_layer = 0
	state = State.DODGE
	_goal = Vector2(global_position.x, global_position.z) + away * (car.half_width + 1.3 - miss.dot(away))
	_timer = 1.0
	_play(walk_clip, 0.05)


## Кричит: фраза видна над головой и слышна рядом. kind: scream, hit или near.
func yell(kind: String) -> void:
	if tier > 1:
		return
	if not _voice:
		_voice = AudioStreamPlayer3D.new()
		_voice.unit_size = 7.0
		_voice.max_distance = 70.0
		_voice.position.y = height * 0.9
		_voice.pitch_scale = randf_range(0.93, 1.06)  # у каждого голос чуть свой
		add_child(_voice)
	var row := NpcYells.pick(kind, female)
	_voice.stream = row.stream
	_voice.play()
	_silent = 8.0
	if row.text != "":
		say(row.text, YELL_TIME)


func _knock_down(motion: Vector2, car: VehicleBody3D = null) -> void:
	collision_layer = 0  # машина не врезается в человека, как в столб
	_partner = null
	_head.target = Vector3.INF
	state = State.FALL
	hush()
	slide = motion.limit_length(9.0) * 0.55
	_hop = 0.0
	if car:
		slide = motion.limit_length(16.0) * 0.6
		_hop = clampf(motion.length() * 0.2 - 0.5, 0.0, 3.6)
		yell("scream")
		crowd.hit_person(self, car, motion.length())
	_facing = atan2(-motion.x, -motion.y) if falls_back else atan2(motion.x, motion.y)
	rotation.y = _facing
	if not _is_open(slide.normalized(), slide.length() * 0.4 + 0.5):
		slide = Vector2.ZERO
	_play(&"Fall", 0.08)
	_timer = _clip_length(&"Fall")


func _fall(delta: float) -> void:
	_lift += _hop * delta
	_hop -= 9.8 * delta
	if _lift <= 0.0:
		_lift = 0.0
		_hop = 0.0
	_visual.position.y = _lift
	slide = slide.move_toward(Vector2.ZERO, (7.0 if _lift <= 0.0 else 1.5) * delta)
	_move_to(Vector2(global_position.x, global_position.z) + slide * delta, delta)
	if _timer <= 0.0 and slide.is_zero_approx() and _lift <= 0.0:
		state = State.LIE
		if fall_cause == &"car":
			yell("hit")
		_timer = randf_range(lie_time.x, lie_time.y)


func _resume() -> void:
	_pace = 0.0
	_blocked = 0.0
	_plan_left = 0.0
	_heading = 0.0
	if route:
		_along = route.curve.get_closest_offset(route.to_local(global_position))
		_next_point = _find_next_point()
		state = State.WALK
		_play(walk_clip)
	else:
		_start_busy()


## Свободно ли до этого места: заборы, стены и столбы мешают.
func _is_open(way: Vector2, distance: float) -> bool:
	_ray.from = global_position + Vector3.UP * 0.5
	_ray.to = _ray.from + Vector3(way.x, 0.0, way.y) * (distance + RADIUS)
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	return hit.is_empty() or hit.normal.y > 0.7


# --- драка: этим пользуется NpcBrawl ---

## Здесь ли житель: не ушёл и не уходит со двора.
func is_around() -> bool:
	return not school_away and school_exit.is_empty()


func leave_company() -> void:
	hush()
	if _partner:
		_partner._partner = null
		_partner = null


func fall(motion: Vector2) -> void:
	_knock_down(motion)


func resume() -> void:
	_resume()


func sit_down(place: Vector3, facing: float) -> void:
	global_position = place
	reset_physics_interpolation()
	_ground = place.y
	_facing = facing
	rotation.y = facing
	seated = true


func is_open(way: Vector2, distance: float) -> bool:
	return _is_open(way, distance)


func step_to(at: Vector2, delta: float) -> void:
	_move_to(at, delta)


func face(way: Vector2) -> void:
	_facing = atan2(way.x, way.y)
	rotation.y = _facing


func face_to(way: Vector2, delta: float) -> void:
	if way != Vector2.ZERO:
		_turn(way, delta)


## Повторный вызов не начинает клип заново, если не просить.
func play_clip(clip: StringName, blend := 0.35, again := false) -> void:
	if again and _clip == clip:
		_animation.stop(true)
	elif _clip == clip:
		return
	_play(clip, blend)


## Сколько циклов клипа в секунду для модели своего роста.
func pace_clip(cycles: float) -> void:
	_animation.speed_scale = cycles / _visual.scale.x * _animation.current_animation_length


func walk_at(pace: float) -> void:
	_pace = pace
	play_clip(walk_clip)
	_animate_walk()


func head_bone() -> Skeleton3D:
	return _head.get_skeleton()


# --- общее ---

func _watch_player() -> void:
	var target := Vector3.INF
	var to := crowd.player_head - global_position
	var near := 4.5 if state != State.SHOCK else INF
	if crowd.kids_look_away and not is_adult():
		near = 0.0
	if crowd.player_head != Vector3.INF and Vector2(to.x, to.z).length() < near:
		target = crowd.player_head
	elif _partner:
		target = _partner.global_position + Vector3.UP * (1.15 if _partner.seated else _partner.height * 0.93)
	_head.target = Vector3.INF if _is_at_lips() else target


## Рука с сигаретой у рта.
func _is_at_lips() -> bool:
	if _clip not in SMOKING or _animation.current_animation != _clip:
		return false
	var part := fmod(_animation.current_animation_position / _animation.current_animation_length * 2.0, 1.0)
	return part > DRAG.x and part < DRAG.y


func _turn(to: Vector2, delta: float) -> void:
	_facing = lerp_angle(_facing, atan2(to.x, to.y), 1.0 - exp(-turn_speed * delta))
	rotation.y = _facing


func _move_to(at: Vector2, delta: float) -> void:
	global_position = Vector3(at.x, move_toward(global_position.y, _ground, 2.5 * delta), at.y)
	_probe(false)


## Высота земли под ногами. Луч нужен, только если сдвинулся.
func _probe(force: bool) -> void:
	var at := Vector2(global_position.x, global_position.z)
	if not force and at.distance_squared_to(_probed) < 0.03:
		return
	_probed = at
	var land := crowd.land_height(global_position)
	var top := land + 1.5 if force and not is_nan(land) else global_position.y + 0.6
	_ray.from = Vector3(at.x, top, at.y)
	_ray.to = Vector3(at.x, top - 3.0, at.y)
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty() and not hit.collider is RigidBody3D and hit.normal.y > 0.6:
		_ground = hit.position.y
	elif not is_nan(land):  # коллизия рельефа есть только рядом с игроком
		_ground = land


func _animate_walk() -> void:
	if _clip == walk_clip and _animation.has_animation(walk_clip):
		_animation.speed_scale = _pace / (walk_stride * _visual.scale.x) * _animation.get_animation(walk_clip).length


func _play(clip: StringName, blend := 0.35) -> void:
	_animation.speed_scale = 1.0
	_clip = clip
	if _animation.has_animation(clip):
		_animation.play(clip, blend)


func _clip_length(clip: StringName) -> float:
	return _animation.get_animation(clip).length if _animation.has_animation(clip) else 1.0

## Убирает жителя с карты или возвращает на его место. Так гости «Спарты» появляются только вечером.
func set_away(away: bool) -> void:
	if away == school_away:
		return
	school_away = away
	collision_layer = 0 if away else 1
	if away:
		hush()
		_partner = null
		if brawl:
			brawl.drop()
		set_tier(1000.0)
		return
	if not route:
		_post = _home
		_post_facing = _home_facing
		global_position = Vector3(_home.x, global_position.y, _home.y)
		_facing = _home_facing
		rotation.y = _facing
	_resume()
	set_tier(0.0)
	reset_physics_interpolation()


# Уход из школьного двора. Движение по пути обновляется и вдали от камеры.
var school_away := false
var school_exit := PackedVector2Array()
var _day_place: Transform3D
var _day_layer := 1

func school_schedule(open: bool, leaving: bool, delta: float) -> void:
	if school_away:
		if open and not leaving:
			school_away = false
			global_transform = _day_place
			_facing = rotation.y
			_ground = global_position.y
			collision_layer = _day_layer
			_resume()
			reset_physics_interpolation()
			set_tier(0.0)
		return
	if school_exit.is_empty():
		if not leaving and open: return
		if state >= State.FIGHT and open: return  # сначала додерётся, встанет и вернётся
		if brawl: brawl.drop()
		_day_place = global_transform
		_day_layer = collision_layer if collision_layer else 1
		hush()
		_partner = null
		state = State.WALK
		_play(walk_clip)
		var p := global_position
		var lane_offset := (get_index() % 3 - 1) * 0.35
		if p.x > 425.0:
			if p.z > 270:
				school_exit.append_array(PackedVector2Array([Vector2(449,307),Vector2(441,271),Vector2(429,234)]))
			school_exit.append_array(PackedVector2Array([Vector2(427,224),Vector2(424,216),Vector2(422,208)]))
		elif p.z < 255:
			school_exit.append_array(PackedVector2Array([Vector2(401,240),Vector2(422,234),Vector2(427,225),Vector2(424,216),Vector2(422,208)]))
		elif route:
			school_exit.append(Vector2(356,273))
		else:
			school_exit.append_array(PackedVector2Array([Vector2(368,292.4),Vector2(365.75,292.4),Vector2(363.77,292.22),Vector2(361,293.14),Vector2(355,273)]))
		for k in school_exit.size():
			school_exit[k] += Vector2(lane_offset,lane_offset)
	if open:
		var at := Vector2(global_position.x,global_position.z)
		var next := _walk_to(at, school_exit[0], maxf(speed,1.35), delta)
		velocity = (next - at) / delta
		at = next
		_blocked = _blocked + delta if _halt else maxf(_blocked - delta,0.0)
		if _blocked > 2.0:  # жители застряли друг за другом: проходят, игрока всё равно обходят
			_blocked = 0.0
			_squeeze = 2.5
		var left := at.distance_to(school_exit[0])
		if left < 0.12 or (left < 1.2 and crowd.is_taken(self,school_exit[0],PERSONAL)): school_exit.remove_at(0)
	if not open or school_exit.is_empty():
		school_exit.clear()
		school_away = true
		collision_layer = 0
		set_tier(1000.0)
		hide()

