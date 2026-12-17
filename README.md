# BuldiDev Godot Kit

Shaders, systems and tools from my games, free to use. Made with Godot 4.

Each piece has its own folder with a demo scene and a README. Copy only the folder you need.

| Section | Piece | |
|---|---|---|
| [shaders](shaders/) | [Water](shaders/water/) | Stylized ocean, calm zones, floating objects with wakes and splashes, underwater look. [Guide](shaders/water/README.md#contents), [download](https://github.com/BuldiDev/buldidev-godot-kit/releases) |
| [shaders](shaders/) | [Sky tear](shaders/sky_tear/) | Draw a line on the sky: it rips along it like paper and a second sky shows through. [Guide](shaders/sky_tear/README.md#contents), [download](https://github.com/BuldiDev/buldidev-godot-kit/releases) |
| [systems](systems/) | | coming soon |
| [tools](tools/) | | coming soon |

## Water

[![Water demo](shaders/water/screenshot.jpg)](shaders/water/README.md#contents)

| Calm zones | Wakes |
|---|---|
| [![Calm zone around the island](shaders/water/calm_zone.jpg)](shaders/water/README.md#4-calm-zones) | [![Boat wake along the shore](shaders/water/wake.jpg)](shaders/water/README.md#wakes) |

| Underwater | From below |
|---|---|
| [![Underwater light shafts and specks](shaders/water/underwater.jpg)](shaders/water/README.md#6-underwater) | [![Boat and wake seen from below](shaders/water/from_below.jpg)](shaders/water/README.md#3-color-foam-and-light) |

| Ship and splashes | Crate splash |
|---|---|
| ![Pirate ship sailing with its bow splash and wake](shaders/water/ship_splashes.gif) | ![A crate dropped into the water splashes](shaders/water/crate_splash.gif) |

| Island | Underwater reef |
|---|---|
| ![Flying around the island and its shore foam](shaders/water/island.gif) | ![Diving along the reef under the island](shaders/water/underwater_reef.gif) |

Gerstner waves, clear water, lingering crest foam, calm zones near the coast, floating objects with foam wakes and splashes, underwater light shafts, caustics and floating specks. [Read the guide](shaders/water/README.md#contents), [download the zip](https://github.com/BuldiDev/buldidev-godot-kit/releases) or the complete demo project, ready to open in Godot.

## Sky tear

[![The sky torn open, a nebula and a planet behind it](shaders/sky_tear/screenshot.jpg)](shaders/sky_tear/README.md#contents)

[![A sword thrust out of a tear in the sky and pulled back](shaders/sky_tear/sword.gif)](shaders/sky_tear/README.md#5-objects-behind-the-sky)

Lines drawn across the sky, a rip that runs along each one with paper edges and flying scraps, and a second sky behind. Several tears at once, and they merge where they cross. It tears whatever sky your scene has, the second one is a built-in nebula or your own panorama, and meshes can come out of a tear. [Read the guide](shaders/sky_tear/README.md#contents) or [download the complete demo project](https://github.com/BuldiDev/buldidev-godot-kit/releases), ready to open in Godot.

## How to use

1. Open the repo in Godot 4.7+ to try the demos.
2. Copy the folder you want into your project, for example `shaders/water/`, or download its zip from [Releases](https://github.com/BuldiDev/buldidev-godot-kit/releases) and extract it in your project root.
3. Check that folder's README for the settings.

## License

[CC BY 4.0](LICENSE), Copyright (c) 2026 BuldiDev.

Use it in anything, commercial games too, and change it as you want. Just give credit, in your credits, description or README:

```
Water shader by BuldiDev (https://github.com/BuldiDev/buldidev-godot-kit)
```

If you make something with it, tag me, I'd like to see it.

## Credits

The ships, palms, props and rocks in the screenshots and GIFs are from the [Pirate Kit](https://kenney.nl/assets/pirate-kit) by Kenney (CC0). They are not included in the kit.

The sword in the sky tear demo is the [Antique Estoc](https://polyhaven.com/a/antique_estoc) from Poly Haven (CC0). It is included, in `shaders/sky_tear/demo/sword/`.
