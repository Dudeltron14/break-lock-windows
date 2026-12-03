# Race aircraft — original low-poly GLBs

Drop these files into the game's `res://planes/` directory. Godot forward is **−Z**, up is **+Y**, units are metres, with the aircraft origin near its centre. Geometry and colours are original, with no borrowed logos, markings, textures, or source meshes. They are unrigged static visuals; the game's flight controller and collisions remain separate.

| File | Silhouette / reference | Reference dimensions (span × height × length) | Exported bounds (X × Y × Z) | Triangles |
|---|---|---|---|---:|
| `trainer.glb` | Straight high wing, propeller, fixed gear; Cessna Skyhawk 172 | 11.00 × 2.72 × 8.28 m | 5.50 × 1.36 × 4.14 m | 274 |
| `swept.glb` | Swept wings, separate tailplanes, bubble canopy; North American F-86A Sabre | 37 ft 1 in × 14 ft 8 in × 37 ft 6 in (≈11.30 × 4.47 × 11.43 m) | 5.65 × 2.235 × 5.715 m | 288 |
| `delta.glb` | Wide tailless delta wing, needle nose, vertical fin; Dassault Mirage 2000-5 | 9.1 × 5.2 × 14.3 m | 4.55 × 2.61 × 7.15 m | 256 |

The shapes are stylized race craft inspired by planform categories, **not replicas or flight-physics specifications**. The delta's 2.61 m measured height differs 0.01 m from the nominal half-height due to its modeled body underside. The F-86A foot/inch conversions are rounded to centimetres.

## Primary specification sources

- Textron Aviation, [Cessna Skyhawk product card](https://cessna.txtav.com/-/media/cessna/files/product-cards/piston/skyhawk_product_card.pdf): 36 ft 1 in (11.00 m) wingspan, 8 ft 11 in (2.72 m) height, 27 ft 2 in (8.28 m) length; manufacturer identifies it as a flight trainer.
- National Museum of the U.S. Air Force, [North American F-86A Sabre fact sheet](https://www.nationalmuseum.af.mil/Visit/Museum-Exhibits/Fact-Sheets/Display/Article/196118/north-american-f-86a-sabre/): 37 ft 1 in span, 14 ft 8 in height, 37 ft 6 in length; identifies the type as a swept-wing fighter.
- Dassault Aviation, [Welcome Aboard 2014–2015 (PDF)](https://www.dassault-aviation.com/wp-content/blogs.dir/2/files/2015/05/BAT_DAS_61_BAB_VA_BD.pdf): Mirage 2000-5 wingspan 9.1 m, height 5.2 m, length 14.3 m. The stylized delta planform and no horizontal tail are intentional design choices.

## Rebuild and verification

Blender 5.1.2 was used. Run from any working directory:

```bash
"C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python "C:/Users/Noah/Documents/Crafty Codes/3D Game Dev/evaluation-artifacts/flight-race/planes/build_planes.py"
```

`build_planes.py` exports all three GLBs, clears the scene, **reimports each GLB in Blender**, checks measured bounds, checks frontmost nose direction and fewer than 500 triangles per aircraft. The Blender-native authoring conversion `(x, y, z) → (x, −z, y)` and glTF exporter `export_yup=True` place the models in Godot's X-right/Y-up/−Z-forward convention. The colour materials are embedded in GLB and require no external texture dependencies. There are no animations, rigs, cockpit internals, landing-gear mechanisms, or collision meshes.
