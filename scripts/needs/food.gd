class_name Food
extends Resource
## Одна еда или напиток из магазина. Меняется в инспекторе.

@export var title := "Пирожок"
@export var price := 15  # грн
@export var satiety := 20.0  # насколько насыщает, из 100
@export var fat := 4.0  # насколько растёт жир, из 100
@export var heal := 5.0  # сколько здоровья возвращает, из 100
@export var drink := 0.0  # насколько сильнее потом захочется в туалет, из 100
