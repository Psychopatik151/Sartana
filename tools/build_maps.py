"""Строит карту высот и карту цвета игрового ядра Сартаны (4096 x 4096 м, 1 м на пиксель).

Запуск из корня проекта:
    pip install numpy rasterio geopandas pyarrow
    python tools/build_maps.py

В raw_data/ должны лежать dem.tif (Copernicus DEM GLO-30, лист N47 E037)
и слои Overture Maps: land_use, land, water, segment, building (.parquet).
Результат: raw_data/height.r16 и raw_data/color.png.
Затем запустите tools/import_terrain.gd, см. README.md.
"""
from pathlib import Path

import geopandas as gpd
import numpy as np
import pyarrow.parquet as pq
import rasterio
import shapely
from rasterio.crs import CRS
from rasterio.features import rasterize
from rasterio.transform import from_origin
from rasterio.warp import Resampling, reproject

RAW = Path("raw_data")
E0, N0 = 400680, 5225730  # эта точка UTM 37N становится (0, 0) в игре
SIZE = 4096
LOW, HIGH = -50.0, 150.0  # диапазон высот в .r16, тот же в import_terrain.gd
CRS_GAME = CRS.from_epsg(32637)
# Terrain3D ставит пиксель на вершину сетки, поэтому растр сдвинут на полметра.
GRID = from_origin(E0 - SIZE / 2 - 0.5, N0 + SIZE / 2 + 0.5, 1, 1)

ROAD_WIDTH = {"tertiary": 7.0, "unclassified": 6.0, "residential": 5.5, "service": 3.5,
              "track": 3.0, "path": 1.5, "footway": 1.5}
DIRT = {"track", "path", "footway"}
GRASS = (122, 132, 82)


def layer(name):
    table = pq.read_table(RAW / f"{name}.parquet").to_pandas()
    frame = gpd.GeoDataFrame(table, geometry=shapely.from_wkb(table.geometry), crs=4326)
    return frame.to_crs(CRS_GAME)


def build_height():
    height = np.full((SIZE, SIZE), np.nan, "float32")
    with rasterio.open(RAW / "dem.tif") as src:
        reproject(src.read(1).astype("float32"), height, src_transform=src.transform, src_crs=src.crs,
                  dst_transform=GRID, dst_crs=CRS_GAME, dst_nodata=np.nan, resampling=Resampling.bilinear)
    assert not np.isnan(height).any(), "в карте высот есть пустые пиксели"
    assert height.min() > LOW and height.max() < HIGH
    np.rint((height - LOW) / (HIGH - LOW) * 65535).astype("<u2").tofile(RAW / "height.r16")
    print(f"высоты {height.min():.2f}..{height.max():.2f} м, в точке (0, 0) {height[SIZE // 2, SIZE // 2]:.2f} м")


def build_color():
    color = np.empty((SIZE, SIZE, 3), "uint8")
    color[:] = GRASS

    def paint(shapes, rgb):
        shapes = [s for s in shapes if not s.is_empty]
        if shapes:
            color[rasterize(shapes, (SIZE, SIZE), transform=GRID, default_value=1).astype(bool)] = rgb

    def polygons(frame, rule):
        part = frame[rule & frame.geom_type.isin(["Polygon", "MultiPolygon"])]
        return list(part.geometry)

    use, land, water, roads = layer("land_use"), layer("land"), layer("water"), layer("segment")
    paint(polygons(use, use.subtype == "residential"), (146, 140, 104))
    paint(polygons(use, use["class"].isin(["farmland", "farmyard"])), (176, 152, 92))
    paint(polygons(use, use["class"].isin(["meadow", "grass"])), (132, 142, 84))
    paint(polygons(use, use["class"] == "industrial"), (150, 142, 132))
    paint(polygons(land, land.subtype == "forest"), (72, 96, 54))
    paint(polygons(use, use.subtype == "park"), (88, 116, 62))
    paint(polygons(water, water.subtype.notna()), (62, 98, 116))
    lines = water[water.geom_type.isin(["LineString", "MultiLineString"])]
    paint([g.buffer(11) for g in lines[lines["class"] == "river"].geometry], (62, 98, 116))
    paint([g.buffer(1.5) for g in lines[lines["class"] == "stream"].geometry], (62, 98, 116))
    roads = roads[roads.subtype == "road"]
    for kind, width in sorted(ROAD_WIDTH.items(), key=lambda item: item[1]):
        rgb = (140, 116, 84) if kind in DIRT else (92, 92, 94)
        paint([g.buffer(width / 2) for g in roads[roads["class"] == kind].geometry], rgb)
    paint(list(layer("building").geometry), (196, 176, 156))

    with rasterio.open(RAW / "color.png", "w", driver="PNG", width=SIZE, height=SIZE, count=3, dtype="uint8") as out:
        out.write(color.transpose(2, 0, 1))
    print("карта цвета готова")


(RAW / ".gdignore").touch()  # чтобы Godot не импортировал исходные данные
build_height()
build_color()
