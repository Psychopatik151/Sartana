class_name BikeSpecs
extends Resource
## Характеристики велосипеда. Файлы лежат в assets/bikes, код у всех общий (bike.gd).

@export var title := ""
@export var cruise_speed := 25.0  # км/ч, обычная езда по ровному
@export var sprint_speed := 35.0  # км/ч, с зажатым Shift
@export var max_speed := 55.0  # км/ч, с горы быстрее не разгонится
@export var acceleration := 2.6  # м/с², с места
@export_range(0.0, 1.0) var hill_effect := 0.45  # насколько горка тормозит и разгоняет, 1 как в жизни
@export var braking := 5.5  # м/с²
@export_range(10.0, 70.0) var steer_angle := 52.0  # градусы на малой скорости
@export var cornering := 5.0  # м/с² вбок в повороте, больше: поворачивает круче и сильнее наклоняется
@export_range(0.0, 1.0) var wet_grip := 0.6  # сколько тормоза и поворота остаётся на мокрой дороге
@export_range(0.0, 1.0) var rider_lean := 0.62  # рад, насколько седок наклонён к рулю
