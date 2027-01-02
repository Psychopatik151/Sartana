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


SMOCK = (.38, .58, .76)  # голубой халат школьных техничек


def smock(s, low=.42, sleeve=.50, loose=.014):
    """рабочий халат: белый кант на рукавах, накладные карманы, пояс"""
    dark = tuple(c * .78 for c in SMOCK)
    s.top('weave', 1.03, sleeve, SMOCK, sr=.062, loose=loose, neck=(.085, .12), vneck=.05, collar=POLO | {'mat': 'weave'}, buttons=(1.33, 1.1, (.9, .9, .88)),
        trims=[(cuff(sleeve - .018), WHITE, .003), (lambda v, n: [.036 - np.abs(v[:, 0] - .09), .036 - np.abs(v[:, 1] - 1.25), n[:, 2]], dark, .004)])
    s.skirt('weave', 1.085, low, SMOCK, flare=.045, folds=5); s.belt(1.075, dark, off=.032)


def sweeper(s):
    s.kerchief(); smock(s, .38, .44); s.shoes(.075, (.12, .12, .13), (.07, .07, .07), (.50, .42, .36), .30)


def cleaner_zina(s):  # крупная, короткая рыжая стрижка
    s.long_hair(1.535, 1.55, h=.020, fringe=104); smock(s, .45, .40); s.shoes(.055, (.60, .12, .16), (.80, .78, .74), (.55, .44, .36), .30)


def cleaner_luda(s):  # худая, помоложе, тёмные волосы до плеч
    s.long_hair(1.40, 1.47, fringe=102); smock(s, .50, .47, .011); s.shoes(.060, (.80, .80, .79), (.85, .85, .84), (.55, .40, .32), .30)


def uncle(s):  # пузатый, усы с проседью, рубашка в клетку навыпуск
    s.hair_shell(.007, .001); s.beard(0, .0075, chin=False); s.top('check', .88, .43, sr=.072, loose=.016, neck=(.084, .112), vneck=.045, collar=POLO | {'mat': 'check'}, buttons=(1.37, .95, (.85, .85, .82)))
    s.trousers('weave', (.24, .23, .21), cuff=.088, knee=.096, loose=.014); s.shoes(.078, (.16, .12, .10), (.10, .09, .08), (.18, .18, .19), .14)


def vest(s):  # пузатый, майка, спортивные шорты и тапки
    s.hair_shell(.004); s.top('knit', .905, .165, (.78, .78, .76), sr=.01, loose=.010, neck=(.112, .150), collar=TEE); c = (.10, .12, .19)
    s.trousers('weave', c, ankle=.50, knee=.118, cuff=.118, loose=.016); s.shoes(.052, (.12, .17, .30), (.08, .10, .16))


def beard(s):  # короткая борода, тёмная футболка, сумка через плечо
    s.hair_shell(.010, .0015); s.beard(.0065, .0045); s.top('knit', .90, .42, (.17, .18, .21), sr=.066, loose=.013, neck=(.083, .112), collar=TEE, trims=[(chest(1.225, 1.245), (.72, .42, .16), .003), (chest(1.19, 1.215), (.60, .62, .64), .003)])
    s.strap(.024, (.07, .07, .08)); s.pouch((-.235, .99, .05), (.036, .075, .085), (.08, .08, .09)); s.trousers('weave', (.20, .25, .34), cuff=.078, knee=.086, loose=.011); s.shoes(.085, (.75, .75, .74), (.82, .82, .80), (.8, .8, .8), .14)


def beige(s):  # мужчина средних лет в бежевом поло, с животиком
    s.hair_shell(.007, .001); s.top('knit', .895, .43, (.66, .58, .46), sr=.070, loose=.014, neck=(.083, .110), vneck=.035, collar=POLO, buttons=(1.40, 1.34, (.45, .38, .30)), trims=[(cuff(.415), (.50, .43, .33), .003)])
    s.trousers('weave', (.19, .21, .26), cuff=.084, knee=.092, loose=.013); s.shoes(.078, (.22, .15, .11), (.10, .08, .07), (.16, .16, .18), .14)


def tank(s):  # худой пацан: синяя майка, бриджи, белая кепка
    s.hair_shell(.006); s.ballcap((.80, .80, .78)); d = (.10, .11, .14); s.top('knit', .895, .165, (.09, .23, .56), sr=.01, loose=.012, neck=(.108, .145), collar=TEE, trims=[(chest(1.17, 1.19), WHITE, .003), (chest(1.14, 1.15), WHITE, .003)])
    s.trousers('weave', d, ankle=.30, knee=.096, cuff=.092, loose=.016); s.shoes(.055, (.20, .30, .56), (.16, .24, .46))


