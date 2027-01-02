"""Анимации прохожих: часть взята у манекена (CC0) и доработана, остальное поставлено здесь обратной кинематикой.
python tools/models/npc/build_anims.py /tmp/npc_anims.json
godot --headless --script res://tools/models/npc/build_anims.gd -- /tmp/npc_anims.json"""
import json, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + '/../hero')
from common import Rig, acc
from scipy.spatial.transform import Rotation as R

FPS = 30
NARROW = .032  # сдвиг плеч у дворничихи, под неё подогнан хват метлы
GRIP = np.array([.026, .088, .004])  # середина кулака от запястья: к ладони, вдоль кисти, к большому пальцу
BROOM_LOW, BROOM_HAND = 1.02, .27  # от низа метлы до правой руки и от правой до левой
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)
ease = lambda x: (lambda t: t * t * (3 - 2 * t))(np.clip(x, 0, 1))
rx, ry, rz = [lambda a, k=k: R.from_euler(k, a, degrees=True) for k in 'xyz']


def between(a, b):
    a, b = unit(a), unit(b); c = np.cross(a, b); s = np.linalg.norm(c)
    return R.from_rotvec(c / s * np.arctan2(s, a @ b)) if s > 1e-8 else R.identity()


class Pose:
    """повороты костей относительно родителя и положение таза"""
    def __init__(s, loc, hips): s.loc, s.hips = dict(loc), np.array(hips, float)
    def copy(s): return Pose(s.loc, s.hips)
    def g(s, b): return s.g(PAR[b]) * s.loc[b] if b in PAR else s.loc[b]
    def p(s, b):
        if b == 'hips': return s.hips
        return s.p(PAR[b]) + s.g(PAR[b]).apply(OFF[b]) if b in PAR else np.zeros(3)
    def set(s, b, rot): s.loc[b] = s.g(PAR[b]).inv() * rot
    def turn(s, b, rot): s.set(b, rot * s.g(b))
    def ik(s, a, b, c, target, pole, end=None):
        """ставит конец цепочки a-b-c в target, сустав b смотрит в сторону pole; end: поворот кисти или стопы"""
        target = np.asarray(target, float); end = end or s.g(c); A = s.p(a); la, lb = [np.linalg.norm(OFF[k]) for k in (b, c)]; d = target - A; L = min(np.linalg.norm(d), (la + lb) * .999); n = unit(d)
        q = np.asarray(pole, float); q = unit(q - n * (q @ n)); x = (la * la - lb * lb + L * L) / (2 * L); mid = A + n * x + q * np.sqrt(max(la * la - x * x, 0)); tip = A + n * L
        s.turn(a, between(s.p(b) - A, mid - A)); s.turn(b, between(s.p(c) - s.p(b), tip - s.p(b)))
        if 'arm' in b:  # половину разворота кисти берёт предплечье, иначе запястье перекручивается
            ax = unit(tip - mid); rest = s.g(b) * REST[b].inv() * REST[c]; q4 = (end * rest.inv()).as_quat(); tw = 2 * np.arctan2(q4[:3] @ ax, q4[3]); tw = (tw + np.pi) % (2 * np.pi) - np.pi; s.turn(b, R.from_rotvec(ax * tw * .5))
        s.set(c, end); return np.linalg.norm(target - s.p(c))


def mix(a, b, k, only=None):
    o = a.copy(); o.hips = a.hips + (b.hips - a.hips) * k if only is None else a.hips
    for n in a.loc:
        if only is None or only(n): o.loc[n] = a.loc[n] * R.from_rotvec((a.loc[n].inv() * b.loc[n]).as_rotvec() * k)
    return o


# ---------- скелет
rig = Rig(); N = rig.j['nodes']; nm = lambda i: N[i]['name'].replace('DEF-', '')
BONES = [n.replace('DEF-', '') for n in rig.names]; PAR = {nm(c): nm(i) for i in rig.joints for c in N[i].get('children', [])}
REST = {b: R.from_matrix(rig.rest[k][:3, :3]) for k, b in enumerate(BONES)}; POS = {b: rig.rest[k][:3, 3].copy() for k, b in enumerate(BONES)}
for b in BONES:
    if any(k in b for k in ('upper_arm', 'forearm', 'hand', 'f_', 'thumb')): POS[b][0] -= NARROW * (1 if b.endswith('.L') else -1)
