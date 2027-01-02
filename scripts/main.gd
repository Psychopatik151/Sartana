extends Node3D
## Главная сцена: игрок на улице, по F2 камера для осмотра карты с подписями.

## X и Z в метрах от начала координат игры. Источник: контуры OpenStreetMap.
const CONTROL_POINTS := {
	"Свято-Георгиевский храм": Vector2(479, 883),
	"Школа №8": Vector2(407, 278),
	"Аграрный лицей": Vector2(265, -81),
	"Детсад №166": Vector2(774, 86),
	"Братская могила": Vector2(151, -144),
	"Перекрёсток Челюскінців / Куркчі": Vector2(484, 722),
	"Въездной знак": Vector2(-1951, 664),
}
const LABEL_HEIGHT := 25.0
<<<<<<< HEAD
const PLAYER_HELP := "WASD бег, Shift быстрее, Ctrl шагом, пробел прыжок, колесо камера, P в туалет\nЛевая кнопка мыши удар, правая блок, Q перекат\nE сесть в машину, на велосипед или мопед, F говорить с жителями, X закурить, T телефон, F2 полёт над картой, Esc меню"
=======
const PLAYER_HELP := "WASD бег, Shift быстрее, Ctrl шагом, пробел прыжок, колесо камера, P в туалет\nЛевая кнопка мыши удар, правая блок, Q перекат\nE сесть в машину, на велосипед или мопед, F говорить с жителями, T телефон, F2 полёт над картой, F6 вид графики, Esc меню"
>>>>>>> origin/main
const CAR_HELP := "WASD ехать, пробел ручник, V вид из салона, L фары, R поставить на колёса, держать R починить\nРадио: Q и Z станция, C другая песня, [ ] громкость\nE выйти, F2 полёт над картой, Esc меню"
const BIKE_HELP := "WASD ехать, Shift быстрее, пробел задний тормоз и занос\nE сойти, F2 полёт над картой, Esc меню"
const MOPED_HELP := "WASD ехать, пробел задний тормоз и занос, L фара\nE сойти, F2 полёт над картой, Esc меню"
const FLY_HELP := "WASD движение, Q/E ниже и выше, Shift быстрее\nF2 вернуться на землю, Esc меню"

var _flying := false
var _labels := Node3D.new()
## Сеть дорог и Яблочко на четырке, заборы после него чинит FenceDamage.
var _roads := RoadMap.new()
var _fences := FenceDamage.new()
var _yablochko: Car = preload("res://world/yablochko.tscn").instantiate()
## Велосипеды и доступ к машинам лежат отдельной сценой, чтобы не мешать правкам карты.
var _transport: Transport = preload("res://world/transport.tscn").instantiate()
var _minimap: Minimap = preload("res://scenes/minimap.tscn").instantiate()
var _weather: Weather = preload("res://scenes/weather/weather.tscn").instantiate()
var _lamps: VillageLamps = preload("res://world/village_lamps.tscn").instantiate()
var _night_people: NightWalkers = preload("res://world/npc_night.tscn").instantiate()
var _street_people: StreetWalkers = preload("res://world/npc_street.tscn").instantiate()
var _police: Police = preload("res://scenes/police/police.tscn").instantiate()
var _wallet: Wallet = preload("res://scenes/wallet.tscn").instantiate()
var _needs: HeroNeeds = preload("res://scenes/needs.tscn").instantiate()
var _body: BodyShape = preload("res://scenes/body_shape.tscn").instantiate()
## Реалистичная картинка, F6 листает варианты и прежний вид.
var _realism := Realism.new()
var _save := SaveGame.new()
var _pause: PauseMenu = preload("res://scenes/pause_menu.tscn").instantiate()

@onready var _terrain: Terrain3D = $Terrain3D
@onready var _player: Player = $Player
@onready var _fly: Camera3D = $FlyCamera
@onready var _day: DayCycle = $DayCycle
@onready var _info: Label = $HUD/Info


