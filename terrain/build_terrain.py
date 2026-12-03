"""Crop Aleph's AWS DEM to a meter-scale Big Sur Godot terrain GLB.
Run with Aleph's existing venv Python. No imagery, OSM, or new dependencies.
"""
import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).parent
CAP = ROOT / "aleph-20261105T172426Z-6lo9tjxg"
BBOX = (36.290, -121.975, 36.405, -121.835)  # south, west, north, east
STEP = 2  # DEM pixels: ~31 m on the ground
SKIRT_M = 500  # schematic taper outside the DEM; leaves mapped coordinates intact
R = 6378137.0


def merc(lat, lon):
    return R * math.radians(lon), R * math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))


def main():
    manifest = json.loads((CAP / "manifest.json").read_text())
    assert manifest["state"] == "complete" and manifest["options"]["include"] == ["terrain"]
    img = Image.open(CAP / "terrain.tif")
    tie = img.tag_v2[33922]
    px = img.tag_v2[33550][0]
    assert img.mode == "I" and img.tag_v2[42113] == "-32768" and px > 0
    south, west, north, east = BBOX
    mx0, my0 = merc(south, west)
    mx1, my1 = merc(north, east)
    col0 = round((mx0 - tie[3]) / px)
    col1 = round((mx1 - tie[3]) / px)
    row0 = round((tie[4] - my1) / px)
    row1 = round((tie[4] - my0) / px)
    assert 0 <= col0 < col1 < img.width and 0 <= row0 < row1 < img.height
    cols = np.arange(col0, col1 + 1, STEP, dtype=np.int32)
    rows = np.arange(row0, row1 + 1, STEP, dtype=np.int32)
    # Native pixels only: sample aligned source values, never interpolate nodata.
    raw = np.asarray(img, dtype=np.int16)[np.ix_(rows, cols)]
    assert raw.min() != -32768 and np.all(raw != -32768)
    h = np.where(raw <= 1, 0, raw).astype(np.float32)  # source encodes open water as +1 m in some tiles
    latmid = (north + south) / 2
    ground_scale = math.cos(math.radians(latmid))
    x = ((cols - cols[0]) * px * ground_scale).astype(np.float32)
    z = ((rows - rows[0]) * px * ground_scale).astype(np.float32)
    x -= (x[-1] + x[0]) / 2
    z -= (z[-1] + z[0]) / 2
    H, W = h.shape
    xx, zz = np.meshgrid(x, z)
    positions = np.stack((xx, h, zz), axis=-1).astype('<f4').reshape(-1, 3)
    # Up-facing winding in Godot's +Y-up, +X-east, +Z-south coordinate system.
    idx = np.arange(H * W, dtype=np.uint32).reshape(H, W)
    a, b, c, d = idx[:-1, :-1], idx[:-1, 1:], idx[1:, :-1], idx[1:, 1:]
    faces = np.stack((a, c, b, b, c, d), axis=-1).astype('<u4').reshape(-1)
    dz, dx = np.gradient(h, float(z[1] - z[0]), float(x[1] - x[0]))
    normals = np.stack((-dx, np.ones_like(h), -dz), axis=-1)
    normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
    normals = normals.astype('<f4').reshape(-1, 3)
    # Simple reusable vertex tint, not satellite imagery or a phototexture.
    knots = np.array([0, 1, 150, 450, 800, 1200], dtype=np.float32)
    palette = np.array([[25, 87, 116], [53, 91, 61], [85, 119, 70],
                        [124, 119, 86], [151, 137, 116], [190, 178, 157]], dtype=np.float32)
    colors = np.stack([np.interp(h, knots, palette[:, i]) for i in range(3)], axis=-1).astype('u1')
    rgba = np.concatenate((colors, np.full((H, W, 1), 255, dtype='u1')), axis=-1).reshape(-1, 4)

    # Share the DEM boundary vertices: one outward ring, no seam or interior reindexing.
    boundary = np.r_[idx[0, :], idx[1:, -1], idx[-1, -2::-1], idx[-2:0:-1, 0]]
    outer = positions[boundary].copy()
    shift_x = np.where(np.isclose(np.abs(outer[:, 0]), abs(x[-1])), np.sign(outer[:, 0]), 0)
    shift_z = np.where(np.isclose(np.abs(outer[:, 2]), abs(z[-1])), np.sign(outer[:, 2]), 0)
    outer[:, 0] += shift_x * SKIRT_M
    outer[:, 2] += shift_z * SKIRT_M
    outer[:, 1] = 0
    outer_normals = np.stack((shift_x * positions[boundary, 1] / SKIRT_M,
                              np.ones(len(boundary)), shift_z * positions[boundary, 1] / SKIRT_M), axis=-1)
    outer_normals /= np.linalg.norm(outer_normals, axis=-1, keepdims=True)
    positions = np.concatenate((positions, outer.astype('<f4')))
    normals = np.concatenate((normals, outer_normals.astype('<f4')))
    rgba = np.concatenate((rgba, np.tile(np.array([25, 87, 116, 255], dtype='u1'), (len(boundary), 1))))
    nxt = np.roll(boundary, -1)
    outer_idx = H * W + np.arange(len(boundary), dtype=np.uint32)
    faces = np.concatenate((faces, np.stack((boundary, nxt, outer_idx,
                                             nxt, np.roll(outer_idx, -1), outer_idx), axis=-1).astype('<u4').reshape(-1)))

    blobs = [positions.tobytes(), normals.tobytes(), rgba.tobytes(), faces.tobytes()]
    offsets = []
    binary = bytearray()
    for blob in blobs:
        offsets.append(len(binary))
        binary.extend(blob)
        binary.extend(b'\0' * (-len(binary) % 4))
    views = [{"buffer": 0, "byteOffset": off, "byteLength": len(blob),
              "target": 34963 if i == 3 else 34962}
             for i, (off, blob) in enumerate(zip(offsets, blobs))]
    count = len(positions)
    accessors = [
        {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3",
         "min": positions.min(axis=0).tolist(), "max": positions.max(axis=0).tolist()},
        {"bufferView": 1, "componentType": 5126, "count": count, "type": "VEC3"},
        {"bufferView": 2, "componentType": 5121, "normalized": True, "count": count, "type": "VEC4"},
        {"bufferView": 3, "componentType": 5125, "count": len(faces), "type": "SCALAR",
         "min": [0], "max": [count - 1]},
    ]
    gltf = {"asset": {"version": "2.0", "generator": "Aleph AWS DEM + build_terrain.py"},
            "scene": 0, "scenes": [{"nodes": [0]}],
            "nodes": [{"name": "Big Sur / Bixby Creek terrain, meters", "mesh": 0}],
            "meshes": [{"name": "Big Sur coast terrain", "primitives": [{
                "attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2},
                "indices": 3, "material": 0, "mode": 4}]}],
            "materials": [{"name": "Elevation tint (no satellite imagery)", "doubleSided": True,
                           "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1],
                                                    "metallicFactor": 0, "roughnessFactor": 1}}],
            "buffers": [{"byteLength": len(binary)}], "bufferViews": views,
            "accessors": accessors}
    payload = json.dumps(gltf, separators=(',', ':')).encode()
    payload += b' ' * (-len(payload) % 4)
    glb = b'glTF' + struct.pack('<II', 2, 12 + 8 + len(payload) + 8 + len(binary))
    glb += struct.pack('<I4s', len(payload), b'JSON') + payload
    glb += struct.pack('<I4s', len(binary), b'BIN\0') + binary
    (ROOT / 'terrain.glb').write_bytes(glb)

    # Shaded-relief preview: intentionally illustrative, with explicit source labeling.
    light = np.clip((0.7 + 0.45 * (-dx) - 0.35 * dz) / np.sqrt(1 + dx * dx + dz * dz), 0.48, 1.1)
    rgb = np.clip(colors.astype(np.float32) * light[:, :, None], 0, 255).astype('u1')
    preview = Image.fromarray(rgb, 'RGB').resize((W * 2, H * 2), Image.Resampling.BILINEAR)
    canvas = Image.new('RGB', (preview.width, preview.height + 55), '#101d24')
    canvas.paste(preview, (0, 55))
    draw = ImageDraw.Draw(canvas)
    draw.text((12, 9), 'BIG SUR / BIXBY CREEK  |  AWS DEM shaded-relief preview', fill='white')
    draw.text((12, 29), 'N up  |  Pacific west  |  land altitude meters  |  sea flattened to 0', fill='#afc6c5')
    canvas.save(ROOT / 'preview.png')

    meta = {"place": "Big Sur coast and Bixby Creek, Monterey County, California",
            "requested_bbox_lat_lon": {"south": south, "west": west, "north": north, "east": east},
            "orientation": "+X east, +Y elevation, +Z south; mesh origin at horizontal center",
            "units": "meters; Godot 1 unit = 1 meter", "ground_scale_cos_latitude": ground_scale,
            "source_raster": str(CAP / 'terrain.tif'), "source_crs": "EPSG:3857",
            "source_pixel_size_projected_m": px, "source_nodata": -32768,
            "source_dem_elevation_min_max_m": [int(raw.min()), int(raw.max())],
            "grid": [W, H], "sample_step_source_pixels": STEP,
            "cropped_pixel_bounds_inclusive": [col0, row0, int(cols[-1]), int(rows[-1])],
            "actual_width_m": float(x[-1] - x[0]), "actual_depth_m": float(z[-1] - z[0]),
            "min_y_m": float(h.min()), "max_y_m": float(h.max()),
            "vertices": count, "triangles": int(len(faces) // 3),
            "skirt_width_m": SKIRT_M, "skirt_outer_y_m": 0,
            "mesh_width_m": float(positions[:, 0].max() - positions[:, 0].min()),
            "mesh_depth_m": float(positions[:, 2].max() - positions[:, 2].min()),
            "modification": "Source open-water pixels include negative bathymetry and a +1 m sentinel; all DEM values <=1 m flattened to sea-level y=0 (also flattens any 1-m land). Land above 1 m retains DEM altitude. 2-pixel native subsampling; no vertical exaggeration. Horizontal EPSG:3857 spacing corrected using cos(center latitude). A continuous 500 m schematic perimeter ring tapers DEM boundary heights to sea level; original sampled DEM positions and mapped overlay coordinates are unchanged.",
            "source_urls": [t['source_url'] for t in manifest['stages'][0]['results']],
            "attribution": "Terrain Tiles was accessed on 2026-11-05 from https://registry.opendata.aws/terrain-tiles/. United States 3DEP (formerly NED) and global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey. Global ETOPO1 terrain data U.S. National Oceanic and Atmospheric Administration (offshore source uncertain).",
            "attribution_reference": "https://github.com/tilezen/joerd/blob/master/docs/attribution.md",
            "aws_registry": "https://registry.opendata.aws/terrain-tiles/",
            "limitations": "Terrain-only blockout; the added perimeter is a schematic sea-level taper, not surveyed geography or additional DEM coverage. No roads, bridge, structures, imagery, coastline vector, or collision mesh. Source dataset mix per pixel and elevation accuracy not verified. Not for navigation."}
    (ROOT / 'metadata.json').write_text(json.dumps(meta, indent=2) + '\n')
    # Runnable self-check: GLB layout, extents, face count, and winding.
    assert struct.unpack_from('<I', glb, 8)[0] == len(glb)
    assert positions[:, 1].min() == 0 and np.allclose(positions[:, 0].min(), -positions[:, 0].max())
    assert np.allclose(positions[:, 2].min(), -positions[:, 2].max())
    assert len(faces) == 6 * ((W - 1) * (H - 1) + len(boundary))
    assert np.cross(positions[faces[1]] - positions[faces[0]],
                    positions[faces[2]] - positions[faces[0]])[1] > 0
    # The sampled DEM grid must be byte-for-byte identical after adding the skirt.
    interior = np.stack((xx, h, zz), axis=-1).astype('<f4').reshape(-1, 3)
    assert np.array_equal(positions[:H * W], interior)
    boundary = np.r_[idx[0, :], idx[1:, -1], idx[-1, -2::-1], idx[-2:0:-1, 0]]
    ring = positions[H * W:]
    assert len(ring) == len(boundary) and np.max(np.abs(ring[:, 1])) <= 1
    assert np.all(np.abs(ring[:, [0, 2]]) >= np.abs(positions[boundary][:, [0, 2]]))
    seam = np.stack((boundary, np.roll(boundary, -1), H * W + np.arange(len(boundary))), axis=-1)
    skirt_faces = faces[6 * (W - 1) * (H - 1):].reshape(-1, 3)
    assert np.array_equal(skirt_faces[::2], seam)
    assert np.array_equal(skirt_faces[1::2], np.stack((seam[:, 1], np.roll(seam[:, 2], -1), seam[:, 2]), axis=-1))
    assert np.all(np.cross(positions[skirt_faces[:, 1]] - positions[skirt_faces[:, 0]],
                           positions[skirt_faces[:, 2]] - positions[skirt_faces[:, 0]])[:, 1] > 0)
    print(json.dumps({k: meta[k] for k in ('grid', 'vertices', 'triangles', 'actual_width_m',
                                        'actual_depth_m', 'min_y_m', 'max_y_m')}))


if __name__ == '__main__':
    main()
