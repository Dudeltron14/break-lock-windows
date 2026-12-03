import json, math, os, random, urllib.request
from io import BytesIO

# Greater Seattle bounding box:
# West Seattle (-122.42) -> Redmond (-122.08)
# Kent (47.37) -> Lynnwood (47.84)
LAT_MIN, LAT_MAX = 47.37, 47.84
LON_MIN, LON_MAX = -122.42, -122.08

ARENA_W = 9000.0
ARENA_H = 12000.0
GRID = 257

def latlon_to_world(lat, lon):
    u = (lon - LON_MIN) / (LON_MAX - LON_MIN)
    v = (LAT_MAX - lat) / (LAT_MAX - LAT_MIN)
    return round((u - 0.5) * ARENA_W, 1), round((v - 0.5) * ARENA_H, 1)

def latlon_to_tile(lat, lon, z):
    lat_rad = math.radians(lat)
    n = 2.0 ** z
    xt = int((lon + 180.0) / 360.0 * n)
    yt = int((1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n)
    return xt, yt

def latlon_to_pixel(lat, lon, z):
    lat_rad = math.radians(lat)
    n = 2.0 ** z
    xf = (lon + 180.0) / 360.0 * n
    yf = (1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n
    return xf * 256.0, yf * 256.0

def fetch_terrarium_heightmap():
    from PIL import Image
    z = 11
    tx0, ty0 = latlon_to_tile(LAT_MAX, LON_MIN, z)
    tx1, ty1 = latlon_to_tile(LAT_MIN, LON_MAX, z)
    tiles = {}
    for tx in range(tx0, tx1 + 1):
        for ty in range(ty0, ty1 + 1):
            url = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{tx}/{ty}.png"
            req = urllib.request.Request(url, headers={"User-Agent": "UrbanAirSuperiorityMapGen/2.0"})
            with urllib.request.urlopen(req, timeout=15) as resp:
                tiles[(tx, ty)] = Image.open(BytesIO(resp.read())).convert("RGB")
    heights = []
    for gz in range(GRID):
        lat = LAT_MAX - (gz / (GRID - 1)) * (LAT_MAX - LAT_MIN)
        row = []
        for gx in range(GRID):
            lon = LON_MIN + (gx / (GRID - 1)) * (LON_MAX - LON_MIN)
            px, py = latlon_to_pixel(lat, lon, z)
            tx, ty = int(px // 256), int(py // 256)
            lx, ly = int(px % 256), int(py % 256)
            img = tiles.get((tx, ty))
            if img is None:
                row.append(0.0)
            else:
                r, g, b = img.getpixel((lx, ly))
                elev = (r * 256.0 + g + b / 256.0) - 32768.0
                h = max(0.0, elev) * 1.45 if elev > 0.5 else -12.0
                row.append(round(h, 1))
        heights.append(row)
    return heights

def sample_h(heights, wx, wz):
    u = max(0.0, min(1.0, (wx / ARENA_W) + 0.5)) * (GRID - 1)
    v = max(0.0, min(1.0, (wz / ARENA_H) + 0.5)) * (GRID - 1)
    return heights[int(round(v))][int(round(u))]

def build_seattle_skylines(heights):
    rng = random.Random(2062026)
    buildings = []
    # [x, z, w, h, d, style_id(0=glass_blue,1=steel_silver,2=bronze_granite,3=dark_obsidian), has_setback(0/1), has_spire(0/1)]
    heroes = [
        (47.6045, -122.3306, 52, 285, 52, 3, 1, 1), # Columbia Center
        (47.6083, -122.3352, 46, 260, 44, 0, 1, 0), # Rainier Square
        (47.6075, -122.3340, 48, 240, 46, 1, 1, 1), # Two Union Square
        (47.6054, -122.3318, 44, 232, 44, 2, 1, 1), # 1201 Third Ave
        (47.6109, -122.3345, 42, 215, 42, 0, 1, 0), # F5 / US Bank
        (47.6152, -122.3385, 48, 175, 44, 0, 1, 0), # Amazon Day 1
        (47.6142, -122.3360, 44, 165, 42, 1, 1, 0), # Denny Triangle
        (47.6020, -122.3316, 36, 155, 36, 1, 1, 1), # Smith Tower
        (47.6164, -122.2015, 48, 195, 46, 0, 1, 1), # Bellevue City Center
        (47.6178, -122.2008, 46, 185, 44, 1, 1, 0), # Lincoln Square Bellevue
        (47.6148, -122.1985, 44, 175, 42, 0, 1, 0), # Skyline Tower Bellevue
        (47.6192, -122.1965, 42, 160, 42, 3, 1, 0), # Amazon Bellevue 600
    ]
    seen = set()
    for lat, lon, w, h, d, st, sb, sp in heroes:
        x, z = latlon_to_world(lat, lon)
        seen.add((int(x // 52), int(z // 52)))
        buildings.append([x, z, w, h, d, st, sb, sp])

    # High-rise urban districts
    clusters = [
        (47.608, -122.334, 0.016, 0.013, 85, 62, 215), # Downtown Seattle & Belltown
        (47.622, -122.337, 0.011, 0.011, 34, 48, 130), # South Lake Union
        (47.616, -122.200, 0.012, 0.012, 46, 55, 168), # Downtown Bellevue
        (47.674, -122.125, 0.014, 0.016, 26, 34, 78),  # Redmond Town Center & Campus
        (47.561, -122.386, 0.013, 0.011, 18, 30, 65),  # West Seattle Junction
        (47.821, -122.315, 0.013, 0.015, 22, 32, 72),  # Lynnwood City Center
        (47.381, -122.235, 0.012, 0.015, 20, 30, 62),  # Kent Station / Valley
        (47.661, -122.313, 0.009, 0.010, 20, 42, 102), # University District
    ]
    for clat, clon, slat, slon, cnt, hmin, hmax in clusters:
        for _ in range(cnt):
            lat = clat + rng.gauss(0, slat * 0.45)
            lon = clon + rng.gauss(0, slon * 0.45)
            x, z = latlon_to_world(lat, lon)
            if sample_h(heights, x, z) <= 2.5:
                continue
            cell = (int(x // 52), int(z // 52))
            if cell in seen:
                continue
            seen.add(cell)
            h = round(rng.uniform(hmin, hmax), 1)
            w = round(rng.uniform(30, 52), 1)
            d = round(rng.uniform(28, 48), 1)
            st = rng.randint(0, 3)
            sb = 1 if h > 95.0 else 0
            sp = 1 if h > 165.0 and rng.random() < 0.45 else 0
            buildings.append([x, z, w, h, d, st, sb, sp])

    # Low-rise urban/suburban neighborhood blocks filling the metro fabric
    lowrise = []
    neighborhoods = [
        (47.625, -122.320, 0.025, 0.020, 85),  # Capitol Hill / First Hill
        (47.635, -122.357, 0.020, 0.018, 60),  # Queen Anne / Interbay
        (47.668, -122.380, 0.022, 0.022, 65),  # Ballard / Fremont
        (47.555, -122.382, 0.032, 0.022, 70),  # West Seattle
        (47.555, -122.295, 0.035, 0.025, 70),  # Beacon Hill / Rainier Valley
        (47.615, -122.170, 0.035, 0.035, 90),  # Bellevue / Kirkland / Crossroads
        (47.675, -122.130, 0.030, 0.030, 65),  # Redmond / Overlake
        (47.765, -122.325, 0.045, 0.035, 80),  # Shoreline / Edmonds / Lynnwood
        (47.460, -122.260, 0.045, 0.035, 80),  # Tukwila / Renton / Kent
    ]
    for clat, clon, slat, slon, cnt in neighborhoods:
        for _ in range(cnt):
            lat = clat + rng.gauss(0, slat * 0.55)
            lon = clon + rng.gauss(0, slon * 0.55)
            x, z = latlon_to_world(lat, lon)
            if abs(x) > ARENA_W * 0.48 or abs(z) > ARENA_H * 0.48:
                continue
            if sample_h(heights, x, z) <= 3.0:
                continue
            cell = (int(x // 68), int(z // 68))
            if cell in seen:
                continue
            seen.add(cell)
            w = round(rng.uniform(34, 64), 1)
            d = round(rng.uniform(30, 58), 1)
            h = round(rng.uniform(14, 34), 1)
            lowrise.append([x, z, w, h, d, rng.randint(0, 3)])

    return buildings, lowrise

def main():
    os.makedirs("game/maps/seattle", exist_ok=True)
    print(f"Fetching {GRID}x{GRID} real AWS Terrarium DEM tiles for Greater Seattle...")
    heights = fetch_terrarium_heightmap()
    buildings, lowrise = build_seattle_skylines(heights)
    out = {
        "id": "seattle",
        "arena_w": ARENA_W,
        "arena_h": ARENA_H,
        "grid": GRID,
        "heights": heights,
        "buildings": buildings,
        "lowrise": lowrise,
    }
    path = "game/maps/seattle/seattle_data.json"
    with open(path, "w") as f:
        json.dump(out, f)
    print(f"Wrote {path}: {os.path.getsize(path) / 1024:.1f} KB | {GRID}x{GRID} DEM | {len(buildings)} towers | {len(lowrise)} neighborhood blocks")

if __name__ == "__main__":
    main()
