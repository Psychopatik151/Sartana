class_name NpcBrawl
extends RefCounted
## Драка со стороны жителя: подходит, замахивается, получает, сдаётся или убегает, потом возвращается на место.
## Создаётся, когда жителя впервые задели. Шаги вызывает Npc в состояниях FIGHT и FLEE.

enum Mode { NONE, APPROACH, SWING, REST, HURT, RUN, BREATHE, RETURN }

const HEALTH := 60.0
const REACH := 1.1  # м, на таком расстоянии бьёт
const HIT_REACH := 1.55  # м, дальше кулак не достаёт
const WINDUP := 0.53  # с от начала клипа Swing до касания
const CHASE_SPEED := 3.4
const RUN_SPEED := 4.8
const RUN_STRIDE := 5.0  # м за цикл бега
const RUN_TIME := Vector2(4.5, 7.0)
const GIVE_UP := 12.0  # м, дальше за героем не гонится
const SULK := 90.0  # с после проигрыша больше не лезет, а убегает
const CRUMB := 0.8  # м между отметками пути назад

const ANGRY := ["Ты чё, попутал?", "Ах ты так!", "Ну всё, держись!", "Руки убрал!", "Сам напросился!"]
const SCARED := ["Помогите!", "Ай! Не надо!", "Отстань от меня!", "Ненормальный!", "Мамочки!"]
const BEATEN := ["Всё, всё, сдаюсь!", "Ладно, мир.", "Ох, голова...", "Здоровый, зараза.", "Больше не лезу."]
const PROUD := ["То-то же!", "Полежи, подумай.", "Ещё раз полезешь, добавлю.", "Остынь, герой."]
const LEFT := ["И чтоб я тебя не видел!", "Давай, беги!", "Вот и вали."]
const DONE := ["Ладно, проехали.", "Всё, хватит."]

var mode := Mode.NONE
var health := HEALTH
var fists: HeroFists

var _npc: Npc
var _left := 0.0
var _struck := false
var _sulk_until := -INF
var _trail := PackedVector2Array()  # где проходил, чтобы вернуться той же дорогой, а не сквозь забор
var _heading := Vector2.ZERO
var _lost := 0.0
var _seat := Vector3.INF
var _seat_facing := 0.0
var _after := Mode.NONE


func _init(npc: Npc, hero_fists: HeroFists) -> void:
	_npc = npc
	fists = hero_fists


func is_fighting() -> bool:
	return mode in [Mode.APPROACH, Mode.SWING, Mode.REST, Mode.HURT] and _after != Mode.RUN


## Герой попал. true, если житель упал.
func take_hit(power: float, from: Vector3, heavy: bool) -> bool:
	_enter()
	health -= power / _npc.toughness
	var away := _flat(_npc.global_position - from).normalized()
	if health <= 0.0:
		mode = Mode.NONE
		_sulk_until = _now() + SULK
		_npc.fall_cause = &"fight"
		_npc.fall(away * 4.0)
		return true
	var brave := _npc.temper == Npc.Temper.BRAVE and _now() > _sulk_until
	if mode == Mode.NONE or mode >= Mode.RUN:
		_npc.say((ANGRY if brave else SCARED).pick_random(), 2.5)
	_after = Mode.APPROACH if brave else Mode.RUN
	# лёгкий удар не сбивает начатый замах, иначе житель никогда не ответит
	if brave and mode == Mode.SWING and not heavy:
		return false
	mode = Mode.HURT
	_left = 0.5
	_npc.face(-away)
	_npc.slide = away * (2.6 if heavy else 1.4)
	_npc.play_clip(&"fight/Hurt_Head" if heavy or randf() < 0.5 else &"fight/Hurt_Body", 0.06, true)
	return false


## Испугался, хотя его не трогали.
func scare(from: Vector3) -> void:
	if mode != Mode.NONE:
		return
	_enter()
	_run(from)
	_npc.say(SCARED.pick_random(), 2.0)


## Драка кончилась: герой упал, ушёл или вмешалась полиция.
func calm_down(line := "") -> void:
	if not is_fighting():
		return
	if line != "":
		_npc.say(line, 3.0)
	_breathe(1.5)


func hero_lost() -> void:
	calm_down(PROUD.pick_random())


