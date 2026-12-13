# Water for Blender

A port of the ocean shader (`../water.gdshader`) to Blender (the file is saved with Blender 5.3), for renders and animations: the same Gerstner waves, colors, foam and light, built with geometry nodes and a shader node group. Works with Cycles and EEVEE.

![The demo scene rendered with Cycles](blender_render.jpg)

This folder has a `.gdignore`, so Godot skips it: you don't need it in your game project.

## Quick start

`ocean_water.blend` has the water and a demo scene (island, boat, rocks, sun, camera): open it and render, or press play to see the waves move.

To use the water in your own file:

1. **File > Append**, pick `ocean_water.blend`, then `Object > OceanWater` (it brings its node groups and material along). Or append only `NodeTree > OceanWater Waves` and `Material > OceanWater`, add a Geometry Nodes modifier to any mesh object and pick `OceanWater Waves`.
2. In the modifier panel set **Sea Floor** to the terrain under the water (an island, the sea bed). Without it the sea is all deep water.
3. Optional: **Calm Zone** (an empty: the waves get lower inside its X/Y scale) and **Floating Objects** (a collection: boats and rocks get a foam line where they touch the water).
4. Colors, foam and light are on the `OceanWater Surface` node of the material, grouped in panels like the Godot inspector. Set **Sun Direction** to the direction your sun shines from (the Z axis of the sun lamp).
5. Press play: the waves follow the scene time.

## What maps to what

Godot is Y-up, Blender is Z-up: Godot (x, z) on the sea is Blender (x, y).

| Godot | Blender |
|---|---|
| `waves` of `OceanWater` (direction, wavelength, height, steepness) | Wave 1-5 panels of the modifier. Same defaults (Lively). |
| `vertex()`: `wave_offset()`, `calm_factor()` | Geometry nodes `OceanWater Waves`: a grid moved by the waves. |
| `wave_normal()`: squeeze, rise | Stored on the mesh as `ocean_squeeze`, `ocean_rise`, read by the material. |
| Depth buffer: depth of the water, shore, beach | A ray down to the Sea Floor: `ocean_depth`, `ocean_flat_floor`. |
| Contact foam on objects | Distance to the Floating Objects: `ocean_contact`. Along the beach it uses the depth, like Godot. |
| `CalmZone` | Calm Zone empty: location and X/Y scale (one zone). |
| Shader parameters | Inputs of `OceanWater Surface`, same names and defaults. |
| `TIME` | Scene time, stored as `ocean_time`; Time Scale and Time Offset in the modifier. |
| Foam texture (cellular `NoiseTexture2D`) | Voronoi (F1) texture. |
| Ripple normal map | Two scrolling noise textures. |

The floor seen through the water is a Transparent BSDF tinted like in Godot, so in Cycles it is really rendered behind the surface. In EEVEE the material uses the Blended render method.

## Not ported

These rely on Godot scripts or on the screen texture: wakes (`WaterTrail`), lingering crest foam (`crest_foam_memory`), splashes, the boat hull mask, the underside seen from below, the underwater look, and the ripples bending the floor. Instead of the ring grid that follows the camera, the water is one grid, **Size** x **Size** meters: raise **Resolution** for close-ups, lower it for speed.

## Credit

CC BY 4.0, like the rest of the water: credit BuldiDev, linking [github.com/BuldiDev/buldidev-godot-kit](https://github.com/BuldiDev/buldidev-godot-kit).
