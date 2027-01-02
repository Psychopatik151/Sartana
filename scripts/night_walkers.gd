class_name NightWalkers
extends NpcCrowd
## Ночные прохожие у школы. Днём по улице ходят одни люди, ночью другие, в ливень не гуляет никто.
## Люди появляются и пропадают, пока на них не смотрят. Если смотреть не отрываясь, сменятся через полчаса игры.

@export_range(0.0, 24.0) var from := 21.5  # с этого часа выходят ночные
@export_range(0.0, 24.0) var to := 5.5  # и до этого часа гуляют

const PATIENCE := 30.0  # игровых минут

var day_crowd: NpcCrowd  # дневные жители, ставит main.gd
var _clock: DayCycle
var _weather: Weather
var _wait := 0.5
var _late := {}  # Npc: с какой минуты ему пора появиться или уйти


func _ready() -> void:
	super()
	_clock = get_tree().get_first_node_in_group(&"day_cycle")
	_weather = get_tree().get_first_node_in_group(&"weather")
	_settle.call_deferred()


## Сразу после запуска все оказываются там, где должны быть в этот час.
func _settle() -> void:
	_swap(true)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.5
		_swap(false)


func _swap(now: bool) -> void:
	var night := _clock.is_between(from, to)
	var dry := _weather == null or not _weather.is_pouring()
	for npc in people:
		_move(npc, night and dry, now)
	if not day_crowd:
		return
	for npc in day_crowd.people:
		# остальных дневных жителей уводит со двора street_night.gd
		if npc.route and npc.name != &"Sweeper":
			_move(npc, not night and dry, now)


func _move(npc: Npc, outside: bool, now: bool) -> void:
	if npc.school_away != outside:
		_late.erase(npc)
		return
	var minute := _clock.total_minutes()
	if not _late.has(npc):
		_late[npc] = minute
	var camera := get_viewport().get_camera_3d()
	var seen := camera != null and camera.global_position.distance_to(npc.global_position) < 150.0 \
			and camera.is_position_in_frustum(npc.global_position + Vector3.UP)
	if now or not seen or minute - float(_late[npc]) > PATIENCE:
		npc.set_away(not outside)
		_late.erase(npc)
