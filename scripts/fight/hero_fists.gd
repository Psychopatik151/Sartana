class_name HeroFists
extends Node
## Кулаки героя: левая кнопка мыши бьёт, правая держит блок, Q перекат. Кладётся внутрь Player.
## Кровь, оружие и смерть не предусмотрены: проигравший падает и встаёт.
##
## Сила от мышц: get_tree().set_group(&"fists", &"strength", 1.3). 1.0 обычная.
## Прервать драку: get_tree().call_group(&"fists", &"stop_fight").
## О драке узнают группы "social" (телефон) и "police", обе через report(kind, place, npc).

signal fight_started(npc: Npc)
signal npc_down(npc: Npc)
signal hero_down(npc: Npc)

@export_range(0.3, 3.0) var strength := 1.0  # множитель силы удара, его меняет накачанность
@export var health_max := 100.0
@export var recovery := 9.0  # здоровья в секунду, когда давно не били, но только до rested
@export var rested := 50.0  # до стольких отдышится сам, дальше быстро лечит еда
@export var slow_recovery := 0.5  # здоровья в секунду после rested: без еды полное минуты за полторы
@export var jab_power := 11.0
@export var cross_power := 20.0
@export_range(0.0, 1.0) var block_part := 0.15  # сколько удара проходит сквозь блок
@export var roll_distance := 3.4

const REACH := 2.3  # м, с такого расстояния герой сам делает шаг к цели
const HIT_REACH := 1.5
const HIT_TIME := 0.2  # с от щелчка до касания
const ROLL_TIME := 0.62  # с движения, столько же героя нельзя задеть
const ROLL_PACE := 1.55
const ROLL_LOCK := 0.8
const BUFFER := 0.3  # щелчок чуть раньше времени не теряется
const WITNESS := 9.0  # м, отсюда видят драку
const QUIET := 4.0  # с без ударов, и драка забыта
const LIBRARY := "res://assets/models/npc/fight_anims.res"
const LOCKED_KEYS: Array[Key] = [KEY_E, KEY_B, KEY_F, KEY_SPACE]  # лёжа в машину не сядешь
const LOWER := ["DEF-hips", "DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe"]
const POPS := ["БАЦ!", "БУМ!", "ХЛОП!", "ТРЯСЬ!", "БДЫЩ!"]
const WITNESS_LINES := ["Хватит, вы чего!", "Э, а ну разошлись!", "Во дают!", "Люди, драка!", "Делать вам нечего!"]
const ELDER_LINES := ["Бесстыжий!", "Я твою маму знаю!", "Совсем совесть потерял?"]

var health := 100.0
var downed := false
var blocking := false

var _hud := FightHud.new()
var _clock := 0.0
var _free_at := 0.0  # когда можно бить снова
var _hit_at := INF
var _hit_heavy := false
var _target: Npc
var _queued := -INF
var _combo := 0
var _combo_until := 0.0
var _roll_until := 0.0
var _safe_until := 0.0  # после подъёма сразу не бьют
var _up_at := INF
var _last_blow := -INF
var _next_attack := 0.0
var _rivals: Array[Npc] = []  # с кем идёт драка
var _beaten_by: Npc
var _guard := 0.0
var _shake := 0.0
var _hit_push := 0.0  # до этого времени действует рывок
var _sounds := {}

@onready var _player: Player = get_parent()
@onready var _tree: AnimationTree = _player.get_node("AnimationTree")
@onready var _camera: Camera3D = _player.get_node("Visual/CameraPivot/SpringArm3D/Camera3D")


func _ready() -> void:
	add_to_group(&"fists")
	process_physics_priority = -2  # рывок нужен раньше шага героя
	health = health_max
	add_child(_hud)
	_build_animation()
	var hits := AudioStreamRandomizer.new()
	hits.random_pitch = 1.12
	for i in 3:
		hits.add_stream(-1, load("res://assets/audio/fight/hit_%d.wav" % (i + 1)))
	_sounds = {&"hit": hits}
	for title: String in ["swing", "block", "fall"]:
		_sounds[StringName(title)] = load("res://assets/audio/fight/%s.wav" % title)


