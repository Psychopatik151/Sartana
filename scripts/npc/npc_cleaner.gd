class_name NpcCleaner
extends Npc
## Школьная техничка: метёт двор по своему пути и ругается на тех, кто ходит по подметённому, ездит и курит.
## Если не уняться, идёт на героя с метлой. Никого не бьёт. Фразы в списках ниже, одна строка одна фраза.

@export_group("Характер")
@export_multiline var scold := ""  # герой топчется рядом или бежит
@export_multiline var scold_wheels := ""  # ездит по двору
@export_multiline var scold_smoke := ""  # курит
@export_multiline var scold_people := ""  # проворчать на прохожего или просто так
@export_multiline var threat := ""  # третье замечание: пошла с метлой
@export var patience := 3  # на каком замечании берётся за метлу
@export var chase_speed := 2.6

const SEE := 6.5  # м
const SEE_WHEELS := 14.0
const CHASE_TIME := 7.0
const REACH := 1.5  # м, догнала
const QUIET := 90.0  # с спокойствия, и старые замечания забыты

var _annoyed := 0
var _scold_left := 5.0
var _grumble_left := 15.0
var _quiet := 0.0
var _chase_left := 0.0
var _last := ""


func _physics_process(delta: float) -> void:
	super(delta)
	if school_away or tier > 0:
		return
	_scold_left -= delta
	_grumble_left -= delta
	_quiet += delta
	if _quiet > QUIET:
		_annoyed = 0
	if _scold_left > 0.0 or not can_react() or crowd.is_talking():
		return
	_scold_left = 0.4
	var lines := _reason()
	if not lines.is_empty():
		_annoyed += 1
		_quiet = 0.0
		_scold_left = 6.5
		if _annoyed >= patience and crowd.player_head != Vector3.INF and not seated:
			_annoyed = 0
			_chase_left = CHASE_TIME
			_scold_left = 20.0
			lines = threat
		react(_pick(lines), 3.2)
	elif _grumble_left <= 0.0:
		_grumble_left = randf_range(16.0, 32.0)
		if crowd.player_head != Vector3.INF and crowd.player_head.distance_to(global_position) < NpcSmallTalk.HEAR:
			say(_pick(scold_people), 3.0)


## За что ругать прямо сейчас. Пусто, если герой ведёт себя прилично.
func _reason() -> String:
	var hero := get_tree().get_first_node_in_group(&"player") as Player
	if not hero:
		return ""
	if not hero.visible:
		for car in crowd.cars:
			if car.body.get("active") and car.body.linear_velocity.length() > 1.5 \
					and car.body.global_position.distance_to(global_position) < SEE_WHEELS:
				return scold_wheels
	if crowd.player_head == Vector3.INF:
		return ""
	var distance := crowd.player_head.distance_to(global_position + Vector3.UP * 1.65)
	if distance > SEE or not sees(crowd.player_head):
		return ""
	if not hero.visible:  # на велосипеде или мопеде
		return scold_wheels
	var smoking := get_tree().get_first_node_in_group(&"smoking") as HeroSmoking
	if smoking and smoking.smoking:
		return scold_smoke
	var fast := Vector2(hero.velocity.x, hero.velocity.z).length()
	return scold if fast > 3.0 or (distance < 2.2 and fast > 0.5) else ""


func _pick(lines: String) -> String:
	var all := lines.split("\n", false)
	if all.size() > 1 and _last in all:
		all.remove_at(all.find(_last))
	_last = all[randi() % all.size()] if not all.is_empty() else "Оф, мана!"
	return _last


## Пока злится, идёт за героем с метлой, догнала или устала: возвращается мести.
func _shock(delta: float) -> void:
	if _chase_left <= 0.0:
		super(delta)
		return
	_chase_left -= delta
	var hero := crowd.player_head
	var at := Vector2(global_position.x, global_position.z)
	var to := Vector2(hero.x, hero.z) - at
	if hero == Vector3.INF or _chase_left <= 0.0:
		_chase_left = 0.0
		_timer = 0.0
		return
	if to.length() < REACH:
		_chase_left = 0.0
		_play(busy_clips[0])
		_show_bubble(_pick(scold))
		_timer = 2.6
		return
	play_clip(walk_clip)
	_walk_to(at, at + to, chase_speed, delta)
