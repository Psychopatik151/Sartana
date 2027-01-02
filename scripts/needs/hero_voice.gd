class_name HeroVoice
extends CanvasLayer
## Фразы героя внизу экрана. Одна строка это одна фраза. Повторяются, только когда прозвучали все.

@export_multiline var hungry := ""  # немного проголодался
@export_multiline var starving := ""  # очень хочет есть
@export_multiline var tasty := ""  # поел
@export_multiline var overeaten := ""  # ел сытым
@export_multiline var tired := ""  # кончились силы бежать
@export_multiline var toilet := ""  # хочет в туалет
@export_multiline var toilet_urgent := ""  # очень хочет в туалет
@export_multiline var no_toilet := ""  # нажали P, а не хочется
@export_multiline var relief := ""  # сходил
@export_multiline var caught := ""  # кто-то увидел
@export_multiline var smoked := ""  # докурил

const PAUSE := 5.0  # с тишины между фразами, которые герой говорит сам

var _left := 0.0
var _silence := 0.0
var _bags := {}  # какие фразы ещё не звучали
var _last := {}

@onready var _label: Label = $Phrase


func _ready() -> void:
	_label.hide()


## Говорит случайную фразу, kind это имя списка выше. Важная фраза перебивает прошлую.
func say(kind: StringName, important := false) -> bool:
	if not important and _silence > 0.0:
		return false
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		if crowd.is_talking():
			return false
	var line := _take(kind)
	if line.is_empty():
		return false
	_label.text = line
	_label.show()
	_left = maxf(2.8, line.length() * 0.075)
	_silence = _left + PAUSE
	return true


func _process(delta: float) -> void:
	_silence -= delta
	if _left > 0.0:
		_left -= delta
		_label.modulate.a = clampf(_left * 3.0, 0.0, 1.0)
		if _left <= 0.0:
			_label.hide()


func _take(kind: StringName) -> String:
	var bag: Array = _bags.get(kind, [])
	if bag.is_empty():
		bag = Array(String(get(kind)).split("\n", false))
		if bag.is_empty():
			return ""
		bag.shuffle()
		if bag.size() > 1 and bag.back() == _last.get(kind, ""):
			bag.push_front(bag.pop_back())
		_bags[kind] = bag
	_last[kind] = bag.pop_back()
	return _last[kind]