## Встал после падения или отскочил от машины. false, если драться и возвращаться незачем.
func go_on(after_fall: bool) -> bool:
	if after_fall:
		health = HEALTH
		if _npc.fall_cause == &"fight":
			_npc.say(BEATEN.pick_random(), 3.0)
	elif mode == Mode.NONE:
		return false
	if after_fall or mode >= Mode.RUN:
		_npc.state = Npc.State.FLEE
		_breathe(1.5)
	else:
		_npc.state = Npc.State.FIGHT
		mode = Mode.REST
		_left = 0.3
	return true


## Житель уходит с карты посреди драки: всё забыто, сидевший снова сидит.
func drop() -> void:
	mode = Mode.NONE
	health = HEALTH
	_trail.clear()
	if _seat != Vector3.INF:
		_npc.sit_down(_seat, _seat_facing)
		_seat = Vector3.INF


func step(delta: float) -> void:
	_left -= delta
	_drop_crumb()
	match mode:
		Mode.APPROACH:
			_approach(delta)
		Mode.SWING:
			_npc.face_to(_to_hero(), delta * 2.5)
			if not _struck and _left <= 1.3 - WINDUP:
				_struck = true
				_strike()
			if _left <= 0.0:
				_rest(randf_range(0.35, 1.0))
		Mode.REST:
			_npc.face_to(_to_hero(), delta * 2.0)
			_step_back(delta)
			if _left <= 0.0:
				mode = Mode.APPROACH
		Mode.HURT:
			_slide(delta)
			if _left <= 0.0:
				if _after == Mode.RUN:
					_run(fists.hero_place())
				else:
					_rest(randf_range(0.0, 0.35))
		Mode.RUN:
			_flee(delta)
		Mode.BREATHE:
			if _left <= 0.0:
				mode = Mode.RETURN
				_npc.play_clip(_npc.walk_clip)
		Mode.RETURN:
			_go_back(delta)
	if is_fighting():
		_check_hero(delta)


func _enter() -> void:
	if _trail.is_empty():
		_trail.append(_at())
	if _npc.seated:
		_stand_up()
	_npc.leave_company()
	_npc.state = Npc.State.FIGHT


func _stand_up() -> void:
	_seat = _npc.global_position
	_seat_facing = _npc.rotation.y
	_npc.seated = false
	var ahead := Vector2(sin(_seat_facing), cos(_seat_facing))
	_npc.step_to(_at() + ahead * 0.6, 0.0)


func _approach(delta: float) -> void:
	var to := _to_hero()
	var gap := to.length()
	if gap > REACH:
		var way := _open_way(to.normalized())
		_npc.face_to(to, delta * 2.0)
		if way != Vector2.ZERO:
			_npc.step_to(_at() + way * minf(CHASE_SPEED * delta, gap - REACH + 0.02), delta)
		_move_clip(CHASE_SPEED if way != Vector2.ZERO else 0.0)
	elif fists.may_attack():
		mode = Mode.SWING
		_left = 1.3
		_struck = false
		_npc.play_clip(&"fight/Swing", 0.1, true)
		fists.warn(_npc)
	else:
		_npc.face_to(to, delta * 2.0)
		_npc.play_clip(&"fight/Guard", 0.15)


func _strike() -> void:
	var to := _to_hero()
	var facing := Vector2(sin(_npc.rotation.y), cos(_npc.rotation.y))
	if to.length() < HIT_REACH and absf(facing.angle_to(to)) < 0.9:
		fists.take_hit(_npc.punch, _npc)
	else:
		fists.play_sound(&"swing", _npc.global_position)


func _rest(time: float) -> void:
	mode = Mode.REST
	_left = time
	_npc.play_clip(&"fight/Guard", 0.2)


## Слишком близко, отступает, чтобы не стоять внутри героя.
func _step_back(delta: float) -> void:
	var to := _to_hero()
	if to.length() < 0.85 and _npc.is_open(-to.normalized(), 0.3):
		_npc.step_to(_at() - to.normalized() * 1.2 * delta, delta)


func _slide(delta: float) -> void:
	if _npc.slide.is_zero_approx():
		return
	if not _npc.is_open(_npc.slide.normalized(), 0.15):
		_npc.slide = Vector2.ZERO
		return
	_npc.step_to(_at() + _npc.slide * delta, delta)
	_npc.slide = _npc.slide.move_toward(Vector2.ZERO, 7.0 * delta)


