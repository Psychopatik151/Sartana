class_name SocialPost
extends RefCounted
## Одна запись в ленте «Забора».

var author := ""
var handle := ""  # адрес страницы латиницей
var color := Color.GRAY  # фон кружка с буквой
var text := ""
var photo: Texture2D
var stamp := 0.0  # игровые минуты с начала игры
var likes := 0
var fame := 1.0  # насколько быстро растут лайки
var liked := false  # лайк героя
var about_hero := false  # о происшествии с героем: приходит уведомление
var comments: Array[Dictionary] = []  # author, text
