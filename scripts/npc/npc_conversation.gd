class_name NpcConversation
extends Node
## Двое жителей болтают между собой, реплики видны над головами, пока игрок рядом.
## Одна строка это одна реплика, говорят по очереди. Румейские слова пишутся с переводом: {Кала!|Хорошо!}

@export var first: Npc
@export var second: Npc
@export_multiline var text := ""
@export var hear_distance := 11.0
@export var line_time := 4.0  # с, длинные реплики висят дольше
@export var pause := Vector2(6.0, 14.0)  # с между разговорами

var _lines := PackedStringArray()
var _next := 0
var _left := 2.0


func _ready() -> void:
	_lines = NpcDialogue.split(text)


func _physics_process(delta: float) -> void:
	if _lines.is_empty() or not first or not second or not first.crowd:
		return
	var head := first.crowd.player_head
	var heard := head != Vector3.INF and head.distance_to(first.global_position) < hear_distance
	if not heard or not first.can_chatter() or not second.can_chatter():
		first.hush()
		second.hush()
		_left = maxf(_left, 1.5)
		return
	_left -= delta
	if _left > 0.0:
		return
	first.hush()
	second.hush()
	if _next >= _lines.size():
		_next = 0
		first.part()  # договорили, можно пройтись
		second.part()
		_left = randf_range(pause.x, pause.y)
		return
	var line := _lines[_next]
	var speaker := first if _next % 2 == 0 else second
	speaker.chatter(line, second if speaker == first else first)
	_next += 1
	_left = maxf(line_time, line.length() * 0.065)