def chubby(s):  # пухлый пацан: белая майка с полосами, чёрные шорты, кепка
    s.hair_shell(.006); s.ballcap((.77, .76, .70), (.68, .67, .62)); s.top('knit', .895, .175, (.80, .80, .77), sr=.01, loose=.010, neck=(.100, .130), collar=TEE, trims=[(chest(1.15, 1.25), (.80, .60, .20), .003), (chest(1.18, 1.215), (.20, .20, .22), .005), (chest(1.265, 1.28), (.66, .16, .14), .003)])
    s.trousers('weave', (.08, .08, .09), ankle=.55, knee=.118, cuff=.118, loose=.014); s.shoes(.055, (.20, .30, .56), (.16, .24, .46))


def shirt(s):  # парень в белой рубашке и джинсах
    s.hair_shell(.010, .0015); w = (.80, .80, .80); s.top('knit', .925, .66, w, sr=.060, loose=.012, neck=(.083, .112), vneck=.06, collar=POLO, buttons=(1.36, .97, (.60, .60, .62)), trims=[(cuff(.63), (.74, .74, .75), .003)])
    s.trousers('weave', (.15, .20, .30), cuff=.072, knee=.080, loose=.010); s.shoes(.075, (.10, .09, .09), (.07, .07, .07), (.12, .12, .13), .14)


def burgundy(s):  # женщина, длинные тёмные волосы, бордовое платье
    c = (.40, .07, .13); s.long_hair(1.30, 1.47); s.top('knit', 1.05, .34, c, sr=.050, loose=.006, neck=(.095, .125), collar=TEE); s.skirt('knit', 1.07, .50, c, flare=.004, off=.010, folds=2); s.shoes(.045, (.10, .09, .10), (.07, .07, .07))


def blouse(s):  # девушка: голубая блузка, белые брюки
    s.long_hair(1.26, 1.46); s.top('knit', .93, .50, (.58, .69, .82), sr=.064, loose=.014, neck=(.115, .135), collar=TEE); s.trousers('weave', (.80, .80, .80), ankle=.12, cuff=.050, knee=.064, loose=.006); s.shoes(.045, (.72, .60, .50), (.55, .45, .38))


def grey(s):  # полная женщина, каре с чёлкой, серое платье
    c = (.27, .28, .30); s.long_hair(1.530, 1.545, h=.016, fringe=104); s.top('knit', 1.06, .60, c, sr=.054, loose=.010, neck=(.090, .118), collar=TEE); s.skirt('knit', 1.085, .44, c, flare=.015, folds=3); s.shoes(.050, (.08, .08, .09), (.06, .06, .06), (.16, .14, .14), .58)


def turquoise(s):  # мальчик: бирюзовая рубашка, джинсы
    s.hair_shell(.010, .0015); s.top('knit', .90, .40, (.16, .62, .66), sr=.068, loose=.014, neck=(.080, .108), vneck=.04, collar=POLO, buttons=(1.38, .97, (.80, .88, .88))); s.trousers('weave', (.28, .38, .52), cuff=.078, knee=.084, loose=.012); s.shoes(.085, (.30, .28, .27), (.70, .70, .68), (.5, .5, .5), .14)


def red(s):  # девочка: красное платье, белые колготки, бантики
    c = (.72, .05, .08); s.long_hair(1.46, 1.48, fringe=102); s.top('knit', 1.06, .17, c, sr=.01, loose=.008, neck=(.095, .125), collar=TEE); s.skirt('knit', 1.085, .50, c, flare=.13, folds=10); s.shoes(.060, (.08, .08, .09), (.06, .06, .06), (.80, .79, .78), .62)
    for x in (-.075, .075): s.bow((x, 1.765 + s.dy, .02), (.78, .12, .18), 1.1)


def boss(s):  # полный мужчина: светлая рубашка с коротким рукавом, тёмные брюки
    s.hair_shell(.008, .001); s.top('knit', .90, .43, (.72, .76, .80), sr=.072, loose=.015, neck=(.085, .113), vneck=.05, collar=POLO, buttons=(1.36, .97, (.55, .58, .62)), trims=[(cuff(.412), (.64, .68, .73), .003)])
    s.trousers('weave', (.09, .10, .12), cuff=.086, knee=.096, loose=.013); s.shoes(.078, (.07, .06, .06), (.05, .05, .05), (.10, .10, .11), .14)


