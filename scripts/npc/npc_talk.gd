class_name NpcTalk
extends RefCounted
## Один разговор героя с жителем: что житель отвечает и о чём его можно спросить.
## Личные вопросы лежат в NpcAnswers, реплики «что нового» в dialogue жителя, остальное здесь.
## Строки ответа показывает NpcCrowd, после последней появляются options().

const GIVE_CHANCE := 0.6  # курящий даёт сигарету
const SELL_CHANCE := 0.2  # или продаёт, иначе отказывает
const PRICE := 3  # грн
const GIVE_PAUSE := 6 * 60.0  # игровых минут, раньше второй раз не даёт
const PLACES_SHOWN := 6

const AGAIN := ["О, снова ты! Ну, рассказывай.", "Опять ты? Ну, давай поговорим.", "Не наговорились? Слушаю."]
const AGAIN_KID := ["О, ты вернулся!", "А я тебя помню!", "Привет ещё раз!"]
const BYE := ["Ну, бывай.", "Давай, до встречи.", "{Фінум ія, сту кало!|Всего хорошего!}", "{Кало на ешсь!|Всего тебе хорошего!}"]
const ANGRY := ["После того, что ты устроил? Иди, куда шёл.", "С тобой мне говорить не о чем.", "Ты сначала извинись, а потом подходи."]

const PHRASES := ["{Калімера!|Доброе утро!} Это пока солнце не высоко.", "{Ти кансь?|Как дела?} С этого любой разговор начинается.",
		"{Кала!|Хорошо!} Если спросили, как дела, и всё хорошо.", "{Ена юрух.|Так себе.} Если не очень хорошо.",
		"{Галя-галя.|Потихоньку.} Ответ на все вопросы.", "{Назіс!|Благодарю тебя!} Самое нужное слово.",
		"{Калініхта!|Спокойной ночи!} Это на ночь.", "{Уртаху-м!|Друг мой!} Это я тебе.",
		"{Омурфу!|Красиво!} Про степь, про девушку, про забор.", "{Калос урісіт!|Добро пожаловать!} Так гостей встречают.",
		"{Орісте!|Пожалуйста!} Это когда угощают.", "{Баро мі!|Конечно, да!} А если нет, то {Баро йох!|конечно, нет!}",
		"{На мі каньсь хасавєть!|Не переживай!} Полезно каждому.", "{Кардьака-мас та чоля.|Наши родные степи.} Это из сердца.",
		"{Ту матьіму ен плушия.|Знания это богатство.} Вот ты сейчас и разбогател.", "{Туком ту спіт.|Мой дом.} Запомни, пригодится.",
		"{Хаірлидьку т’ страта сас ас ен!|Счастливой дороги!} Длинное, зато от души."]
const LESSON := ["Запоминай.", "Ну, слушай.", "Повторяй за мной.", "Ого, учиться захотел? Хорошо."]

const NO_SMOKES := ["Не курю. И тебе не советую.", "Бросил. Третий год держусь, не соблазняй.", "Не курю, врач запретил. А тебе сам запрещаю.",
		"Нету. Семечки есть, будешь?"]
const NO_SMOKES_WOMAN := ["Ещё чего! Не курю и тебе не дам.", "Какие сигареты? Лучше яблоко съешь.", "Не курю. И ты бросай, пока молодой."]
const NO_SMOKES_ELDER := ["Сигарету? А по шее не хочешь?", "Я тебе сейчас такую сигарету дам, мать прибежит!", "Ишь ты. Лёгкие береги, они одни."]
const GIVES := ["Держи. Последнюю пачку распечатал.", "На, не жалко.", "Бери. Сам бросаю, помоги мне быстрее закончить.",
		"Держи, {уртаху-м|друг мой}. Но вообще это дрянь, знай."]
const GIVES_FRIEND := ["Тебе не жалко. Ты меня угощал.", "Держи, должок за мной был."]
const SELLS := ["Просто так не раздаю, цены видел? %s, и твоя.", "Штучно продаю. %s. Бизнес!"]
const REFUSES := ["Последняя осталась. Сам понимаешь.", "Нету, сам хожу стреляю.", "Дома забыл. Честно."]
const TOO_SOON := ["Я тебе уже давал. Имей совесть!", "Опять? Магазин вон там.", "Ты так бросить мне поможешь быстрее, чем врач."]
const STILL_NO := ["Говорю же, нету.", "С того раза не появились."]
const TREATED := ["О, вот это человек! {Назіс!|Благодарю тебя!}", "Не откажусь. {Назіс, уртаху-м!|Спасибо, друг мой!}"]

static var _phrase := randi()

