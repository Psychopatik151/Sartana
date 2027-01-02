"""Сборка прохожих: тело MakeHuman (CC0), одежда, обувь, платок, кепка и текстуры рисуются здесь.
Запуск из корня проекта: python tools/models/npc/build_npc.py [имя ...]   Описание в README.md рядом."""
import copy, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE + '/../hero')
from face import *
from mesh import *
from parts import tube, resample, smoothline, near, unit, frames, ell, cKDTree
from tex import raster, fbm, mask, front, save, nmap
from hair import Head, lock
from anim import Anim, skin
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, map_coordinates, distance_transform_edt
from people import PEOPLE

OUT = HERE + '/../../../assets/models/npc/'
lin = lambda c: [((x + .055) / 1.055) ** 2.4 if x > .04045 else x / 12.92 for x in c]
M = 'macrodetails/'


class NpcRig(Rig):
    """Скелет манекена, у которого можно сдвинуть плечи к середине. Повороты костей прежние, анимации общие."""
    def __init__(s, narrow):
        super().__init__(); s.j = copy.deepcopy(s.j)
        for n, i in s.idx.items():
            if any(k in n for k in ('upper_arm', 'forearm', 'hand', 'f_', 'thumb')):
                s.rest[i][0, 3] -= narrow * (1 if n.endswith('.L') else -1)
        s.ibm = np.linalg.inv(s.rest)
        par = {c: i for i, n in enumerate(s.j['nodes']) for c in n.get('children', [])}
        for k, i in enumerate(s.joints):  # поза покоя узлов точно равна позе привязки
            p = par.get(i); up = s.rest[s.joints.index(p)] if p in s.joints else np.eye(4)
            m = np.linalg.inv(up) @ s.rest[k]; n = s.j['nodes'][i]
            n['translation'] = m[:3, 3].tolist(); n['rotation'] = Ro.from_matrix(m[:3, :3]).as_quat().tolist(); n.pop('scale', None)
        hips = s.j['nodes'].index(next(n for n in s.j['nodes'] if n['name'] == 'DEF-hips'))
        for a in s.j['animations']:
            a['channels'] = [c for c in a['channels'] if c['target']['path'] == 'rotation' or c['target']['node'] == hips and c['target']['path'] == 'translation']


from scipy.spatial.transform import Rotation as Ro