def suit(s):  # женщина: чёрный костюм, яркая кофта, длинные тёмные волосы
    c = (.075, .075, .085); s.long_hair(1.28, 1.46); s.top('knit', 1.0, .30, (.80, .16, .34), sr=.05, loose=.004, neck=(.088, .115), collar=TEE)
    s.top('weave', .90, .67, c, sr=.056, loose=.014, neck=(.092, .122), vneck=.24, collar=STAND); s.trousers('weave', c, ankle=.07, cuff=.074, knee=.078, loose=.010); s.shoes(.050, (.07, .07, .08), (.05, .05, .05))


def grandpa(s):  # плотный седой мужчина с усами, синяя футболка
    s.hair_shell(.012, .002); s.beard(0, .0085, chin=False); s.top('knit', .90, .43, (.10, .20, .42), sr=.072, loose=.015, neck=(.083, .112), collar=TEE); s.trousers('weave', (.26, .25, .24), cuff=.086, knee=.096, loose=.013); s.shoes(.078, (.13, .11, .10), (.08, .07, .07), (.16, .16, .17), .14)


def oil(s, spots, dark=.42):
    """масляные пятна спереди: (x, y, радиус). Темнят цвет вершин, поэтому края мягкие"""
    for i, (t, V, w, uv, c, N) in enumerate(s.parts['weave']):
        k = sum(np.exp(-((V[:, 0] - x) ** 2 + ((V[:, 1] - y) * .75) ** 2) / r ** 2) for x, y, r in spots) * (N[:, 2] > 0)
        s.parts['weave'][i] = (t, V, w, uv, c * (1 - dark * np.clip(k, 0, 1))[:, None], N)


def mihalych(s):  # автомеханик: синяя роба в масляных пятнах, под ней тельняшка, кепка, седые усы
    c = (.47, .53, .61); d = (.41, .47, .55); s.hair_shell(.007, .001); s.cap((.62, .58, .52)); s.beard(0, .0145, chin=False)
    s.top('knit', 1.16, .17, (.80, .80, .78), loose=.003, sr=.03, neck=(.084, .112), collar=TEE, trims=[(chest(y, y + .013), (.10, .14, .28), .002) for y in np.arange(1.17, 1.47, .029)])
    s.top('weave', .865, .665, c, sr=.070, loose=.019, neck=(.088, .118), vneck=.175, collar=POLO | {'mat': 'weave'}, buttons=(1.25, .93, (.50, .50, .50)),
        trims=[(cuff(.62), d, .003), (hem(.895), d, .003), (lambda v, n: [.050 - np.abs(v[:, 0] - .115), .055 - np.abs(v[:, 1] - 1.235), n[:, 2]], d, .004)])
    s.trousers('weave', c, cuff=.090, knee=.098, loose=.015); s.shoes(.085, (.20, .17, .15), (.12, .11, .11), (.16, .16, .17), .14)
    oil(s, [(-.10, 1.10, .026), (.13, 1.20, .022), (.06, .97, .024), (-.10, .53, .030), (.09, .56, .024)])


def strong(s):  # крепкий мужчина: белая майка, тёмные джинсы, узор вокруг плеча
    s.hair_shell(.008, .001); s.top('knit', .93, .160, (.79, .79, .76), sr=.01, loose=.008, neck=(.108, .150), collar=TEE); s.trousers('weave', (.11, .13, .18), cuff=.082, knee=.092, loose=.012); s.shoes(.085, (.14, .14, .15), (.70, .70, .68), (.15, .15, .16), .14)


GOLD = (.78, .58, .18); RED = (.66, .06, .09)
def vee(a, b): return lambda v, n: [(v[:, 1] - 1.215 - 1.5 * np.abs(v[:, 0])) * -.55 - a, b + (v[:, 1] - 1.215 - 1.5 * np.abs(v[:, 0])) * .55, n[:, 2], .16 - np.abs(v[:, 0]), v[:, 1] - 1.12]  # кант вдоль выреза жилета
def sprig(v, n): x = np.abs(v[:, 0]); return [.011 - np.abs(np.hypot(x - .085, (v[:, 1] - 1.165) * 1.3) - .026), n[:, 2]]  # вышивка на груди


def dancer(s):  # танцор: белая рубаха с широкими рукавами, чёрный жилет с золотом, красный пояс, белые сапоги
    w = (.80, .80, .78); s.hair_shell(.011, .0015); s.top('knit', .965, .66, w, sr=.060, loose=.008, neck=(.080, .108), collar=STAND, bell=.075)
    s.top('weave', 1.07, .178, (.06, .06, .07), sr=.01, loose=.026, neck=(.098, .13), vneck=.235, trims=[(vee(.004, .016), GOLD, .003), (sprig, GOLD, .003), (hem(1.085), GOLD, .003)])
    s.trousers('weave', (.07, .075, .10), ankle=.36, knee=.100, cuff=.095, loose=.014); s.sash(.935, 1.085, RED, .037); s.shoes(.085, w, (.55, .50, .45), w, .44)