OFF = {b: REST[p].inv().apply(POS[b] - POS[p]) for b, p in PAR.items()}
T = Pose({b: REST[PAR[b]].inv() * REST[b] if b in PAR else REST[b] for b in BONES}, POS['hips'])
FING = [b for b in BONES if b.startswith(('f_', 'thumb'))]; ARM = ('shoulder', 'upper_arm', 'forearm', 'hand', 'f_', 'thumb')
SRC = {a['name']: a for a in rig.j['animations']}
SIDES = (('L', 1), ('R', -1))


def src(name, t):
    a = SRC[name]; o = T.copy()
    for c in a['channels']:
        b = nm(c['target']['node']); q = c['target']['path']; s = a['samplers'][c['sampler']]
        if b not in T.loc or q == 'scale' or q == 'translation' and b != 'hips': continue
        ti, v = acc(rig.j, rig.b, s['input']), acc(rig.j, rig.b, s['output']).astype(float); k = int(np.clip(np.searchsorted(ti, t) - 1, 0, max(len(ti) - 2, 0))); f = np.clip((t - ti[k]) / (ti[k + 1] - ti[k]), 0, 1) if len(ti) > 1 else 0; w = v[min(k + 1, len(v) - 1)]
        if q == 'translation': o.hips = REST['root'].apply(v[k] * (1 - f) + w * f)
        else: o.loc[b] = R.from_quat(v[k] * (1 - f) + (w if v[k] @ w > 0 else -w) * f)
    return o


dur = lambda n: max(rig.j['accessors'][s['input']]['max'][0] for s in SRC[n]['samplers'])
FIST = src('Idle_Loop', 0)


def fingers(p, k, side='LR'):
    """0 прямые пальцы, 1 кулак"""
    for b in FING:
        if b[-1] in side: f = k * (.6 if 'thumb' in b else 1); p.loc[b] = T.loc[b] * R.from_rotvec((T.loc[b].inv() * FIST.loc[b]).as_rotvec() * f)
    return p


def legs(p, feet, toe=8, knee=.12):
    for sd, s in SIDES:
        t = feet[sd]; p.ik('thigh.' + sd, 'shin.' + sd, 'foot.' + sd, t, (s * knee, 0, 1), ry(s * toe) * REST['foot.' + sd]); p.loc['toe.' + sd] = T.loc['toe.' + sd]
    return p


FEET = {'L': (.105, .104, -.02), 'R': (-.105, .104, -.05)}


def spine(p, pitch=0, yaw=0, head=0):
    """наклон и поворот корпуса по трём позвонкам, head: наклон головы отдельно"""
    for b in ('spine.001', 'spine.002', 'spine.003'): p.loc[b] = p.loc[b] * R.identity(); p.turn(b, ry(yaw / 3) * rx(pitch / 3))
    for b in ('neck', 'head'): p.turn(b, rx(head / 2))
    return p


def hang(p, out=9, bend=14, sway=0):
    for sd, s in SIDES:
        p.loc['shoulder.' + sd] = T.loc['shoulder.' + sd]; c = p.g('spine.003') * REST['spine.003'].inv()
        for b, o, f in (('upper_arm', out, -3 + sway), ('forearm', out - 5, bend + sway), ('hand', out - 7, bend + 4 + sway)): p.set(b + '.' + sd, R.from_rotvec([0, c.as_rotvec()[1] * .7, 0]) * rx(-f) * rz(s * (o - 90)) * ry(0) * REST[b + '.' + sd])
    return fingers(p, .38)


def stand(ph=0):
    b = np.sin(ph * 2 * np.pi); c = np.sin(ph * 2 * np.pi - .6); w = np.sin(ph * 2 * np.pi + 1.2)
    p = T.copy(); p.hips = p.hips + [.008 * w, -.014 - .002 * b, .004]; spine(p, 2 + 1.0 * b, 1.2 * w, 2 - 1.2 * c); hang(p, 9 + .8 * b, 14 + c); return legs(p, FEET)


def clip(name, length, fn, loop=True):
    n = round(length * FPS); CLIPS[name] = (length, loop, [fn(i / n) for i in range(n + 1)])


CLIPS, INFO, ERR = {}, {}, {}
clip('Stand', 4, stand)