# --- для жителей ---

func hero_place() -> Vector3:
	return _player.global_position


## Герой на месте и на ногах: не в машине, не в полёте и не лежит.
func is_here() -> bool:
	return _player.active and _player.visible and not downed


## Дерётся, держит блок или лежит: не время есть и отвлекаться.
func is_busy() -> bool:
	return downed or blocking or _in_fight()


## Лечит, например после еды. Полное здоровье 100.
func heal(amount: float) -> void:
	if not downed:
		health = clampf(health + amount, 0.0, health_max)


## Бьют по очереди, даже если дерутся несколько.
func may_attack() -> bool:
	return is_here() and _clock >= _next_attack and _clock >= _safe_until


## Житель замахнулся: над ним знак, есть полсекунды на блок или перекат.
func warn(npc: Npc) -> void:
	_next_attack = _clock + 1.15
	_hud.warn(npc)


func take_hit(power: float, npc: Npc) -> void:
	if not is_here() or _clock < _safe_until:
		return
	if _clock < _roll_until:
		play_sound(&"swing", _player.global_position)
		return
	_last_blow = _clock
	var from := _flat(npc.global_position - _player.global_position)
	var place := _player.global_position + Vector3.UP * 1.45 + from * 0.3
	if blocking and _facing().dot(from) > 0.2:
		health -= power * block_part
		play_sound(&"block", place)
		_player.dash = -from * 1.2
		_shake = 0.3
	else:
		health -= power
		play_sound(&"hit", place)
		_hud.pop(place, POPS.pick_random())
		_shoot(&"Hurt_Head" if randf() < 0.6 else &"Hurt_Body")
		_hit_at = INF
		_free_at = maxf(_free_at, _clock + 0.35)
		_player.dash = -from * 2.2
		_shake = 1.0
	_hit_push = _clock + 0.12
	if health <= 0.0:
		_fall(npc)


func play_sound(title: StringName, place: Vector3) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = _sounds[title]
	player.bus = &"Шаги"
	player.volume_db = 8.0
	player.unit_size = 6.0
	player.max_distance = 45.0
	_player.get_parent().add_child(player)
	player.global_position = place
	player.finished.connect(player.queue_free)
	player.play()


## Прекращает драку, например когда приехала полиция.
func stop_fight() -> void:
	for npc in _rivals:
		npc.brawl.calm_down(NpcBrawl.DONE.pick_random())
	_rivals.clear()


# --- управление ---

func _input(event: InputEvent) -> void:
	# лежащий герой не садится в машину, не прыгает и не болтает
	if downed and event is InputEventKey and event.pressed and event.physical_keycode in LOCKED_KEYS \
			and _player.active:
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_here() or _player.frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return  # первый щелчок только возвращает мышь
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_queued = _clock
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			blocking = true
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q:
		_roll()


