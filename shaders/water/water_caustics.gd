@tool
class_name WaterCaustics
extends Node3D
## Water caustics by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
##
## The moving net of bright lines that sunlight focused by the waves draws under water, on
## every surface: sand, rocks, wrecks, your own models. No material changes and no images.
##
## How it works: two spot lights sit at the water surface around the camera, shine along the
## sunlight and project a net of lines (a light "projector" texture). It's real light: it takes
## the sun's color and strength, is blocked by anything above (shadows) and lights only what is
## below the surface. The two nets drift in different directions and their crossings move,
## like real caustics.
## The net texture is drawn once at start by a small shader (caustics_net.gdshader) and copied
## into an image: Godot can't project a texture that keeps changing.
##
## The lights follow the camera in steps of one net cell, so the net stays put on the ground
## while you move. The light starts at the surface, so the net is finer in shallow water and
## coarser deep down; where the ground is much shallower or deeper than `snap_depth` a step
## can show as a small shift. With a low sun the cone is kept narrow enough not to reach dry
## land, and the lit area gets smaller.

const NET_SHADER := preload("res://shaders/water/caustics_net.gdshader")

@export var water: OceanWater
## Strength of the lines compared to the sun (1 = as bright as the sunlight itself).
@export var strength: float = 1.2
## Meters between two lines at `snap_depth` below the surface.
@export var cell_size: float = 2.0
## Depth the net is sized for (m): shallower ground gets a finer net, deeper a coarser one.
@export var snap_depth: float = 6.0
## How fast the two nets drift (m/s).
@export var drift_speed: float = 0.35
## Below this depth (m) the lines are gone.
@export var max_depth: float = 30.0
## Shadows: anything above (boats, rocks) takes the lines away. Costs one shadow map per light.
@export var shadows: bool = true

## Cells across the net texture (the texture repeats every cell).
const CELLS := 16
const TEXTURE_SIZE := 1024

var _lights: Array[SpotLight3D] = []
var _clock: float = 0.0


func _ready() -> void:
	for i in 2:
		var light := SpotLight3D.new()
		light.light_specular = 0.0
		light.shadow_enabled = shadows
		light.spot_angle_attenuation = 0.5
		# no fall off with distance: the lines fade only towards spot_range (max_depth)
		light.spot_attenuation = 0.0
		# the lines are on surfaces only, not in the underwater fog (that's the light shafts)
		light.light_volumetric_fog_energy = 0.0
		light.visible = false
		add_child(light, false, Node.INTERNAL_MODE_FRONT)
		_lights.append(light)
	_make_net()


## Draws the net in a SubViewport once, copies it into an image and gives it to both lights.
func _make_net() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(TEXTURE_SIZE, TEXTURE_SIZE)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.transparent_bg = false
	var rect := ColorRect.new()
	rect.size = Vector2(TEXTURE_SIZE, TEXTURE_SIZE)
	var mat := ShaderMaterial.new()
	mat.shader = NET_SHADER
	mat.set_shader_parameter("cells", float(CELLS))
	rect.material = mat
	viewport.add_child(rect)
	add_child(viewport, false, Node.INTERNAL_MODE_BACK)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	for light in _lights:
		light.light_projector = texture
		light.visible = true


func _process(delta: float) -> void:
	if water == null or water.sun == null or _lights.is_empty():
		return
	_clock += delta
	var camera: Camera3D
	if Engine.is_editor_hint():
		if Engine.has_singleton(&"EditorInterface"):
			camera = Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0).get_camera_3d()
	else:
		camera = get_viewport().get_camera_3d()
	if camera == null:
		return
	var sun := water.sun
	var to_sun := sun.global_basis.z.normalized()
	var height := clampf(to_sun.y, 0.0, 1.0)
	var on := sun.visible and height > 0.05
	for i in _lights.size():
		_place(_lights[i], i, camera, to_sun, on)
		_lights[i].light_color = sun.light_color
		_lights[i].light_energy = sun.light_energy * strength * smoothstep(0.05, 0.4, height)


## Puts light i at the surface, shining along the sunlight onto the ground around the camera.
func _place(light: SpotLight3D, i: int, camera: Camera3D, to_sun: Vector3, on: bool) -> void:
	light.visible = on and light.light_projector != null
	if not light.visible:
		return
	var level := water.global_position.y
	var down := -to_sun
	var slant := maxf(-down.y, 0.2)
	# the second net is a bit bigger, so the two never line up
	var cell := cell_size * (1.0 if i == 0 else 1.37)
	# Distance along the beam from the surface to where the whole texture (CELLS cells) is
	# CELLS * cell wide: snap_depth, or deeper if the cone would get so wide that it reaches
	# above the surface (the light sits on the surface: nothing above the water may be inside
	# the cone, or dry land would get lines too).
	var half := cell * CELLS * 0.5
	var tilt := acos(slant)
	var max_angle := deg_to_rad(86.0) - tilt
	var along := maxf(snap_depth / slant, half / tan(max_angle))
	light.spot_angle = rad_to_deg(atan(half / along))
	light.spot_range = max_depth / slant * 1.2
	# how the light is turned (texture axes right and up, across the beam)
	var up_hint := Vector3.FORWARD if absf(down.y) > 0.99 else Vector3.UP
	var basis := Basis.looking_at(down, up_hint)
	# One net cell along each texture axis, carried down the beam onto flat ground: the net
	# repeats by these two steps on the ground.
	var step_a := _flatten(basis.x * cell, down)
	var step_b := _flatten(basis.y * cell, down)
	# the ground point the beam center should hit: a bit ahead of the camera, where it looks
	var look := -camera.global_basis.z
	var ahead := Vector2(look.x, look.z).normalized() * cell * CELLS * 0.3 if absf(look.y) < 0.99 else Vector2.ZERO
	var target := Vector2(camera.global_position.x, camera.global_position.z) + ahead
	# follow the camera in whole cells (written in the two steps), so the net stays put
	var m := Transform2D(step_a, step_b, Vector2.ZERO)
	var k := m.affine_inverse() * target
	# drift along both steps, each wrapping every cell so it never jumps
	var speed := drift_speed / cell
	var drift := Vector2(fposmod(_clock * speed * (0.8 if i == 0 else -0.5), 1.0),
			fposmod(_clock * speed * (0.35 if i == 0 else 0.9), 1.0))
	var ground := m * (k.round() + drift)
	var origin := Vector3(ground.x, level - along * slant, ground.y) - down * along
	light.global_transform = Transform3D(basis, origin)


## Moves a vector across the beam along the beam until it lies flat (y = 0).
func _flatten(v: Vector3, down: Vector3) -> Vector2:
	var flat := v - down * (v.y / down.y)
	return Vector2(flat.x, flat.z)
