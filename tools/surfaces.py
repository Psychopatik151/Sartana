"""Общее для дорог посёлка и улиц: ширина, план покрытий, укладка фигур на рельеф."""
import json
import math
import pickle

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter1d, minimum_filter1d
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

WIDTH = json.load(open("tools/road_widths.json", encoding="utf-8"))
STREETS = ("tertiary", "unclassified", "residential")
PLAN = "raw_data/roads/plan.pkl"


def polys(g):
    return [p for p in (g.geoms if hasattr(g, "geoms") else [g]) if p.geom_type == "Polygon" and p.area > 0.02]


def segments(g):
    return [p for p in (g.geoms if hasattr(g, "geoms") else [g]) if p.geom_type == "LineString" and p.length > 0.05]


def mask(geom, rect, scale=1, grow=0.0):
    """Доля пикселя, занятая фигурой, в прямоугольнике rect = (x, z, ширина, высота). Центр пикселя на целых метрах."""
    x0, z0, w, h = rect
    img = Image.new("L", (w * scale, h * scale))
    draw = ImageDraw.Draw(img)
    for p in polys(geom.buffer(grow) if grow else geom):
        to = lambda ring: [((x - x0 + .5) * scale - .5, (z - z0 + .5) * scale - .5) for x, z in ring.coords]
        if p.interiors:  # дырки рисуем отдельно, чтобы не стереть соседей внутри
            one = Image.new("L", img.size)
            d1 = ImageDraw.Draw(one)
            d1.polygon(to(p.exterior), fill=255)
            for hole in p.interiors:
                d1.polygon(to(hole), fill=0)
            img.paste(255, (0, 0), one)
        else:
            draw.polygon(to(p.exterior), fill=255)
    a = np.asarray(img, "float32") / 255
    return a.reshape(h, scale, w, scale).mean((1, 3)) if scale > 1 else a


def sampler(grid, x0, z0):
    """Высота в любой точке: билинейно между вершинами через метр. Принимает числа и массивы."""
    h, w = grid.shape

    def height(x, z):
        fx, fz = np.clip(np.asarray(x, float) - x0, 0, w - 1.001), np.clip(np.asarray(z, float) - z0, 0, h - 1.001)
        i, j = fx.astype(int), fz.astype(int)
        u, v = fx - i, fz - j
        r = (grid[j, i] * (1 - u) + grid[j, i + 1] * u) * (1 - v) + (grid[j + 1, i] * (1 - u) + grid[j + 1, i + 1] * u) * v
        return float(r) if np.ndim(r) == 0 else r
    return height


