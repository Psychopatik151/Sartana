class_name SocialPost
extends RefCounted
## Одна запись в ленте «Сартаграма».

var author := ""
var handle := ""  # адрес страницы латиницей
var color := Color.GRAY  # фон кружка с буквой
var text := ""
var photo: Texture2D
var stamp := 0.0  # игровые минуты с начала игры
var likes := 0
var fame := 1.0  # насколько быстро растут лайки
var liked := false  # лайк героя
var news := false  # происшествие рядом с героем: приходит уведомление
var comments: Array[Dictionary] = []  # author, text
