class_name Wallet
extends CanvasLayer
## Деньги героя в гривнах и их показ справа вверху. Это единственное место, где хранятся деньги.
## Найти из любого скрипта: get_tree().get_first_node_in_group(&"wallet") as Wallet.
## Заработок: wallet.earn(80, "Дядя Вася"). Трата: if wallet.spend(50, "Магазин"): отдать покупку.

signal changed(money: int)

@export var start_money := 0  # сколько гривен у героя в начале игры
@export var test_keys := true  # клавиши + и − для проверки, в собранной игре не работают

const TEST_EARN := 50
const TEST_SPEND := 20
const NOTE_TIME := 2.5  # с, сколько видна подпись об изменении
const COUNT_SPEED := 8.0  # как быстро число на экране догоняет настоящее
const GREEN := Color(0.55, 0.95, 0.5)
const RED := Color(1.0, 0.5, 0.42)

var money: int:
	get:
		return _money

var _money := 0
var _shown := 0.0
var _note_left := 0.0

@onready var _sum: Label = $Rows/Sum
@onready var _note: Label = $Rows/Note


func _enter_tree() -> void:
	add_to_group(&"wallet")
	add_to_group(&"saved")


func _ready() -> void:
	_money = maxi(start_money, 0)
	_shown = _money
	_sum.text = in_hryvnias(_money)
	_note.modulate.a = 0.0


func save_key() -> String:
	return "wallet"


func save_state() -> Dictionary:
	return {"money": _money}


func load_state(state: Dictionary) -> void:
	_money = maxi(state.get("money", _money), 0)
	_shown = _money
	_sum.text = in_hryvnias(_money)
	changed.emit(_money)


func can_pay(amount: int) -> bool:
	return amount >= 0 and _money >= amount


## Даёт герою деньги. reason это подпись на экране, можно не писать.
func earn(amount: int, reason := "") -> void:
	if amount <= 0:
		if amount < 0:
			push_error("Wallet.earn: сумма меньше нуля, для трат есть spend")
		return
	_money += amount
	_say("+" + in_hryvnias(amount), reason, GREEN)
	changed.emit(_money)


## Забирает деньги. Если их не хватает, ничего не списывает, пишет об этом и возвращает false.
func spend(amount: int, reason := "") -> bool:
	if amount < 0:
		push_error("Wallet.spend: сумма меньше нуля, для заработка есть earn")
		return false
	if amount == 0:
		return true
	if not can_pay(amount):
		_say("Не хватает " + in_hryvnias(amount - _money), reason, RED)
		return false
	_money -= amount
	_say("−" + in_hryvnias(amount), reason, RED)
	changed.emit(_money)
	return true


## Сумма для экрана, например «12 500 грн».
static func in_hryvnias(amount: int) -> String:
	var digits := str(absi(amount))
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, "\u00a0")
	return ("−" if amount < 0 else "") + digits + "\u00a0грн"


func _process(delta: float) -> void:
	if roundi(_shown) != _money:
		_shown = lerpf(_shown, _money, 1.0 - exp(-COUNT_SPEED * delta))
		_sum.text = in_hryvnias(roundi(_shown))
	if _note_left > 0.0:
		_note_left -= delta
		_note.modulate.a = clampf(_note_left * 2.0, 0.0, 1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not test_keys or not OS.is_debug_build() or not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_EQUAL, KEY_KP_ADD:
			earn(TEST_EARN, "проверка")
		KEY_MINUS, KEY_KP_SUBTRACT:
			spend(TEST_SPEND, "проверка")


func _say(text: String, reason: String, color: Color) -> void:
	_note.text = text if reason.is_empty() else "%s  %s" % [text, reason]
	_note.add_theme_color_override("font_color", color)
	_note.modulate.a = 1.0
	_note_left = NOTE_TIME
