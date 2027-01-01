"""Прохожие. Все вымышленные, марок на одежде нет. Здесь меняются телосложение, лица, цвета и одежда."""
import numpy as np
M = 'macrodetails/'
TEE = {'prof': [[-.004, -.004], [.004, -.003], [.005, .006], [.001, .010], [-.004, .007]]}
POLO = {'gap': 1, 'prof': [[-.003, -.006], [.004, -.004], [.018, -.004], [.019, .000], [.003, .030], [-.002, .030], [-.004, .01]]}
STAND = {'gap': 1, 'prof': [[-.004, -.008], [.004, -.008], [.009, .012], [.012, .040], [.008, .043], [.003, .030], [-.002, .010]]}
WHITE = (.80, .80, .79)


# полосы: где >0, там накладка. Координаты в позе покоя: руки в стороны, X вбок, Y вверх
LEG = lambda v: v[:, 2] - np.interp(v[:, 1], [.1, .53, .93], [-.036, 0, .002])
def sleeve(a, b): return lambda v, n: [v[:, 2] + .067 - a, b - v[:, 2] - .067, n[:, 1] + .1, np.abs(v[:, 0]) - .11, v[:, 1] - 1.38]
def side(a, b): return lambda v, n: [LEG(v) - a, b - LEG(v), n[:, 0] * np.sign(v[:, 0]) + .1]
def zipper(w, y): return lambda v, n: [v[:, 1] - y, w - v[:, 0], v[:, 0] + w, n[:, 2]]
def hem(y): return lambda v, n: [y - v[:, 1]]
def cuff(x): return lambda v, n: [np.abs(v[:, 0]) - x]
def chest(a, b): return lambda v, n: [v[:, 1] - a, b - v[:, 1], .215 - np.abs(v[:, 0])]


def jacket(s, col, trims, tee, deep=.085, low=.905):
    """олимпийка с молнией, под ней футболка"""
    s.top('knit', 1.22, .17, tee, loose=.003, sr=.03, collar=TEE)
    dark = tuple(c * .72 for c in col)
    s.top('knit', low, .715, col, sr=.060, loose=.017, neck=(.084, .115), vneck=deep, collar=STAND, trims=[*trims, (hem(low + .035), dark, .003), (cuff(.685), dark, .003), (zipper(.0055, low + .004), (.62, .62, .63), .004)])


def black(s):  # чёрный костюм, одна широкая белая полоса
    c = (.075, .078, .09); s.hair_shell(.008, .001)
    jacket(s, c, [(sleeve(-.016, .016), WHITE, .003)], (.13, .13, .14)); s.trousers('weave', c, cuff=.082, knee=.088, loose=.014, trims=[(side(-.016, .016), WHITE, .003)]); s.shoes(.085, (.72, .72, .71), (.80, .80, .79), (.8, .8, .8), .14)


def olive(s):  # хаки, два тонких тёмных канта и тёмная кокетка
    c = (.37, .36, .29); d = (.13, .13, .12); s.hair_shell(.0015)
    k = [(sleeve(-.020, -.010), d, .003), (sleeve(.008, .018), d, .003)]; jacket(s, c, k, (.70, .69, .66), .06); s.trousers('weave', c, cuff=.084, knee=.090, loose=.014, trims=[(side(-.020, -.010), d, .003), (side(.008, .018), d, .003)]); s.shoes(.085, (.12, .12, .13), (.72, .72, .70), (.15, .15, .15), .14)


def polo(s):  # синее поло и тёмные спортивки
    s.hair_shell(.011, .0015); d = (.10, .11, .15); s.top('knit', .895, .43, (.10, .36, .62), sr=.068, loose=.014, neck=(.082, .110), vneck=.035, collar=POLO, buttons=(1.40, 1.34, (.85, .87, .9)),
        trims=[(chest(1.235, 1.262), WHITE, .003), (chest(1.215, 1.226), (.10, .16, .30), .003), (cuff(.415), (.10, .16, .30), .003)])
    s.trousers('weave', d, cuff=.080, knee=.086, loose=.013, trims=[(side(-.006, .006), (.60, .62, .66), .003)]); s.shoes(.085, (.17, .20, .28), (.80, .80, .79), (.8, .8, .8), .14)