## Герой ушёл далеко, сел в машину или лежит.
func _check_hero(delta: float) -> void:
	var gone := not fists.is_here() or _to_hero().length() > GIVE_UP
	_lost = _lost + delta if gone else 0.0
	if _lost > 1.5:
		calm_down(LEFT.pick_random())


func _run(from: Vector3) -> void:
	mode = Mode.RUN
	_after = Mode.NONE
	_npc.state = Npc.State.FLEE
	_left = randf_range(RUN_TIME.x, RUN_TIME.y)
	_heading = (_at() - _flat(from)).normalized()
	if _heading == Vector2.ZERO:
		_heading = Vector2.DOWN


func _flee(delta: float) -> void:
	if fists.is_here():
		var away := -_to_hero()
		if away.length() < 6.0:
			_heading = _heading.slerp(away.normalized(), minf(2.0 * delta, 1.0)).normalized()
	var way := _open_way(_heading)
	if way == Vector2.ZERO:  # загнан в угол
		_npc.play_clip(&"fight/Block", 0.2)
	else:
		_heading = way
		_npc.face_to(way, delta * 2.0)
		_npc.step_to(_at() + way * RUN_SPEED * delta, delta)
		_move_clip(RUN_SPEED)
	if _left <= 0.0:
		_breathe(randf_range(4.0, 8.0))


func _breathe(time: float) -> void:
	mode = Mode.BREATHE
	_after = Mode.NONE
	_lost = 0.0
	_left = time
	_npc.state = Npc.State.FLEE
	_npc.play_clip(&"Stand", 0.3)


func _go_back(delta: float) -> void:
	if _trail.is_empty():
		_finish(delta)
		return
	var to := _trail[-1] - _at()
	if to.length() < 0.15:
		_trail.remove_at(_trail.size() - 1)
		return
	if _npc.crowd.is_taken(_npc, _at() + to.normalized() * 0.5, 0.6):
		_npc.play_clip(&"Stand", 0.2)
		_left -= delta
		if _left < -4.0:  # на дороге кто-то стоит: идёт к следующей отметке
			_trail.remove_at(_trail.size() - 1)
			_left = 0.0
		return
	_npc.face_to(to, delta)
	_npc.step_to(_at() + to.limit_length(_npc.speed * delta), delta)
	_npc.walk_at(_npc.speed)


func _finish(delta: float) -> void:
	if _seat != Vector3.INF:
		var ahead := Vector2(sin(_seat_facing), cos(_seat_facing))
		_npc.face_to(ahead, delta)
		_npc.play_clip(&"Stand", 0.2)
		if absf(angle_difference(_npc.rotation.y, _seat_facing)) > 0.1:
			return
		_npc.sit_down(_seat, _seat_facing)
		_seat = Vector3.INF
	mode = Mode.NONE
	health = HEALTH
	_npc.resume()


func _drop_crumb() -> void:
	if mode == Mode.RETURN or mode == Mode.NONE:
		return
	var at := _at()
	if _trail.is_empty():
		_trail.append(at)
		return
	if at.distance_to(_trail[-1]) < CRUMB:
		return
	for i in _trail.size() - 1:  # вернулся туда, где уже был: петля не нужна
		if at.distance_to(_trail[i]) < CRUMB * 0.7:
			_trail.resize(i + 1)
			return
	_trail.append(at)


## Ближайшее к нужному свободное направление. Ноль, если идти некуда.
func _open_way(wanted: Vector2) -> Vector2:
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var way := wanted.rotated(angle)
		if _npc.is_open(way, 0.7) and not _npc.crowd.is_taken(_npc, _at() + way * 0.6, 0.55):
			return way
	return Vector2.ZERO


func _move_clip(pace: float) -> void:
	if pace <= 0.0:
		_npc.play_clip(&"fight/Guard", 0.2)
	else:
		_npc.play_clip(&"fight/Run", 0.15)
		_npc.pace_clip(pace / RUN_STRIDE)


func _to_hero() -> Vector2:
	return _flat(fists.hero_place()) - _at()


func _at() -> Vector2:
	return _flat(_npc.global_position)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