def dance(u):
    """120 ударов в минуту, клип это 8 долей: шаг в сторону и обратно, колени пружинят, руки у пояса, потом вверху"""
    beat = u * 8; dip = .5 - .5 * np.cos(beat * 2 * np.pi); side = np.sin(beat * np.pi / 2); up = ease(np.sin(u * 2 * np.pi) * 1.6)
    p = T.copy(); p.hips = p.hips + [.055 * side, -.035 - .035 * dip, .004]; spine(p, 5 + 3 * dip, 11 * side, -3 + 5 * dip)
    for sd, s in SIDES:
        sh = p.p('upper_arm.' + sd); k = .05 * np.sin(beat * np.pi + (s > 0) * np.pi)
        low = sh + [s * .10, -.22 + k, .27]; high = sh + [s * .17, .30 + k - .03 * dip, .16]
        p.ik('upper_arm.' + sd, 'forearm.' + sd, 'hand.' + sd, low * (1 - up) + high * up, (s * 1, -.55, -.25), ry(s * -25) * rx(-60 - 25 * up) * rz(s * -90) * REST['hand.' + sd])
    fingers(p, .7); lift = {'L': max(side, 0), 'R': max(-side, 0)}
    return legs(p, {sd: (FEET[sd][0] + .03 * (1 if sd == 'L' else -1), FEET[sd][1] + .03 * (1 - lift[sd]) * dip, FEET[sd][2]) for sd in 'LR'}, 12, .2)
clip('Dance', 4, dance)


# ---------- ходьба
def walk(u): return fingers(src('Walk_Loop', u * dur('Walk_Loop')), .45)
clip('Walk', dur('Walk_Loop'), walk)
WF = [src('Walk_Formal_Loop', u * dur('Walk_Formal_Loop')) for u in np.linspace(0, 1, 40, endpoint=False)]
MEAN = {b: R.concatenate([p.loc[b] for p in WF]).mean() for b in BONES}


def walk_old(u):
    a = src('Walk_Formal_Loop', u * dur('Walk_Formal_Loop')); p = a.copy(); H = .030
    for b in BONES:
        k = .55 if b.startswith(ARM) else .8 if b.startswith('spine') else None
        if k: p.loc[b] = MEAN[b] * R.from_rotvec((MEAN[b].inv() * a.loc[b]).as_rotvec() * k)
    p.hips = a.hips * [1.25, 1, 1] - [0, H + (a.hips[1] - .89) * .4, 0]; spine(p, 15, 0, -11)
    for sd, s in SIDES:
        f = a.p('foot.' + sd); t = np.array([s * .098, .104 + (f[1] - .104) * .62, -.045 + (f[2] + .045) * .62]); flat = ry(s * 9) * REST['foot.' + sd]; e = flat * R.from_rotvec((flat.inv() * a.g('foot.' + sd)).as_rotvec() * .62)
        p.ik('thigh.' + sd, 'shin.' + sd, 'foot.' + sd, t, (s * .15, 0, 1), e); q = a.loc['toe.' + sd]; p.loc['toe.' + sd] = T.loc['toe.' + sd] * R.from_rotvec((T.loc['toe.' + sd].inv() * q).as_rotvec() * .62)
    return fingers(p, .45)


clip('Walk_Old', 1.5, walk_old)
for n in ('Walk', 'Walk_Old'):  # длина шага: скорость стопы, пока она стоит на земле
    L, _, P = CLIPS[n]; z = np.array([[p.p('foot.' + sd)[1:] for p in P] for sd in 'LR']); v = np.diff(z[:, :, 1], axis=1); low = (z[:, 1:, 0] < .115) & (z[:, :-1, 0] < .115) & (v < -.005); INFO[n + ' метров за цикл'] = round(float(-np.median(v[low]) * len(v[0])), 3)


# ---------- сидя
SEAT = {'L': (.10, .104, .115), 'R': (-.11, .104, .085)}


def sit_base(a, breath):
    p = a.copy(); q = src('Sitting_Idle_Loop', 0); p.hips = q.hips * [0, 1, 1]; p.loc['hips'] = q.loc['hips']; spine(p, 1.2 * breath - 3, 0, 2 - breath); return legs(p, SEAT, 6, .10)


