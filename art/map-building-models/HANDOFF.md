# Map building models — commit handoff

**Status:** Asset kit built and verified. Nothing was copied into the game, staged, committed, or pushed by this work. This handoff covers the building kit only, not the separate lighting, UI, or gameplay work in the checkout.

- **Source kit (outside Git):** `C:/Users/Noah/Documents/Crafty Codes/3D Game Dev/evaluation-artifacts/map-building-models`
- **Target repo:** `C:/Users/Noah/Documents/Crafty Codes/3D Game Dev/evaluation-artifacts/flight-race`
- **Observed checkout:** `main` at `b0a821112eec73db7a163b127d6b55a3286d96d5`, with an empty index and unrelated local changes, including lighting, combat, and UI. Recheck on arrival; do not stage, stash, reset, or discard someone else's work.

## What was done and verified

- Inspected the Big Sur mapped overlay, Seattle's row-driven visual batches, and the Alpine Canyons/Pacific Archipelago procedural landmarks. Made 38 base models and 19 optional LOD1s, including a bespoke Space Needle, both Seattle stadiums, airport/industrial buildings, hangars, Alpine observatory and dam buildings, and the Pacific offshore platform. See the replacement table and offsets in the source kit's `README.md`.
- `building-library.glb` is the runtime mesh source: 57 named meshes sharing one embedded atlas and material. The meshes overlap at the origin by design; extract the named mesh resources and instance them, not the whole scene. `building-library.blend` is the editable source, and `glb/` contains standalone exports. `preview/` contains individual boards and the matched Seattle comparison.
- Blender 5.1.2 exported the kit. `python review.py` loaded all 57 GLBs on Godot 4.7.1 Compatibility / RX 7800 XT and checked the mesh counts, material/atlas bindings, and bounds. The handoff pass rechecked all file hashes against `verification.json`. Combined GLB SHA-256: `7804676a058a2714d8c3b6a0b8179dd312e40913522de9a91d1f0623293a1994`.
- `python fit_seattle.py` produced fits for 219 towers and 584 low-rise buildings, with 84 setbacks and 13 spires. `python review_seattle.py` rendered the real Seattle generator in a disposable project: `SEATTLE_MAP_REVIEW_OK placements=900 batches=18 collider_boxes=219`, plus the Space Needle rendered separately. Evidence: `preview/seattle-map-comparison.png` and `seattle-review.log` in the source kit. This is not live-game integration, LOD transition, or multiplayer FPS validation.
- `python fit_bigsur.py` enumerated all 169 mapped buildings and flagged 100 for manual review. None of those fits have placement approval. Alpine and Pacific one-offs were imported and rendered as assets; their map placements were not tested.

## Recommended first commit: asset kit only

Keep the deliverables outside `game/` so the current all-resources Godot export doesn't package unused content. Commit only the combined GLB, editable Blender source, and this handoff. The original source kit still contains the standalone exports, fit reports, generator/QA scripts, and previews, so don't duplicate them in this commit. If the other agent is on another machine, transfer these files and the source kit's `README.md` first; the local paths alone won't work there.

Git Bash on the same machine, **for the receiving agent**, after checking `git status --short --branch` and confirming the index is empty and the proposed destination does not already exist:

```bash
cd 'C:/Users/Noah/Documents/Crafty Codes/3D Game Dev/evaluation-artifacts/flight-race' &&
SRC='../map-building-models' && DST='art/map-building-models' &&
test -z "$(git diff --cached --name-only)" && test ! -e "$DST" &&
mkdir -p "$DST" &&
cp "$SRC/building-library.glb" "$SRC/building-library.blend" "$SRC/HANDOFF.md" "$DST/" &&
cmp "$SRC/building-library.glb" "$DST/building-library.glb" &&
cmp "$SRC/building-library.blend" "$DST/building-library.blend" &&
git add -- "$DST/building-library.glb" "$DST/building-library.blend" "$DST/HANDOFF.md" &&
git diff --cached --check && git diff --cached --name-status
```

Expect exactly three additions under `art/map-building-models/`. If anything else is staged, stop. Otherwise `git commit -m "Add map building and landmark model library"`, then verify with `git show --format=oneline --name-status HEAD`. Do not push unless separately authorized.

## If the requested commit must also replace buildings in-game

Make that a separate commit. Start with Seattle in `game/procedural_maps.gd::_build_seattle()`: port the render-only batching demonstrated by `review_seattle.py`, reuse the existing ground heights, site transforms and style flags, and leave `BuildingColliders` and the Space Needle collider intact. Preserve the original visuals until all expected meshes are loaded; don't add a collider per mesh or a separate node per repeated building. Use the source kit's `README.md` for the remaining landmark offsets. For Big Sur, preserve the combined road/trail surfaces in `game/terrain/details.glb` and retain the original extrusion where a replacement fit has not been checked. Keep upstream OpenStreetMap attribution with any committed derived footprints. Do not include captured imagery or unrelated map data. Before claiming an integration commit is ready, run actual map imports, check clearance/collider preservation and perform matched in-game flybys; measure host frame times separately if enabling the replacement meshes by default.
