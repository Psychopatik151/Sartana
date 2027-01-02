class_name NpcSmallTalk
extends Node
## Жители, которые встретились на улице: останавливаются и перебрасываются парой фраз или здороваются на ходу.
## Один узел на толпу, его ставит NpcCrowd. Постоянные разговоры соседей описаны отдельно, в NpcConversation.

const MEET := 2.3  # м, с такого расстояния замечают друг друга
const HEAR := 11.0  # м, дальше игрок реплик не видит
const LOOK_TIME := 0.5  # с, как часто ищет встречи
const STOP_CHANCE := 0.6  # остальные только здороваются на ходу
const REST := Vector2(45.0, 110.0)  # с до следующей встречи
const MANY := 3  # столько разговоров сразу, больше не нужно

## Реплики по очереди через «/». when: any, hot, rain (скоро дождь или мокро), evening.
const CHATS := {
	"any": [
		"{Ти кансь?|Как дела?} / {Галя-галя.|Потихоньку.} А сам чего? / Да так, хожу. / Ну и правильно.",
		"Ты мне дрель когда вернёшь? / Какую дрель? / Синюю. С мая. / А, так она твоя!",
		"Слышал, кто-то опять забор снёс? / Яблочко, кто ж ещё. / Бедный забор. / Бедное Яблочко!",
		"Абрикосы надо? У нас осыпаются. / У всех осыпаются. / Ну хоть ведро возьми! / Ладно, одно.",
		"На базаре была? / Была. Помидоры дороже мяса. / {Вуй, како!|Ой, беда!}",
		"Ты куда? / Да туда. А ты? / Оттуда. / Понятно. Ну, поговорили.",
		"Интернет есть у вас? / С утра не было. / А сейчас? / А сейчас я тут.",
		"Кум звонил? / Звонил. Опять насос. / {Ула-па безепса.|Всё надоело.}",
		"Как мать? / {Кала!|Хорошо!} На огороде, не поймаешь. / Привет передавай. / {Назіс!|Благодарю тебя!}",
		"Ты похудел, что ли? / Нет, это рубашка большая. / А. Ну, рубашка хорошая.",
		"Кошку нашу не видели? Серая такая. / На заборе сидела. / Которую неделю сидит. Гордая.",
	],
	"hot": [
		"Ну и жара. / А завтра ещё хуже обещали. / {На мі каньсь хасавєть!|Не переживай!} Переживём.",
		"Асфальт уже мягкий, смотри. / Это не асфальт, это ты жвачку поймал. / Тьфу ты!",
		"На Кальмиус поехали? / Сейчас? / А когда? Вода как чай. / Поехали вечером.",
	],
	"rain": [
		"Тучи видишь? / Вижу. А бельё висит! / Так беги! / Бегу!",
		"Колено ноет, к дождю. / У меня тоже. / Вот тебе и прогноз.",
	],
	"evening": [
		"Хорошо как вечером. / Дышать можно. / {Омурфу.|Красиво.} Сверчки поют.",
		"«Спарту» слышно? / У меня шкаф под неё танцует. / Зато весело.",
		"Ну что, по домам? / Ещё круг, и по домам. / {Калініхта!|Спокойной ночи!}",
	],
}
const KIDS := ["Догоняй! / Так нечестно, ты раньше побежал!",
		"Смотри, жук! / Где? / Улетел. / Ну во-о-от.",
		"Спорим, не допрыгнешь? / Допрыгну! / Не-а. / Завтра допрыгну."]
const HELLOS := ["{Калімера!|Доброе утро!}", "{Ора калі!|Добрый час!}", "Здорово!", "Привет!", "Моё почтение!",
		"О, какие люди!"]

var crowd: NpcCrowd
var _left := 1.0
var _meetings: Array[Dictionary] = []


func _physics_process(delta: float) -> void:
	for i in range(_meetings.size() - 1, -1, -1):
		if not _go_on(_meetings[i], delta):
			_meetings.remove_at(i)
	_left -= delta
	if _left <= 0.0:
		_left = LOOK_TIME
		_look()


func _look() -> void:
	if _meetings.size() >= MANY:
		return
	for a in crowd.people:
		if not a.can_meet() or not a.is_strolling() or a.carried:
			continue
		for b in crowd.people:
			if b == a or b.is_adult() != a.is_adult() or not b.can_meet() \
					or a.global_position.distance_squared_to(b.global_position) > MEET * MEET:
				continue
			_start(a, b)
			return


func _start(a: Npc, b: Npc) -> void:
	if a.is_adult() and randf() > STOP_CHANCE:
		var hello: String = HELLOS[0] if crowd.hour() < 11.0 and crowd.hour() > 4.0 else HELLOS.slice(1).pick_random()
		if _heard(a):
			a.say(hello, 2.2)
		a.rested_from_talk = randf_range(REST.x, REST.y)
		b.rested_from_talk = 6.0
		return
	a.meet(b)
	b.meet(a)
	var text: String = KIDS.pick_random() if not a.is_adult() else (CHATS[_topic()] as Array).pick_random()
	_meetings.append({"a": a, "b": b, "lines": text.split(" / "), "next": 0, "left": 0.7})


func _topic() -> String:
	if randf() < 0.5:
		return "any"
	if crowd.weather() and (crowd.weather().clouds > 0.3 or crowd.weather().wetness > 0.3):
		return "rain"
	if crowd.hour() > 19.0 or crowd.hour() < 5.0:
		return "evening"
	return "hot" if crowd.hour() > 11.0 and crowd.hour() < 18.0 else "any"


## Одна реплика за другой. Возвращает false, когда разошлись или их разогнали.
func _go_on(meeting: Dictionary, delta: float) -> bool:
	var a: Npc = meeting.a
	var b: Npc = meeting.b
	if not a.is_with(b) or not b.is_with(a):
		for npc: Npc in [a, b]:
			if npc.is_with(b if npc == a else a):
				npc.part(randf_range(REST.x, REST.y))
		return false
	meeting.left -= delta
	if meeting.left > 0.0:
		return true
	a.hush()
	b.hush()
	if meeting.next >= meeting.lines.size():
		a.part(randf_range(REST.x, REST.y))
		b.part(randf_range(REST.x, REST.y) * 0.5)
		return false
	var line: String = meeting.lines[meeting.next]
	var speaker := a if meeting.next % 2 == 0 else b
	speaker.chatter(line, b if speaker == a else a, _heard(speaker))
	meeting.next += 1
	meeting.left = maxf(2.8, line.length() * 0.07)
	return true


func _heard(npc: Npc) -> bool:
	return crowd.player_head != Vector3.INF and crowd.player_head.distance_to(npc.global_position) < HEAR