var npc: Npc
var crowd: NpcCrowd
var _options: Array[Dictionary] = []  # {title, act}, act возвращает строки ответа
var _asked := {}


func _init(who: Npc, where: NpcCrowd) -> void:
	npc = who
	crowd = where


func options() -> PackedStringArray:
	var out := PackedStringArray()
	for option in _options:
		out.append(option.title)
	return out


func choose(number: int) -> PackedStringArray:
	var act: Callable = _options[number].act
	_main_menu()
	return act.call()


## Открыта вложенная страница, с неё F возвращает к вопросам.
func is_inside() -> bool:
	return not _options.is_empty() and _options[0].has("inside")


func back() -> void:
	_main_menu()


func greeting() -> PackedStringArray:
	if _is_angry():
		return [ANGRY.pick_random()]
	_main_menu()
	var met: bool = npc.memory.has("met")
	npc.memory.met = true
	if met:
		return [(AGAIN if npc.is_adult() else AGAIN_KID).pick_random()]
	var line := npc.dialogue.first()
	if "{Калімера" in line and (crowd.hour() > 13.0 or crowd.hour() < 4.0):
		line = "{Ора калі!|Добрый час!}"
	return [line]


func farewell() -> PackedStringArray:
	_options.clear()
	return [npc.dialogue.last() if randf() < 0.6 or not npc.is_adult() else BYE.pick_random()]


## Кого герой побил, тот с ним не разговаривает, пока не остынет.
func _is_angry() -> bool:
	if npc.fall_cause != &"fight":
		return false
	if not npc.memory.has("hurt"):
		npc.memory.hurt = _now()
	if _now() - float(npc.memory.hurt) < 4 * 60.0:
		return true
	npc.memory.erase("hurt")
	npc.fall_cause = &""
	return false


func _main_menu() -> void:
	_options.clear()
	_add("Как дела?", _mood)
	var all := NpcAnswers.questions(npc.dialogue.title)
	for i in all.size():
		if all[i].root and not _asked.has(i):
			_add_question(all, i)
		elif _asked.has(i) and all[i].next >= 0 and not _asked.has(all[i].next):
			_add_question(all, all[i].next)
	_add("Что нового?", func() -> PackedStringArray: return npc.dialogue.news(2))
	_add("Как пройти…", _ask_way)
	_add("Научите чему-нибудь по-румейски" if npc.is_adult() else "Знаешь что-нибудь по-румейски?", _teach)
	if npc.is_adult():
		_add("Сигареты не найдётся?", _ask_cigarette)
		if _smokes() and _pocket() and _pocket().cigarettes > 0 and not npc.memory.has("treated"):
			_add("Угостить сигаретой", _treat)


func _add(title: String, act: Callable) -> void:
	_options.append({"title": title, "act": act})


func _add_question(all: Array, i: int) -> void:
	_add(all[i].ask, func() -> PackedStringArray:
		_asked[i] = true
		_main_menu()
		return all[i].lines)


# --- как дела ---

func _mood() -> PackedStringArray:
	var out := PackedStringArray()
	if npc.fall_cause == &"car":
		out.append("Да вот, машина сбила. Всё болит, но хожу. Смотрят они вообще, куда едут?")
	elif not npc.is_adult():
		out.append(["Нормально!", "{Кала!|Хорошо!} Гуляем!", "Скучно. А у тебя?"].pick_random())
	else:
		out.append(["{Кала!|Хорошо!} Жаловаться не на что.", "{Ена юрух.|Так себе.} Но бывало и хуже.",
				"{Галя-галя.|Потихоньку.} Спасибо, что спросил.", "Живём! А что нам ещё делать."].pick_random())
	var weather := crowd.weather()
	var hour := crowd.hour()
	var to_rain := weather.hours_to_rain() if weather else INF
	if weather and weather.is_pouring():
		out.append("Вот только льёт как из ведра. Ты бы под крышу шёл.")
	elif to_rain < 3.0:
		out.append("Парит сегодня. Часа через %s гроза будет, помяни моё слово." % ["два", "три"][int(to_rain > 1.5)] if to_rain > 0.7
				else "Гляди, какие тучи. Сейчас ливанёт!")
	elif weather and weather.wetness > 0.4:
		out.append("После дождя хоть дышать можно. Дорога только скользкая, осторожно.")
	elif hour > 22.0 or hour < 4.5:
		out.append("Поздно уже. Не спится что-то.")
	elif hour < 9.0:
		out.append("С утра прохладно, самое время дела делать.")
	elif hour > 11.0 and hour < 18.0:
		out.append("Жара только. В тень бы.")
	elif hour > 19.0:
		out.append("Вечер хороший, сверчки поют.")
	return out