def dancer_girl(s):  # танцовщица: белое платье с полосами, чёрный жилет с золотом, белый платок
    w = (.80, .80, .78); s.kerchief('misc'); s.top('knit', 1.04, .62, w, sr=.056, loose=.006, neck=(.085, .112), collar=TEE, bell=.045)
    s.skirt('knit', 1.085, .24, lambda y: GOLD if .505 < y < .545 or .405 < y < .425 else (.08, .50, .58) if .315 < y < .405 else (.55, .20, .28) if .455 < y < .475 else w, flare=.15, folds=12, n=52)
    s.top('weave', 1.085, .20, (.06, .06, .07), sr=.05, loose=.015, neck=(.100, .13), vneck=.235, trims=[(vee(.004, .016), GOLD, .003), (sprig, GOLD, .003), (hem(1.10), GOLD, .003)]); s.shoes(.055, (.80, .78, .74), (.55, .50, .45), w, .40)


def senior_white(s):  # старшеклассник: белая школьная рубашка с закатанными рукавами, чёрные брюки, кеды
    s.hair_shell(.014, .0025); w = (.80, .80, .80); s.top('knit', .90, .47, w, sr=.064, loose=.014, neck=(.083, .112), vneck=.085, collar=POLO, buttons=(1.33, .95, (.62, .62, .64)), trims=[(cuff(.445), (.73, .73, .75), .005)])
    s.trousers('weave', (.085, .09, .11), cuff=.070, knee=.078, loose=.010); s.shoes(.082, (.10, .10, .11), (.80, .80, .78), (.78, .78, .77), .13)


def senior_track(s):  # старшеклассник: тёмно-синяя олимпийка с белым кантом, серые спортивки
    c = (.11, .19, .42); s.hair_shell(.007, .001); jacket(s, c, [(sleeve(-.018, -.006), WHITE, .003), (sleeve(.006, .018), WHITE, .003)], (.74, .74, .73), .10)
    s.trousers('weave', (.36, .37, .39), cuff=.064, knee=.080, loose=.012, trims=[(side(-.006, .006), WHITE, .003)]); s.shoes(.085, (.74, .74, .73), (.80, .80, .79), (.10, .10, .11), .14)


def senior_tee(s):  # старшеклассник: свободная бордовая футболка, джинсы
    s.hair_shell(.011, .002); s.top('knit', .865, .44, (.50, .09, .12), sr=.076, loose=.018, neck=(.083, .112), collar=TEE, trims=[(chest(1.21, 1.235), (.76, .74, .68), .003)])
    s.trousers('weave', (.25, .34, .49), cuff=.074, knee=.084, loose=.012); s.shoes(.085, (.13, .13, .14), (.80, .80, .78), (.78, .78, .77), .14)


def senior_girl(s):  # старшеклассница: белая блузка, чёрные брюки, волосы до лопаток
    s.long_hair(1.30, 1.45); s.top('knit', .92, .46, (.80, .80, .80), sr=.060, loose=.013, neck=(.088, .115), vneck=.03, collar=POLO, buttons=(1.38, .98, (.66, .66, .68))); s.trousers('weave', (.08, .08, .095), ankle=.09, cuff=.056, knee=.068, loose=.008); s.shoes(.060, (.78, .78, .76), (.72, .72, .70))


NAVY = (.055, .065, .10); GREY = (.50, .52, .55)
def uniform(s, belly=0):  # форма патруля: тёмно-синее поло со светлыми полосами, кепка, ремень с подсумками. Надписи лежат в scenes/police
    s.ballcap(NAVY); s.top('knit', .935, .43, NAVY, sr=.068, loose=.013, neck=(.082, .110), vneck=.03, collar=POLO, buttons=(1.40, 1.34, (.16, .17, .20)), trims=[(chest(1.150, 1.170), GREY, .003), (cuff(.415), GREY, .003)])
    s.trousers('weave', (.06, .068, .095), cuff=.084, knee=.092, loose=.014); s.belt(.955, (.045, .045, .05), h=.024, off=.024 + belly)
    for x, z in ((-.19, .02), (.185, .05), (.15, -.09)): s.pouch((x, .945, z), (.026, .050, .034), (.05, .05, .055))
    s.shoes(.11, (.05, .05, .055), (.04, .04, .04), (.06, .06, .07), .2)


