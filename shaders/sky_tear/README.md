# Sky tear

A line is drawn across the sky, the sky rips along it like a sheet of paper and a second sky shows through the gap. It works over whatever sky your scene has, up to 6 tears at the same time, and meshes can come out of a tear. For Godot 4.7.

![The sky torn open, a nebula and a planet behind it](screenshot.jpg)

**Demo:** open `demo/demo.tscn` and press F6. Walk with WASD (Shift runs, Space jumps), look around with the right mouse button, drag with the left one to draw a line. Click on a tear to close it, R to close them all, E for a ready-made one, F to send something through the last tear and back.

**Download:** in [Releases](https://github.com/BuldiDev/buldidev-godot-kit/releases), `sky-tear-x.y.z-demo-project.zip` is a complete Godot project with the demo, ready to run: import its `project.godot` and press F5.

## Contents

1. [Quick start](#1-quick-start)
2. [How it works](#2-how-it-works)
3. [Tearing from code](#3-tearing-from-code)
4. [The two skies](#4-the-two-skies)
5. [Objects behind the sky](#5-objects-behind-the-sky)
6. [Settings](#6-settings)
7. [Notes and performance](#7-notes-and-performance)
8. [Files](#8-files)
9. [Credit](#9-credit)

---

## 1. Quick start

1. Copy `shaders/sky_tear/` to the same path in your project.
2. Add `sky_tear.tscn` to your scene. Nothing to set up for the sky you already have: it stays as it is, and it is the one that gets torn.
3. On the node, set `second_sky` to the panorama you want behind the tears (or leave it empty for the built-in nebula).
4. Call `tear_between(from, to)` with two directions, or feed it the mouse (see [Tearing from code](#3-tearing-from-code)).

[↑ Contents](#contents)

## 2. How it works

The node has a `Rift` child: a quad that covers the screen, drawn right in front of the far plane, so only where the sky shows. It is hidden while the sky is whole and costs nothing then. Where there is a tear it draws the second sky in the gap, and around the gap it redraws your own sky, read from the screen, dragged apart and shaded like lifted paper. Your environment, its sky material and its lighting are never touched.

- **The line** is a list of directions from the camera, joined by arcs. The node keeps only the points it takes to follow what you drew: one every 20 degrees on a straight stretch, more where it bends, 32 at most. For every pixel the shader finds the closest point of each arc nearby.
- **The gap** is the union of the pieces each arc opens, pointed at both ends. A line can curl or cross itself, and tears can cross each other: the gaps merge, with no seams.
- **The rip** runs a little off the line, wandering left and right. Both edges come from that one wandering line, so the two flaps fit together like the halves of a torn sheet.
- **The flaps**: each torn edge has a thin frayed band of bare paper, with fibers and a shadow. The first sky is dragged apart with the flaps and shaded as if the paper was lifting, lit from the node's `sun`.
- **The animation** (`sky_tear.gd`): the line is written, glows brighter, the rip runs along it in jerks with a spark at its head, then the gap springs open past its full width and settles. `heal()` brings the two flaps back together until they join, then the line is unwritten from its end to its start and disappears.
- **Shreds**: scraps of sky fly off the rip's head while it runs, fall and shrink away, sky on one face and paper on the other. They are the `Shreds` particles in `sky_tear.tscn`: change their look, fall and lifetime there.
- **Light**: a thin rim on the torn edge, rays leaking over the first sky and a flash that travels with the rip, all in `rift_color`.

[↑ Contents](#contents)

## 3. Tearing from code

Every point is a direction from the camera, not a position: the sky is infinitely far, so only where you look matters.

```gdscript
@onready var tear: SkyTear = $SkyTear

# a straight line between two directions
tear.tear_between(Vector3(-0.4, 0.6, -1.0), Vector3(0.5, 0.3, -1.0))

# a line through several directions
tear.tear_along(PackedVector3Array([a, b, c, d]))

# drawn with the mouse
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			tear.begin_stroke(camera.project_ray_normal(event.position))
		else:
			tear.end_stroke()
	elif event is InputEventMouseMotion:
		tear.add_stroke_point(camera.project_ray_normal(event.position))

tear.heal()                # close every tear
tear.heal_at(direction)    # close the one at this direction
```

Signals: `stroke_started` (a line has started: with the mouse, when the pen first moves after `begin_stroke()`), `tear_started` (the paper gives way: shake the camera, play the sound), `tear_opened`, `tear_closed`. `open_amount` goes from 0 to 1 with the widest gap. `end_stroke()` returns false when the line was too short to tear, so a click can do something else (the demo closes the tear under the pointer).

Up to 6 tears at once (`MAX_TEARS`, in both the script and the shader). A new line when all 6 are taken closes the oldest tear instead.

[↑ Contents](#contents)

## 4. The two skies

**The first sky** is the one in your scene at that moment: a `ProceduralSkyMaterial`, a panorama, your own sky shader, a day and night cycle. There is nothing to choose. If it changes while a tear is open, the flaps change with it.

**The second sky** is chosen on the node, group `Skies`:

| Setting | |
|---|---|
| `second_sky` | The sky behind the tears: a panorama image (equirectangular, HDR or not). Empty = the built-in nebula with stars and a planet |
| `second_sky_energy` | Its brightness |
| `second_sky_rotation` | Turns it around the vertical (degrees): choose what shows behind a tear |
| `second_sky_spin` | It keeps turning slowly (degrees per second) |

The colors, stars and planet of the built-in nebula are in the `Rift`'s material, group `sky_b`.

[↑ Contents](#contents)

## 5. Objects behind the sky

A mesh can live on the other side and come out of a tear.

![A sword thrust out of a tear, cut where it crosses the sky, and pulled back](sword.gif)

The sky is treated as a sheet 150 m from the camera, all around it (`sky_distance`). `behind_sky.gdshader` hides every pixel of its mesh that is further than the sheet, unless a gap is in front of it. So the same mesh:

- further than 150 m, shows only through the gaps;
- closer than 150 m, shows like any other object;
- across the sheet, is cut exactly where it crosses it, with a glow on the cut.

Shadows follow the same rule: only the part that has come through casts one. What is still behind the sky casts none, even where you see it in a gap.

Nothing else is needed to make it come out: move the mesh from far to near, through a tear.

1. Give the mesh a `ShaderMaterial` with `behind_sky.gdshader`.
2. Add that material to `behind_materials` on the SkyTear node, so it knows where the tears are.
3. Move it:

```gdscript
var direction := tear.last_tear_center()   # middle of the newest open tear
if direction != Vector3.ZERO:
	var eye := camera.global_position
	mesh.global_position = eye + direction * 400.0   # behind the sky: only in the gap
	var tween := create_tween()
	tween.tween_property(mesh, "global_position", eye + direction * 60.0, 2.0)   # out
```

`last_tear_tangent()` is the way that tear runs at its middle. Lean the mesh's path that way and the part of it that is still behind the sky shows along the gap, instead of hiding behind the whole sky next to it.

In the demo, `demo/demo_visitor.gd` does this with a 240 m sword (F key): it is thrust out point first through the middle of the tear, leaning along it, turning as it comes, and it stops with a jolt that shakes the camera. With a tear that runs down toward the ground it ends up stuck in it.

The script moves its node and nothing else, so it sends through whatever you put under it. To change the sword for your own model, in `demo/demo.tscn`:

1. Put the model under `Visitor` in place of `Sword`, with its leading end on `Visitor`'s origin and pointing along `Visitor`'s +Y.
2. Give each of its surfaces a material with `behind_sky.gdshader`, and add those materials to `behind_materials` on the SkyTear node.
3. On `Visitor`, set how far it comes out (`reach`), where it starts (`depth`), how much it leans (`slant`) and the feel of the thrust (`thrust_time`, `return_time`, `spin`, `recoil`, `rock`).

| Setting of the material | |
|---|---|
| `sky_distance` | Where the sheet is (m). Keep it further than your scenery and inside the camera's far plane, and behind the sheet keep the mesh inside the far plane too |
| `albedo`, `albedo_texture`, `roughness`, `metallic`, `emission` | The surface |
| `normal_texture`, `orm_texture` | Optional maps: a normal map, and one with roughness in green and metallic in blue (as in glTF), multiplied by `roughness` and `metallic` |
| `rift_color`, `crossing_glow`, `crossing_width` | The glow where the mesh crosses the sheet (0 = none) and how thick it is (m) |

**With your own shader**: include `sky_tear.gdshaderinc` and discard what is behind the sheet and not in a gap, as `behind_sky.gdshader` does:

```glsl
#include "res://shaders/sky_tear/sky_tear.gdshaderinc"

varying vec3 world_position;
varying vec3 eye;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;   // the camera, also while shadows are drawn
}

void fragment() {
	vec3 from_camera = world_position - eye;
	if (length(from_camera) > 150.0 && (IN_SHADOW_PASS || tear_gap(normalize(from_camera)) > 0.0)) {
		discard;
	}
	// ... your material
}
```

`tear_gap(direction)` is negative where the sky is open. `IN_SHADOW_PASS` is what keeps the hidden part from casting a shadow. The material still goes in `behind_materials`.

[↑ Contents](#contents)

## 6. Settings

Everything you are likely to change is on the node. It writes the `Skies` and `Look` groups into the `Rift`'s material, also while the game runs, so you can animate them.

| Setting | |
|---|---|
| `behind_materials` | Materials of the [objects behind the sky](#5-objects-behind-the-sky) |
| `sun` | Your `DirectionalLight3D`: the flaps are shaded as if lit by it. Empty = lit from above |

Group `Look`:

| Setting | |
|---|---|
| `rift_color` | Light that leaks from the tears: the rim of the edges, the rays, the flash |
| `edge_glow`, `rays` | How bright that light is on the torn edges and over the first sky |
| `line_color`, `line_width` | The drawn line and its spark |
| `tip_sharpness` | Shape of the ends: below 1 round, above 1 long thin points |
| `edge_wander` | How far the rip strays from the line you drew |
| `paper_edge`, `paper_color` | The band of bare paper on the torn edges (0 = none) and its color |
| `shred_color` | Printed face of the scraps: set it close to the main color of your first sky |

Other groups:

| Setting | |
|---|---|
| `point_spacing`, `min_length`, `max_length` | How a drawn line is sampled, the shortest line that tears, the longest it can get (degrees) |
| `width_ratio`, `min_width`, `max_width` | Half width of the gap: a part of the line's length, within limits in degrees |
| `write_time`, `charge_time`, `rip_time`, `open_time`, `heal_time`, `retract_time` | Length of each step of the animation (s) |
| `auto_heal` | A tear closes by itself after this many seconds. 0 = stays open |
| `shred_count`, `shred_distance` | Scraps thrown by one tear (0 = none) and how far from the camera they fly |

Finer settings are in the `Rift`'s material (open `sky_tear.tscn`, or turn on Editable Children on the node in your scene). Group `shape`: `rip_front`, `edge_scale`, `edge_softness`. Group `paper`: `fiber_width`, `edge_paper_max`, `pull`, `lift_width`, `lift_shade`, `shadow_width`, `shadow_strength`, `paper_brightness`. Group `light`: `rim_width`, `ray_length`. If you change the `shape` group and you have objects behind the sky, set the same values in their materials, or they are cut along a different edge.

[↑ Contents](#contents)

## 7. Notes and performance

- The glow of the line and of the edge is HDR: turn on Glow in the environment to see it bloom.
- With no tears the `Rift` is hidden. With tears, every pixel of sky that is not far from a line goes through that line's arcs, so the cost follows the number of tears on screen and how much their lines bend: a straight line is a few arcs, a curly one up to 31.
- The tears are drawn on the screen, not in the sky itself: the scene's ambient light and reflections keep coming from your first sky, and the second sky doesn't light the scene. For a change of light, tween your own lights or environment on `tear_started`.
- The `Rift` reads the screen, like a glass or water material does. Such materials don't see each other: through one of them the sky shows without its tears.
- Scenery is never dragged with the flaps, only sky: near a tear, a tree in front of the sky stays where it is.
- Shreds fly `shred_distance` meters from the camera: keep it inside the camera's far plane. Scenery closer than that hides them, like it hides the sky.
- Made and tested with the Forward+ renderer.

[↑ Contents](#contents)

## 8. Files

| File | |
|---|---|
| `sky_tear.tscn` | The node to add to your scene, with its `Rift` and its shred particles |
| `sky_tear.gd` | Its script: collects the lines, plays the animations, throws the shreds |
| `sky_tear.gdshader` | The `Rift`: the line, the rip, the flaps, the second sky |
| `sky_tear.gdshaderinc` | The shape of the tears, shared with the objects behind the sky |
| `behind_sky.gdshader` | Material for the objects behind the sky |
| `shred.gdshader` | The scraps of sky |
| `demo/` | Demo scene: its player, day sky, grid floor and the sword that comes through (`demo/sword/`, a CC0 model) |

[↑ Contents](#contents)

## 9. Credit

[CC BY 4.0](../../LICENSE). Give credit in your credits, description or README:

```
Sky tear by BuldiDev (https://github.com/BuldiDev/buldidev-godot-kit)
```

The sword of the demo is the [Antique Estoc](https://polyhaven.com/a/antique_estoc) from Poly Haven (CC0): no credit needed for it.