# --- дорога ---

func _ask_way() -> PackedStringArray:
	var map := npc.get_tree().get_first_node_in_group(&"minimap") as Minimap
	if not map:
		return ["Ой, сейчас и не соображу."]
	var here := Vector2(npc.global_position.x, npc.global_position.z)
	var places := map.destinations()
	var titles := places.keys().filter(func(title: String) -> bool: return here.distance_to(places[title]) > 25.0)
	titles.sort_custom(func(a: String, b: String) -> bool: return here.distance_to(places[a]) < here.distance_to(places[b]))
	_options.clear()
	for title: String in titles.slice(0, PLACES_SHOWN):
		_add(title, func() -> PackedStringArray: return _show_way(title, places[title], map))
		_options[-1].inside = true
	return ["Куда тебе?" if npc.is_adult() else "А куда надо? Я тут всё знаю!"]


func _show_way(title: String, place: Vector2, map: Minimap) -> PackedStringArray:
	var away := place - Vector2(crowd.player_head.x, crowd.player_head.z)
	var camera := npc.get_viewport().get_camera_3d()
	var ahead := -camera.global_basis.z
	var turn := Vector2(ahead.x, ahead.z).angle_to(away)
	var side := "вон туда, прямо перед тобой"
	if absf(turn) > 2.3:
		side = "это назад, у тебя за спиной"
	elif absf(turn) > 0.5:
		side = "это направо" if turn > 0.0 else "это налево"
	var metres := away.length()
	var far := "метров %d, рукой подать" % (roundi(metres / 10.0) * 10)
	if metres > 1200.0:
		far = "километра %s, пешком не советую, бери колёса" % String.num(metres / 1000.0, 1).replace(".", ",")
	elif metres > 250.0:
		far = "метров %d, минут %d пешком" % [roundi(metres / 50.0) * 50, maxi(roundi(metres / 80.0), 3)]
	map.set_mark(place)
	return ["%s? %s. %s." % [title, side[0].to_upper() + side.substr(1), far[0].to_upper() + far.substr(1)],
			"Я тебе на карте флажок поставлю, не заблудишься."]


# --- румейский ---

func _teach() -> PackedStringArray:
	_phrase += 1
	var line: String = PHRASES[_phrase % PHRASES.size()]
	if not npc.is_adult():
		return ["Бабушка так говорит: " + line.get_slice("}", 0) + "}"]
	return [LESSON.pick_random(), line]


# --- сигареты ---

func _smokes() -> bool:
	return npc.is_adult() and NpcAnswers.smokes(npc.dialogue.title)


func _pocket() -> HeroSmoking:
	return npc.get_tree().get_first_node_in_group(&"smoking") as HeroSmoking


func _ask_cigarette() -> PackedStringArray:
	if not _smokes():
		if npc.temper == Npc.Temper.ELDER:
			return [NO_SMOKES_ELDER.pick_random()]
		return [(NO_SMOKES_WOMAN if npc.female else NO_SMOKES).pick_random()]
	if _now() - float(npc.memory.get("gave", -INF)) < GIVE_PAUSE:
		return [TOO_SOON.pick_random()]
	if npc.memory.has("treated"):
		npc.memory.erase("treated")
		return _give(GIVES_FRIEND.pick_random())
	if _now() - float(npc.memory.get("refused", -INF)) < GIVE_PAUSE * 0.5:
		return [STILL_NO.pick_random()]
	var luck := randf()
	if luck < GIVE_CHANCE:
		return _give(GIVES.pick_random())
	if luck < GIVE_CHANCE + SELL_CHANCE:
		var price := Wallet.in_hryvnias(PRICE)
		_options.clear()
		_add("Держите, %s" % price, _buy)
		_options[-1].inside = true
		_add("Дорого, обойдусь", func() -> PackedStringArray: return ["Ну, дело твоё. Здоровее будешь."])
		return [SELLS.pick_random() % price]
	npc.memory.refused = _now()
	return [REFUSES.pick_random()]


func _give(line: String) -> PackedStringArray:
	npc.memory.gave = _now()
	_pocket().add(1)
	return [line]


func _buy() -> PackedStringArray:
	var wallet := npc.get_tree().get_first_node_in_group(&"wallet") as Wallet
	if not wallet or not wallet.spend(PRICE, "Сигарета"):
		return ["Так у тебя и денег нет! Ну, артист. Заработаешь, приходи."]
	return _give("Держи. С тобой приятно иметь дело.")


func _treat() -> PackedStringArray:
	_pocket().add(-1)
	npc.memory.treated = true
	_main_menu()
	return [TREATED.pick_random()]


func _now() -> float:
	return crowd.minutes()
