"""Deterministic, seamless grayscale material maps for OSM road/trail/wall/roof.
Generated maps are original; the Godot shader retains each GLB's material color.
"""
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).parent
SIZE = 256

def noise(cells: int, seed: int) -> np.ndarray:
    lattice = np.random.default_rng(seed).random((cells, cells))
    coords = np.arange(SIZE) * cells / SIZE
    integer = np.floor(coords).astype(int)
    blend = coords - integer
    blend = blend * blend * (3 - 2 * blend)
    a, b = integer % cells, (integer + 1) % cells
    return (lattice[np.ix_(a, a)] * (1-blend[:,None]) * (1-blend[None,:]) +
            lattice[np.ix_(b, a)] * blend[:,None] * (1-blend[None,:]) +
            lattice[np.ix_(a, b)] * (1-blend[:,None]) * blend[None,:] +
            lattice[np.ix_(b, b)] * blend[:,None] * blend[None,:])

coarse, fine = noise(8, 7), noise(32, 11)
rows, cols = np.indices((SIZE, SIZE))
materials = {
    'road': 0.43 + 0.40*coarse + 0.16*fine,
    'trail': 0.43 + 0.32*noise(6, 17) + 0.23*noise(48, 23),
    'wall': 0.55 + 0.23*noise(5, 31) + 0.18*noise(40, 37),
    'roof': (0.50 + 0.24*noise(10, 41) + 0.18*noise(40, 43)) *
            np.where((rows % 32 < 2) | ((cols + (rows//32 % 2)*32) % 64 < 2), 0.72, 1.0),
}
for name, values in materials.items():
    pixels = np.clip(values*255, 0, 255).astype('uint8')
    assert pixels.max() - pixels.min() > 40 and pixels.shape == (SIZE, SIZE)
    Image.fromarray(pixels, 'L').save(OUT / (name + '.png'))
    print(name, int(pixels.min()), int(pixels.max()))
