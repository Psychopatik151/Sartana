class_name HeroNeeds
extends Node
## Сытость, силы на бег и туалет героя. Голод мягкий: не убивает и не ранит, голодный просто быстрее устаёт.
## Найти из любого скрипта: get_tree().get_first_node_in_group(&"needs") as HeroNeeds.
## Накормить: needs.eat(food). Фигуру меняет BodyShape, здоровье HeroFists.

signal eaten(food: Food)

@export_range(0.0, 100.0) var satiety := 70.0  # сытость в начале игры
@export_range(0.0, 100.0) var bladder := 25.0  # насколько хочется в туалет в начале игры
@export var hungry_minutes := 45.0  # за столько настоящих минут сытость падает со 100 до 0
@export var toilet_minutes := 30.0  # за столько настоящих минут хочется в туалет без напитков
@export var sprint_time := 40.0  # с бега с Shift, если герой сыт
@export_range(0.1, 1.0) var hungry_stamina := 0.45  # какая доля сил остаётся у совсем голодного
@export var rest_time := 14.0  # с отдыха до полных сил

const HUNGRY := 45.0
const STARVING := 20.0
const WANT := 60.0
const WANT_MUCH := 88.0
const FULL := 92.0  # кто ест с такой сытостью, толстеет быстрее
const SECOND_WIND := 0.3  # выдохшийся герой снова бежит, когда вернётся такая доля сил

var player: Player  # даёт main.gd
var stamina := 100.0
var max_stamina: float:
	get:
		return 100.0 * lerpf(hungry_stamina, 1.0, clampf(satiety / HUNGRY, 0.0, 1.0))

var _hunger_left := 20.0
var _toilet_left := 40.0

@onready var voice: HeroVoice = $Voice
@onready var toilet: HeroToilet = $Toilet
@onready var shop: FoodShop = $Shop
@onready var _satiety_bar: ProgressBar = $HUD/Rows/Satiety/Bar
@onready var _stamina_bar: ProgressBar = $HUD/Rows/Stamina/Bar
@onready var _bladder_bar: ProgressBar = $HUD/Rows/Toilet/Bar


func _enter_tree() -> void:
	add_to_group(&"needs")
	add_to_group(&"saved")


func save_key() -> String:
	return "needs"


func save_state() -> Dictionary:
	return {"satiety": satiety, "bladder": bladder, "stamina": stamina, "gift_day": shop.gift_day}


func load_state(state: Dictionary) -> void:
	satiety = state.get("satiety", satiety)
	bladder = state.get("bladder", bladder)
	stamina = state.get("stamina", stamina)
	shop.gift_day = state.get("gift_day", shop.gift_day)


func _physics_process(delta: float) -> void:
	satiety = maxf(satiety - delta * 100.0 / (hungry_minutes * 60.0), 0.0)
	if not toilet.busy:
		bladder = minf(bladder + delta * 100.0 / (toilet_minutes * 60.0), 100.0)
	_update_stamina(delta)
	_update_talk(delta)
	_satiety_bar.value = satiety
	_stamina_bar.value = stamina
	_bladder_bar.value = bladder


## Герой съел или выпил food. За деньги отвечает магазин.
func eat(food: Food) -> void:
	var overeaten := satiety >= FULL and food.satiety > 0.0
	satiety = minf(satiety + food.satiety, 100.0)
	bladder = minf(bladder + food.drink, 100.0)
	stamina = minf(stamina + food.satiety, max_stamina)
	get_tree().call_group(&"body", &"eat", food.fat * (1.5 if overeaten else 1.0), food.title)
	get_tree().call_group(&"fists", &"heal", food.heal)
	voice.say(&"overeaten" if overeaten else &"tasty", true)
	_hunger_left = maxf(_hunger_left, 30.0)
	eaten.emit(food)


func _update_stamina(delta: float) -> void:
	if player.is_sprinting():
		stamina -= delta * 100.0 / sprint_time
		if stamina <= 0.0:
			player.can_sprint = false
			voice.say(&"tired")
	else:
		stamina += delta * 100.0 / rest_time
	stamina = clampf(stamina, 0.0, max_stamina)
	if stamina >= max_stamina * SECOND_WIND:
		player.can_sprint = true


## Иногда герой сам говорит, что ему нужно. Чем сильнее хочется, тем чаще.
func _update_talk(delta: float) -> void:
	if toilet.busy:
		return
	if satiety < HUNGRY:
		_hunger_left -= delta
		if _hunger_left <= 0.0:
			var much := satiety < STARVING
			if voice.say(&"starving" if much else &"hungry"):
				_hunger_left = randf_range(60.0, 110.0) if much else randf_range(120.0, 200.0)
	if bladder > WANT:
		_toilet_left -= delta
		if _toilet_left <= 0.0:
			var much := bladder > WANT_MUCH
			if voice.say(&"toilet_urgent" if much else &"toilet"):
				_toilet_left = randf_range(50.0, 90.0) if much else randf_range(110.0, 180.0)