func _physics_process(delta: float) -> void:
	_clock += delta
	if downed and _clock >= _up_at:
		_rise()
	if blocking and (not is_here() or not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		blocking = false
	if not is_here():
		_hit_at = INF
		_queued = -INF
	if _clock - _queued < BUFFER and _clock >= _free_at:
		_queued = -INF
		_punch()
	if _clock >= _hit_at:
		_hit_at = INF
		_land_punch()
	if _clock >= _roll_until and _clock >= _hit_push:
		_player.dash = Vector3.ZERO
	_player.slow = 0.45 if blocking else 1.0
	_player.face = _wanted_face()
	if _clock - _last_blow > QUIET and not downed:
		health = minf(health + (recovery if health < rested else slow_recovery) * delta, health_max)
	_rivals = _rivals.filter(func(npc: Npc) -> bool: return npc.brawl.is_fighting())


func _process(delta: float) -> void:
	var wanted := 1.0 if is_here() and (blocking or _in_fight()) else 0.0
	_guard = move_toward(_guard, wanted, 6.0 * delta)
	_tree.set("parameters/fight_guard/blend_amount", _guard)
	_tree.set("parameters/fight_pose/transition_request", "block" if blocking else "guard")
	_shake = move_toward(_shake, 0.0, 5.0 * delta)
	_camera.h_offset = sin(_clock * 70.0) * 0.035 * _shake
	_camera.v_offset = cos(_clock * 55.0) * 0.025 * _shake
	var rival := _target if _target and _target.brawl and _target.brawl.is_fighting() else null
	if not rival and not _rivals.is_empty():
		rival = _rivals[0]
	_hud.show_health(health / health_max, rival, _player.visible and (rival != null or health < health_max))


func _in_fight() -> bool:
	return not _rivals.is_empty() or _clock - _last_blow < 1.2


func _punch() -> void:
	var found := _find_target()
	if found and found.temper in [Npc.Temper.CHILD, Npc.Temper.ELDER]:
		_refuse(found)
		return
	_target = found
	var heavy := _combo == 2 and _clock < _combo_until
	_combo = 0 if heavy or _clock >= _combo_until else _combo
	_combo = 0 if heavy else _combo + 1
	_combo_until = _clock + 0.9
	_hit_heavy = heavy
	_hit_at = _clock + HIT_TIME
	_free_at = _clock + (0.62 if heavy else 0.4)
	_shoot(&"Cross" if heavy else &"Jab", 0.06)
	play_sound(&"swing", _player.global_position + Vector3.UP * 1.4)
	if _target:
		_last_blow = _clock
		var to := _target.global_position - _player.global_position
		var gap := Vector2(to.x, to.z).length() - 1.0
		if gap > 0.05:
			_player.dash = _flat(to) * gap / HIT_TIME
			_hit_push = _hit_at
	_scare_kids()


func _land_punch() -> void:
	if not _target or not is_instance_valid(_target) or not can_hit(_target):
		return
	var to := _target.global_position - _player.global_position
	if Vector2(to.x, to.z).length() > HIT_REACH or absf(to.y) > 1.2:
		return
	var npc := _target
	var fresh := not npc.brawl or not npc.brawl.is_fighting()
	if not npc.brawl:
		npc.brawl = NpcBrawl.new(npc, self)
	var place := npc.global_position + Vector3.UP * npc.height * 0.85 - _flat(to) * 0.2
	play_sound(&"hit", place)
	_hud.pop(place, POPS.pick_random())
	_shake = 0.5
	var fell := npc.brawl.take_hit((cross_power if _hit_heavy else jab_power) * strength,
			_player.global_position, _hit_heavy)
	if fresh:
		fight_started.emit(npc)
		_report(&"fight", npc)
		_call_witness(npc)
	if fell:
		_rivals.erase(npc)
		play_sound(&"fall", npc.global_position)
		_hud.stars(npc, npc.head_bone())
		npc_down.emit(npc)
		_report(&"fight_won", npc)
		get_tree().call_group(&"police", &"report", &"knockout", npc.global_position, npc)
	elif npc.brawl.is_fighting() and npc not in _rivals:
		_rivals.append(npc)


func can_hit(npc: Npc) -> bool:
	return npc.tier == 0 and npc.is_visible_in_tree() and npc.is_around() and npc.state < Npc.State.FALL and npc.temper != Npc.Temper.CALM


## Ближайший житель перед героем. Смотрит туда, куда камера, или туда, куда идёт герой.
func _find_target() -> Npc:
	var ahead := _flat(_player.velocity) if _player.velocity.length() > 1.0 else _flat(-_camera.global_basis.z)
	var best := INF
	var found: Npc
	for npc in _people():
		if not can_hit(npc):
			continue
		var to := npc.global_position - _player.global_position
		var distance := Vector2(to.x, to.z).length()
		if distance > REACH or absf(to.y) > 1.2:
			continue
		var angle := ahead.angle_to(_flat(to))
		if angle > 1.3 and distance > 1.0:
			continue
		var score := distance + angle - (0.6 if npc in _rivals else 0.0)
		if score < best:
			best = score
			found = npc
	return found


## Жители всех групп: дневных и ночных.
func _people() -> Array[Npc]:
	var all: Array[Npc] = []
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		all.append_array(crowd.people)
	return all


func _refuse(npc: Npc) -> void:
	_free_at = _clock + 0.6
	if npc.temper == Npc.Temper.ELDER:
		npc.say(ELDER_LINES.pick_random(), 2.5)
		_hud.say("На стариков рука не поднимается")
	else:
		_hud.say("Детей не бьём")


func _roll() -> void:
	if _clock < _free_at or not _player.is_on_floor():
		return
	var way := _player.wanted_direction()
	if way == Vector3.ZERO:
		# без клавиш назад, а если там кто-то стоит, вбок
		for angle: float in [PI, PI * 0.5, -PI * 0.5, PI * 0.25, -PI * 0.25]:
			way = _facing().rotated(Vector3.UP, angle)
			if not _player.test_move(_player.global_transform, way * 1.2):
				break
	_hit_at = INF
	_roll_until = _clock + ROLL_TIME
	_free_at = _clock + ROLL_LOCK
	_player.dash = way * roll_distance / ROLL_TIME
	_body(&"Roll", ROLL_PACE)


func _fall(npc: Npc) -> void:
	health = 0.0
	downed = true
	blocking = false
	_beaten_by = npc
	_hit_at = INF
	_player.downed = true
	_player.dash = Vector3.ZERO
	_up_at = _clock + _tree.get_animation(&"fight/Knockout").length - 0.25
	_body(&"fight/Knockout", 1.0)
	play_sound(&"fall", _player.global_position)
	_hud.stars(_player, _player.find_children("*", "Skeleton3D", true, false)[0])
	for rival in _rivals:
		if rival == npc:
			rival.brawl.hero_lost()
		else:
			rival.brawl.calm_down()
	_rivals.clear()
	hero_down.emit(npc)
	_report(&"fight_lost", npc)


func _rise() -> void:
	downed = false
	_up_at = INF
	_player.downed = false
	health = health_max * 0.5
	_safe_until = _clock + 1.5


func _wanted_face() -> Vector3:
	if downed and is_instance_valid(_beaten_by):
		return _flat(_beaten_by.global_position - _player.global_position) if _up_at - _clock > 4.0 else _facing()
	if _clock < _roll_until:
		return _flat(_player.dash)
	var near := is_instance_valid(_target) and _target.state < Npc.State.FALL \
			and _target.global_position.distance_to(_player.global_position) < 4.0
	if near and (_clock < _free_at or blocking):
		return _flat(_target.global_position - _player.global_position)
	if blocking or (_clock < _free_at and not near):
		return _flat(-_camera.global_basis.z)
	return Vector3.ZERO


func _report(kind: StringName, npc: Npc) -> void:
	get_tree().call_group(&"social", &"report", kind, npc.global_position, npc)


func _scare_kids() -> void:
	if not _target:
		return
	for npc in _people():
		if npc.temper == Npc.Temper.CHILD and not npc.seated and npc.tier == 0 and npc.is_around() and npc.state <= Npc.State.BUSY \
				and npc.global_position.distance_to(_player.global_position) < WITNESS * 0.7:
			if not npc.brawl:
				npc.brawl = NpcBrawl.new(npc, self)
			npc.brawl.scare(_player.global_position)


## Кто-нибудь из взрослых рядом возмущается.
func _call_witness(rival: Npc) -> void:
	var near := _people().filter(func(npc: Npc) -> bool:
		return npc != rival and npc.temper != Npc.Temper.CHILD and npc.tier == 0 and npc.state <= Npc.State.BUSY \
				and npc.global_position.distance_to(_player.global_position) < WITNESS)
	if not near.is_empty():
		var npc: Npc = near.pick_random()
		npc.say((ELDER_LINES if npc.temper == Npc.Temper.ELDER else WITNESS_LINES).pick_random(), 3.0)


func _facing() -> Vector3:
	return _player.model_direction()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


# --- анимация ---

## Добавляет в конец дерева анимаций стойку, удары и движения всем телом. Сцена игрока остаётся прежней.
func _build_animation() -> void:
	var animations: AnimationPlayer = _tree.get_node(_tree.anim_player)
	if not animations.has_animation_library(&"fight"):
		animations.add_animation_library(&"fight", load(LIBRARY))
	var tree := _tree.tree_root.duplicate() as AnimationNodeBlendTree
	var last := &"state"  # последний узел сцены перед выходом
	tree.disconnect_node(&"output", 0)
	var upper: Array[NodePath] = []
	var clip := animations.get_animation(&"fight/Guard")
	for i in clip.get_track_count():
		var path := clip.track_get_path(i)
		if not LOWER.any(func(part: String) -> bool: return path.get_concatenated_subnames().begins_with(part)):
			upper.append(path)

	var pose := AnimationNodeTransition.new()
	pose.xfade_time = 0.12
	pose.add_input("guard")
	pose.add_input("block")
	tree.add_node(&"fight_pose", pose)
	_add_clip(tree, &"fight_guard_clip", &"fight/Guard")
	_add_clip(tree, &"fight_block_clip", &"fight/Block")
	tree.connect_node(&"fight_pose", 0, &"fight_guard_clip")
	tree.connect_node(&"fight_pose", 1, &"fight_block_clip")
	var guard := AnimationNodeBlend2.new()
	tree.add_node(&"fight_guard", guard)
	tree.connect_node(&"fight_guard", 0, last)
	tree.connect_node(&"fight_guard", 1, &"fight_pose")

	var strike := AnimationNodeOneShot.new()
	strike.fadein_time = 0.05
	strike.fadeout_time = 0.18
	tree.add_node(&"fight_strike", strike)
	_add_clip(tree, &"fight_strike_clip", &"fight/Jab")
	tree.add_node(&"fight_strike_from", AnimationNodeTimeSeek.new())
	tree.connect_node(&"fight_strike_from", 0, &"fight_strike_clip")
	tree.connect_node(&"fight_strike", 0, &"fight_guard")
	tree.connect_node(&"fight_strike", 1, &"fight_strike_from")
	for node: AnimationNode in [guard, strike]:  # ноги продолжают идти
		node.filter_enabled = true
		for path in upper:
			node.set_filter_path(path, true)

	var body := AnimationNodeOneShot.new()
	body.fadein_time = 0.08
	body.fadeout_time = 0.25
	tree.add_node(&"fight_body", body)
	_add_clip(tree, &"fight_body_clip", &"Roll")
	tree.add_node(&"fight_body_pace", AnimationNodeTimeScale.new())
	tree.connect_node(&"fight_body_pace", 0, &"fight_body_clip")
	tree.connect_node(&"fight_body", 0, &"fight_strike")
	tree.connect_node(&"fight_body", 1, &"fight_body_pace")
	tree.connect_node(&"output", 0, &"fight_body")
	_tree.tree_root = tree


func _add_clip(tree: AnimationNodeBlendTree, title: StringName, clip: StringName) -> void:
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	tree.add_node(title, node)


func _shoot(clip: StringName, from := 0.0) -> void:
	_node(&"fight_strike_clip").animation = StringName("fight/" + clip)
	_tree.set("parameters/fight_strike/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_tree.set("parameters/fight_strike_from/seek_request", from)


func _body(clip: StringName, pace: float) -> void:
	_node(&"fight_body_clip").animation = clip
	_tree.set("parameters/fight_body_pace/scale", pace)
	_tree.set("parameters/fight_body/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _node(title: StringName) -> AnimationNodeAnimation:
	return (_tree.tree_root as AnimationNodeBlendTree).get_node(title) as AnimationNodeAnimation