class Body:
    def __init__(s, p):
        s.p = p; s.rig = NpcRig(p.get('narrow', 0)); base = {M + 'caucasian-male-young': -1, M + 'universal-male-young-averagemuscle-averageweight': -.6,
            M + 'universal-male-young-averagemuscle-minweight': -.4, M + 'proportions/male-young-averagemuscle-averageweight-idealproportions': -.5}
        for k, v in {'expression/units/caucasian/mouth-corner-puller': p.get('smile', .35), 'mouth/mouth-angles-up': .3, **p['body']}.items(): base[k] = base.get(k, 0) + v
        s.o, s.T, s.F, s.FT, s.G, W, _ = make(s.rig, base); s.W = W.astype(float); s.ix = s.rig.idx; s.nb = len(s.rig.names)
        k = np.unique(np.concatenate([s.F[i] for i in np.where(s.G == 'helper-l-eye')[0]])); c = (s.o[k].min(0) + s.o[k].max(0)) / 2
        s.eye = c; s.dy = c[1] - 1.6655  # насколько глаза выше или ниже, чем у героя
        q = np.array([s.F[i] for i in np.where(s.G == 'helper-tights')[0]]); s.tq, s.tv, s.tw = compact(q, s.o, s.W)
        s.parts = {}; s.head = s.ix['DEF-head']

    def one(s, n, bone): w = np.zeros((n, s.nb)); w[:, s.ix[bone]] = 1; return w

    def add(s, mat, t, V, w, uv=None, col=(1, 1, 1), N=None):
        """col: цвет или массив цветов sRGB"""
        c = np.array([lin(x) for x in np.atleast_2d(col)]); c = np.broadcast_to(c, (len(V), 3)) if len(c) == 1 else c
        s.parts.setdefault(mat, []).append((t, V, w, np.zeros((len(V), 2)) if uv is None else uv, c, normals(V, t) if N is None else N))

    # ---------- кожа, глаза, волосы
    def hairline(s, v):
        a = np.degrees(np.abs(np.arctan2(v[:, 0], v[:, 2] + .01)))
        return v[:, 1] - s.dy - s.p.get('bald', 0) * np.interp(a, [0, 60, 100], [1, 1, .3]) - np.interp(a, [0, 20, 38, 50, 62, 80, 95, 120, 150, 180], [1.766, 1.768, 1.764, 1.742, 1.705, 1.672, 1.690, 1.660, 1.625, 1.612])

    def skin(s, name):
        o, W, F, p = s.o, s.W, s.F, s.p; lips, sc, lid = [mask(n, F, len(o)) for n in ('lips', 'scalp', 'eyelids')]
        b = np.where(s.G == 'body')[0]; Q = np.array([F[i] for i in b]); QT = np.array([s.FT[i] for i in b]); ce = o[Q].mean(1)
        at = np.concatenate([W, np.stack([lips, sc, lid], 1)], 1); nb = normals(o, tri(Q))
        hm = (ce[:, 1] > 1.40) & (np.abs(ce[:, 0]) < .13) & ((np.hypot(ce[:, 0] / .105, (ce[:, 1] - 1.545) / .14) < 1) | (ce[:, 1] > 1.53))
        if p.get('covered'): hm &= ~s.covered(ce)
        qh, vh, wh, Nh = compact(Q[hm], o, at, nb); th = tri(qh); al = np.arctan2(vh[:, 0], vh[:, 2] + .01)
        ua = lambda a: .5 + .5 * np.sign(a) * (np.minimum(np.abs(a) / np.pi, 1)) ** .7 + np.maximum(np.abs(a) - np.pi, 0) * .12 * np.sign(a)
        tc = al[th].copy(); mx = (tc.max(1) - tc.min(1)) > np.pi; tc[mx] = np.where(tc[mx] < 0, tc[mx] + 2 * np.pi, tc[mx])
        uvc = np.stack([ua(tc), .25 + .75 * np.clip((vh[th][:, :, 1] - 1.40) / .44, 0, 1)], -1).reshape(-1, 2)
        uq, iv = np.unique(np.concatenate([th.reshape(-1, 1), np.round(uvc, 5)], 1), axis=0, return_inverse=True); vi = uq[:, 0].astype(int)
        A = (iv.reshape(-1, 3), vh[vi], wh[vi], uq[:, 1:], Nh[vi])
        lo, hi = p['legs_skin']; bm = ((np.abs(ce[:, 0]) > p['arm_skin']) & (ce[:, 1] > p.get('arm_low', -9))) | ((ce[:, 1] > lo) & (ce[:, 1] < hi) & (np.abs(ce[:, 0]) < .3))
        tb = tri(Q[bm]); tu = tri(QT[bm]); uq, iv = np.unique(np.stack([tb.ravel(), tu.ravel()], 1), axis=0, return_inverse=True)
        B = (iv.reshape(-1, 3), o[uq[:, 0]], at[uq[:, 0]], s.T[uq[:, 1]] * .245, nb[uq[:, 0]])
        t = np.concatenate([A[0], B[0] + len(A[1])]); v, a, uv, N = [np.concatenate([A[k], B[k]]) for k in (1, 2, 3, 4)]
        s.paint(name, t, v, uv, N, a); s.add('skin', t, v, a[:, :s.nb], uv * [1, -1] + [0, 1], N=N)
        for sd in 'lr':
            k = np.unique(np.concatenate([F[i] for i in np.where(s.G == 'helper-%s-eye' % sd)[0]])); c = (o[k].min(0) + o[k].max(0)) / 2; R = .0158; c[2] = o[k].max(0)[2] - R
            a, bb = np.meshgrid(np.linspace(0, np.pi * .5, 7), np.linspace(0, 2 * np.pi, 17), indexing='ij'); d = np.stack([np.sin(a) * np.cos(bb), np.sin(a) * np.sin(bb), np.cos(a)], -1).reshape(-1, 3)
            uv = d[:, :2] * .5 + .5; uv[:, 0] -= .02 * (1 if sd == 'r' else -1); s.add('eye', grid(7, 17), c + d * R, s.one(len(d), 'DEF-head'), uv)
            ql = np.array([F[i] for i in np.where(s.G == 'helper-%s-eyelashes-2' % sd)[0]]); q, v = compact(ql, o); s.add('misc', both(tri(q)), np.concatenate([v, v]), s.one(2 * len(v), 'DEF-head'), col=(.14, .10, .08))
        full = np.unique(Q[(ce[:, 1] > 1.53) & (np.abs(ce[:, 0]) < .13)]); s.H = Head(o[full], None, (0, 1.735 + s.dy, -.008)); s.scalp = (th, vh, wh, Nh)

    def paint(s, name, t, o, uv, N, at, n=1024):
        n = 2048 if s.p.get('tattoo') else n  # узору на плече нужна чёткость
        p, W = s.p, at[:, :s.nb]; lips, sc, lid = at[:, -3], at[:, -2], at[:, -1]; lid = lid; hd = W[:, s.head]
        sc = np.where(hd > .5, np.clip(s.hairline(o) / .012 + .5, 0, 1), 0)
        tip = sum(W[:, s.ix['DEF-%s.03.%s' % (f, sd)]] + .35 * W[:, s.ix['DEF-%s.02.%s' % (f, sd)]] for sd in 'LR' for f in ('thumb', 'f_index', 'f_middle', 'f_ring', 'f_pinky'))
        k = np.argsort(np.hypot(o[t].mean(1)[:, 0], o[t].mean(1)[:, 2] + .01))
        R = raster(uv, [(f, f) for f in t[k]], np.concatenate([o, N, np.stack([lips, sc, lid, tip, hd], 1)], 1), n); ok = ~np.isnan(R[..., 0])
        i = distance_transform_edt(~ok, return_distances=False, return_indices=True); R = R[i[0], i[1]].astype(float)
        x, y, z, nx, ny, nz, lp, sc, lid, tip, hd = np.moveaxis(R, -1, 0); y = y - s.dy; ax = np.abs(x); C = np.ones((n, n, 3)) * p['skin']; tone = np.array(p['skin']) / [.80, .585, .47]
        face = (hd > .5) * (z > .03) * (nz > .05)
        def mix(m, c, a=1.):
            nonlocal C; m = np.clip(m * a, 0, 1)[..., None]; C = C * (1 - m) + np.array(c) * m
        g = lambda cx, cy, rx, ry: np.exp(-((ax - cx) / rx) ** 2 - ((y - cy) / ry) ** 2) * face
        rosy = p.get('rosy', .5); mix(g(.045, 1.640, .022, .018), tone * [.80, .44, .36], rosy); mix(g(0, 1.624, .014, .014), tone * [.80, .46, .38], rosy)
        mix(g(.030, 1.653, .022, .008), tone * [.64, .42, .36], .3 + .3 * p.get('old', 0)); mix(lid, tone * [.72, .48, .40], .45)
        if p.get('stubble'): mix(np.maximum(g(0, 1.575, .045, .030), g(.045, 1.59, .03, .03)) , tone * [.60, .47, .41], p['stubble'])
        mix(tip, tone * [.80, .47, .40], .45); mix(smooth(.45, .85, lp), p['lips'], .75)
        if p.get('old'):  # морщины: лоб, уголки глаз, у рта
            d = np.zeros((n, n)); ln = lambda f, w: np.exp(-(f / w) ** 2)
            for k, h in enumerate((1.712, 1.722, 1.732)): d += ln(y - h - .003 * np.sin(x * 70 + k), .0011) * smooth(.045, .02, ax) * .7
            for a in (-.25, .05, .35): d += ln((y - 1.667) - a * (ax - .05), .0010) * smooth(.050, .054, ax) * smooth(.072, .060, ax)
            d += ln(ax - (.020 + .55 * np.clip(1.625 - y, 0, .05)), .0018) * smooth(1.578, 1.59, y) * smooth(1.628, 1.618, y)
            mix(gaussian_filter(np.clip(d, 0, 1) * face, .6), tone * [.55, .36, .30], .55 * p['old'])
            mix(smooth(.9, 2., fbm(n, 6, 5)), tone * [.66, .44, .34], .25 * p['old'])
        C *= (1 + .016 * fbm(n, 7, 1) + .012 * fbm(n, 8, 2))[..., None]
        B, Mu = front(); q = [(1 - (y - 1.56) / .16) * 1024, (x + .08) / .16 * 1024]; br = map_coordinates(B, q, order=1) * face; mu = map_coordinates(Mu, q, order=1) * face
        mix(gaussian_filter(br, 3), tone * [.45, .32, .25], .35); mix(br, p['brow'], p.get('brow_a', .85))
        if p.get('moustache'): mix(np.clip(gaussian_filter(mu, 3) * 2.5 + mu, 0, 1), p['moustache'], .95)
        if p.get('tattoo'):  # выдуманный узор на левом плече: волны и зубцы
            q = (z + .067) / .050; c = x - .250; band = (np.abs(c - .030) < .005) | (np.abs(c + .030) < .005) | (np.abs(c - .020 * (2 * np.abs((q * 1.5) % 1 - .5) * 2 - 1)) < .0055) | (np.hypot(c, (q * 1.5 % 1 - .5) * .033) < .005)
            mix(gaussian_filter((band & (x > .15) & (x < .30) & (hd < .5)).astype(float), .6), (.13, .16, .19), .85)
        mix(smooth(.3, .8, sc), p['hair'], .9); save(C, OUT + name + '_skin.png')

    def hair_shell(s, thick, noise=0):
        """стриженые волосы: оболочка над кожей головы"""
        t, v, w, N = s.scalp; f = np.where(w[:, s.head] > .5, s.hairline(v) + .002, -.01); th, ph = s.angles(v); ear = (np.linalg.norm(v - s.H.c, axis=1) - s.H.r(np.minimum(th, 1.6), ph) > .009) & (np.abs(v[:, 0]) > .07) & (v[:, 1] - s.dy < 1.70); f = np.where(ear, -.01, f)
        h = thick * smooth(0, .03, s.hairline(v)); V = v + N * (h + .0025)[:, None]
        if noise:
            r = np.random.default_rng(3); q = V * 95; V = V + N * (noise * (np.sin(q[:, 0] + 2 * np.sin(q[:, 1])) * np.cos(q[:, 2] * 1.3)) * smooth(0, .02, s.hairline(v)))[:, None]
        al = np.arctan2(v[:, 0], v[:, 2] + .01); t, V, al = clip(t, f, V, al[:, None])
        s.add('hair', t, V, s.one(len(V), 'DEF-head'), np.stack([al[:, 0] * 1.2, V[:, 1] * 3], 1), s.p['hair'])

    def beardline(s, v):
        """>0 там, где растёт борода: челюсть, подбородок и усы, без губ"""
        x, y = np.abs(v[:, 0]), v[:, 1] - s.dy; top = np.interp(x, [0, .018, .030, .045, .058, .070], [1.580, 1.583, 1.600, 1.612, 1.632, 1.668]); low = np.interp(x, [0, .04, .07], [1.520, 1.530, 1.560])
        jaw = np.minimum(top - y, y - low); lip = np.minimum.reduce([.030 - x, 1.6165 - .10 * x - y, y - 1.6035 + .25 * np.maximum(x - .018, 0)]); return np.where(v[:, 2] > -.005, np.maximum(np.minimum(jaw, v[:, 2] - .016 + .4 * np.clip(1.57 - y, 0, .05)), lip), -.01)

    def beard(s, thick, moustache=None, chin=True):
        """борода или одни усы: оболочка над кожей лица"""
        t, v, w, N = s.scalp; f = s.beardline(v); y = v[:, 1] - s.dy
        if not chin: f = np.where((y > 1.590) & (np.abs(v[:, 0]) < .034), f, -.01)
        f = np.where(w[:, s.head] > .3, f, -.01); h = thick * smooth(0, .010, f) * (1 + .5 * smooth(1.57, 1.54, y))
        if moustache: h = np.where((y > 1.598) & (np.abs(v[:, 0]) < .034), moustache * smooth(0, .004, f), h)
        V = v + N * (h + .0006)[:, None] * np.array([1, 1, 1]); r = V * 140; V = V + N * (.0006 * np.sin(r[:, 0] + 2 * np.sin(r[:, 1])) * smooth(0, .006, f))[:, None]
        t, V, a = clip(t, f, V, np.arctan2(v[:, 0], v[:, 2] + .01)[:, None]); s.add('hair', t, V, s.one(len(V), 'DEF-head'), np.stack([a[:, 0] * 1.2, V[:, 1] * 3], 1), s.p.get('beard_col', s.p['hair']))

    def strap(s, off, col, w=.019, y=1.235, k=1.0):
        """ремень сумки через плечо: полоса в наклонной плоскости вокруг торса. Ставить после top"""
        v = s.tv; t = tri(s.tq); N = normals(v, t); d = (v[:, 1] - y - k * v[:, 0]) / np.hypot(1, k); f = np.minimum.reduce([w - np.abs(d), 1.47 - v[:, 1], .20 - np.abs(v[:, 0]), v[:, 1] - .99])
        V = s.hang(v + N * (off * (1 + .7 * smooth(1.28, 1.05, v[:, 1])))[:, None], v, smooth(.19, .25, np.abs(v[:, 0])), 1); V = relax(t, V, 6) + N * .004; t, P, w_, n = clip(t, f, V, s.tw, N, snap=.02); s.add('misc', both(t), np.concatenate([P, P]), np.clip(np.concatenate([w_, w_]), 0, None), col=col)

    def sash(s, lo, hi, col, off):
        """широкий матерчатый пояс"""
        v = s.tv; t = tri(s.tq); N = normals(v, t); V = relax(t, s.hang(v + N * off, v, np.zeros(len(v)), 1), 6); V[:, 1] = v[:, 1]; V += normals(V, t) * (.003 * np.sin(v[:, 1] * 210))[:, None]
        t, P, w, n = clip(t, np.minimum.reduce([v[:, 1] - lo, hi - v[:, 1], .27 - np.abs(v[:, 0])]), V, s.tw, N, snap=.02); s.add('weave', t, P, np.clip(w, 0, None), np.stack([P[:, 0], P[:, 1]], 1), col)

    def pouch(s, at, size, col):
        V, t = ball(np.zeros(3), np.ones(3), 9, 16); V = np.sign(V) * np.abs(V) ** .45 * size + at; s.add('misc', t, V, near(s.tv, s.tw, V), col=col)

    def locks(s, L, seg=4):
        """L: (ph0, th0, ph1, th1, h0, h1, ширина, толщина) в градусах и метрах"""
        r = np.random.default_rng(7); D = np.radians
        for a0, b0, a1, b1, h0, h1, wd, tk in L:
            u = np.linspace(0, 1, 9); P = s.H.pt(D(b0 + (b1 - b0) * u), D(a0 + (a1 - a0) * u ** 1.3), h0 + (h1 - h0) * smooth(0, .5, u)); c = unit(P - s.H.c)
            k = np.sqrt(np.clip(1 - u ** 6, .01, 1)) * (.5 + .5 * smooth(0, .2, u)); v, t, uv = lock(P, c, wd * k, tk * k, r.uniform(), seg)
            s.add('hair', t, v, s.one(len(v), 'DEF-head'), uv * [.5, .6], np.array(s.p['hair']) * r.uniform(.85, 1.15))

    def covered(s, v):
        """что закрыто платком или кепкой: эту кожу не строим"""
        th, ph = s.angles(v); return np.degrees(th) < np.interp(np.degrees(np.abs(ph)), *s.p['covered'])

    def angles(s, v):
        d = v - [0, 1.735 + s.dy, -.008]; th = np.arccos(np.clip(d[:, 1] / np.linalg.norm(d, axis=1), -1, 1)); return np.where(d[:, 1] < -.003, np.radians(92) - d[:, 1] / .105, th), np.arctan2(d[:, 0], d[:, 2])

    # ---------- одежда
    def cloth(s, mat, field, V, uv, col, hem=.012):
        """вырезает деталь по field>0 и подгибает край"""
        t = tri(s.tq); N = normals(V, t); t, V, w, uv, N = clip(t, field, V, s.tw, uv, N, snap=.12); w = np.clip(w, 0, None)
        loops = border(t)
        for l in loops:
            k = l[:-1] if l[0] == l[-1] else l; V[k] = smoothline(V[k], 12, True)
        N = normals(V, t); T_, V_, W_, U_, n = [t], [V], [w], [uv], len(V); nb = relax(t, V, 6)
        for l in loops:
            k = l[:-1] if l[0] == l[-1] else l; m = len(k); d = unit(nb[k] - V[k]); x = [V[k], V[k] - N[k] * .004 + d * hem]; V_.append(x[1]); W_.append(w[k]); U_.append(uv[k])
            i = np.arange(m); j = (i + 1) % m; T_ += [np.stack([k[j], k[i], n + i], 1), np.stack([k[j], n + i, n + j], 1)]; n += m
        s.add(mat, np.concatenate(T_), np.concatenate(V_), np.concatenate(W_), np.concatenate(U_), col); return t, V, w, N

    def top(s, mat, hem, sleeve, col=(1, 1, 1), loose=.010, sr=.058, neck=(.078, .105), vneck=0, collar=None, buttons=None, trims=(), bell=0):
        v = s.tv; t = tri(s.tq); N = normals(v, t); ax = np.abs(v[:, 0]) * (v[:, 1] > 1.25); arm = smooth(.19, .25, ax); off = loose * (1 + .8 * smooth(1.2, .95, v[:, 1]) * (1 - arm)); V = v + N * off[:, None]
        c = np.stack([v[:, 1] - 1.441, v[:, 2] + .067], 1); r = np.linalg.norm(c, axis=1); R = np.maximum(r + off, sr) + bell * smooth(.34, .64, ax) ** 1.5; q = c / r[:, None] * R[:, None]
        V[:, 1] = V[:, 1] * (1 - arm) + (1.441 + q[:, 0]) * arm; V[:, 2] = V[:, 2] * (1 - arm) + (-.067 + q[:, 1]) * arm
        V = s.hang(V, v, arm, 1); V = relax(t, V, 5, .5, keep=.55 + .45 * smooth(.25, .2, ax) * smooth(1.25, 1.4, v[:, 1]) * 0); V += normals(V, t) * .004
        wr = .0035 * np.sin(v[:, 1] * 48 + 9 * v[:, 0] + 2 * np.sin(v[:, 0] * 22)) * smooth(1.28, 1.05, v[:, 1]) + .0035 * np.sin(ax * 62 + 14 * v[:, 2]) * arm; V += normals(V, t) * wr[:, None]
        nk = np.hypot(v[:, 0] / (neck[0]), (v[:, 1] - 1.545) / neck[1]) - 1
        if vneck: nk = np.minimum(nk, (np.abs(v[:, 0]) * 1.5 - (v[:, 1] - 1.445 + vneck)) * 9 + 20 * (v[:, 2] < -.02))
        f = np.minimum.reduce([(v[:, 1] - hem) * (1 - arm) + arm, sleeve - ax, nk * .08]); m = v[np.abs(v[:, 0]) < .02]; m = m[np.argsort(m[:, 1])]; zf, zb = [np.interp(v[:, 1], q[:, 1], np.abs(q[:, 2])) for q in (m[m[:, 2] > 0], m[m[:, 2] < 0])]
        wrap = .8 * np.clip(np.where(v[:, 2] > 0, zf, zb) - np.abs(v[:, 2]), 0, .2) * (1 - arm); uv = np.stack([v[:, 0] + np.sign(v[:, 0]) * wrap, v[:, 1] + .8 * v[:, 2] * smooth(1.34, 1.42, v[:, 1])], 1)
        T2, V2, W2, N2 = s.cloth(mat, f, V, uv, col); s.trim(mat, f, V, uv, trims)
        if collar:
            l = [l for l in border(T2) if V2[l, 1].mean() > 1.40 and abs(V2[l, 0].mean()) < .05]; l = max(l, key=len); P = resample(V2[l[:-1] if l[0] == l[-1] else l], 44, True)
            a = np.arctan2(P[:, 0], P[:, 2] + .03); P = P[np.argsort(a)]; gap = collar.get('gap', 0); P = np.concatenate([P, P[:1]]) if not gap else P
            a = np.sort(a); k = np.argmin(np.abs(a)) if gap else 0; P = np.roll(P, -k, 0) if gap else P
            C = P.mean(0) + [0, .06, -.01]; out = unit((P - C) * [1, 0, 1]); up = unit(unit(C + [0, .08, 0] - P) * .25 + np.array([0, 1., 0])); n = len(P); pr = np.array(collar['prof']); V, tt, u = tube(P, out, up, np.broadcast_to(pr, (n, len(pr), 2)), caps=bool(gap))
            s.add(collar.get('mat', mat), tt, V, near(V2, W2, V), u, collar.get('col', col))
        if buttons:
            for y in np.arange(buttons[0], buttons[1], -.085):
                fr = V2[:, 2] > 0; k = np.argsort(np.hypot(V2[fr, 0], V2[fr, 1] - y))[:4]; c = V2[fr][k].mean(0); c[0] = 0; c[1] = y; nn = unit(N2[fr][k].mean(0)); A, _, U_ = frames(np.array([c, c + nn * .004]), np.array([[0, 1., 0]] * 2))
                P = np.array([c - nn * .002, c + nn * .0045]); S_ = np.cross(nn, [0, 1., 0]); S_ = unit(np.stack([S_, S_])); V, tt, _ = tube(P, S_, np.cross(S_, nn), ell(2, 8, .0065, .0065), caps=True); V[-1] = P[1]; s.add('misc', both(tt), np.concatenate([V, V]), near(V2, W2, np.concatenate([V, V])), col=buttons[2])

    def trim(s, mat, f, V, uv, trims):
        """накладка: (функция от точек и нормалей позы покоя, цвет, высота над тканью)"""
        t0 = tri(s.tq); N0 = normals(V, t0); Nr = normals(s.tv, t0)
        for g, c, h in trims:  # поля режут по одному: узкая полоса проходит и между вершинами
            fs = np.stack([f, *g(s.tv, Nr)], 1); t, P, w, u, N = t0, V + N0 * h, s.tw, uv, N0
            for k in range(fs.shape[1]):
                if not (fs[t, k] > 0).any(): t = t[:0]; break
                t, P, w, u, N, fs = clip(t, fs[:, k], P, w, u, N, fs, snap=.02)
            if len(t): s.add(mat, t, P, np.clip(w, 0, None), u, c, N)

    def hang(s, V, v, arm, k):
        """ниже талии ткань натягивается по выпуклому контуру тела"""
        from scipy.spatial import ConvexHull
        out = V.copy(); body = arm < .01
        for i in np.where(body & (v[:, 1] < 1.14))[0]:
            y = v[i, 1]; key = round(y / .02)
            if key not in s.__dict__.setdefault('hulls', {}):
                p = V[body & (np.abs(v[:, 1] - key * .02) < .03)][:, [0, 2]]; s.hulls[key] = ConvexHull(p).equations
            e = s.hulls[key]; c = np.array([0, .01]); d = V[i, [0, 2]] - c; L = np.linalg.norm(d); d = d / L; g = e[:, :2] @ d; R = np.min(np.where(g > 1e-3, -(e[:, 2] + e[:, :2] @ c) / np.maximum(g, 1e-3), 9))
            R = L + (max(R, L) - L) * k * smooth(1.14, 1.02, y) + .010 * smooth(1.02, .92, y); out[i, [0, 2]] = c + d * R
        s.hulls = {}; return out

    def trousers(s, mat, col, waist=1.0, ankle=.055, knee=.082, cuff=.080, loose=.010, trims=()):
        v = s.tv; t = tri(s.tq); N = normals(v, t); V = v + N * loose; leg = smooth(.84, .72, v[:, 1]); sg = np.sign(v[:, 0]); cx = sg * .089; cz = np.interp(v[:, 1], [.1, .53, .93], [-.036, 0, .002])
        d = np.stack([v[:, 0] - cx, v[:, 2] - cz], 1); foot = v[:, 1] < .11; r = np.linalg.norm(d, axis=1) + 1e-9; R = np.interp(v[:, 1], [.04, .5, .8], [cuff, knee, .1]); R = np.where(foot, R, np.maximum(r + loose, R)); q = d / r[:, None] * R[:, None]
        q[:, 1] = np.where(foot, np.minimum(q[:, 1], R), q[:, 1]); V[:, 0] = V[:, 0] * (1 - leg) + (cx + q[:, 0]) * leg; V[:, 2] = V[:, 2] * (1 - leg) + (cz + q[:, 1]) * leg
        V = relax(t, V, 4, .5); V += normals(V, t) * (.004 + .004 * np.sin(v[:, 1] * 60 + 8 * v[:, 2]) * smooth(.3, .08, v[:, 1]))[:, None]
        f = np.minimum(waist - v[:, 1], np.where(v[:, 1] > max(.3, ankle + .1), 1, v[:, 1] - ankle - .035 * smooth(.02, -.06, v[:, 2]) * 0)); uv = np.stack([np.arctan2(d[:, 0], d[:, 1]) * .1, v[:, 1]], 1); f = np.where(np.abs(v[:, 0]) > .3, -1, f)
        s.cloth(mat, f, V, uv, col); s.trim(mat, f, V, uv, trims)

    def skirt(s, mat, top, hem, col=(1, 1, 1), flare=.05, off=.012, folds=9, n=15):
        """юбка: обводит бёдра снаружи и расширяется книзу"""
        K = 48; ys = np.linspace(top, hem, n); a = np.linspace(-np.pi, np.pi, K + 1); D = np.stack([np.sin(a), np.cos(a)], 1); b = s.tv[np.abs(s.tv[:, 0]) < .26]; R = []; prev = 0
        for y in ys:
            p = b[np.abs(b[:, 1] - max(y, .62)) < .035][:, [0, 2]] - [0, .01]; r = (p @ D.T).max(0); R.append(r)
        R = np.array(R); i = np.argmax(R.sum(1)); R[i:] = np.maximum(R[i:], R[i] * .97); R = gaussian_filter(R, (1, 2), mode=('nearest', 'wrap')); u = np.linspace(0, 1, n)[:, None]
        R = R + off + flare * u ** 1.3 + .011 * smooth(.25, 1, u) * np.sin(a * folds + .8 * np.sin(a * 2)); P = np.stack([R * np.sin(a), np.broadcast_to(ys[:, None], R.shape), .01 + R * np.cos(a)], -1).reshape(-1, 3)
        t = grid(n, K + 1); t = t[:, ::-1]; t = t if ((P[t[:, 0]] - [0, .7, .01]) * np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]])).sum() > 0 else t[:, ::-1]
        w = np.zeros((len(P), s.nb)); y = P[:, 1]; leg = smooth(1.0, .74, y) * .92; sh = smooth(.60, .42, y) * .8; L = smooth(-.11, .11, P[:, 0]); w[:, s.ix['DEF-hips']] = 1 - leg
        for sd, q in (('L', L), ('R', 1 - L)): w[:, s.ix['DEF-thigh.' + sd]] = leg * q * (1 - sh); w[:, s.ix['DEF-shin.' + sd]] = leg * q * sh
        uv = np.stack([np.tile(a * .34 * 4 / (2 * np.pi), n), y], 1); m = len(P); N = normals(P, t); N = N.reshape(n, K + 1, 3); N[:, 0] = N[:, -1] = unit(N[:, 0] + N[:, -1]); N = N.reshape(-1, 3)
        col = np.tile(np.array([col(k) for k in P[:, 1]]), (2, 1)) if callable(col) else col  # цвет по высоте: полосы на подоле
        s.add(mat, np.concatenate([t, t[:, ::-1] + m]), np.concatenate([P, P - N * .003]), np.concatenate([w, w]), np.concatenate([uv, uv]), col, np.concatenate([N, -N])); s.waist = (ys[0], R[0], a)

    def belt(s, y, col, h=.022, off=.016, mat='misc'):
        b = s.tv[(np.abs(s.tv[:, 1] - y) < .03) & (np.abs(s.tv[:, 0]) < .26)][:, [0, 2]] - [0, .01]; a = np.linspace(-np.pi, np.pi, 41); D = np.stack([np.sin(a), np.cos(a)], 1); r = gaussian_filter((b @ D.T).max(0), 1.5, mode='wrap') + off
        P = np.stack([r * np.sin(a), 0 * a + y, .01 + r * np.cos(a)], 1); O = np.stack([np.sin(a), 0 * a, np.cos(a)], 1); pr = np.array([[-.012, -h], [.002, -h], [.005, -h * .6], [.005, h * .6], [.002, h], [-.012, h]])
        V, t, u = tube(P, O, np.broadcast_to([0, 1., 0], O.shape), np.broadcast_to(pr, (41, 6, 2))); s.add(mat, t, V, near(s.tv, s.tw, V), u, col)

    def shoes(s, height, col, sole, sock=None, sock_h=.2):
        v = s.tv; t = tri(s.tq); N = normals(v, t); g = np.abs(v[:, 0]) < .3
        if sock: s.cloth('misc', np.where(g, np.minimum(sock_h - v[:, 1], v[:, 1] - height + .012), -1), v + N * .003, np.zeros((len(v), 2)), sock, .004)
        V = v + N * .008; lo = smooth(.075, .03, v[:, 1]); ft = relax(t, V, 6); m = (g * smooth(.10, .07, v[:, 1]))[:, None]; V = V * (1 - m) + (ft + normals(ft, t) * .006) * m; V[:, 1] = np.where(g & (v[:, 1] < .1), np.interp(V[:, 1], [.022, .036, .06, .1], [0, .008, .055, .1]), V[:, 1]); V[:, 0] += N[:, 0] * .004 * lo; V[:, 2] += N[:, 2] * .006 * lo
        f = np.where(g, height + .03 * smooth(0, -.08, v[:, 2]) - v[:, 1], -1); n0 = len(s.parts.get('misc', [])); T2, V2, _, _ = s.cloth('misc', f, V, np.zeros((len(v), 2)), col, .006); t, V, w, uv, _, N = s.parts['misc'].pop(n0)
        for f, c in ((V[:, 1] - .019, col), (.019 - V[:, 1], sole)): a = clip(t, f, V, w, uv, N, snap=.02); s.add('misc', a[0], a[1], np.clip(a[2], 0, None), a[3], c, a[4])

    # ---------- головные уборы
    def kerchief(s, mat='scarf'):
        """платок, завязанный под подбородком"""
        D = np.radians; K, n = 48, 13; a = np.linspace(-180, 180, K + 1); aa = np.abs(a); end = np.interp(aa, [0, 30, 55, 72, 85, 125, 180], [50, 54, 72, 112, 154, 168, 176]); u = np.linspace(0, 1, n)[:, None]
        th = u * end; ear = np.exp(-((aa - 92) / 24) ** 2) * smooth(60, 90, th) * smooth(165, 140, th); h = .012 + .016 * ear + .008 * smooth(125, 180, aa) * smooth(60, 110, th) + .0028 * np.sin(D(a) * 11 + th * .06) * smooth(30, 90, th)
        P = s.H.pt(D(th.ravel()), D(np.broadcast_to(a, th.shape)).ravel(), h.ravel()); back = (smooth(110, 170, np.broadcast_to(aa, th.shape)) * smooth(120, 175, th)).ravel(); P[:, 2] -= .022 * back; P[:, 1] -= .035 * back
        t = grid(n, K + 1); t = t if ((P[t[:, 0]] - s.H.c) * np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]])).sum() > 0 else t[:, ::-1]
        uv = np.stack([P[:, 0], P[:, 2] - P[:, 1]], 1); N = normals(P, t).reshape(n, K + 1, 3); N[:, 0] = N[:, -1] = unit(N[:, 0] + N[:, -1]); N[0] = [0, 1, 0]; N = N.reshape(-1, 3); m = len(P)
        y = P[:, 1] - s.dy; nk = smooth(1.60, 1.50, y)[:, None]; w = s.one(m, 'DEF-head') * (1 - nk * .5) + s.one(m, 'DEF-neck') * nk * .5
        E_ = np.arange((n - 1) * (K + 1), n * (K + 1)); Q = P - N * .006; s.add(mat, np.concatenate([t, t[:, ::-1] + m, rim(E_, E_ + m)]), np.concatenate([P, Q]), np.concatenate([w, w]), np.concatenate([uv, uv]), N=np.concatenate([N, -N]))
        chin = s.o[(np.abs(s.o[:, 0]) < .01) & (s.o[:, 1] - s.dy < 1.58) & (s.o[:, 1] - s.dy > 1.53) & (s.o[:, 2] > .03)]; c = chin[chin[:, 2].argmax()].copy(); c[0] = 0; knot = c + [0, -.030, -.004]
        for sg in (-1, 1):  # концы платка идут под подбородок к узлу
            e = P.reshape(n, K + 1, 3)[-3]; i0 = np.argmin(np.abs(a - sg * 84)); A = e[i0]; mid = (A + knot) / 2 + [sg * .018, -.010, -.002]; q = np.linspace(0, 1, 9)[:, None]; L = A * (1 - q) ** 2 + 2 * mid * q * (1 - q) + knot * q ** 2
            out = unit(L - s.H.c * [1, 0, 1] - [0, 1, 0] * L); T, S, U = frames(L, out); wd = np.linspace(.040, .012, 9); pr = np.stack([ell(9, 8, 1, 1)[i] * [wd[i], .006 + .004 * q[i, 0]] for i in range(9)]); V, tt, uu = tube(L, S, U, pr); s.add(mat, both(tt), np.concatenate([V, V]), s.one(2 * len(V), 'DEF-head'), np.tile(np.stack([V[:, 0], V[:, 2] - V[:, 1]], 1), (2, 1)))
            L = knot + np.array([[0, 0, .002], [sg * .014, -.012, .010], [sg * .030, -.040, .014], [sg * .040, -.075, .010]]); L = resample(L, 7); T, S, U = frames(L, np.broadcast_to([0, 0, 1.], L.shape)); wd = np.array([.008, .014, .019, .022, .022, .017, .004]); pr = np.stack([ell(7, 8, 1, 1)[i] * [wd[i], .005] for i in range(7)])
            V, tt, _ = tube(L, S, U, pr); w = .5 * s.one(2 * len(V), 'DEF-head') + .5 * s.one(2 * len(V), 'DEF-neck'); s.add(mat, both(tt), np.concatenate([V, V]), w, np.tile(V[:, :2], (2, 1)))
        V, t = ball(knot, (.015, .012, .012)); s.add(mat, t, V, s.one(len(V), 'DEF-head'), V[:, :2])

    def cap(s, col):
        """кепка-восьмиклинка"""
        D = np.radians; K, n = 40, 10; a = np.linspace(-180, 180, K + 1); u = np.linspace(0, 1, n)[:, None]; end = np.interp(np.abs(a), [0, 60, 110, 180], [67, 78, 90, 98]); th = u * end
        puff = .020 + .024 * np.sin(np.pi * np.clip(u, 0, 1) ** 1.6) + .010 * np.cos(D(a)) * smooth(.1, .7, u) - .010 * smooth(.86, 1, u); P = s.H.pt(D(th.ravel()), D(np.broadcast_to(a, th.shape)).ravel(), np.broadcast_to(puff, th.shape).ravel()); yc = s.H.c[1] + .055; P[:, 1] = np.where(P[:, 1] > yc, yc + (P[:, 1] - yc) * .72, P[:, 1]); P[:, 1] += .10 * np.maximum(-P[:, 2], -.1) * smooth(20, 60, th.ravel()) * 0
        t = grid(n, K + 1); t = t if ((P[t[:, 0]] - s.H.c) * np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]])).sum() > 0 else t[:, ::-1]
        N = normals(P, t).reshape(n, K + 1, 3); N[:, 0] = N[:, -1] = unit(N[:, 0] + N[:, -1]); N[0] = [0, 1, 0]; N = N.reshape(-1, 3); m = len(P); w = s.one(m, 'DEF-head'); uv = np.stack([P[:, 0], P[:, 2] - P[:, 1]], 1); E_ = np.arange((n - 1) * (K + 1), n * (K + 1))
        s.add('cap', np.concatenate([t, t[:, ::-1] + m, rim(E_, E_ + m)]), np.concatenate([P, P - N * .008]), np.concatenate([w, w]), np.concatenate([uv, uv]), col, np.concatenate([N, -N]))
        e = P.reshape(n, K + 1, 3)[-1]; k = np.where(np.abs(a) < 66)[0]; A = e[k] + [0, .006, 0]; q = np.linspace(-1, 1, len(k)); rows = [A - [0, 0, .01]] + [A + np.stack([0 * q, -.020 * f ** 1.2 - .010 * f * q ** 2, .062 * f * np.sqrt(np.clip(1 - q ** 2, 0, 1)) + .002], 1) for f in (.5, 1)]
        V = np.concatenate(rows); t = grid(3, len(k)); m = len(V); N = normals(V, t); N *= np.sign(N[:, 1].mean()); t = t if normals(V, t)[:, 1].mean() > 0 else t[:, ::-1]; Ei = np.arange(2 * len(k), 3 * len(k)); w = s.one(2 * m, 'DEF-head'); s.add('cap', np.concatenate([t, t[:, ::-1] + m, rim(Ei, Ei + m)]), np.concatenate([V, V - [0, .006, 0]]), w, np.tile(V[:, [0, 2]], (2, 1)), np.array(col) * .9, np.concatenate([N, -N]))

    def ballcap(s, col, brim=None):
        """бейсболка с козырьком"""
        D = np.radians; K, n = 40, 10; a = np.linspace(-180, 180, K + 1); u = np.linspace(0, 1, n)[:, None]; end = np.interp(np.abs(a), [0, 60, 110, 180], [77, 84, 97, 106]); th = u * end
        puff = .016 + .010 * np.sin(np.pi * u) - .004 * smooth(.9, 1, u) - .0010 * (np.abs((a / 60 + .5) % 1 - .5) < .03); P = s.H.pt(D(th.ravel()), D(np.broadcast_to(a, th.shape)).ravel(), np.broadcast_to(puff, th.shape).ravel())
        t = grid(n, K + 1); t = t if ((P[t[:, 0]] - s.H.c) * np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]])).sum() > 0 else t[:, ::-1]
        N = normals(P, t).reshape(n, K + 1, 3); N[:, 0] = N[:, -1] = unit(N[:, 0] + N[:, -1]); N[0] = [0, 1, 0]; N = N.reshape(-1, 3); m = len(P); w = s.one(m, 'DEF-head'); uv = np.stack([P[:, 0], P[:, 2] - P[:, 1]], 1); E_ = np.arange((n - 1) * (K + 1), n * (K + 1))
        s.add('cap', np.concatenate([t, t[:, ::-1] + m, rim(E_, E_ + m)]), np.concatenate([P, P - N * .006]), np.concatenate([w, w]), np.concatenate([uv, uv]), col, np.concatenate([N, -N]))
        e = P.reshape(n, K + 1, 3)[-1]; k = np.where(np.abs(a) < 64)[0]; A = e[k] + [0, .004, 0]; q = np.linspace(-1, 1, len(k)); rows = [A - [0, 0, .008]] + [A + np.stack([0 * q, -.012 * f - .016 * f * q ** 2, .078 * f * np.clip(1 - np.abs(q) ** 2.6, 0, 1) ** .6 + .002], 1) for f in (.33, .66, 1)]
        V = np.concatenate(rows); t = grid(4, len(k)); m = len(V); t = t if normals(V, t)[:, 1].mean() > 0 else t[:, ::-1]; N = normals(V, t); Ei = np.arange(3 * len(k), 4 * len(k)); w = s.one(2 * m, 'DEF-head')
        s.add('cap', np.concatenate([t, t[:, ::-1] + m, rim(Ei, Ei + m)]), np.concatenate([V, V - [0, .004, 0]]), w, np.tile(V[:, [0, 2]], (2, 1)), np.array(brim or col) * .95, np.concatenate([N, -N]))

    def glasses(s, col, w=.0240, h=.0160, r=.0012):
        """прямоугольные очки без стёкол: две рамки, переносица, дужки за уши. w, h: половины размера рамки, r: половина толщины"""
        b = np.unique(np.concatenate([s.F[i] for i in np.where(s.G == 'body')[0]])); v = s.o[b]; v = v[(v[:, 1] > 1.58 + s.dy) & (np.abs(v[:, 0]) < .12)]; y = s.eye[1] - .002
        ex = max(abs(s.o[np.concatenate([s.F[i] for i in np.where(s.G == 'helper-l-eye')[0]]), 0].mean()), w + .0085); f = v[(v[:, 2] > .03) & (np.abs(v[:, 1] - y) < h + .004)]; fr = lambda x, m=.006: f[np.abs(np.abs(f[:, 0]) - x) < m, 2].max()
        sq = np.array([[1, 1], [-1, 1], [-1, -1], [1, -1]]) * r
        def bar(P, O):  # брусок вдоль линии P, O смотрит наружу
            T = unit(np.gradient(P, axis=0)); S_ = unit(O - (O * T).sum(1)[:, None] * T); V, t, _ = tube(P, S_, np.cross(S_, T), np.broadcast_to(sq, (len(P), 4, 2)), caps=True)
            t = t if np.einsum('ij,ij->i', V[t[:, 0]], np.cross(V[t[:, 1]], V[t[:, 2]])).sum() > 0 else t[:, ::-1]; n = np.cross(V[t[:, 1]] - V[t[:, 0]], V[t[:, 2]] - V[t[:, 0]])  # грани плоские
            s.add('misc', np.arange(3 * len(t)).reshape(-1, 3), V[t].reshape(-1, 3), s.one(3 * len(t), 'DEF-head'), col=col, N=np.repeat(unit(n), 3, 0))
        zi = fr(ex - w * .8) + .003; zo = max(fr(ex + w * .8) + .004, zi - .008); zm = fr(ex) + .004; zi = max(zi, zm); k = (zo - zi) / (2 * w); Z = lambda x: zi + k * (x - ex + w)  # рамка чуть загнута к вискам
        a = np.radians(np.arange(0, 360, 30) + 15); q = .0045; c = np.stack([np.sign(np.cos(a)) * (w - q) + q * np.cos(a), np.sign(np.sin(a)) * (h - q) + q * np.sin(a)], 1); c = np.concatenate([c, c[:2]])
        for sg in (-1, 1):
            x = ex + c[:, 0]; bar(np.stack([sg * x, y + c[:, 1], Z(x)], 1), np.stack([sg * c[:, 0], c[:, 1], 0 * x], 1))
            x = ex + w; yt = y + h * .55; z = np.array([Z(x), Z(x) - .004, .080, .045, .025, .005, -.012, -.024, -.034]); near_ = lambda q: v[(np.abs(v[:, 2] - q) < .010) & (np.abs(v[:, 1] - yt) < .012), 0]
            X = np.array([x + .001, x + .004] + [np.abs(near_(k)).max() + .004 if k > .035 else np.abs(near_(k)).min() + .005 for k in z[2:]])  # сзади берём голову без уха
            bar(np.stack([sg * X, yt + np.array([0, 0, 0, 0, 0, 0, 0, -.006, -.020]), z], 1), np.broadcast_to([sg * 1., 0, 0], (9, 3)))
        x = np.linspace(-1, 1, 7); g = ex - w; top = f[(np.abs(f[:, 0]) < .004) & (np.abs(f[:, 1] - y - .004) < .005), 2].max() + .0025; z0 = Z(ex - w); bar(np.stack([x * g, y + .004 + .003 * (1 - x ** 2), z0 + max(top - z0, .001) * (1 - x ** 2)], 1), np.broadcast_to([0, 0, 1.], (7, 3)))

    def long_hair(s, back, front, h=.012, fringe=None):
        """длинные волосы или каре: над кожей головы, по бокам и сзади свисают. back, front: до какой высоты"""
        D = np.radians; K, n, m = 56, 12, 11; a = np.linspace(-180, 180, K + 1); aa = np.abs(a); end = np.interp(aa, [0, 22, 40, 54, 66, 80, 180], [67, 68, 73, 80, 88, 92, 92]); end = np.maximum(end, np.interp(aa, [0, 30, 46, 54], [fringe, fringe, fringe - 2, 0])) if fringe else end
        u = np.linspace(0, 1, n)[:, None]; th = u * end; q = (aa / 360 + .5) * 0; puff = h * (1 - .45 * smooth(.75, 1, u) * smooth(66, 50, aa)) + .0016 * np.sin(D(a) * 23) * smooth(.1, .6, u) + .004 * smooth(.02, .2, aa / 180) * smooth(.1, .4, u)
        P = s.H.pt(D(th.ravel()), D(np.broadcast_to(a, th.shape)).ravel(), puff.ravel()).reshape(n, K + 1, 3); fall = smooth(60, 74, aa); low = np.interp(aa, [70, 100, 130, 180], [front, front, back, back]); E = P[-1]; rows = []
        b = s.tv[np.abs(s.tv[:, 0]) < .17]; dn = np.stack([np.sin(D(a)), np.cos(D(a))], 1)
        for k in range(1, m + 1):
            f = k / m; y = E[:, 1] + (low + s.dy * .0 - E[:, 1]) * f * fall; X = E.copy(); X[:, 1] = y; X[:, [0, 2]] += dn * (.006 * np.sin(np.pi * f) - .010 * f ** 2)[None, None] * fall[:, None]
            for i in np.where(fall > 0)[0]:  # не заходит в шею, плечи и спину
                near_ = b[np.abs(b[:, 1] - y[i]) < .025]
                if len(near_):
                    g = near_[np.abs(near_[:, 0] - X[i, 0]) < .03]
                    if len(g):
                        if aa[i] > 95: X[i, 2] = min(X[i, 2], g[:, 2].min() - .020)
                        elif y[i] < 1.50: X[i, 2] = max(X[i, 2], g[:, 2].max() + .018)
            rows.append(X)
        P = np.concatenate([P, np.array(rows)]); P[n:] = gaussian_filter(P[n:], (1, 1, 0), mode='nearest') * fall[None, :, None] + P[n:] * (1 - fall[None, :, None]); R = n + m; P = P.reshape(-1, 3)
        t = grid(R, K + 1); t = t if ((P[t[:, 0]] - s.H.c) * np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]])).sum() > 0 else t[:, ::-1]; ar = np.linalg.norm(np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]]), axis=1); t = t[ar > 1e-8]
        N = normals(P, t).reshape(R, K + 1, 3); N[:, 0] = N[:, -1] = unit(N[:, 0] + N[:, -1]); N[0] = [0, 1, 0]; N = N.reshape(-1, 3); bad = np.linalg.norm(N, axis=1) < .5; N[bad] = [0, 0, 1]
        y = P[:, 1] - s.dy; c = smooth(1.56, 1.44, y)[:, None]; w = s.one(len(P), 'DEF-head') * (1 - c) + s.one(len(P), 'DEF-spine.003') * c; uv = np.stack([np.tile(a / 180 * 3.77, R), np.repeat(np.linspace(0, 2, R), K + 1)], 1); M_ = len(P)
        col = np.array(s.p['hair']) * (1 + .10 * np.sin(np.tile(a, R) * .7) * np.sin(np.tile(a, R) * .23))[:, None]
        s.add('hair', np.concatenate([t, t[:, ::-1] + M_]), np.concatenate([P, P - N * .004]), np.concatenate([w, w]), np.concatenate([uv, uv]), np.concatenate([col, col]), np.concatenate([N, -N]))

    def bow(s, at, col, k=1.0):
        for sg in (-1, 1): V, t = ball(np.zeros(3), np.ones(3)); V = V * [.022, .016, .009] * np.array([k] * 3) + at + [sg * .020 * k, 0, 0]; s.add('misc', t, V, s.one(len(V), 'DEF-head'), col=col)
        V, t = ball(np.array(at, float), (.008 * k,) * 3); s.add('misc', t, V, s.one(len(V), 'DEF-head'), col=col)

    # ---------- затенение и запись
    def bake(s):
        import trimesh
        from trimesh.ray.ray_pyembree import RayMeshIntersector
        an = Anim(s.rig); MS = an.pose('Idle_Loop', 0); L = [(m, k) for m in s.parts for k in range(len(s.parts[m]))]; Vp = [skin(s.parts[m][k][1], s.parts[m][k][2], MS) for m, k in L]; n = 0; Ts = []
        for (m, k), v in zip(L, Vp): Ts.append(s.parts[m][k][0] + n); n += len(v)
        RI = RayMeshIntersector(trimesh.Trimesh(np.concatenate(Vp), np.concatenate(Ts), process=False)); d = unit(np.random.default_rng(0).normal(size=(40, 3))); s.ao = {}
        Wa = [s.parts[m][k][2] for m, k in L]
        for (m, k), v, w in zip(L, Vp, Wa):
            A = np.tensordot(w, MS, 1)[:, :3, :3]; N = unit(np.einsum('nij,nj->ni', A, s.parts[m][k][5])); acc_ = 0
            for q in d:
                q = unit(q + N); o = v + N * .003; h, i, _ = RI.intersects_location(o, q, multiple_hits=False); r = np.full(len(N), 9.); r[i] = np.linalg.norm(h - o[i], axis=1); acc_ = acc_ + np.clip(r / .16, 0, 1) ** .6
            lo = {'skin': .62, 'hair': .78}.get(m, .55); s.ao[m, k] = lo + (1 - lo) * np.clip(acc_ / len(d) * 1.15, 0, 1)
        s.height = max(v[:, 1].max() for v in Vp)


