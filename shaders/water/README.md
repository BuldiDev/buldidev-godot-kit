# Water

Stylized ocean for Godot 4.7: Gerstner waves, calm zones near the coast, floating objects and an underwater look with light shafts, caustics and bubbles. From the game I'm working on.

![Water demo](screenshot.jpg)

*The island and sea life in the screenshots are from [Aquatic Animal Models](https://rkuhlf-assets.itch.io/aquatic-animal-models) by Riley and are not included.*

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

- **Color**: the depth buffer tells how much water the camera looks through. Shallow is turquoise and shows the floor, deep is blue.
- **Foam**: on steep crests, in bands along the shore and around objects touching the water.
- **Light**: crest glow toward the sun, sky reflection, sparkles from a scrolling normal map.
- **From below**: rippled surface, the world above bent inside Snell's window, the water mirrored outside it.

[↑ Contents](#contents)

## 4. Calm zones

![Calm zone around the island: flat water near the shore, full waves outside](calm_zone.jpg)

Each `CalmZone` is a disc; scale it on X and Z for an ellipse. `water.gd` sends them to the shader every frame and the waves shrink inside. Where zones overlap the calmest wins, so a few of them can follow a coastline. The green disc only shows in the editor.

[↑ Contents](#contents)

## 5. Floating objects

Read the water height every physics tick:

```gdscript
var h: float = $Water.get_height(global_position)
```

`demo/floater.gd` is a full example: it follows the height, tilts with the slope and gets cheaper far from the camera:

- beyond `far_distance` it reads the water once every `far_every` ticks and stops tilting;
- `get_height()` uses 2 steps instead of 6;
- floaters start their tick count at random, so the far ones don't all update on the same frame.

[↑ Contents](#contents)

## 6. Underwater

![Underwater: light shafts from the sun, caustics on the sand, bubbles](underwater.jpg)

`underwater/underwater.tscn` switches the camera to an underwater environment when it goes below the surface:

- **Light shafts**: volumetric fog columns leaning along the sun. They come in brighter and darker patches, flicker, and get weaker with a low or dim sun.
- **Depth color**: the deeper the camera, the darker and bluer the fog, the background and the surface seen from below.
- **Bubbles**: particles drawn as small spheres of air: clear in the middle, lit on the rim, with a highlight towards the sun. They wobble as they rise.
- **Vignette**: darker screen edges.

For sharp shafts raise the volumetric fog resolution in Project Settings > Rendering > Environment > Volumetric Fog (the demo uses `volume_size` 128 and `volume_depth` 96). Caustics on the sea floor come from `demo/sand.gdshader`; use it or copy its caustics into your terrain shader.

[↑ Contents](#contents)

## 7. The demo scene

- Sea floor with caustics (`demo/sand.gdshader`) and a calm zone.
- A crate, a barrel and a buoy floating in the calm zone.
- An `AnimationPlayer` flying the camera above and below the water.

[↑ Contents](#contents)

## 8. Settings

**OceanWater** (`water.gd`)

| Property | |
|---|---|
| `waves` | Up to 8: `x` direction (deg), `y` wavelength (m), `z` height (m), `w` steepness 0-1. Keep total steepness under 1. |
| `finest_step`, `cells_per_level`, `levels` | Grid density and ring count. `set_grid()` changes them at runtime. |
| `horizon_distance` | How far the flat border goes. |
| `sun` | Light used for glint, sparkles, crest glow and the underwater shafts. |
| `set_hull()` | Hides the water inside a boat hull. |

**CalmZone**

| Property | |
|---|---|
| `calm` | 0 = no effect, 1 = flat at the center. |
| `softness` | How much of the radius fades back to full waves. |

**Underwater**

| Property | |
|---|---|
| `water` | The OceanWater to follow. |
| `environment` | Environment used underwater. Its colors change with the depth: give each Underwater its own. |
| `shallow_color`, `deep_color`, `depth_range` | Water color right under the surface and `depth_range` meters down. |
| `margin` | How far below the surface the camera must be to count as underwater. |
| `shafts_depth` | Height of the light shafts box, relative to the water. |

The shader uniforms (colors, foam, light, ripples, underside, shafts, bubbles) are commented in each `.gdshader`.

[↑ Contents](#contents)

## 9. Notes and performance

- Shallow color and shore foam need something behind the water in the depth buffer (sea floor, terrain).
- Max 64 calm zones. Change `MAX_CALM_ZONES` in both `water.gd` and `water.gdshader`.
- With hundreds of floating objects, call `get_height()` with fewer steps (e.g. 2), as `floater.gd` does.
- Light shafts cost volumetric fog: turn them off on low settings, the rest of the underwater look stays.

[↑ Contents](#contents)

## 10. Files

| Path | |
|---|---|
| `water.tscn`, `water.gd`, `water.gdshader` | The ocean. |
| `calm_zone/` | Calm zone scene and script. |
| `underwater/` | Underwater scene, script, environment, shafts, bubbles and vignette shaders. |
| `demo/` | Demo scene, floater, sand shader. |

[↑ Contents](#contents)

## 11. Credit

CC BY 4.0:

```
Water shader by BuldiDev (https://github.com/BuldiDev/buldidev-godot-kit)
```

[↑ Contents](#contents)
