"""Описание поз собственной анимированной фигуры. Единицы: сантиметры, пол y=0."""
from math import cos, sin, radians as R
F = {}
def d(a): return (cos(R(a)), sin(R(a)))
def rot(x, y, a): return (x*cos(R(a))-y*sin(R(a)), x*sin(R(a))+y*cos(R(a)))
def tip(x, a):
    """Лодыжка при подъёме на носок: носок остаётся на полу в точке x+11."""
    dx, dy = rot(-11, 7, -a); return [x+11+dx, dy]
def heelrock(x, a):
    """Лодыжка при подъёме носка: пятка остаётся на полу."""
    dx, dy = rot(4, 7, a); return [x-4+dx, dy]
def from_sh(sx, sy, t):
    """Таз по положению плеча и углу корпуса (длина от плеча 44)."""
    a = d(t); return [sx-44*a[0], sy-44*a[1]]

def explicit(p, k, v):
    """Те же вычисления колена и локтя, что в движке, чтобы смешивать способы записи."""
    g = lambda n, dv=0: (p.get(n) or [dv])[0]
    u = d(g('t', 90)); n = (u[1], -u[0]); q = p['p']; neck = (q[0]+48*u[0], q[1]+48*u[1]); fr = v != 's'; sg = -1 if k[0] == 'r' else 1
    if k[1] == 'a':
        w = sg*g('sw', 17) if fr else g('ss'); b = 3 if fr else 4
        o = (neck[0]+n[0]*w-u[0]*b, neck[1]+n[1]*w-u[1]*b); a, c = 29, 25; bend = sg if fr else -1
    else:
        w = sg*g('hw', 8) if fr else 0; o = (q[0]+n[0]*w, q[1]+n[1]*w); a, c = 43, 41; bend = sg if fr else 1
    t = p[k]
    if len(t) == 3: bend = t[2]
    dx, dy = t[0]-o[0], t[1]-o[1]; L = max((dx*dx+dy*dy)**.5, .001); e = (dx/L, dy/L); l = min(max(L, abs(a-c)+.5), a+c-.05)
    x = (a*a-c*c+l*l)/(2*l); h = max(0, a*a-x*x)**.5*min(1, (a+c-l)/(.03*(a+c)))
    return [o[0]+e[0]*l, o[1]+e[1]*l, o[0]+e[0]*x-e[1]*h*bend, o[1]+e[1]*x+e[0]*h*bend]

def fig(id, v, hl, *frames, props=(), cam=None):
    """frames: (переход мс, пауза мс, поза). Позы наследуют предыдущую."""
    cur, out = {}, []
    for m, h, p in frames:
        cur = {**cur, **{k: (list(x) if isinstance(x, (list, tuple)) else [x]) for k, x in p.items()}}
        out.append([m, h, dict(cur)])
    keys = set().union(*[f[2].keys() for f in out])
    first = {}
    for f in out:
        for k in f[2]: first.setdefault(k, f[2][k])
    base = {'hs': 0, 'h': 0, 'c': 0, 'rf': 0, 'lf': 0, 'ss': 0, 'arch': 0, 'toe': 0, 'curl': 0, 'heel': 0, 'w': 0, 'spread': 0, 'pinch': 0, 'roll': 0}
    for f in out:
        for k in keys:
            if k not in f[2]: f[2][k] = [base[k]] if k in base else first[k]
    for k in ('ra', 'la', 'rl', 'll'):
        if len({len(f[2][k]) for f in out if k in f[2]}) > 1:
            for f in out:
                if len(f[2][k]) < 4: f[2][k] = explicit(f[2], k, v)
    for k in keys:
        n = {len(f[2][k]) for f in out}
        assert len(n) == 1, (id, k, n)
    F[id] = dict(v=v, hl=list(hl), props=list(props),
                 k=[dict(m=m, h=h, v={k: [round(float(n), 1) for n in x] for k, x in p.items()}) for m, h, p in out])
    if cam: F[id]['cam'] = cam

P = lambda k, **kw: dict(k=k, **kw)
arr = lambda a, b: P('arr', a=a, b=b, z=1)
chair = lambda x=0, **kw: P('chair', x=x, **kw)
mat = lambda x, w: P('mat', x=x, w=w)

# --- базовые позы, вид сбоку ---
STAND = dict(p=[0, 90], t=90, ra=[3, 86], la=[1, 86], rl=[1, 7], ll=[-1, 7])
SIT = dict(p=[0, 54], t=90, ra=[27, 60], la=[25, 60], rl=[44, 7], ll=[42, 7])
SUP = dict(p=[0, 10], t=180, ra=[9, 5], la=[9, 5], rl=[40, 7], ll=[40, 7])
SUPL = dict(p=[0, 10], t=180, ra=[9, 5], la=[9, 5], rl=[83, 8], ll=[83, 8], rf=82, lf=82)
PRONE = dict(p=[0, 10], t=1, ra=[-9, 7], la=[-9, 7], rl=[-83, 8], ll=[-83, 8], rf=180, lf=180)
QUAD = dict(p=[0, 49], t=7, ra=[45, 6], la=[43, 6], rl=[-41, 6, 0, 6], ll=[-41, 6, 0, 6], rf=180, lf=180)
def plank(sy, a=14, x=0, arm='s'):
    s = (x, sy); pv = from_sh(*s, a); ak = [pv[0]-83*cos(R(a)), pv[1]-83*sin(R(a))]
    return dict(p=pv, t=a, rl=ak, ll=ak, rf=-62, lf=-62)