def lap(p, sd, s, dx=0, lift=0):
    """ладонь лежит на бедре"""
    k = p.p('shin.' + sd); h = p.p('thigh.' + sd); c = h + (k - h) * .60; w = c + [-s * .01 + dx, .098 + lift, -.07]
    y = unit([-s * .30, -.16, 1]); x = np.array([0, s * -1., 0]); x = unit(x - y * (x @ y)); p.ik('upper_arm.' + sd, 'forearm.' + sd, 'hand.' + sd, w, (s * .55, -.5, -1), R.from_matrix(np.stack([x, y, np.cross(x, y)], 1))); fingers(p, .22, sd)


def sit(u, lift=0):
    b = np.sin(u * 2 * np.pi); p = sit_base(src('Sitting_Idle_Loop', 0), b)
    for sd, s in SIDES: lap(p, sd, s, lift=lift)
    return p


def sit_talk(u):
    b = np.sin(u * 4 * np.pi); p = sit_base(src('Sitting_Talking_Loop', u * dur('Sitting_Talking_Loop')), b); fingers(p, .35, 'R'); lap(p, 'L', 1); p.turn('head', rx(3 * np.sin(u * 6 * np.pi)) * ry(5 * np.sin(u * 2 * np.pi))); return p


clip('Sit', 4, sit); clip('Sit_Talk', dur('Sitting_Talking_Loop'), sit_talk)


# ---------- стоя: разговор и телефон
def talk(u):
    a = src('Idle_Talking_Loop', u * dur('Idle_Talking_Loop')); p = stand(u)
    for b in BONES:
        if b.startswith(ARM) and b.endswith('.R'): p.loc[b] = a.loc[b]
    p.turn('head', rx(3 * np.sin(u * 6 * np.pi)) * ry(5 * np.sin(u * 2 * np.pi + 1))); return fingers(p, .35, 'R')


clip('Talk', dur('Idle_Talking_Loop'), talk)


def prop(p, origin, basis):
    """предмет относительно кости правой кисти"""
    q = p.g('hand.R').inv(); return (q * basis).as_matrix(), q.apply(origin - p.p('hand.R'))


def phone(u):
    b = np.sin(u * 2 * np.pi); p = stand(u); spine(p, 3, 0, 0); p.turn('neck', rx(13)); p.turn('head', rx(17 + 1.5 * np.sin(u * 2 * np.pi + 1)))
    at = np.array([-.055, 1.275 + .004 * b, .345]); eyes = p.p('head') + p.g('head').apply([0, .085, .10]); n = unit(unit(eyes - at) + [0, -.10, -.28]); up = np.array([0, 1., .0]); up = unit(up - n * (up @ n)); side = np.cross(up, n)  # экран: side, up, n
    y = unit(up * .80 + side * .60); x = -n; w = at - n * .030 - y * .088
    err = p.ik('upper_arm.R', 'forearm.R', 'hand.R', w, (-.35, -1, -.35), R.from_matrix(np.stack([x, y, np.cross(x, y)], 1))); fingers(p, .42, 'R')
    p.turn('thumb.01.R', R.from_rotvec(n * .0)); tap = max(np.sin(u * 2 * np.pi * 6), 0) * ease(np.sin(u * 2 * np.pi) * 3); p.loc['thumb.02.R'] = p.loc['thumb.02.R'] * R.from_rotvec((T.loc['thumb.02.R'].inv() * FIST.loc['thumb.02.R']).as_rotvec() * .35 * tap)
    M = prop(p, at, R.from_matrix(np.stack([side, up, n], 1))); INFO['Phone'] = M; INFO['Phone промах руки'] = max(err, INFO.get('Phone промах руки', 0)); return p


clip('Phone', 5, phone)


# ---------- сигарета
SMOKER, LIPS = .008, np.array([-.010, 1.588, .121])  # сдвиг плеч (narrow) у тех, кто курит, и губы в позе покоя
CIG, CURL = .030, .30  # от губ до пальцев вдоль сигареты, сгиб пальцев
WIDE = {b: REST[PAR[b]].inv().apply(POS[b] + [(NARROW - SMOKER) * (1 if b.endswith('.L') else -1), 0, 0] - POS[PAR[b]]) for b in ('upper_arm.L', 'upper_arm.R')}
RIGHT = lambda b: b.endswith('.R') and b.startswith(ARM)


def gap(p):
    """место между указательным и средним пальцами, в координатах кисти"""
    a = [p.p('f_%s.0%d.R' % (f, k)) for f in ('index', 'middle') for k in (2, 3)]; return p.g('hand.R').inv().apply(np.mean(a, 0) - p.p('hand.R'))