def drape(geom, height, lift=0.03, cell=2.0, skirt=True):
    """Кладёт фигуру на землю: режет на клетки, берёт высоту в каждой вершине. Возвращает вершины и грани."""
    tris, rims = [], []
    for p in polys(geom):
        ax, az, bx, bz = p.bounds
        gx, gz = np.meshgrid(np.arange(math.floor(ax / cell), math.ceil(bx / cell)) * cell,
                             np.arange(math.floor(az / cell), math.ceil(bz / cell)) * cell)
        gx, gz = gx.ravel(), gz.ravel()
        cells = shapely.box(gx, gz, gx + cell, gz + cell)
        shapely.prepare(p)
        full = shapely.contains_properly(p, cells)
        x, z = gx[full], gz[full]
        a, b, c, d = (np.stack([x + i * cell, z + j * cell], 1) for i, j in ((0, 0), (1, 0), (1, 1), (0, 1)))
        tris += [np.stack([a, d, c], 1), np.stack([a, c, b], 1)]
        cut = cells[~full & shapely.intersects(p, cells)]
        parts = [q for g in shapely.intersection(p, cut) for q in polys(g)]
        if parts:
            t = shapely.get_parts(shapely.constrained_delaunay_triangles(np.array(parts)))
            t = shapely.get_coordinates(t).reshape(-1, 4, 2)[:, :3]
            e, f = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
            area = e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]
            t[area > 0] = t[area > 0][:, ::-1]  # в игре Z смотрит на юг, верх требует обратного обхода
            tris.append(t[np.abs(area) > 1e-5])
        for k, ring in enumerate([p.exterior, *p.interiors] if skirt else []):
            pts = np.array(ring.segmentize(cell).coords)
            if ring.is_ccw == (k == 0):  # чтобы юбка смотрела наружу
                pts = pts[::-1]
            rims.append(np.stack([pts[:-1], pts[1:]], 1))
    flat = np.concatenate(tris) if tris else np.zeros((0, 3, 2))
    v = flat.reshape(-1, 2)
    verts = [np.column_stack([v[:, 0], height(v[:, 0], v[:, 1]) + lift, v[:, 1]])]
    faces = [np.arange(len(v)).reshape(-1, 3)]
    if rims:
        r = np.concatenate(rims)
        a, b = r[:, 0], r[:, 1]
        ya, yb = height(a[:, 0], a[:, 1]) + lift, height(b[:, 0], b[:, 1]) + lift
        quad = np.stack([np.column_stack([a[:, 0], ya, a[:, 1]]), np.column_stack([b[:, 0], yb, b[:, 1]]),
                         np.column_stack([b[:, 0], yb - .3, b[:, 1]]), np.column_stack([a[:, 0], ya - .3, a[:, 1]])], 1)
        k = len(v) + np.arange(len(quad))[:, None] * 4
        verts.append(quad.reshape(-1, 3))
        faces += [k + [0, 1, 2], k + [0, 2, 3]]
    verts, faces = np.concatenate(verts), np.concatenate(faces)
    edge = (np.arange(len(verts)) >= len(v))[:, None]  # у юбки свои вершины, иначе край темнеет
    _, first, index = np.unique(np.hstack([np.round(verts, 3), edge]), axis=0, return_index=True, return_inverse=True)
    return verts[first], index.ravel()[faces]


def add_mesh(name, verts, faces, material, uvs=None):
    """Сетка в сцену Blender; вершины в осях игры, UV в метрах."""
    import bpy
    uvs_given = uvs is not None
    verts = np.asarray(verts, float)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -z, y) for x, y, z in verts.tolist()], [], faces.tolist() if hasattr(faces, "tolist") else faces)
    uvs = np.column_stack([verts[:, 0], -verts[:, 2]]) if uvs is None else np.asarray(uvs, float)
    loops = np.empty(len(mesh.loops), int)
    mesh.loops.foreach_get("vertex_index", loops)
    mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", uvs[loops].ravel())
    mesh.materials.append(bpy.data.materials.get(material) or bpy.data.materials.new(material))
    if not uvs_given:
        mesh.polygons.foreach_set("use_smooth", np.ones(len(mesh.polygons), bool))  # общие нормали, файл втрое меньше
    mesh.validate()
    bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, mesh))
    return len(faces)


