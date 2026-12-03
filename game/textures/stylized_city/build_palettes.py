"""Local-only city-wide color statistics; never reproduces atlas positions or detail."""
from pathlib import Path
from PIL import Image
import hashlib
import json

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).with_name('palettes.json')
result = {}

def rgb_to_hsv(r, g, b):
    rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
    mx = max(rf, gf, bf)
    mn = min(rf, gf, bf)
    df = mx - mn
    if df == 0:
        h = 0.0
    elif mx == rf:
        h = (60.0 * ((gf - bf) / df) + 360.0) % 360.0
    elif mx == gf:
        h = (60.0 * ((bf - rf) / df) + 120.0) % 360.0
    else:
        h = (60.0 * ((rf - gf) / df) + 240.0) % 360.0
    s = 0.0 if mx == 0 else df / mx
    v = mx
    return h, s, v

for city in ('new_york', 'tokyo', 'chicago'):
    files = sorted((ROOT / 'maps' / city).glob('city_*.jpg'))
    assert files, city
    pixels = []
    veg_pixels = []
    for file in files:
        with Image.open(file) as image:
            image = image.convert('RGB').resize((32, 32), Image.Resampling.BOX)
            for r, g, b in image.getdata():
                luminance = (r + g + b) / 3
                # Reject dark, near-black atlas padding
                if luminance < 25 or luminance > 245:
                    continue

                # Excess Green Index: ExG = (2G - R - B) / (R + G + B)
                rgb_sum = r + g + b
                exg = (2.0 * g - r - b) / max(rgb_sum, 1.0)
                h, s, v = rgb_to_hsv(r, g, b)

                # HSV foliage hue [65°, 165°] & saturation >= 0.18 filter
                if exg >= 0.05 and 65.0 <= h <= 165.0 and s >= 0.18 and v >= 0.12:
                    veg_pixels.append((r, g, b))

                # Shadow lifting: L_lifted = 155 * (L / 155)^0.55 for deep canyon shadows
                if luminance < 155:
                    l_lifted = 155.0 * ((luminance / 155.0) ** 0.55)
                    scale = l_lifted / max(luminance, 1.0)
                    r_lift = min(255, max(0, round(r * scale)))
                    g_lift = min(255, max(0, round(g * scale)))
                    b_lift = min(255, max(0, round(b * scale)))
                    # Neutralize blue skylight cast in deep shadows
                    if b_lift > r_lift:
                        shadow_depth = (155.0 - luminance) / 155.0
                        neutral_adj = round(0.35 * shadow_depth * (b_lift - r_lift))
                        b_lift = max(0, b_lift - neutral_adj)
                        r_lift = min(255, r_lift + neutral_adj // 2)
                else:
                    l_lifted = luminance
                    r_lift, g_lift, b_lift = r, g, b

                # Normalize brightness to avoid copying photographed illumination
                pixels.append(tuple(max(0, min(255, round(c * 160 / max(l_lifted, 1.0)))) for c in (r_lift, g_lift, b_lift)))

    assert len(pixels) >= 1000
    sample = Image.new('RGB', (len(pixels), 1))
    sample.putdata(pixels)
    quantized = sample.quantize(colors=8, method=Image.Quantize.MEDIANCUT)
    counts = sorted(quantized.getcolors(), reverse=True)
    palette = quantized.getpalette()
    colors = [palette[index * 3:index * 3 + 3] for _, index in counts]

    # Extract representative vegetation colors
    if len(veg_pixels) >= 16:
        veg_sample = Image.new('RGB', (len(veg_pixels), 1))
        veg_sample.putdata(veg_pixels)
        v_quantized = veg_sample.quantize(colors=4, method=Image.Quantize.MEDIANCUT)
        v_counts = sorted(v_quantized.getcolors(), reverse=True)
        v_palette = v_quantized.getpalette()
        veg_colors = [v_palette[index * 3:index * 3 + 3] for _, index in v_counts]
    else:
        veg_colors = [[56, 115, 46], [42, 92, 38], [72, 138, 58], [34, 76, 30]]

    result[city] = {
        'colors': colors,
        'vegetation': veg_colors,
        'atlas_count': len(files),
        'sample_count': len(pixels),
        'veg_sample_count': len(veg_pixels),
        'glb_sha256': hashlib.file_digest((ROOT / 'maps' / city / 'city.glb').open('rb'), 'sha256').hexdigest()
    }

OUT.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
# A preloaded GDScript resource is included in Godot exports; raw JSON is metadata.
script = (
    'extends RefCounted\n\n'
    'const COLORS := ' + json.dumps({city: data['colors'] for city, data in result.items()}, indent=2) + '\n\n'
    'const VEGETATION := ' + json.dumps({city: data['vegetation'] for city, data in result.items()}, indent=2) + '\n\n'
    'const VEGETATION_COLORS := VEGETATION\n'
)
OUT.with_name('palettes.gd').write_text(script, encoding='utf-8')
print('Wrote', OUT)