def police(s): s.hair_shell(.006); s.beard(0, .0075, chin=False); uniform(s, .004)  # старший: плотный, с усами
def police_young(s): s.hair_shell(.007); uniform(s)  # напарник помоложе
def yablochko(s):  # парень в очках: чёрная кепка и куртка, тёмная футболка, джинсы
    c = (.060, .061, .068); s.hair_shell(.0025); s.ballcap((.070, .071, .078)); s.glasses((.05, .05, .055)); jacket(s, c, [], (.15, .16, .18), .10)
    s.trousers('weave', (.20, .27, .38), cuff=.076, knee=.084, loose=.011); s.shoes(.085, (.16, .16, .18), (.80, .80, .78), (.75, .75, .74), .14)


COVER = ([0, 30, 55, 72, 85, 125, 180], [40, 44, 58, 92, 140, 152, 160])
FO = M + 'universal-female-old-averagemuscle-'; MY = M + 'universal-male-young-averagemuscle-'; MM = M + 'universal-male-young-maxmuscle-'; C = M + 'caucasian-male-young'
MO = M + 'universal-male-old-averagemuscle-'; CO = M + 'caucasian-male-old'; BELLY = 'stomach/stomach-pregnant-incr'; CAP = ([0, 60, 110, 180], [56, 64, 80, 88])
KID = {M + 'caucasian-male-child': .45, M + 'universal-male-child-averagemuscle-averageweight': .45}
CF = M + 'caucasian-female-young'; FY = M + 'universal-female-young-averagemuscle-'; WOMAN = dict(narrow=.030, legs_skin=(.03, .62), smile=.45, rosy=.6, brow_a=.75, bald=-.01)
GIRL = {M + 'caucasian-female-child': .6, M + 'universal-female-child-averagemuscle-averageweight': .6}
MAN = dict(narrow=-.004, legs_skin=(9, 9), smile=.3, rosy=.5)  # смуглые, нос с горбинкой, тёмные глаза и брови
BARE = dict(arm_skin=.10, legs_skin=(.035, .62))
LAD = dict(narrow=0, legs_skin=(9, 9), smile=.2)
TEEN = {C: .85, M + 'caucasian-male-child': .15, M + 'universal-male-child-averagemuscle-averageweight': .15}
SENIOR = LAD | dict(narrow=.008, smile=.25, bald=-.024, rosy=.55)  # плечи у всех одинаковые: под них подогнана рука с сигаретой, см. SMOKER в build_anims.py
PEOPLE = {
    'senior_white': SENIOR | dict(dress=senior_white, skin=(.80, .59, .48), lips=(.70, .45, .40), hair=(.15, .10, .07), brow=(.14, .10, .07), arm_skin=.43,
        body={**TEEN, MY + 'minweight': .45, MY + 'averageweight': .4, 'head/head-oval': .6, 'nose/nose-hump-incr': .4, 'eyes/#-eye-scale-incr': .2}),
    'senior_track': SENIOR | dict(dress=senior_track, skin=(.77, .56, .44), lips=(.66, .43, .38), hair=(.08, .06, .05), brow=(.08, .06, .05), arm_skin=.69,
        body={**TEEN, MY + 'averageweight': .85, 'head/head-square': .4, 'nose/nose-hump-incr': .6, 'nose/nose-scale-horiz-incr': .2, 'chin/chin-width-decr': .2}),
    'senior_tee': SENIOR | dict(dress=senior_tee, skin=(.83, .63, .52), lips=(.73, .47, .42), hair=(.46, .33, .20), brow=(.38, .27, .17), brow_a=.7, rosy=.8, arm_skin=.40,
        body={**TEEN, MY + 'averageweight': .5, MY + 'maxweight': .35, 'head/head-round': .5, 'nose/nose-scale-vert-decr': .4, 'eyes/#-eye-scale-incr': .3}),
    'senior_girl': WOMAN | dict(dress=senior_girl, skin=(.82, .61, .50), lips=(.74, .44, .41), hair=(.22, .14, .09), brow=(.19, .13, .09), arm_skin=.42, legs_skin=(.03, .17), smile=.35,
        body={CF: .9, M + 'caucasian-female-child': .1, M + 'universal-female-child-averagemuscle-averageweight': .1, FY + 'minweight': .4, FY + 'averageweight': .5, 'eyes/#-eye-scale-incr': .3, 'head/head-oval': .4}),
    'black': LAD | dict(dress=black, bald=-.022, skin=(.80, .60, .49), lips=(.70, .45, .40), hair=(.30, .22, .15), brow=(.26, .19, .13), rosy=.35, stubble=.25, arm_skin=.69,
        body={C: 1, MY + 'averageweight': 1, 'head/head-rectangular': .5, 'nose/nose-scale-vert-incr': .3, 'chin/chin-height-incr': .3, 'eyes/#-eye-scale-incr': .25}),
    'olive': LAD | dict(dress=olive, bald=-.020, skin=(.79, .58, .47), lips=(.68, .44, .39), hair=(.42, .33, .25), brow=(.33, .25, .18), brow_a=.7, rosy=.45, stubble=.4, arm_skin=.69, covered=None,
        body={C: 1, MM + 'averageweight': .6, MY + 'averageweight': .4, 'head/head-square': .5, 'nose/nose-hump-incr': .5, 'nose/nose-scale-horiz-incr': .3}),
    'polo': LAD | dict(dress=polo, bald=-.026, skin=(.84, .63, .52), lips=(.74, .47, .42), hair=(.50, .34, .18), brow=(.44, .30, .18), brow_a=.7, rosy=.6, arm_skin=.40, smile=.4,
        body={C: 1, MY + 'averageweight': .6, MY + 'maxweight': .4, 'head/head-round': .6, 'nose/nose-scale-vert-decr': .4, 'eyes/#-eye-scale-incr': .3}),
    'wine': LAD | dict(dress=wine, bald=-.012, skin=(.74, .53, .41), lips=(.64, .41, .36), hair=(.12, .09, .07), brow=(.11, .08, .06), rosy=.3, stubble=.5, arm_skin=.69, covered=([0, 60, 110, 180], [56, 64, 74, 84]),
        body={C: 1, MY + 'minweight': .5, MY + 'averageweight': .5, 'head/head-oval': .5, 'nose/nose-hump-incr': .7, 'chin/chin-width-decr': .3}),
    'uncle': MAN | dict(dress=uncle, bald=-.006, skin=(.70, .48, .36), lips=(.58, .36, .31), hair=(.40, .39, .38), brow=(.20, .17, .15), old=.8, stubble=.35, arm_skin=.39,
        body={CO: .8, C: .2, MO + 'maxweight': .9, MY + 'maxweight': .1, BELLY: 1.0, 'nose/nose-hump-incr': .9, 'nose/nose-scale-vert-incr': .5, 'nose/nose-scale-horiz-incr': .4, 'head/head-square': .4, 'neck/neck-double-incr': 1, 'head/head-fat-incr': 0.8, 'cheek/#-cheek-volume-incr': 0.6}),
    'vest': MAN | BARE | dict(dress=vest, bald=.006, skin=(.68, .46, .34), lips=(.56, .35, .30), hair=(.11, .09, .08), brow=(.09, .07, .06), old=.4, stubble=.8,
        body={CO: .4, C: .6, MO + 'maxweight': .5, MY + 'maxweight': .6, BELLY: 1.2, 'nose/nose-hump-incr': 1, 'nose/nose-scale-horiz-incr': .5, 'head/head-round': .7, 'neck/neck-double-incr': 1, 'head/head-fat-incr': 1, 'cheek/#-cheek-volume-incr': 0.8}),
    'beard': MAN | dict(dress=beard, bald=-.016, skin=(.76, .55, .43), lips=(.64, .41, .36), hair=(.17, .11, .07), beard_col=(.22, .13, .08), brow=(.15, .10, .07), stubble=.5, arm_skin=.38,
        body={C: 1, MM + 'averageweight': .5, MY + 'averageweight': .5, 'nose/nose-hump-incr': .6, 'nose/nose-scale-vert-incr': .3, 'head/head-rectangular': .4}),
    'beige': MAN | dict(dress=beige, bald=-.014, skin=(.76, .55, .44), lips=(.62, .40, .35), hair=(.16, .13, .11), brow=(.14, .11, .09), old=.4, rosy=.6, stubble=.35, arm_skin=.40,
        body={CO: .4, C: .6, MO + 'averageweight': .4, MY + 'maxweight': .6, BELLY: .45, 'head/head-fat-incr': 0.4, 'cheek/#-cheek-volume-incr': 0.3, 'nose/nose-hump-incr': .4, 'head/head-oval': .5}),
    'tank': LAD | BARE | dict(dress=tank, bald=-.02, skin=(.78, .57, .45), lips=(.70, .45, .40), hair=(.16, .11, .08), brow=(.14, .10, .08), brow_a=.6, rosy=.5, covered=CAP, smile=.5, narrow=.016,
        body={**KID, C: .55, MY + 'minweight': .45, MY + 'averageweight': .1, 'head/head-oval': .4, 'eyes/#-eye-scale-incr': .4}),
    'chubby': LAD | BARE | dict(dress=chubby, bald=-.02, skin=(.80, .58, .47), lips=(.72, .46, .41), hair=(.14, .10, .08), brow=(.13, .10, .08), brow_a=.6, rosy=.9, covered=CAP, narrow=.010,
        body={**KID, C: .55, MY + 'maxweight': .55, BELLY: .6, 'head/head-fat-incr': 0.8, 'cheek/#-cheek-volume-incr': 0.8, 'head/head-round': .9, 'eyes/#-eye-scale-incr': .4, 'nose/nose-scale-vert-decr': .6}),
    'shirt': MAN | dict(dress=shirt, bald=-.020, skin=(.75, .54, .42), lips=(.64, .41, .36), hair=(.10, .08, .07), brow=(.09, .07, .06), stubble=.5, arm_skin=.62,
        body={C: 1, MM + 'averageweight': .6, MY + 'averageweight': .4, 'nose/nose-hump-incr': .7, 'head/head-oval': .5, 'chin/chin-height-incr': .3}),
    'burgundy': WOMAN | dict(dress=burgundy, skin=(.79, .58, .47), lips=(.68, .30, .30), hair=(.08, .06, .06), brow=(.10, .07, .06), arm_skin=.31,
        body={CF: 1, FY + 'averageweight': .7, FY + 'maxweight': .3, 'nose/nose-hump-incr': .3, 'head/head-oval': .5}),
    'blouse': WOMAN | dict(dress=blouse, skin=(.81, .60, .49), lips=(.74, .42, .40), hair=(.30, .19, .12), brow=(.22, .15, .10), arm_skin=.46, legs_skin=(.03, .20),
        body={CF: 1, FY + 'averageweight': .6, FY + 'minweight': .4, 'eyes/#-eye-scale-incr': .3, 'head/head-oval': .5}),
    'grey': WOMAN | dict(dress=grey, skin=(.79, .58, .47), lips=(.66, .32, .32), hair=(.07, .06, .06), brow=(.10, .07, .06), old=.2, arm_skin=.56,
        body={CF: .8, M + 'caucasian-female-old': .2, FY + 'maxweight': .9, FY + 'averageweight': .1, 'head/head-round': .5, 'cheek/#-cheek-volume-incr': .4}),
    'turquoise': LAD | dict(dress=turquoise, bald=-.022, skin=(.80, .59, .48), lips=(.72, .46, .41), hair=(.20, .14, .10), brow=(.18, .13, .09), brow_a=.6, rosy=.6, arm_skin=.37, narrow=.018, smile=.4,
        body={**KID, C: .55, MY + 'minweight': .3, MY + 'averageweight': .25, 'eyes/#-eye-scale-incr': .4}),
    'red': WOMAN | BARE | dict(dress=red, skin=(.83, .62, .51), lips=(.76, .46, .43), hair=(.24, .15, .10), brow=(.24, .16, .11), brow_a=.55, rosy=.8, narrow=.030, smile=.4,
        body={**GIRL, CF: .4, FY + 'minweight': .2, FY + 'averageweight': .2, 'eyes/#-eye-scale-incr': .7, 'head/head-round': .5}),
    'boss': MAN | dict(dress=boss, bald=-.008, skin=(.76, .54, .43), lips=(.62, .39, .34), hair=(.15, .13, .12), brow=(.13, .10, .09), old=.5, rosy=.7, stubble=.25, arm_skin=.39,
        body={CO: .5, C: .5, MO + 'maxweight': .6, MY + 'maxweight': .5, BELLY: .8, 'nose/nose-hump-incr': .5, 'nose/nose-scale-horiz-incr': .4, 'head/head-round': .5, 'neck/neck-double-incr': .9, 'head/head-fat-incr': .9, 'cheek/#-cheek-volume-incr': .6}),
    'suit': WOMAN | dict(dress=suit, skin=(.80, .59, .48), lips=(.72, .26, .30), hair=(.10, .07, .06), brow=(.11, .08, .07), old=.15, arm_skin=.63, legs_skin=(.03, .15),
        body={CF: .9, M + 'caucasian-female-old': .1, FY + 'averageweight': .6, FY + 'maxweight': .4, 'nose/nose-hump-incr': .4, 'head/head-oval': .3}),
    'grandpa': MAN | dict(dress=grandpa, bald=-.018, skin=(.77, .55, .45), lips=(.62, .40, .35), hair=(.55, .55, .55), brow=(.34, .33, .32), old=.8, rosy=.7, stubble=.1, arm_skin=.39,
        body={CO: .7, C: .3, MO + 'maxweight': .8, MY + 'maxweight': .3, BELLY: .7, 'nose/nose-scale-horiz-incr': .5, 'head/head-square': .5, 'neck/neck-double-incr': 1, 'head/head-fat-incr': .7, 'cheek/#-cheek-volume-incr': .5}),
    'mihalych': MAN | dict(dress=mihalych, bald=-.010, skin=(.82, .56, .42), lips=(.60, .38, .33), hair=(.80, .79, .77), brow=(.48, .47, .45), old=.9, rosy=.85, stubble=.3, smile=.55, arm_skin=.64, covered=([0, 60, 110, 180], [56, 64, 74, 84]),
        body={CO: .75, C: .25, MO + 'maxweight': .8, MY + 'maxweight': .25, BELLY: .8, 'nose/nose-scale-horiz-incr': .7, 'nose/nose-scale-vert-incr': .3, 'head/head-round': .6, 'neck/neck-double-incr': .8, 'head/head-fat-incr': .6, 'cheek/#-cheek-volume-incr': .7}),
    'strong': MAN | BARE | dict(dress=strong, tattoo=True, arm_low=1.2, legs_skin=(9, 9), bald=-.014, skin=(.79, .57, .46), lips=(.64, .42, .37), hair=(.24, .17, .12), brow=(.22, .16, .11), stubble=.4, smile=.1,
        body={CO: .2, C: .8, MM + 'maxweight': .9, MM + 'averageweight': .2, BELLY: .25, 'head/head-square': .6, 'nose/nose-scale-horiz-incr': .3, 'neck/neck-scale-horiz-incr': .5}),
    'dancer': MAN | dict(dress=dancer, bald=-.022, skin=(.70, .49, .37), lips=(.60, .38, .33), hair=(.08, .06, .05), brow=(.08, .06, .05), arm_skin=.60,
        body={C: 1, MM + 'averageweight': .4, MY + 'averageweight': .6, 'nose/nose-hump-incr': .6, 'head/head-oval': .6}),
    'dancer_girl': WOMAN | dict(dress=dancer_girl, skin=(.78, .57, .45), lips=(.72, .32, .32), hair=(.12, .08, .06), brow=(.10, .07, .06), arm_skin=.57, covered=COVER, legs_skin=(.03, .45),
        body={CF: 1, FY + 'averageweight': .6, FY + 'minweight': .4, 'eyes/#-eye-scale-incr': .4, 'head/head-oval': .5}),
    'sweeper': dict(dress=sweeper, narrow=.036, skin=(.78, .58, .47), lips=(.66, .40, .36), hair=(.62, .60, .58), brow=(.50, .45, .41), brow_a=.5, old=1, rosy=.6, covered=COVER, legs_skin=(.27, .45), arm_skin=.37,
        body={M + 'caucasian-female-old': 1, FO + 'averageweight': .65, FO + 'maxweight': .35, 'nose/nose-scale-horiz-incr': .3}),
    'cleaner_zina': WOMAN | dict(dress=cleaner_zina, skin=(.80, .57, .47), lips=(.74, .22, .24), hair=(.40, .15, .07), brow=(.20, .10, .06), old=.45, rosy=.9, arm_skin=.37, legs_skin=(.27, .52),
        body={CF: .6, M + 'caucasian-female-old': .4, FY + 'maxweight': 1, 'head/head-round': .6, 'neck/neck-double-incr': .7, 'head/head-fat-incr': .7, 'cheek/#-cheek-volume-incr': .7, 'nose/nose-scale-horiz-incr': .3}),
    'cleaner_luda': WOMAN | dict(dress=cleaner_luda, skin=(.79, .59, .48), lips=(.68, .38, .36), hair=(.13, .09, .07), brow=(.11, .08, .07), old=.15, arm_skin=.44, legs_skin=(.27, .57),
        body={CF: 1, FY + 'averageweight': .4, FY + 'minweight': .6, 'nose/nose-hump-incr': .5, 'head/head-oval': .6}),
    'police': MAN | dict(dress=police, bald=-.012, covered=CAP, skin=(.77, .55, .44), lips=(.62, .40, .35), hair=(.20, .17, .15), brow=(.17, .14, .12), old=.45, rosy=.7, stubble=.2, arm_skin=.39, smile=.15,
        body={CO: .45, C: .55, MO + 'maxweight': .6, MY + 'maxweight': .4, BELLY: .5, 'head/head-square': .5, 'nose/nose-scale-horiz-incr': .4, 'neck/neck-double-incr': .6, 'head/head-fat-incr': .5, 'cheek/#-cheek-volume-incr': .4}),
    'police_young': MAN | dict(dress=police_young, bald=-.018, covered=CAP, skin=(.80, .60, .49), lips=(.68, .44, .39), hair=(.34, .25, .17), brow=(.28, .20, .14), rosy=.5, stubble=.3, arm_skin=.39, smile=.1,
        body={C: 1, MM + 'averageweight': .5, MY + 'averageweight': .5, 'head/head-oval': .5, 'nose/nose-scale-vert-incr': .3, 'chin/chin-height-incr': .3, 'eyes/#-eye-scale-incr': .2}),
}
