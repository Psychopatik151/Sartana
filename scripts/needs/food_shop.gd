class_name FoodShop
extends Node3D
## Покупка еды у двери магазина: G открывает список, цифры покупают. Купленное герой съедает сразу.
## Дверь берётся у здания building, если оно есть на карте, иначе место самого узла.

@export var building := "SchoolMarket"  # имя здания в сцене карты, это «Продукти» у школы
@export var door := Vector3(-1.6, 1.06, 20.3)  # место перед дверью в координатах здания
@export var goods: Array[Food] = []
@export var gift: Food  # раз в игровой день, если не хватает денег даже на самое дешёвое

const REACH := 3.0  # м
const HEIGHT := 3.0  # м, выше и ниже этого до двери не достать

var gift_day := -1  # в какой день угощали последний раз

@onready var _needs: HeroNeeds = get_parent()
@onready var _prompt: Label = $HUD/Prompt
@onready var _box: PanelContainer = $HUD/Box
@onready var _list: Label = $HUD/Box/List


func _ready() -> void:
	_prompt.hide()
	_box.hide()
	_find_door.call_deferred()


func _find_door() -> void:
	var house := get_tree().current_scene.find_child(building, true, false) as Node3D
	if house:
		global_position = house.global_transform * door


func _process(_delta: float) -> void:
	var near := is_near()
	_prompt.visible = near and not _box.visible
	if _box.visible:
		if near:
			_list.text = _menu()
		else:
			_box.hide()


func is_near() -> bool:
	var player := _needs.player
	if not player.active or _needs.toilet.busy:
		return false
	var to := player.global_position - global_position
	return Vector2(to.x, to.z).length() < REACH and absf(to.y) < HEIGHT


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or not is_near():
		return
	var key: Key = event.physical_keycode
	if key == KEY_G:
		_box.visible = not _box.visible
		_list.text = _menu()
	elif _box.visible and key >= KEY_1 and key <= KEY_9:
		buy(key - KEY_1)
	elif _box.visible and key >= KEY_KP_1 and key <= KEY_KP_9:
		buy(key - KEY_KP_1)
	else:
		return
	get_viewport().set_input_as_handled()


func buy(number: int) -> void:
	if number == goods.size() and _has_gift():
		gift_day = _day()
		_needs.eat(gift)
	elif number < goods.size() and _wallet() and _wallet().spend(goods[number].price, goods[number].title):
		_needs.eat(goods[number])


func _menu() -> String:
	var rows := PackedStringArray(["Продукти"])
	for i in goods.size():
		rows.append("%d   %s, %s" % [i + 1, goods[i].title, Wallet.in_hryvnias(goods[i].price)])
	if _has_gift():
		rows.append("%d   %s, бесплатно: «Бери, не стесняйся»" % [goods.size() + 1, gift.title])
	rows.append("G   закрыть")
	return "\n".join(rows)


func _has_gift() -> bool:
	if not gift or gift_day == _day() or not _wallet():
		return false
	return not goods.any(func(food: Food) -> bool: return _wallet().can_pay(food.price))


func _wallet() -> Wallet:
	return get_tree().get_first_node_in_group(&"wallet") as Wallet


func _day() -> int:
	var time := get_tree().get_first_node_in_group(&"day_cycle") as DayCycle
	return time.days if time else 0