func _ready() -> void:
	_add_yablochko()
	_transport.terrain = _terrain
	_transport.player = _player
	add_child(_transport)
	_minimap.terrain = _terrain
	_minimap.day = _day
	_minimap.places = CONTROL_POINTS.duplicate()
	var garage := get_tree().get_first_node_in_group(&"tuning_garage") as Node3D
	if garage:
		_minimap.places["Михалыч"] = Vector2(garage.global_position.x, garage.global_position.z)
	add_child(_minimap)
	add_child(_wallet)
	var gates := Breakables.new()
	gates.name = "Breakables"
	add_child(gates)
	_needs.player = _player
	add_child(_needs)
	_weather.day = _day
	add_child(_weather)
	_realism.day = _day
	_realism.weather = _weather
	_realism.world = $WorldEnvironment
	_lamps.terrain = _terrain
	add_child(_lamps)
	_night_people.day_crowd = $NpcKurkchi
	add_child(_night_people)
	move_child(_night_people, 0)  # телефон берёт последнюю толпу на карте, это не должны быть ночные прохожие
	_street_people.roads = _roads
	add_child(_street_people)
	move_child(_street_people, 0)
	_police.terrain = _terrain
	_police.player = _player
	_police.transport = _transport
	_police.day = _day
	add_child(_police)
	add_child(_realism)
	_body.player = _player
	_body.transport = _transport
	add_child(_body)
	add_child(_labels)
	for title: String in CONTROL_POINTS:
		var point: Vector2 = CONTROL_POINTS[title]
		var label := Label3D.new()
		label.text = title
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.0008
		label.outline_size = 12
		_labels.add_child(label)
		var ground := _terrain.data.get_height(Vector3(point.x, 0.0, point.y))
		label.global_position = Vector3(point.x, ground + LABEL_HEIGHT, point.y)
	var start := _player.global_position
	_player.global_position.y = _terrain.data.get_height(start) + 0.3
	_set_flying(false)
	add_child(_save)
	_pause.save_game = _save
	add_child(_pause)


func _add_yablochko() -> void:
	_roads.add_to_group(&"road_map")
	add_child(_roads)
	add_child(_fences)
	_yablochko.terrain = _terrain
	_yablochko.player = _player
	_yablochko.position = _player.position + Vector3(0.0, -50.0, 0.0)  # пока дороги не собраны, его не видно
	var character: Yablochko = _yablochko.get_node("Character")
	character.fence_damage = _fences
	add_child(_yablochko)
	_roads.built.connect(func() -> void: character.start(_roads))
	_roads.build(self, _terrain)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F2:
		_set_flying(not _flying)


func _process(_delta: float) -> void:
	var hero: Node3D = _fly if _flying else _walker()
	_minimap.follow(hero, _flying)
	var p := hero.global_position
	var help := FLY_HELP if _flying else _ground_help()
	_info.text = "X %.0f   Z %.0f   %d кадров/с\n%s" % [p.x, p.z, Engine.get_frames_per_second(), help]
	var ridden := _transport.ridden()
	if ridden and not _flying:
		_info.text += "\n%d км/ч" % roundi(absf(ridden.forward_speed()) * 3.6)


func _ground_help() -> String:
	var ridden := _transport.ridden()
	if ridden is Moped:
		return MOPED_HELP
	if ridden is Bike:
		return BIKE_HELP
	return CAR_HELP if ridden else PLAYER_HELP


## Кем сейчас управляют на земле: машиной, велосипедом или персонажем.
func _walker() -> Node3D:
	var ridden := _transport.ridden()
	return ridden if ridden else _player


func _set_flying(on: bool) -> void:
	_flying = on
	_labels.visible = on
	_fly.set_process(on)
	_fly.set_process_unhandled_input(on)
	_walker().set_active(not on)
	if on:
		var view := get_viewport().get_camera_3d()
		_fly.global_position = _walker().global_position + Vector3(0, 25, 0)
		_fly.rotation = Vector3(-0.35, view.global_rotation.y if view else 0.0, 0)
		_fly.make_current()
		_terrain.set_camera(_fly)