def bridge(a, sx=-44, ank=26):
    pv = from_sh(sx, 9, 180+a)
    return dict(p=pv, t=180+a, h=min(a, 30)*.9)
# --- вид спереди ---
FST = dict(p=[0, 90], t=90, ra=[-24, 84], la=[24, 84], rl=[-9, 7], ll=[9, 7])
FSIT = dict(p=[0, 54], t=90, ra=[-14, 56, -23, 74], la=[14, 56, 23, 74], rl=[-12, 7, -13, 45], ll=[12, 7, 13, 45])
FC = [P('chair', x=0, front=1)]
SIDE = dict(p=[0, 20], t=176, ra=[-72, 12, -66, 6], la=[-22, 14, -30, 34], rl=[80, 8], ll=[80, 24], rf=0, lf=0, hw=8, sw=14)

# ===== шея =====
fig('chin_tuck', 's', ['neckf'], (0, 500, dict(SIT, hs=4)), (900, 2500, dict(hs=-3.5, h=3)), props=[chair(), arr([26, 126], [15, 126])], cam=[-34, 66, 40, 140])
fig('nod_lift', 's', ['neckf'], (0, 700, dict(SUP, h=-2)), (900, 500, dict(h=10)), (900, 2500, dict(h=22)), props=[mat(-80, 135)], cam=[-86, -8, 6, 52])
fig('neck_ext_iso', 's', ['neckb'], (0, 700, dict(SIT, ra=[-9, 121, 17, 118], la=[-9, 121, 17, 118])), (700, 2500, dict(hs=-1.5)), props=[chair(), arr([-15, 121], [-24, 121])], cam=[-40, 66, 40, 140])
fig('neck_side_iso', 'f', ['necks:r'], (0, 700, dict(FSIT, ra=[-10, 124, -32, 108])), (700, 2500, dict(h=3)), props=FC + [arr([-13, 134], [-25, 134])], cam=[-52, 62, 52, 146])
fig('neck_lift_prone', 's', ['neckb'], (0, 600, dict(PRONE, ra=[48, 5, 36, 6], la=[48, 5, 36, 6], h=8)), (900, 2500, dict(h=-4)), props=[mat(-90, 180)], cam=[-20, -8, 88, 60])
fig('neck_stretch', 'f', ['uptrap:l'], (0, 500, dict(FSIT, ra=[8, 134, -26, 124], h=0)), (1200, 3000, dict(h=28, ra=[-2, 136, -30, 126])), (1200, 0, dict(h=0, ra=[8, 134, -26, 124])), props=FC, cam=[-52, 62, 52, 150])
# ===== лопатки, плечо =====
fig('scap_retract', 's', ['midback'], (0, 500, dict(SIT, ss=4, c=3, ra=[24, 62])), (900, 2200, dict(ss=-4, c=-2, ra=[14, 68], la=[12, 68])), props=[chair()], cam=[-40, 40, 50, 142])
fig('wall_slide', 'f', ['lowtrap', 'serr'], (0, 400, dict(FST, ra=[-34, 156, -38, 131], la=[34, 156, 38, 131])), (1500, 700, dict(ra=[-22, 184, -30, 158], la=[22, 184, 30, 158])), props=[])
fig('prone_y', 's', ['lowtrap'], (0, 400, dict(PRONE, ra=[96, 5, 68, 7], la=[96, 5, 68, 7], h=4)), (900, 1800, dict(ra=[95, 24, 69, 15], la=[95, 24, 69, 15])), props=[mat(-90, 200), arr([104, 6], [104, 22])], cam=[-60, -10, 112, 60])
fig('prone_t', 'top', ['midback'], (0, 300, dict(p=[0, 86], t=90, ra=[-66, 120, -44, 123], la=[66, 120, 44, 123], rl=[-9, 2], ll=[9, 2])), (800, 1800, dict(ra=[-70, 128, -45, 128], la=[70, 128, 45, 128], sw=15)), props=[P('mattop')])
fig('prone_w', 'top', ['midback', 'lowtrap'], (0, 300, dict(p=[0, 86], t=90, ra=[-42, 146, -38, 121], la=[42, 146, 38, 121], rl=[-9, 2], ll=[9, 2])), (800, 1800, dict(ra=[-38, 143, -36, 117], la=[38, 143, 36, 117], sw=14.5)), props=[P('mattop')])
fig('prone_ext', 's', ['midback', 'tri'], (0, 300, dict(PRONE)), (900, 1800, dict(ra=[-7, 29], la=[-7, 29])), props=[mat(-90, 170), arr([-14, 14], [-14, 32])], cam=[-60, -10, 80, 60])
fig('liftoff', 'top', ['cuff:r'], (0, 400, dict(p=[0, 86], t=90, ra=[-3, 98, -36, 104], la=[30, 82], rl=[-9, 7], ll=[9, 7])), (900, 1800, dict(ra=[-7, 94, -39, 102])), props=[])
fig('wall_plus', 's', ['serr'], (0, 400, dict(p=[-46, 86], t=74, ra=[17, 128], la=[17, 126], rl=[-66, 7], ll=[-68, 7], ss=-3, c=-2)), (1000, 1800, dict(p=[-48, 86], ss=4, c=3)), props=[P('wall', x=26)])
fig('wall_push', 's', ['chest', 'tri'], (0, 400, dict(p=[-46, 86], t=74, ra=[17, 126], la=[17, 124], rl=[-66, 7], ll=[-68, 7])), (1400, 500, dict(p=[-27, 83], t=68, rf=-14, lf=-14)), props=[P('wall', x=26)])
fig('er_band', 'f', ['cuff'], (0, 400, dict(FST, ra=[-15, 110, -23, 110], la=[15, 110, 23, 110])), (1100, 1200, dict(ra=[-46, 110, -24, 110], la=[46, 110, 24, 110])), props=[P('band', a='rh', b='lh', z=1)], cam=[-62, 74, 62, 176])
fig('er_wall_iso', 'f', ['cuff:r'], (0, 500, dict(FST, ra=[-34, 111, -24, 110])), (600, 2500, dict(ra=[-38, 111, -24, 110])), props=[P('wall', x=-44), arr([-30, 122], [-42, 122])], cam=[-62, 74, 50, 176])
fig('belly_press', 'f', ['cuff:r', 'chest:r'], (0, 500, dict(FST, ra=[-2, 108, -36, 112])), (600, 2500, dict(ra=[0, 107, -39, 113])), props=[], cam=[-58, 74, 58, 176])
fig('scaption', 'f', ['cuff', 'delt'], (0, 400, dict(FST, ra=[-26, 85], la=[26, 85])), (1500, 1500, dict(ra=[-54, 134, -36, 134], la=[54, 134, 36, 134])), props=[])
fig('front_hold', 's', ['delt'], (0, 400, dict(STAND)), (1300, 1800, dict(ra=[53, 134], la=[52, 134])))
fig('rear_delt_wall', 's', ['delt', 'midback'], (0, 500, dict(STAND, p=[0, 90], ra=[-3, 110, -9, 109], la=[-3, 110, -9, 109])), (700, 2500, dict(ra=[-4, 110, -11, 109], la=[-4, 110, -11, 109])), props=[P('wall', x=-16), arr([-1, 122], [-13, 122])], cam=[-44, 66, 48, 176])
fig('lat_press_table', 's', ['lat'], (0, 500, dict(SIT, ra=[36, 74, 12, 74], la=[34, 74, 12, 74])), (600, 2500, dict(ra=[36, 72.5, 12, 73], la=[34, 72.5, 12, 73], c=-1)), props=[chair(), P('table', x=26, w=60, h=70), arr([46, 92], [46, 76])])
fig('biceps_table', 's', ['biceps'], (0, 500, dict(SIT, ra=[32, 62, 6, 72], la=[30, 62, 6, 72])), (600, 2500, dict(ra=[32, 64, 6, 72], la=[30, 64, 6, 72])), props=[chair(), P('table', x=26, w=60, h=74), arr([20, 66], [20, 82])])
fig('triceps_table', 's', ['tri'], (0, 500, dict(SIT, ra=[32, 80, 2, 78], la=[30, 80, 2, 78])), (600, 2500, dict(ra=[32, 78.5, 3, 77], la=[30, 78.5, 3, 77])), props=[chair(), P('table', x=24, w=60, h=74), arr([44, 96], [44, 80])])
fig('palm_press', 'f', ['chest'], (0, 500, dict(FSIT, ra=[-5, 88, -34, 84], la=[5, 88, 34, 84])), (600, 2500, dict(ra=[-3.4, 88, -34, 85], la=[3.4, 88, 34, 85])), props=FC + [arr([-24, 98], [-9, 98]), arr([24, 98], [9, 98])], cam=[-52, 40, 52, 146])
fig('finger_hook', 'f', ['midback', 'delt'], (0, 500, dict(FSIT, ra=[-3, 92, -34, 88], la=[3, 92, 34, 88])), (600, 2500, dict(ra=[-5, 92, -37, 89], la=[5, 92, 37, 89])), props=FC + [arr([-12, 103], [-28, 103]), arr([12, 103], [28, 103])], cam=[-52, 40, 52, 146])
fig('towel_curl_iso', 's', ['biceps'], (0, 500, dict(SIT, ra=[26, 74, 1, 74], la=[24, 88, 2, 76])), (600, 2500, dict(ra=[26, 77, 1, 74], la=[24, 85, 2, 76])), props=[chair(), arr([38, 66], [38, 80])])
# ===== кисть =====
fig('wrist_ext', 'hand', ['fext'], (0, 300, dict(w=-32, curl=.6, palmdown=1)), (1000, 1200, dict(w=36)), props=[P('desk'), P('dbw')])
fig('wrist_flex', 'hand', ['fflex'], (0, 300, dict(w=-34, curl=.6, palmdown=0)), (1000, 1200, dict(w=38)), props=[P('desk'), P('dbw')])
fig('grip', 'hand', ['fflex'], (0, 300, dict(w=6, curl=.45, palmdown=1)), (500, 1500, dict(curl=.85)), props=[P('squeeze')])
fig('finger_spread', 'palm', ['hand'], (0, 400, dict(spread=0)), (800, 1500, dict(spread=1)), props=[P('ringband')])
fig('pinch', 'palm', ['hand'], (0, 400, dict(pinch=0)), (600, 2200, dict(pinch=1)), props=[P('paper')])
fig('pro_sup', 'palm', ['fore'], (0, 500, dict(roll=0)), (1300, 500, dict(roll=88)), (1300, 0, dict(roll=0)), props=[P('hammer')])
# ===== корпус =====
fig('breath', 's', ['deepcore'], (0, 300, dict(SUP, ra=[6, 21, -18, 9], la=[-32, 21, -20, 9], c=0)), (2600, 300, dict(ra=[6, 25, -18, 9], c=-2)), (3600, 200, dict(ra=[6, 21, -18, 9], c=0)), props=[mat(-80, 135)])
fig('pelvic_tilt', 's', ['abs'], (0, 700, dict(SUP, c=-5)), (1000, 1800, dict(c=3, p=[0, 12], t=182)), props=[mat(-80, 135)])
fig('curl_up', 's', ['abs'], (0, 400, dict(SUP, ra=[0, 5, -20, 7], la=[0, 5, -20, 7], ll=[83, 8], lf=82, c=0)), (900, 2500, dict(t=172, h=8, c=2)), props=[mat(-80, 175)])
fig('abd_hold', 's', ['abs'], (0, 500, dict(p=[0, 10], t=125, ra=[-6, 38, -30, 22], la=[-6, 38, -30, 22], rl=[42, 7], ll=[42, 7], c=1)), (800, 1500, dict(t=122)), props=[mat(-60, 115)])
fig('plank_elbow', 's', ['abs', 'deepcore'], (0, 900, dict(plank(33, 13), ra=[24, 4, 0, 4], la=[24, 4, 0, 4])), (1400, 900, dict(c=.8)), props=[mat(-140, 175)])
fig('plank_knee', 's', ['abs', 'deepcore'], (0, 900, dict(p=from_sh(0, 33, 14), t=14, ra=[24, 4, 0, 4], la=[24, 4, 0, 4], rl=[-120, 20, -81, 6], ll=[-120, 20, -81, 6], rf=130, lf=130)), (1400, 900, dict(c=.8)), props=[mat(-125, 160)])
fig('side_plank', 'f', ['obl:r', 'ql:r'], (0, 600, dict(p=[6, 20], t=158, ra=[-20, 4, -44, 5], la=[4, 38, -14, 58], rl=[86, 8], ll=[86, 14], sw=14, hw=7)), (1100, 2600, dict(p=[8, 33], t=166, ra=[-18, 4, -42, 5])), props=[mat(-90, 190)])
fig('side_plank_knee', 'f', ['obl:r', 'ql:r'], (0, 600, dict(p=[6, 16], t=154, ra=[-20, 4, -44, 5], la=[4, 36, -14, 56], rl=[62, 7, 46, 6], ll=[62, 15, 46, 16], sw=14, hw=7)), (1100, 2600, dict(p=[8, 28], t=163, ra=[-18, 4, -42, 5])), props=[mat(-90, 165)])
fig('bird_dog', 's', ['erector', 'glute'], (0, 400, dict(QUAD)), (1300, 1800, dict(ra=[45, 6], la=[96, 60], rl=[-82, 52, -42, 51], rf=-90)), props=[mat(-60, 125)])
fig('superman', 's', ['erector', 'glute'], (0, 400, dict(PRONE)), (1000, 1800, dict(t=12, c=-3, ra=[-9, 26], la=[-9, 26], h=0)), props=[mat(-90, 170)])
fig('sorensen', 's', ['erector'], (0, 800, dict(PRONE, p=[0, 14], t=2, ra=[32, 12, 50, 8], la=[32, 12, 50, 8])), (1000, 2500, dict(t=9, c=-2, ra=[30, 22, 50, 16], la=[30, 22, 50, 16])), props=[mat(-90, 170), P('box', x=-14, w=26, h=6)])
fig('cat_cow', 's', ['erector', 'abs'], (0, 300, dict(QUAD, c=-9, h=-18)), (1500, 400, dict(c=13, h=34)), props=[mat(-60, 125)])
fig('seated_brace', 's', ['deepcore'], (0, 600, dict(SIT, c=3, ra=[14, 74, -4, 84], la=[12, 74, -4, 84])), (900, 2600, dict(c=-1)), props=[chair()], cam=[-40, 30, 52, 142])
fig('seated_rot', 'f', ['obl'], (0, 300, dict(FSIT, ra=[4, 108, -28, 104], la=[-4, 112, 28, 106], sw=17)), (1300, 900, dict(ra=[14, 110, -2, 98], la=[20, 116, 30, 98], sw=10)), (1300, 300, dict(ra=[4, 108, -28, 104], la=[-4, 112, 28, 106], sw=17)), (1300, 900, dict(ra=[-20, 116, -30, 98], la=[-14, 110, 2, 98], sw=10)), props=FC)
fig('tx_ext_chair', 's', ['midback'], (0, 300, dict(SIT, c=4, ra=[-8, 122, 16, 116], la=[-8, 122, 16, 116], h=8)), (1500, 900, dict(c=-7, t=97, h=-6, ra=[-17, 122, 8, 124], la=[-17, 122, 8, 124])), props=[chair()])
fig('suitcase_stand', 'f', ['obl:l', 'ql:l'], (0, 900, dict(FST)), (900, 900, dict(t=88)), props=[P('db', at='rh', z=1, dy=-7)])
fig('hip_hike', 'f', ['gmed:r', 'ql:l'], (0, 500, dict(p=[-2, 101], t=88, ra=[-14, 100, -34, 116], la=[26, 100], rl=[-8, 19], ll=[12, 10], hw=8)), (1100, 700, dict(p=[-3, 103], t=90, ll=[8, 21])), props=[P('box', x=-22, w=24, h=12)])
fig('pelvic_floor', 'f', ['deepcore', 'deep'], (0, 1200, dict(FSIT)), (700, 2600, dict(p=[0, 54.8])), props=FC + [arr([0, 34], [0, 46])])
# ===== таз, бедро =====
fig('bridge', 's', ['glute', 'ham'], (0, 300, dict(bridge(0), ra=[9, 5], la=[9, 5], rl=[32, 7], ll=[32, 7])), (1100, 1500, dict(bridge(27))), props=[mat(-80, 135)])
fig('bridge_single', 's', ['glute', 'ham'], (0, 300, dict(bridge(0), ra=[9, 5], la=[9, 5], rl=[30, 7], ll=[62, 34, 28, 34], lf=40)), (1100, 1200, dict(bridge(26), ll=[66, 62, 26, 54])), props=[mat(-80, 145)])
fig('bridge_long', 's', ['ham'], (0, 300, dict(bridge(0), ra=[9, 5], la=[9, 5], rl=[70, 52], ll=[58, 74, 28, 44], rf=60, lf=60)), (1100, 1200, dict(bridge(24), ll=[56, 88, 26, 58])), props=[mat(-80, 120), P('box', x=58, w=34, h=44)])
fig('clam', 'f', ['gmed:l', 'deep:l'], (0, 300, dict(SIDE, rl=[36, 7, 36, 12], ll=[38, 16, 36, 27], rf=60, lf=60)), (1000, 1200, dict(ll=[38, 16, 24, 52])), props=[mat(-90, 145)])
fig('side_abd', 'f', ['gmed:l'], (0, 300, dict(SIDE)), (1200, 1500, dict(ll=[75, 66])), props=[mat(-90, 190)])
fig('side_add', 'f', ['addu:r'], (0, 300, dict(SIDE, rl=[82, 8], ll=[22, 9, 34, 46])), (1100, 1200, dict(rl=[80, 27])), props=[mat(-90, 190)])
fig('ball_squeeze', 'f', ['addu'], (0, 500, dict(FSIT)), (600, 2600, dict(rl=[-12, 7, -11, 45], ll=[12, 7, 11, 45])), props=FC + [P('ball', at=[0, 46], r=9), arr([-34, 46], [-20, 46]), arr([34, 46], [20, 46])])
fig('knees_out', 'f', ['gmed'], (0, 500, dict(FSIT, ra=[-20, 52, -29, 74], la=[20, 52, 29, 74])), (600, 2600, dict(rl=[-12, 7, -15, 45], ll=[12, 7, 15, 45], ra=[-22, 52, -31, 74], la=[22, 52, 31, 74])), props=FC + [arr([-22, 34], [-36, 34]), arr([22, 34], [36, 34])])
fig('hip_flex_seat', 's', ['hipflex'], (0, 300, dict(SIT, ra=[6, 48], la=[6, 48])), (1000, 1500, dict(rl=[42, 25, 39, 66])), props=[chair()])
fig('hip_ir_seat', 'f', ['gmed:r'], (0, 400, dict(FSIT)), (1000, 1500, dict(rl=[-30, 13, -13, 46], rf=-20)), props=FC + [arr([-30, 26], [-42, 30])])
fig('hip_er_seat', 'f', ['deep:r', 'glute:r'], (0, 400, dict(FSIT, ll=[20, 7, 18, 45])), (1000, 1500, dict(rl=[8, 14, -13, 46], rf=20)), props=FC + [arr([2, 28], [14, 32])])
fig('hip_ext_stand', 's', ['glute'], (0, 300, dict(STAND, ra=[34, 100], la=[34, 100])), (1100, 1200, dict(rl=[-28, 13], rf=-26, t=87)), props=[P('chair', x=52)])
fig('glute_iso', 's', ['glute'], (0, 800, dict(STAND, c=-3)), (700, 2600, dict(c=0, p=[1.5, 90.4])))
fig('sit_stand', 's', ['quad', 'glute'], (0, 300, dict(p=[-22, 53], t=90, ra=[4, 104, 2, 88], la=[4, 104, 2, 88], rl=[14, 7], ll=[14, 7])), (700, 0, dict(p=[-16, 56], t=58)), (1100, 500, dict(p=[10, 89], t=90, ra=[14, 114, 18, 106], la=[14, 114, 18, 106])), (900, 0, dict(p=[-14, 58], t=58, ra=[4, 104, 2, 88], la=[4, 104, 2, 88])), props=[chair(-24)])
fig('sit_stand_single', 's', ['quad', 'glute'], (0, 300, dict(p=[-22, 53], t=84, ra=[30, 104], la=[30, 104], rl=[14, 7], ll=[52, 16], lf=20)), (700, 0, dict(p=[-14, 57], t=60, ra=[52, 92], la=[52, 92], ll=[60, 18])), (1300, 500, dict(p=[11, 88], t=88, ra=[60, 128], la=[60, 128], ll=[42, 22])), (1100, 0, dict(p=[-14, 57], t=60, ra=[52, 92], la=[52, 92], ll=[60, 18])), props=[chair(-24)])
fig('squat', 's', ['quad', 'glute'], (0, 400, dict(STAND, p=[-2, 90], rl=[0, 7], ll=[0, 7])), (1500, 400, dict(p=[-30, 50], t=62, ra=[38, 92], la=[38, 92])))
fig('wall_sit', 's', ['quad'], (0, 900, dict(p=[-14, 55], t=90, ra=[8, 62], la=[8, 62], rl=[27, 7], ll=[27, 7])), (900, 900, dict(p=[-14, 54])), props=[P('wall', x=-26)])
fig('knee_ext', 's', ['quad'], (0, 300, dict(SIT, ra=[4, 48], la=[4, 48])), (1000, 1800, dict(rl=[83, 52], rf=70)), props=[chair()])
fig('quad_set', 's', ['quad'], (0, 700, dict(p=[0, 10], t=108, ra=[-26, 5], la=[-26, 5], rl=[82, 11], ll=[40, 7], rf=70)), (700, 2600, dict(rl=[83, 9], rf=86)), props=[mat(-40, 135), P('towel', x=43, y=3, w=20, h=7)])
fig('slr', 's', ['quad', 'hipflex'], (0, 500, dict(bridge(0), ra=[9, 5], la=[9, 5], rl=[84, 9], ll=[30, 7], rf=75)), (1200, 1200, dict(rl=[66, 58], rf=112)), props=[mat(-80, 175)])
fig('hinge', 's', ['ham', 'glute'], (0, 400, dict(STAND, rl=[0, 7], ll=[0, 7])), (1500, 500, dict(p=[-20, 86], t=22, ra=[24, 60], la=[24, 60])))
fig('sl_hinge', 's', ['ham', 'glute'], (0, 400, dict(STAND, rl=[0, 7], ll=[-2, 9])), (1700, 700, dict(p=[-8, 88], t=12, ra=[32, 46], la=[36, 46], ll=[-90, 92], lf=-88)))
fig('split_squat', 's', ['quad', 'glute'], (0, 400, dict(p=[0, 78], t=88, ra=[6, 74], la=[2, 74], rl=[32, 7], ll=[-38, 14], lf=-50)), (1400, 500, dict(p=[0, 52], ra=[6, 50], la=[2, 50], ll=[-40, 15, -4, 9])))
fig('step_down', 's', ['quad', 'glute'], (0, 400, dict(p=[0, 111], t=88, ra=[14, 122, 0, 128], la=[14, 122, 0, 128], rl=[0, 29], ll=[22, 30])), (1500, 400, dict(p=[-10, 97], t=74, ll=[24, 10], lf=14, ra=[34, 118], la=[34, 118])), props=[P('box', x=-22, w=40, h=22)])
fig('ham_slide', 's', ['ham', 'glute'], (0, 400, dict(bridge(27), ra=[9, 5], la=[9, 5], rl=[32, 7], ll=[32, 7])), (2000, 300, dict(bridge(8), rl=[74, 7], ll=[74, 7], rf=20, lf=20)), props=[P('towel', x=36, y=1.5, w=0.1, h=0.1)])
fig('nordic', 's', ['ham'], (0, 400, dict(p=[0, 49], t=90, ra=[14, 76, -4, 70], la=[14, 76, -4, 70], rl=[-41, 6, 0, 6], ll=[-41, 6, 0, 6], rf=180, lf=180)), (2200, 200, dict(p=[27, 39], t=52, ra=[70, 60], la=[70, 60])), props=[mat(-60, 130), P('box', x=-60, w=22, h=16, z=1)])
fig('ham_iso_seat', 's', ['ham'], (0, 600, dict(SIT, ra=[6, 48], la=[6, 48], rl=[38, 7], ll=[40, 7])), (600, 2600, dict(rl=[37, 7])), props=[chair(), arr([40, 22], [24, 22])])
fig('thigh_press', 's', ['hipflex', 'abs'], (0, 600, dict(SIT, ra=[28, 63, 8, 76], la=[26, 63, 8, 76])), (600, 2600, dict(ra=[28, 62, 9, 76], la=[26, 62, 9, 76], rl=[43, 10], ll=[41, 10])), props=[chair(), arr([32, 84], [32, 68])])
fig('hipflex_stretch', 's', ['hipflex:l'], (0, 500, dict(p=[-4, 50], t=90, ra=[26, 62], la=[24, 62], rl=[38, 7], ll=[-52, 6, -12, 7], lf=180)), (1500, 3000, dict(p=[8, 48], t=93)), props=[mat(-70, 125)])
fig('piri_stretch', 's', ['glute'], (0, 500, dict(SIT, rl=[37, 58, 30, 66], rf=80, ra=[26, 72], la=[24, 70])), (1500, 3000, dict(t=66, ra=[40, 66], la=[38, 64])), props=[chair()])
fig('ham_stretch', 's', ['ham'], (0, 500, dict(p=[4, 54], t=90, rl=[84, 9], rf=60, ll=[36, 7], ra=[24, 66], la=[24, 66])), (1500, 3000, dict(t=62, ra=[52, 52], la=[50, 52])), props=[chair()])
fig('hinge_iso_add', 'f', ['addu:l'], (0, 700, dict(p=[4, 24], t=164, ra=[-20, 4, -40, 6], la=[2, 32, -14, 50], rl=[48, 10, 42, 18], ll=[74, 38, 46, 34], sw=14, hw=7)), (1100, 2400, dict(p=[6, 34], t=170, rl=[50, 28, 44, 24])), props=[mat(-90, 140), P('box', x=40, w=40, h=26)])
# ===== голень, стопа =====
fig('calf_raise', 's', ['calf'], (0, 300, dict(STAND, ra=[34, 100], la=[34, 100], rl=[0, 7], ll=[0, 7])), (900, 900, dict(p=[4, 101], rl=tip(0, 42), ll=tip(0, 42), rf=-42, lf=-42)), props=[P('chair', x=52)])
fig('calf_single', 's', ['calf'], (0, 300, dict(STAND, ra=[34, 112], la=[34, 112], rl=[0, 7], ll=[-30, 28], lf=-50)), (900, 700, dict(p=[4, 101], rl=tip(0, 42), ll=[-28, 38], rf=-42)), props=[P('wall', x=44)])
fig('soleus_raise', 's', ['soleus'], (0, 300, dict(p=[-10, 82], t=84, ra=[34, 112], la=[34, 112], rl=[0, 7], ll=[-34, 26], lf=-50)), (900, 700, dict(p=[-6, 92], rl=tip(0, 38), ll=[-32, 36], rf=-38)), props=[P('wall', x=44)])
fig('soleus_seat', 's', ['soleus'], (0, 200, dict(SIT, rl=[42, 7], ll=[42, 7])), (600, 300, dict(rl=tip(42, 40), ll=tip(42, 40), rf=-40, lf=-40)), props=[chair()])
fig('toe_raise_seat', 's', ['tib'], (0, 200, dict(SIT, rl=[44, 7], ll=[44, 7])), (600, 500, dict(rl=heelrock(44, 28), ll=heelrock(44, 28), rf=28, lf=28)), props=[chair()])
fig('tib_wall', 's', ['tib'], (0, 300, dict(p=[-10, 87], t=92, ra=[-10, 82], la=[-12, 82], rl=[8, 7], ll=[8, 7])), (800, 900, dict(rl=heelrock(8, 30), ll=heelrock(8, 30), rf=30, lf=30)), props=[P('wall', x=-24)])
fig('ankle_evert', 'f', ['peron:r'], (0, 400, dict(FSIT, rl=[-10, 9, -13, 45])), (900, 1500, dict(rl=[-13, 9, -13, 45], rf=-34)), props=FC + [arr([-22, 6], [-36, 10])], cam=[-44, -5, 44, 50])
fig('ankle_invert', 'f', ['tibp:r'], (0, 400, dict(FSIT, rl=[-14, 9, -13, 45], ll=[18, 7, 16, 45])), (900, 1500, dict(rl=[-11, 9, -13, 45], rf=36)), props=FC + [arr([-4, 4], [8, 9])], cam=[-44, -5, 44, 50])
fig('heel_ball', 'f', ['tibp', 'calf'], (0, 300, dict(FST, ra=[-34, 104], la=[34, 104], rl=[-7, 7], ll=[7, 7])), (900, 900, dict(p=[0, 100], rl=[-7, 17], ll=[7, 17])), props=[P('ball', at='ra', r=4.2, dx=7, dy=1, z=1)])
fig('single_stance', 'f', ['gmed:r', 'foot:r'], (0, 800, dict(p=[-7, 90], t=90, ra=[-34, 112, -34, 128], la=[34, 112, 34, 128], rl=[-9, 7], ll=[8, 30, 13, 58])), (1000, 500, dict(t=88.6, p=[-7.6, 90])), (1000, 500, dict(t=91.4, p=[-6.6, 90])))
fig('sway', 's', ['calf', 'tib'], (0, 300, dict(STAND, p=[3, 90], t=89, rl=[0, 7], ll=[0, 7])), (1200, 300, dict(p=[-3, 90], t=91)))
fig('calf_stretch', 's', ['calf:l'], (0, 500, dict(p=[-20, 84], t=78, ra=[36, 128], la=[36, 126], rl=[4, 7], ll=[-52, 7])), (1400, 3000, dict(p=[-8, 80], t=80, ra=[36, 126], la=[36, 124])), props=[P('wall', x=46)])
fig('knee_wall', 's', ['soleus'], (0, 400, dict(p=[-28, 58], t=84, ra=[24, 96], la=[24, 94], rl=[8, 7], ll=[-60, 13, -36, 8], lf=-60)), (1300, 1000, dict(p=[-12, 55], t=86, ra=[25, 92], la=[25, 90], ll=[-58, 13, -26, 7])), props=[P('wall', x=34)])
fig('short_foot', 'foot', ['foot'], (0, 600, dict(arch=0)), (900, 2500, dict(arch=1)))
fig('toe_curl', 'foot', ['foot'], (0, 300, dict(curl=0)), (700, 700, dict(curl=1)), props=[P('towelflat')])
fig('toe_lift', 'foot', ['tib', 'foot'], (0, 300, dict(toe=0)), (700, 1200, dict(toe=34)))
fig('heel_rock_foot', 'foot', ['foot'], (0, 300, dict(heel=0)), (800, 700, dict(heel=26)))
# ===== ходьба, транспорт =====
def walk(id, hl, lift=22, arms=20, stride=26, t=88, high=None, props=()):
    a = dict(p=[0, 87], t=t, rl=[stride, 9], rf=16, ll=[-stride, 15], lf=-34, ra=[-arms, 94], la=[arms+4, 98])
    b = dict(p=[0, 90], rl=[0, 7], rf=0, ll=[-6, lift], lf=-24, ra=[2, 87], la=[4, 88])
    c = dict(p=[0, 87], rl=[-stride, 15], rf=-34, ll=[stride, 9], lf=16, ra=[arms+4, 98], la=[-arms, 94])
    e = dict(p=[0, 90], ll=[0, 7], lf=0, rl=[-6, lift], rf=-24, ra=[4, 88], la=[2, 87])
    if high:
        b.update(ll=[16, high, 34, high+38], lf=0, la=[-10, 104], ra=[24, 118]); e.update(rl=[16, high, 34, high+38], rf=0, ra=[-10, 104], la=[24, 118])
        b['ll'] = [18, high]; e['rl'] = [18, high]
    fig(id, 's', hl, (320, 0, a), (320, 0, b), (320, 0, c), (320, 0, e), props=props)