def wine(s):  # бордовая олимпийка со светлой грудью, кепка
    s.hair_shell(.006); s.cap((.20, .20, .22)); c = (.36, .075, .10); jacket(s, c, [(chest(1.27, 1.345), (.72, .70, .66), .003), (sleeve(-.012, .012), (.72, .70, .66), .0035)], (.10, .10, .11), .07)
    s.trousers('weave', (.11, .12, .15), cuff=.082, knee=.088, loose=.014, trims=[(side(-.012, .012), (.36, .075, .10), .003)]); s.shoes(.085, (.70, .70, .69), (.80, .80, .79), (.12, .12, .12), .14)


def sweeper(s):
    s.kerchief(); s.top('dress_blue', 1.03, .40, sr=.058, loose=.012, neck=(.085, .12), vneck=.02, collar=TEE, buttons=(1.36, 1.1, (.9, .9, .88)))
    s.skirt('dress_blue', 1.085, .36, flare=.045); s.belt(1.075, (.20, .27, .43)); s.shoes(.075, (.12, .12, .13), (.07, .07, .07), (.50, .42, .36), .30)


COVER = ([0, 30, 55, 72, 85, 125, 180], [40, 44, 58, 92, 140, 152, 160])
FO = M + 'universal-female-old-averagemuscle-'; MY = M + 'universal-male-young-averagemuscle-'; MM = M + 'universal-male-young-maxmuscle-'; C = M + 'caucasian-male-young'
LAD = dict(narrow=0, legs_skin=(9, 9), smile=.2)
PEOPLE = {
    'black': LAD | dict(dress=black, bald=-.022, skin=(.80, .60, .49), lips=(.70, .45, .40), hair=(.30, .22, .15), brow=(.26, .19, .13), rosy=.35, stubble=.25, arm_skin=.69,
        body={C: 1, MY + 'averageweight': 1, 'head/head-rectangular': .5, 'nose/nose-scale-vert-incr': .3, 'chin/chin-height-incr': .3, 'eyes/#-eye-scale-incr': .25}),
    'olive': LAD | dict(dress=olive, bald=-.020, skin=(.79, .58, .47), lips=(.68, .44, .39), hair=(.42, .33, .25), brow=(.33, .25, .18), brow_a=.7, rosy=.45, stubble=.4, arm_skin=.69, covered=None,
        body={C: 1, MM + 'averageweight': .6, MY + 'averageweight': .4, 'head/head-square': .5, 'nose/nose-hump-incr': .5, 'nose/nose-scale-horiz-incr': .3}),
    'polo': LAD | dict(dress=polo, bald=-.026, skin=(.84, .63, .52), lips=(.74, .47, .42), hair=(.50, .34, .18), brow=(.44, .30, .18), brow_a=.7, rosy=.6, arm_skin=.40, smile=.4,
        body={C: 1, MY + 'averageweight': .6, MY + 'maxweight': .4, 'head/head-round': .6, 'nose/nose-scale-vert-decr': .4, 'eyes/#-eye-scale-incr': .3}),
    'wine': LAD | dict(dress=wine, bald=-.012, skin=(.74, .53, .41), lips=(.64, .41, .36), hair=(.12, .09, .07), brow=(.11, .08, .06), rosy=.3, stubble=.5, arm_skin=.69, covered=([0, 60, 110, 180], [56, 64, 74, 84]),
        body={C: 1, MY + 'minweight': .5, MY + 'averageweight': .5, 'head/head-oval': .5, 'nose/nose-hump-incr': .7, 'chin/chin-width-decr': .3}),
    'sweeper': dict(dress=sweeper, narrow=.036, skin=(.78, .58, .47), lips=(.66, .40, .36), hair=(.62, .60, .58), brow=(.50, .45, .41), brow_a=.5, old=1, rosy=.6, covered=COVER, legs_skin=(.27, .45), arm_skin=.37,
        body={M + 'caucasian-female-old': 1, FO + 'averageweight': .65, FO + 'maxweight': .35, 'nose/nose-scale-horiz-incr': .3}),
}
