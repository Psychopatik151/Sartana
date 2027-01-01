class_name Npc
extends AnimatableBody3D
## Прохожий: ходит по своему пути, останавливается и чем-то занят, обходит людей, отскакивает от машин.
## Если машина всё же сбила, падает, лежит и встаёт. Лицо смотрит по +Z. Всеми управляет NpcCrowd.

enum State { WALK, BUSY, DODGE, FALL, LIE, RISE }

@export var height := 1.7  # рост без головного убора, м
@export_group("Путь")
@export var route: Path3D  # без пути сидит или стоит на месте
@export var start := 0.0  # где на пути начинает, доля длины 0..1
@export var backwards := false  # идёт от конца пути к началу
@export var speed := 1.3  # м/с
@export var lane := 0.45  # держится правее середины пути, м
@export var side_limit := 0.9  # дальше от середины не отходит, м
@export var stop_at_points := false  # занятие в каждой точке пути, а не через расстояние
@export var walk_between := Vector2(25.0, 50.0)  # метров между остановками
@export_group("Занятия")
@export var busy_time := Vector2(4.0, 9.0)  # секунд на одно занятие
@export var busy_clips: Array[StringName] = [&"Stand"]
@export var seated := false
@export var friend: Npc  # с ним останавливается поговорить, проходя мимо
@export var talk_time := Vector2(12.0, 20.0)
@export var talk_clip := &"Talk"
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

const LIBRARY := "res://assets/models/npc/npc_anims.res"
const MODEL_HEIGHT := 1.768  # рост моделей до масштаба
const RADIUS := 0.28
const PERSONAL := 0.75  # м между серединами тел при обходе
const LOOK_AHEAD := 3.0
const SLOW_STEP := 0.15  # как часто вдали двигается скелет, с
const DODGE_SPEED := 3.2
const DODGE_TIME := 1.3  # за столько секунд до наезда отскакивает
const PATIENCE := 6.0  # сколько ждёт, если дорогу загородили

var crowd: NpcCrowd
var state := State.WALK
var tier := 0  # 0 рядом, 1 вдали, 2 не видно