walk('walk', ['glute', 'calf'])
walk('walk_fast', ['glute', 'calf'], arms=30, stride=32, t=86)
walk('march', ['hipflex', 'glute'], high=44, stride=6, arms=6)
fig('heel_walk', 's', ['tib'], (0, 60, dict(p=[0, 88], t=90, ra=[14, 92], la=[-8, 92], rl=heelrock(12, 26), ll=heelrock(-14, 26), rf=26, lf=26)), (520, 60, dict(rl=heelrock(-14, 26), ll=heelrock(12, 26), ra=[-8, 92], la=[14, 92])))
fig('toe_walk', 's', ['calf'], (0, 60, dict(p=[0, 99], t=90, ra=[14, 102], la=[-8, 102], rl=tip(10, 38), ll=tip(-16, 38), rf=-38, lf=-38)), (520, 60, dict(rl=tip(-16, 38), ll=tip(10, 38), ra=[-8, 102], la=[14, 102])))
fig('tandem', 's', ['foot', 'gmed'], (0, 500, dict(p=[0, 89], t=90, ra=[34, 118], la=[-30, 118, -20, 122], rl=[12, 7], ll=[-10, 7])), (700, 0, dict(p=[4, 90], ll=[6, 20], lf=-10)), (700, 500, dict(p=[10, 89], ll=[34, 7], lf=0)))
fig('rail_pull', 's', ['lat', 'biceps'], (0, 700, dict(STAND, ra=[16, 178, 24, 150], la=[1, 86])), (700, 2600, dict(ra=[16, 177, 22, 149])), props=[P('post', x=20, h=190), P('rail', x=20, w=14, h=184), arr([32, 176], [32, 160])])
fig('bus_balance', 'f', ['gmed', 'foot'], (0, 400, dict(p=[-3, 88], t=90, ra=[-26, 176, -36, 152], la=[27, 85], rl=[-15, 7], ll=[15, 7])), (1300, 400, dict(p=[4, 88], t=90)), props=[P('rail', x=-26, w=34, h=182)])
fig('run', 's', ['glute', 'calf'], (170, 0, dict(p=[0, 92], t=82, rl=[10, 9], rf=4, ll=[-30, 48], lf=-70, ra=[-16, 114, -20, 122], la=[24, 126, 4, 112])), (170, 0, dict(p=[4, 90], rl=[-12, 9], rf=-20, ll=[14, 42], lf=-10, ra=[4, 112, -8, 112], la=[8, 114, -6, 112])), (170, 0, dict(p=[6, 96], rl=[-40, 34], rf=-60, ll=[30, 30], lf=10, ra=[26, 128, 8, 114], la=[-12, 112, -18, 124])), (170, 0, dict(p=[0, 92], rl=[-30, 48], rf=-70, ll=[10, 9], lf=4, ra=[24, 126, 4, 112], la=[-16, 114, -20, 122])), (170, 0, dict(p=[4, 90], rl=[14, 42], rf=-10, ll=[-12, 9], lf=-20, ra=[8, 114, -6, 112], la=[4, 112, -8, 112])), (170, 0, dict(p=[6, 96], rl=[30, 30], rf=10, ll=[-40, 34], lf=-60, ra=[-12, 112, -18, 124], la=[26, 128, 8, 114])))
fig('posture_change', 's', ['erector'], (0, 1200, dict(SIT, c=6, h=10, hs=3)), (1200, 1400, dict(c=-1, h=0, hs=0)), (1200, 1400, dict(t=106, c=2, h=-4, p=[8, 54])), props=[chair()])
if __name__ == '__main__': print(len(F))