def to_lips(p):
    """кисть у рта, ладонью к лицу, сигарета между пальцами"""
    q = fingers(p.copy(), CURL, 'R'); h = q.p('head') + (q.g('head') * REST['head'].inv()).apply(LIPS - POS['head']); face = q.g('head') * REST['head'].inv()
    x = unit([-.10, .0, 1]); y = np.array([.80, .60, 0]); y = unit(y - x * (x @ y)); H = face * R.from_matrix(np.stack([x, y, np.cross(x, y)], 1)); w = h + H.apply([CIG, 0, 0] - gap(q))
    INFO['Smoke промах руки'] = max(q.ik('upper_arm.R', 'forearm.R', 'hand.R', w, (-.55, -1, .1), H), INFO.get('Smoke промах руки', 0)); return q


def smoke(u, base):
    """две затяжки за цикл. Когда рука у рта, Npc не даёт голове поворачиваться: DRAG в npc.gd"""
    keep = {b: OFF[b] for b in WIDE}; OFF.update(WIDE); v = u * 2 % 1; k = ease((v - .12) / .14) * (1 - ease((v - .42) / .16)); up = np.exp(-((v - .68) / .09) ** 2)
    p = fingers(base(u), CURL, 'R'); p.turn('neck', rx(-4 * up)); p.turn('head', rx(3 * k - 9 * up)); tap = np.exp(-((v - .93) / .03) ** 2); p.turn('hand.R', rx(-14 * tap))
    p = mix(p, to_lips(p), k, RIGHT); INFO['Smoke'] = prop(p, p.p('hand.R') + p.g('hand.R').apply(gap(p)), p.g('hand.R')); OFF.update(keep); return p


clip('Smoke', 14, lambda u: smoke(u, lambda u: stand(u * 3))); clip('Sit_Smoke', 14, lambda u: smoke(u, lambda u: sit(u * 3, .03)))


# ---------- метла
def sweep(u):
    a = 2 * np.pi * u; s = np.sin(a); c = np.cos(a); q = np.tanh(1.6 * c) / np.tanh(1.6)  # мах справа налево и обратно
    p = T.copy(); p.hips = np.array([.01 + .025 * q, .862, -.075]); p.turn('hips', ry(5 * q)); spine(p, 36, 18 + 12 * q, 4); p.turn('head', ry(-10 - 6 * q)); p.turn('shoulder.R', ry(14) * rz(8))
    p = legs(p, {'L': (.135, .104, .10), 'R': (-.135, .104, -.13)}, 14, .25)
    lift = .055 * max(np.sin(a + np.pi), 0) ** .8; chest = p.p('spine.003')
    top = np.array([-.02 + .03 * q, 1.10 + .5 * lift, chest[2] + .19]); tip = np.array([-.16 + .26 * q, lift, 0]); L = BROOM_LOW + BROOM_HAND; tip[2] = top[2] + np.sqrt(L * L - ((top - tip)[:2] ** 2).sum()); d = unit(top - tip); err = 0
    for sd, sg, at, pole in (('R', -1, tip + d * BROOM_LOW, (-1, -.45, -.5)), ('L', 1, top, (1, -.55, -.2))):
        sh = p.p('upper_arm.' + sd); y = at - sh; y = y + np.array([0, .1, .15]); y = unit(y - d * (y @ d)); H = R.from_matrix(np.stack([np.cross(y, d), y, d], 1)); palm = np.array([sg * GRIP[0], GRIP[1], GRIP[2]])
        e_ = (p.ik('upper_arm.' + sd, 'forearm.' + sd, 'hand.' + sd, at - H.apply(palm), pole, H)); ERR.setdefault(sd, []).append(round(e_, 3)); err = max(err, e_); INFO['Sweep ' + sd] = max(e_, INFO.get('Sweep ' + sd, 0))
    fingers(p, .92); X = p.g('hand.R').as_matrix()[:, 0]; INFO['Sweep'] = prop(p, p.p('hand.R') + p.g('hand.R').apply(GRIP * [-1, 1, 1]), R.from_matrix(np.stack([X, d, np.cross(X, d)], 1))); INFO['Sweep промах рук'] = max(err, INFO.get('Sweep промах рук', 0)); return p


clip('Sweep', 2, sweep)