def grid(n, k):
    i = np.arange(n * k).reshape(n, k); A, B, C, D = i[:-1, :-1].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel(), i[:-1, 1:].ravel(); return np.concatenate([np.stack([A, B, C], 1), np.stack([A, C, D], 1)])
def both(t): return np.concatenate([t, t[:, ::-1] + t.max() + 1])
def rim(a, b): return np.concatenate([np.stack([a[:-1], a[1:], b[1:]], 1), np.stack([a[:-1], b[1:], b[:-1]], 1), np.stack([a[:-1], b[1:], a[1:]], 1), np.stack([a[:-1], b[:-1], b[1:]], 1)])
def ball(c, r, n=7, k=12):
    a, b = np.meshgrid(np.linspace(0, np.pi, n), np.linspace(0, 2 * np.pi, k + 1), indexing='ij'); d = np.stack([np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)], -1).reshape(-1, 3); t = grid(n, k + 1); V = np.array(c) + d * r
    return V, t if ((V[t[:, 0]] - c) * np.cross(V[t[:, 1]] - V[t[:, 0]], V[t[:, 2]] - V[t[:, 0]])).sum() > 0 else t[:, ::-1]


# ---------- общие текстуры тканей, 1 повтор = размер в метрах из таблицы MAT
def prints():
    r = np.random.default_rng(11); n = 512
    def flowers(name, bg, petals, leaf, count, size):
        im = Image.new('RGB', (n, n), bg); d = ImageDraw.Draw(im); pts = []
        while len(pts) < count:
            p = r.uniform(0, n, 2)
            if all(np.abs((p - q + n / 2) % n - n / 2).max() > size * 1.9 for q in pts): pts.append(p)
        for p in pts:
            a0 = r.uniform(0, 6.3); c = petals[r.integers(len(petals))]; z = size * r.uniform(.8, 1.15)
            for ox in (-n, 0, n):
                for oy in (-n, 0, n):
                    x, y = p[0] + ox, p[1] + oy
                    for a in (a0 + .6, a0 + 2.9): e = (x + np.cos(a) * z * 1.5, y + np.sin(a) * z * 1.5); d.ellipse([e[0] - z * .42, e[1] - z * .3, e[0] + z * .42, e[1] + z * .3], fill=leaf)
                    for k in range(5): a = a0 + k * 2 * np.pi / 5; d.ellipse([x + np.cos(a) * z * .62 - z * .5, y + np.sin(a) * z * .62 - z * .5, x + np.cos(a) * z * .62 + z * .5, y + np.sin(a) * z * .62 + z * .5], fill=c)
                    d.ellipse([x - z * .3, y - z * .3, x + z * .3, y + z * .3], fill=(238, 200, 90))
        im.save(OUT + name)
    flowers('print_blue.png', (62, 84, 130), [(226, 226, 232), (196, 120, 138), (150, 178, 214)], (78, 116, 92), 34, 24)
    flowers('print_scarf.png', (232, 226, 212), [(186, 58, 62), (66, 92, 148), (206, 134, 64)], (92, 126, 84), 16, 34)
    u = np.arange(n) / n; band = lambda c, w: (np.abs((u * 4 - c + .5) % 1 - .5) < w).astype(float); k = np.stack([band(.25, .15) + .5 * band(.75, .03)] * 2)  # рубашка в клетку
    a = (k[0][:, None] + k[1][None]) / 2; save(np.array([.80, .79, .74]) * (1 - a[..., None]) + np.array([.24, .33, .45]) * a[..., None], OUT + 'print_check.png')
    g = np.zeros((256, 256))
    for sg, k in ((.7, 1), (2, 1.5)): q = gaussian_filter(r.normal(size=(256, 256)), (40, sg), mode='wrap'); g += q / q.std() * k
    save(np.repeat((.80 + .07 * g / g.std())[..., None], 3, 2), OUT + 'npc_hair.png')