var _length := 0.0
var _along := 0.0
var _way := 1.0
var _side := 0.0
var _to_stop := 0.0
var _timer := 0.0
var _blocked := 0.0
var _pace := 0.0
var _facing := 0.0
var _ground := 0.0
var _probed := Vector2.INF
var _goal := Vector2.ZERO
var _slide := Vector2.ZERO
var _clip := &""
var _lag := 0.0
var _partner: Npc
var _talked := false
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
	_visual.scale = Vector3.ONE * (height / MODEL_HEIGHT)
	_facing = global_rotation.y
	if carried:
		_carried_rest = carried.transform
	_ground = global_position.y
	_head = NpcHead.new()
	(_model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(_head)
	_animation.root_node = _animation.get_path_to(_model)
	if not _animation.has_animation_library(&"") and ResourceLoader.exists(LIBRARY):
		_animation.add_animation_library(&"", load(LIBRARY))
	_ray.collision_mask = 1


## Вызывает NpcCrowd, когда пути стоят на своих местах.
func setup() -> void:
	_ray.exclude = crowd.bodies
	if route:
		_length = route.curve.get_baked_length()
		for i in route.curve.point_count:
			_points.append(route.curve.get_closest_offset(route.curve.get_point_position(i)))
		_along = clampf(start, 0.0, 1.0) * _length
		_way = -1.0 if backwards else 1.0
		_side = _lane_side()
		_next_point = _find_next_point()
		_to_stop = randf_range(walk_between.x, walk_between.y) * randf()
		var at := _on_route(_along, _side)
		global_position = Vector3(at.x, global_position.y, at.y)
		_probe(true)
		global_position.y = _ground
		var ahead := _tangent()
		_facing = atan2(ahead.x, ahead.y)
		_play(walk_clip)
	else:
		_start_busy()
	rotation = Vector3(0.0, _facing, 0.0)
	_animation.advance(randf() * 2.0)
	reset_physics_interpolation()


## Чем дальше камера, тем меньше работы. Невидимые стоят.
func set_tier(distance: float) -> void:
	var value := 0 if distance < 60.0 else (1 if distance < 150.0 else 2)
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
	_timer -= delta
	match state:
		State.WALK:
			_walk(delta)
		State.BUSY:
			_busy(delta)
		State.DODGE:
			_dodge(delta)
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
				_resume()
	if state < State.FALL:
		_watch_cars()
		_watch_player()


# --- ходьба ---

func _walk(delta: float) -> void:
	var at := Vector2(global_position.x, global_position.z)
	var side := _choose_side(at)
	var wanted := speed
	if is_inf(side):
		wanted = 0.0
		_blocked += delta
		if _blocked > PATIENCE:  # не пропускают: разворачивается
			_turn_back()
			_blocked = 0.0
	else:
		_blocked = maxf(_blocked - delta, 0.0)
		_side = move_toward(_side, side, 0.9 * delta)
	_pace = move_toward(_pace, wanted, 3.0 * delta)
	# точка впереди по пути: к ней идёт и после того, как отскочил в сторону
	var target := _on_route(clampf(_along + _way * 0.6, 0.0, _length), _side)
	var to := target - at
	var gap := to.length()
	if gap > 0.02:
		at += to / gap * minf(_pace * delta, gap)
		if _pace > 0.05:
			_turn(to, delta)
	if gap < 0.9:
		_along = clampf(_along + _way * _pace * delta, 0.0, _length)
		_to_stop -= _pace * delta
	_move_to(at, delta)
	_animate_walk()
	_look_for_stop(at)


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
	if _timer > 0.0:
		return
	if _partner and not seated:
		_partner._partner = null
		_partner = null
	if route:
		state = State.WALK
		_play(walk_clip)
	else:
		_start_busy()


## Боковое смещение, при котором впереди никого нет. INF, если не обойти.
func _choose_side(at: Vector2) -> float:
	var ahead := _tangent()
	var right := Vector2(-ahead.y, ahead.x) * _way  # вправо от направления пути, а не движения
	var centre := _on_route(_along, 0.0)
	var wanted := _lane_side()
	var near := INF
	var from := 0.0
	for i in crowd.obstacles.size():
		if crowd.owners[i] == self:
			continue
		var spot := crowd.obstacles[i]
		var along := (spot - at).dot(ahead)
		if along < -0.2 or along > LOOK_AHEAD:
			continue
		var side := (spot - centre).dot(right)
		if absf(side - wanted) < PERSONAL and along < near:
			near = along
			from = side
	if is_inf(near):
		return wanted
	var a := from + PERSONAL
	var b := from - PERSONAL
	var best := a if absf(a - _side) < absf(b - _side) else b
	if absf(best) > side_limit:
		best = a + b - best
	if absf(best) > side_limit:
		return INF if near < 1.1 else wanted
	# вплотную сначала отходит вбок и не толкает
	if near < 0.7 and absf(from - _side) < PERSONAL * 0.8:
		_side = move_toward(_side, best, 0.02)
		return INF
	return best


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
		if fast > hit_speed and car.touches(global_position, height, RADIUS + fast * 0.034):
			if not seated:
				_knock_down(motion)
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
	_goal = Vector2(global_position.x, global_position.z) + away * need
	_timer = 1.2
	_play(walk_clip, 0.1)


func _dodge(delta: float) -> void:
	var at := Vector2(global_position.x, global_position.z)
	var to := _goal - at
	_pace = DODGE_SPEED
	if to.length() > 0.05:
		at += to.limit_length(DODGE_SPEED * delta)
		_turn(to, delta * 3.0)
		_animate_walk()
	elif _clip != &"Stand":
		_play(&"Stand")
	_move_to(at, delta)
	if _timer <= 0.0:
		_resume()


func _knock_down(motion: Vector2) -> void:
	collision_layer = 0  # машина не врезается в человека, как в столб
	_partner = null
	_head.target = Vector3.INF
	state = State.FALL
	_slide = motion.limit_length(9.0) * 0.55
	_facing = atan2(-motion.x, -motion.y) if falls_back else atan2(motion.x, motion.y)
	rotation.y = _facing
	if not _is_open(_slide.normalized(), _slide.length() * 0.4 + 0.5):
		_slide = Vector2.ZERO
	_play(&"Fall", 0.08)
	_timer = _clip_length(&"Fall")


func _fall(delta: float) -> void:
	_slide = _slide.move_toward(Vector2.ZERO, 7.0 * delta)
	_move_to(Vector2(global_position.x, global_position.z) + _slide * delta, delta)
	if _timer <= 0.0 and _slide.is_zero_approx():
		state = State.LIE
		_timer = randf_range(lie_time.x, lie_time.y)


func _resume() -> void:
	_pace = 0.0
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


# --- общее ---

func _watch_player() -> void:
	var target := Vector3.INF
	var to := crowd.player_head - global_position
	if crowd.player_head != Vector3.INF and Vector2(to.x, to.z).length() < 4.5:
		target = crowd.player_head
	elif _partner:
		target = _partner.global_position + Vector3.UP * (1.15 if _partner.seated else _partner.height * 0.93)
	_head.target = target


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
