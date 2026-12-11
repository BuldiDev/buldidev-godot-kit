# Water

Stylized ocean for Godot 4.7: Gerstner waves, calm zones near the coast, floating objects with foam wakes and an underwater look with light shafts, caustics and floating specks. From the game I'm working on.

![Water demo: the island with its shore foam, floating objects and the boat's wake](screenshot.jpg)

**Download:** `water-x.y.z.zip` in [Releases](https://github.com/BuldiDev/buldidev-godot-kit/releases) has the files the water needs plus the demo scene (no images). Extract it in your project root.

**Demo:** open `demo/demo.tscn` and press F6. The camera flies over the water, dives and swims over the sea floor.

## Contents

1. [Quick start](#1-quick-start)
2. [Waves and grid](#2-waves-and-grid)
3. [Color, foam and light](#3-color-foam-and-light)
4. [Calm zones](#4-calm-zones)
5. [Floating objects](#5-floating-objects)
6. [Underwater](#6-underwater)
7. [The demo scene](#7-the-demo-scene)
8. [Settings](#8-settings)
9. [Notes and performance](#9-notes-and-performance)
10. [Files](#10-files)
11. [Credit](#11-credit)

---

## 1. Quick start

1. Copy `shaders/water/` to the same path in your project (or extract the release zip in the project root). If you move it, fix the paths in the `.tscn` files.
2. Add `water.tscn` to your scene and set `sun` to your `DirectionalLight3D`.
3. Add `calm_zone/calm_zone.tscn` where you want calm water.
4. For the underwater look, add `underwater/underwater.tscn` and set `water`.

Works with Forward+, Mobile and Compatibility. The underwater light shafts need Forward+.

[↑ Contents](#contents)

## 2. Waves and grid

- **Waves**: `water.gd` adds up to 8 Gerstner waves. The shader moves the vertices with the same math `get_height()` uses on the CPU, so floating objects match what you see.
- **Grid**: square rings around the camera, dense close and coarser far away, plus a flat border out to the horizon. Rings blend into each other, so there are no seams or popping.

[↑ Contents](#contents)

## 3. Color, foam and light

- **Color**: the depth buffer tells how much water the camera looks through. Shallow is turquoise, deep is blue, with soft blotches so the open sea isn't one flat color.
- **Clear water**: the floor shows through for several meters, bent a little by the ripples and tinted more and more with the water color as it gets deeper.
- **Foam**: on crests that fold over, small specks scattered over the whole sea in loose clumps, a wide broken band along the shore that reaches further when a crest passes, around objects touching the water and in the wakes of moving objects.
- **Lingering foam** (optional, `crest_foam_linger`): the foam of a folding crest stays on the water after the crest has passed and thins out into smaller and smaller patches. It stays with the water, not with the crest, and doesn't slide when the camera moves.
- **Light**: crest glow toward the sun, sky reflection, sharp sun glint, sparkles from a scrolling normal map.
- **From below**: rippled surface, the world above bent inside Snell's window, the water mirrored outside it, crest foam and wakes as pale patches.

![The boat and its wake seen from below, inside Snell's window](from_below.jpg)

### Lingering foam

Set `crest_foam_linger` on the water node (seconds, 0 = off; the demo uses 3). A texture around the camera (`crest_foam_area` meters, `crest_foam_resolution` texels per side) remembers where crests folded: every frame it spreads a little, fades, and takes the crests folding right now (`crest_foam_memory.gdshader`). The water uses it as the amount of crest foam, so as it fades the foam breaks into smaller cells instead of turning grey. Past the edge of the square foam is only on the folding crests; the edge fades out, so it doesn't show.

[↑ Contents](#contents)

## 4. Calm zones

![Calm zone around the island: flat water and a broken foam band near the shore, full waves outside](calm_zone.jpg)

Each `CalmZone` is a disc; scale it on X and Z for an ellipse. `water.gd` sends them to the shader every frame and the waves shrink inside. Where zones overlap the calmest wins, so a few of them can follow a coastline. The green disc only shows in the editor.

[↑ Contents](#contents)

## 5. Floating objects

Read the water height every physics tick:

```gdscript
var h: float = $Water.get_height(global_position)
```

`demo/floater.gd` is a full example: it follows the height, tilts with the slope and gets cheaper far from the camera:

- it reads the water in `_physics_process` (60 Hz) and moves towards it in `_process`, so it stays smooth on 144 Hz screens without reading the water more often;
- beyond `far_distance` it reads the water once every `far_every` ticks and stops tilting;
- `get_height()` uses 2 steps instead of 6;
- floaters start their tick count at random, so the far ones don't all read the water on the same tick.

### Wakes

Add a `Node3D` with `water_trail.gd` (`WaterTrail`) under anything that moves, at its stern. While it moves it drops a point every `spacing` meters; `water.gd` sends the points to the shader, which draws foam along them: two sharp arms on the sides and churned, lighter water in the middle, widening and breaking up as it ages. No textures or particles. The demo boat (`demo/boat.gd`) sails in a circle with one.

![The demo boat's wake along the island's shore foam](wake.jpg)

[↑ Contents](#contents)

## 6. Underwater

![Underwater: light shafts from the sun, floating specks, caustics on the sand](underwater.jpg)

`underwater/underwater.tscn` switches the camera to an underwater environment when it goes below the surface:

- **Light shafts**: volumetric fog columns leaning along the sun. They come in brighter and darker patches, flicker, and get weaker with a low or dim sun.
- **Depth color**: deep blue fog that swallows things in the distance and glows towards the sun. The deeper the camera, the darker the fog, the background and the surface seen from below.
- **Blue sunlight**: while the camera is below, the sun's color is multiplied by `light_tint` (water soaks up red first); back above it goes back.
- **Specks**: plain billboard particles, soft round dots floating in the water, mostly light cyan and a few dark. They fade out with the distance before they get smaller than a pixel, so they don't flicker (`speck.gdshader`).
- **Vignette**: darker screen edges.

It works in the editor too: move the editor camera below the surface. Before the scene is saved it puts back everything it changed, so nothing ends up in the scene file. It uses a copy of `environment`, never the resource itself.

For sharp shafts raise the volumetric fog resolution in Project Settings > Rendering > Environment > Volumetric Fog (the demo uses `volume_size` 128 and `volume_depth` 96). Caustics on the sea floor come from `demo/sand.gdshader`: a moving net of lines computed in the shader (no texture), projected along the sun direction, fading with depth and added as emission. To use them on your terrain, copy the caustic lines from its `fragment()`.

[↑ Contents](#contents)

## 7. The demo scene

- A sand island and sea floor (Godot primitives) with caustics and seaweed patches (`demo/sand.gdshader`), and a calm zone around the island.
- Lingering crest foam on (3 s).
- A crate, a barrel and a buoy floating in the calm zone.
- A boat sailing around the island, leaving a wake.
- An `AnimationPlayer` flying the camera above and below the water.

[↑ Contents](#contents)

## 8. Settings

**OceanWater** (`water.gd`)

| Property | |
|---|---|
| `sea_state` | Calm, Lively or Rough: sets `waves` in one go. Custom keeps your own. |
| `waves` | Up to 8: `x` direction (deg), `y` wavelength (m), `z` height (m), `w` steepness 0-1. Keep total steepness under 1. |
| `finest_step`, `cells_per_level`, `levels` | Grid density and ring count. `set_grid()` changes them at runtime. |
| `horizon_distance` | How far the flat border goes. |
| `sun` | Light used for glint, sparkles, crest glow and the underwater shafts. |
| `animate_in_editor` | Waves move in the editor too. |
| `crest_foam_linger` | Seconds crest foam stays on the water after the crest has passed (0 = off). |
| `crest_foam_area`, `crest_foam_resolution` | Side of the square around the camera where foam lingers (m) and its texels per side. |
| `set_hull()` | Hides the water inside a boat hull. |

**CalmZone**

| Property | |
|---|---|
| `calm` | 0 = no effect, 1 = flat at the center. |
| `softness` | How much of the radius fades back to full waves. |

**WaterTrail** (`water_trail.gd`)

| Property | |
|---|---|
| `lifetime` | Seconds the wake stays on the water. |
| `width` | Half width right behind the object (m). |
| `spread` | How much wider it gets as it ages (1 = twice as wide). |
| `spacing` | Meters between points: lower = smoother curves, more points. |
| `min_speed` | Below this speed (m/s) no wake is left. |

**Underwater**

| Property | |
|---|---|
| `water` | The OceanWater to follow. |
| `environment` | Environment used underwater. Its colors change with the depth: give each Underwater its own. |
| `shallow_color`, `deep_color`, `depth_range` | Water color right under the surface and `depth_range` meters down. |
| `light_tint` | Sunlight color underwater (multiplies the sun's color while the camera is below). |
| `margin` | How far below the surface the camera must be to count as underwater. |
| `shafts_depth` | Height of the light shafts box, relative to the water. |

**Water material** (`water.gdshader`), in groups in the inspector:

| Group | |
|---|---|
| Color | Shallow and deep color, how many flat steps between them (`color_steps`), pale strip along the beach, glow of shallow water, large blotches (`color_patches`), darkening far away. |
| Transparency | How far you see the floor (`depth_fade_distance`), its tint and how much the water covers it in the shallows. |
| Light | Wave shading, light through the crests, sky reflection, sun glint (smaller `sun_glint_size` = glossier), sparkles. |
| Ripples | Wind direction and the small scrolling ripples. |
| Foam | Color, pattern, foam on crests (`crest_foam_start`, `crest_foam_end`), specks over the whole sea (`scattered_foam`, 0 = off), line around objects, line on the beach, band along the shore (`shore_foam_depth`, 0 = off). Wakes use the same pattern. |
| Underside | The surface seen from below: how much foam shows through it (`underside_foam`) and an optional net of light lines (`underside_lines`, off by default, and `underside_line_size`). |
| Set_by_OceanWater | Written by the script every frame: leave it. |

Values almost nobody changes are constants under "Fixed values" in the shader. The underwater shaders (shafts, specks, vignette) are commented in their `.gdshader`.

[↑ Contents](#contents)

## 9. Notes and performance

- Shallow color, clear water and shore foam need something behind the water in the depth buffer (sea floor, terrain).
- Floating objects and wakes follow the surface you see: the wake is measured where the waves have pushed the water, not on the flat grid.
- Max 64 calm zones. Change `MAX_CALM_ZONES` in both `water.gd` and `water.gdshader`.
- Max 16 wakes and 128 points all together (`MAX_TRAILS`, `MAX_TRAIL_POINTS`, same two files). Only the water inside the rectangle around a wake checks its points; keep `spacing` around 1 m and `lifetime` short with many boats.
- Calm zones and wakes are sent to the shader only when they change, and whether the camera is underwater is worked out once per frame on the CPU.
- On low settings use a lighter grid, e.g. `set_grid(64, 5)`: about a quarter of the vertices of the default 128 x 6.
- With hundreds of floating objects, call `get_height()` with fewer steps (e.g. 2), as `floater.gd` does.
- Lingering foam draws a 512 x 512 texture every frame with the wave math, plus two such textures in memory (float, about 4 MB). Halve `crest_foam_resolution` on low settings, or set `crest_foam_linger` to 0. With Compatibility the texture may be 8-bit: the foam then lingers a bit less.
- Light shafts cost volumetric fog: turn them off on low settings, the rest of the underwater look stays.

[↑ Contents](#contents)

## 10. Files

| Path | |
|---|---|
| `water.tscn`, `water.gd`, `water.gdshader` | The ocean. |
| `crest_foam_memory.gdshader` | Lingering crest foam, run by `water.gd`. |
| `water_trail.gd` | Wake behind a moving object. |
| `calm_zone/` | Calm zone scene and script. |
| `underwater/` | Underwater scene, script, environment, shafts, specks and vignette shaders. |
| `demo/` | Demo scene, floater, boat, sand shader. |

[↑ Contents](#contents)

## 11. Credit

CC BY 4.0:

```
Water shader by BuldiDev (https://github.com/BuldiDev/buldidev-godot-kit)
```

[↑ Contents](#contents)