# ---------- план покрытий посёлка ----------
def ribbon(line, half, tree, houses, gap=.7, least=1.6):
    """Полоса вдоль линии. Там, где дом стоит близко, сужается с его стороны."""
    line = line.simplify(.05)
    s = np.linspace(0, line.length, max(2, math.ceil(line.length / 3) + 1))
    s = np.unique(np.concatenate([s, [line.project(Point(c)) for c in line.coords]]))
    p = shapely.get_coordinates(shapely.line_interpolate_point(line, s))
    d = shapely.get_coordinates(shapely.line_interpolate_point(line, np.minimum(s + .5, line.length))) \
        - shapely.get_coordinates(shapely.line_interpolate_point(line, np.maximum(s - .5, 0)))
    n = np.column_stack([-d[:, 1], d[:, 0]]) / np.maximum(np.hypot(*d.T), 1e-6)[:, None]
    wide = np.full((2, len(s)), half)
    pts = shapely.points(p)
    for i, j in tree.query(pts, predicate="dwithin", distance=half + gap).T if len(houses) else []:
        q = shapely.get_coordinates(shapely.shortest_line(pts[i], houses[j]))[1]
        side = 0 if np.dot(q - p[i], n[i]) > 0 else 1
        wide[side, i] = min(wide[side, i], max(math.dist(q, p[i]) - gap, least))
    if wide.min() < half:
        wide = np.minimum(gaussian_filter1d(minimum_filter1d(wide, 5, axis=1, mode="nearest"), 1.2, axis=1, mode="nearest"), wide)
    a, b = p + n * wide[0][:, None], p - n * wide[1][:, None]
    quads = [Polygon([a[i], a[i + 1], b[i + 1], b[i]]).buffer(0) for i in range(len(s) - 1)]
    return quads + list(shapely.buffer(pts, wide.min(0), quad_segs=6))


def make_plan():
    """Считает план дорог и тротуаров по tools/village_roads.json и tools/road_widths.json."""
    data = json.load(open("tools/village_roads.json", encoding="utf-8"))
    houses = np.array([Polygon(b).buffer(0) for b in data["buildings"]])
    tree = shapely.STRtree(houses)
    lines = [(r["name"], r["class"], r["dirt"], LineString(r["points"])) for r in data["roads"]]
    asphalt, gravel, walks, foot = [], [], [], []
    for name, kind, dirt, line in lines:
        if kind in STREETS or kind == "service":
            (gravel if dirt or kind == "service" else asphalt).extend(ribbon(line, WIDTH["road"][kind] / 2, tree, houses))
        elif kind == "footway":
            foot.append(line)
            walks += ribbon(line, WIDTH["sidewalk"]["footway"] / 2, tree, houses, .4, .9)
    r = WIDTH["corner"]
    asphalt = unary_union(asphalt).buffer(r).buffer(-r)  # скругления на перекрёстках
    solid = unary_union(list(houses)).buffer(.5)
    asphalt = asphalt.difference(solid)
    gravel = unary_union(gravel).difference(unary_union([asphalt, solid]))
    near_foot = unary_union(foot).buffer(22) if foot else Polygon()
    both = unary_union([asphalt, gravel])
    side_lines = []
    for name, kind, dirt, line in lines:
        if kind not in WIDTH["sidewalk"] or kind == "footway" or dirt or line.length < 12:
            continue
        w = WIDTH["sidewalk"][kind]
        options = []
        for side in (1, -1):
            path = line.simplify(.3).offset_curve(side * (WIDTH["road"][kind] / 2 + WIDTH["verge"] + w / 2), join_style="mitre")
            close = houses[tree.query(path, "dwithin", w / 2 + .6)]
            path = path.difference(unary_union([near_foot, *shapely.buffer(close, w / 2 + .6)]))
            options.append([g for g in segments(path) if g.length > 10])
        options.sort(key=lambda o: -round(sum(g.length for g in o)))
        for g in (options[0] + options[1] if kind == "tertiary" else options[0]):
            walks.append(g.buffer(w / 2, cap_style="flat", join_style="mitre"))
            side_lines.append((name, w, g))
    walks = unary_union(walks).difference(unary_union([asphalt, solid]))
    gravel = gravel.difference(walks)
    plan = dict(lines=lines, asphalt=asphalt.simplify(.05), gravel=gravel.simplify(.05), walks=walks.simplify(.05),
                side_lines=side_lines + [(None, WIDTH["sidewalk"]["footway"], f) for f in foot],
                houses=unary_union(list(houses)), dirt=unary_union([l.buffer(WIDTH["road"]["track"] / 2) for _, k, _, l in lines if k == "track"]))
    pickle.dump(plan, open(PLAN, "wb"))
    return plan


def load_plan():
    return pickle.load(open(PLAN, "rb"))