# материал: текстура, нормали, сила, размер плитки в метрах, шероховатость, двусторонний
HN = '../hero/'
MAT = {'skin': ('*_skin.png', None, 1, None, .58), 'eye': (HN + 'hero_eye.png', None, 1, None, .12), 'hair': ('npc_hair.png', HN + 'hero_hair_n.png', .3, None, .75), 'misc': (None, None, 1, None, .75),
       'dress_blue': ('print_blue.png', HN + 'hero_weave_n.png', .25, .34, .9),  'scarf': ('print_scarf.png', None, 1, .30, .85),
       'check': ('print_check.png', HN + 'hero_weave_n.png', .25, .20, .9),
       'knit': (None, HN + 'hero_knit_n.png', .3, .06, .9), 'weave': (None, HN + 'hero_weave_n.png', .4, .05, .9), 'cap': (None, HN + 'hero_weave_n.png', .8, .04, .95)}


def write(s, name):
    """GLB без анимаций: они общие для всех и лежат в npc_anims.res"""
    import json, struct
    r = s.rig; buf = bytearray(); BV = []; AC = []; j = {'asset': {'version': '2.0', 'generator': 'tools/models/npc'}, 'scene': 0, 'scenes': r.j['scenes'], 'nodes': copy.deepcopy(r.j['nodes'])}
    def put(a, ct, ty, target=None, mm=False, norm=False):
        while len(buf) % 4: buf.append(0)
        v = {'buffer': 0, 'byteOffset': len(buf), 'byteLength': a.nbytes}; buf.extend(a.tobytes()); BV.append(v | ({'target': target} if target else {})); A = {'bufferView': len(BV) - 1, 'componentType': ct, 'count': len(a), 'type': ty}
        if mm: A['min'] = a.min(0).tolist(); A['max'] = a.max(0).tolist()
        if norm: A['normalized'] = True
        AC.append(A); return len(AC) - 1
    sk = copy.deepcopy(r.j['skins'][0]); sk['inverseBindMatrices'] = put(r.ibm.transpose(0, 2, 1).astype('<f4'), 5126, 'MAT4'); j['skins'] = [sk]; imgs = []; j['materials'] = []; pr = []; total = 0
    def img(x): x = x.replace('*', name); imgs.append(x) if x not in imgs else None; return {'index': imgs.index(x)}
    for m, L in s.parts.items():
        tx, nt, ns, tile, ro = MAT[m]; n = 0; Ts = []
        for p in L: Ts.append(p[0] + n); n += len(p[1])
        t = np.concatenate(Ts); V, w, uv, col, N = [np.concatenate([p[k] for p in L]) for k in (1, 2, 3, 4, 5)]; col = np.clip(col * np.concatenate([s.ao[m, k] for k in range(len(L))])[:, None], 0, 1); uv = uv / tile if tile else uv; total += len(t)
        mt = {'name': 'npc_' + m, 'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': ro}}
        if m not in ('skin', 'eye', 'misc', 'hair', 'scarf', 'cap'): mt['doubleSided'] = True
        if tx: mt['pbrMetallicRoughness']['baseColorTexture'] = img(tx)
        if nt: mt['normalTexture'] = img(nt) | {'scale': ns}
        j['materials'].append(mt); o = np.argsort(-w, axis=1)[:, :4]; ww = np.take_along_axis(w, o, 1); ww[ww < 1e-3] = 0; ww /= ww.sum(1, keepdims=True); o[ww == 0] = 0; ca = np.concatenate([col, np.ones((len(V), 1))], 1); bad = np.linalg.norm(N, axis=1) < .5; N = N.copy(); N[bad] = [0, 1, 0]
        pr.append({'attributes': {'POSITION': put(V.astype('<f4'), 5126, 'VEC3', 34962, True), 'NORMAL': put(unit(N).astype('<f4'), 5126, 'VEC3', 34962), 'TEXCOORD_0': put(uv.astype('<f4'), 5126, 'VEC2', 34962), 'COLOR_0': put((ca * 65535).round().astype('<u2'), 5123, 'VEC4', 34962, norm=True),
            'JOINTS_0': put(o.astype('u1'), 5121, 'VEC4', 34962), 'WEIGHTS_0': put(ww.astype('<f4'), 5126, 'VEC4', 34962)}, 'indices': put(t.ravel().astype('<u2' if len(V) < 65535 else '<u4'), 5123 if len(V) < 65535 else 5125, 'SCALAR', 34963), 'material': len(pr)})
    j['meshes'] = [{'name': 'Body', 'primitives': pr}]; next(n for n in j['nodes'] if 'mesh' in n)['name'] = 'Body'; j['images'] = [{'uri': x, 'name': os.path.basename(x)[:-4]} for x in imgs]; j['samplers'] = [{'magFilter': 9729, 'minFilter': 9987}]; j['textures'] = [{'source': i, 'sampler': 0} for i in range(len(imgs))]
    while len(buf) % 4: buf.append(0)
    j['bufferViews'] = BV; j['accessors'] = AC; j['buffers'] = [{'byteLength': len(buf)}]; js = json.dumps(j, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
    open(OUT + name + '.glb', 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(buf)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(buf), 0x004E4942) + bytes(buf)); print(name, total, 'треугольников', len(pr), 'материалов, рост', round(s.height, 3))


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    if len(sys.argv) == 1 or not os.path.exists(OUT + 'npc_hair.png'): prints()
    for name in sys.argv[1:] or PEOPLE:
        s = Body(PEOPLE[name]); s.skin(name); PEOPLE[name]['dress'](s); s.bake(); write(s, name)
