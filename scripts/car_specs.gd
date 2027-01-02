class_name CarSpecs
extends Resource
## Характеристики одной машины. У каждой модели свой файл в assets/cars, код у всех общий (car.gd).

@export var title := ""
@export var mass := 1030.0  # кг
@export_group("Ход")
@export var power := 62000.0  # Вт на колёсах
@export var drive_force := 4200.0  # Н, предел тяги с места
@export var max_speed := 150.0  # км/ч
@export var reverse_speed := 30.0  # км/ч
@export_range(0.0, 1.0) var rear_drive := 1.0  # 1 задний привод, 0 передний, 0.5 полный
@export var braking := 9.0  # м/с²
@export_group("Руль")
@export_range(0.0, 60.0) var steer_angle := 36.0  # градусы на малой скорости
@export var steer_rate := 3.5  # рад/с, как быстро поворачиваются колёса
@export_group("Шины")
@export var front_grip := 1.35  # боковое сцепление в долях веса, от него зависит поворот на скорости
@export var rear_grip := 1.5  # больше переднего: без ручника машина не срывается
@export var slip_angle := 7.0  # градусы увода, при которых шина держит лучше всего
@export_range(0.0, 1.0) var body_roll := 0.25  # крен в поворотах
@export_range(0.0, 1.0) var wet_grip := 0.66  # сколько сцепления остаётся на мокрой дороге, 1 дождь не мешает
@export_group("Занос")
@export_range(0.0, 1.0) var drift_grip := 0.5  # сколько сцепления остаётся сзади в заносе
@export var drift_angle := 38.0  # градусы, на которые машину разворачивает боком
@export var drift_hold := 0.9  # 0 газ занос не держит, 1 держит, пока нажаты газ и поворот
@export var drift_recovery := 0.7  # с, за сколько шины снова цепляются
@export_group("Подвеска")
@export var spring := 34.0  # жёсткость пружин: меньше число, сильнее машину качает
@export var damping := 2.6  # амортизаторы: меньше число, дольше она качается
@export_group("Мотор")
@export var exhaust := Vector3(-0.22, 0.21, -2.2)  # конец выхлопной трубы, нос машины по +Z
@export var idle_rpm := 850.0
@export var shift_rpm := 5300.0
@export var gears: PackedFloat32Array = [3.24, 1.98, 1.29, 1.0]
@export var final_drive := 4.1
@export_group("Тюнинг")
@export_file("*.glb") var tuning_parts := ""  # детали по этому кузову, пусто: только краска, диски и начинка
