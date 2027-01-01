extends AudioStreamPlayer3D
## Наружный звонок школы №8. Начало и конец каждого урока в минутах от полуночи.
const LESSONS := [
	[8*60+30, 9*60+15], [9*60+25, 10*60+10],
	[10*60+30, 11*60+15], [11*60+35, 12*60+20],
	[12*60+30, 13*60+15], [13*60+25, 14*60+10],
	[14*60+20, 15*60+5],
]
const RATE := 24000
@onready var clock: DayCycle = $"../DayCycle"
var last_minute := -1

func _ready() -> void:
	stream = _bell()
	last_minute = clock.total_minutes() - 1

func _process(_delta: float) -> void:
	var now := clock.total_minutes()
	if now == last_minute: return
	var ring := crossed_bell(last_minute, now)
	last_minute = now
	if ring: play()

func crossed_bell(previous: int, now: int) -> bool:
	# При переводе часов не проигрывать пропущенные уроки подряд.
	if now <= previous: return false
	var start := maxi(previous + 1, now - 1)
	for minute in range(start, now + 1):
		for lesson: Array in LESSONS:
			if minute % 1440 in lesson: return true
	return false

## Электромеханический звонок: удары язычка по металлической чашке.
## Записываем короткий импульс один раз, следующие удары накладываем со сдвигом.
func _bell() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 814
	var impulse := PackedFloat32Array()
	impulse.resize(int(0.65 * RATE))
	for i in impulse.size():
		var t := float(i) / RATE
		var metal := sin(TAU*985*t) * exp(-8*t) + 0.62*sin(TAU*1583*t) * exp(-12*t)
		metal += 0.36*sin(TAU*2681*t) * exp(-19*t) + 0.18*sin(TAU*4047*t) * exp(-28*t)
		impulse[i] = metal * minf(1.0, t * 1700) + rng.randf_range(-0.3,0.3) * exp(-360*t)
	var mix := PackedFloat32Array()
	mix.resize(RATE * 4)
	var offset := 0
	while offset < RATE * 3:
		var strength := rng.randf_range(0.76,1.0)
		for j in impulse.size():
			mix[offset+j] += impulse[j] * strength
		offset += rng.randi_range(1710,1850)
	var peak := 0.01
	for value in mix: peak = maxf(peak, absf(value))
	var pcm := PackedByteArray()
	pcm.resize(mix.size()*2)
	for i in mix.size():
		pcm.encode_s16(i*2, roundi(27000.0 * mix[i] / peak))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = pcm
	return sound