# ---------- падение и подъём
S0 = stand(0); END = fingers(src('Death01', 1.9), .5)


def fall(u):
    t = np.interp(u, [0, .30, .72, 1], [.10, .62, 1.14, 1.75]); a = fingers(src('Death01', t), .45); return mix(S0, a, ease(u / .28))


def sat():
    """сидит на земле, опирается руками сзади"""
    p = T.copy(); p.hips = np.array([0, .115, -.50]); p.set('hips', rx(-22) * REST['hips']); spine(p, 26, 0, 14); legs(p, FEET, 10, .25)
    for sd, s in SIDES: y = unit([s * .5, -.2, -.5]); x = np.array([0, -s, 0.]); x = unit(x - y * (x @ y)); p.ik('upper_arm.' + sd, 'forearm.' + sd, 'hand.' + sd, (s * .30, .045, -.74), (s, .1, -.6), R.from_matrix(np.stack([x, y, np.cross(x, y)], 1)))
    return fingers(p, .15)


def crouch(h, z, pitch, reach):
    p = T.copy(); p.hips = np.array([0, h, z]); p.set('hips', rx(pitch * .45) * REST['hips']); spine(p, pitch * .55, 0, -pitch * .45); legs(p, FEET, 10, .35)
    for sd, s in SIDES: k = p.p('shin.' + sd); y = unit([-s * .2, -.5, .8]); x = np.array([0, -s, 0.]); x = unit(x - y * (x @ y)); p.ik('upper_arm.' + sd, 'forearm.' + sd, 'hand.' + sd, k + [s * .0, .085 - reach, -.07], (s, -.1, -.6), R.from_matrix(np.stack([x, y, np.cross(x, y)], 1)))
    return fingers(p, .3)


KEYS = [(0, END), (.34, sat()), (.58, crouch(.40, -.24, 52, 0)), (.76, crouch(.66, -.15, 42, 0)), (1, S0)]


def getup(u):
    k = max(i for i, x in enumerate(KEYS[:-1]) if u >= x[0]); (a, A), (b, B) = KEYS[k], KEYS[k + 1]; f = (u - a) / (b - a); f = ease(f) if k in (0, 3) else .5 * f + .5 * ease(f); p = mix(A, B, f)
    if k == 0:  # стопы подтягиваются к месту, где встанет
        e = ease(f)
        for sd, s in SIDES:
            g = END.p('foot.' + sd); t = g + (np.array(FEET[sd]) - g) * e + [0, .05 * np.sin(np.pi * e), 0]; rot = mix(A, B, e).g('foot.' + sd); way = mix(A, B, f); pole = way.p('shin.' + sd) - way.p('thigh.' + sd) * .5 - way.p('foot.' + sd) * .5; p.ik('thigh.' + sd, 'shin.' + sd, 'foot.' + sd, t, pole + [0, .02, 0], rot)
    else: legs(p, FEET, 10 - 2 * (k == 3) * f, .25 - .13 * (k == 3) * f)
    return p


clip('Fall', 1.1, fall, False); clip('GetUp', 2.6, getup, False)

for n in ('Sit', 'Sit_Talk'): p = CLIPS[n][2][0]; INFO[n] = {k: np.round(p.p(k), 3).tolist() for k in ('hips', 'thigh.L', 'shin.L', 'foot.L', 'foot.R', 'head')}
for k, v in INFO.items():
    if isinstance(v, tuple): m, o = v; v = 'Transform3D(' + ', '.join('%.4f' % x for x in [*m.ravel(), *o]) + ')'
    print(k, v)
out = {}; root = REST['root'].inv()
for n, (L, loop, P) in CLIPS.items():
    tr = {}
    for b in BONES:
        if b == 'root': continue
        q = np.array([p.loc[b].as_quat() for p in P])
        for i in range(1, len(q)): q[i] *= np.sign(q[i] @ q[i - 1]) or 1
        if loop: q[-1] = q[0] * (np.sign(q[0] @ q[-1]) or 1)
        tr['DEF-' + b] = np.round(q, 5).tolist()
    h = np.array([root.apply(p.hips) for p in P]); h[-1] = h[0] if loop else h[-1]; out[n] = {'length': L, 'loop': loop, 'rot': tr, 'hips': np.round(h, 5).tolist()}; print(n, round(L, 3), 'с')
json.dump(out, open(sys.argv[1], 'w'))
