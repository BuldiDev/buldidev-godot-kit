class_name Underwater
extends Node
## Underwater look for OceanWater (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit).
## When the active camera goes below the surface it gets a blue environment (distance fog,
## volumetric fog), light shafts come down from the surface around it, bubbles rise through the
## water and the screen edges darken. The deeper the camera, the darker and bluer the water.
## Back above, the camera goes back to the world environment.
## Light shafts need volumetric fog: Forward+ only. On Mobile and Compatibility you still get
## the fog, the bubbles and the vignette.

@export var water: OceanWater
## Environment the camera uses underwater. Its fog and background colors are changed with the
## depth, so give each Underwater its own.
@export var environment: Environment
## How far below the surface the camera must be to count as underwater (m).
@export var margin: float = 0.0
## Height of the light shafts box center, relative to the water (m).
@export var shafts_depth: float = -18.0
## Water color right under the surface and at depth_range meters down.
@export var shallow_color: Color = Color(0.05, 0.32, 0.5)
@export var deep_color: Color = Color(0.01, 0.1, 0.22)
@export var depth_range: float = 25.0

@onready var shafts: FogVolume = $LightShafts
@onready var bubbles: GPUParticles3D = $Bubbles
@onready var vignette: MeshInstance3D = $Vignette

var _camera: Camera3D
var _ambient: float


func _ready() -> void:
	_ambient = environment.ambient_light_energy


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != _camera and _camera:
		_camera.environment = null
	_camera = camera
	var under := camera != null and water != null \
			and camera.global_position.y < water.get_height(camera.global_position) - margin
	shafts.visible = under
	bubbles.visible = under
	vignette.visible = under
	if camera:
		camera.environment = environment if under else null
	if not under:
		return
	var p := camera.global_position
	shafts.global_position = Vector3(p.x, water.global_position.y + shafts_depth, p.z)
	bubbles.global_position = p
	# deeper = darker and bluer, for the fog, the background and the surface seen from below
	var k := clampf((water.global_position.y - p.y) / depth_range, 0.0, 1.0)
	var color := shallow_color.lerp(deep_color, k)
	environment.fog_light_color = color
	environment.background_color = color
	environment.ambient_light_energy = _ambient * (1.0 - 0.5 * k)
	(water.surface.material_override as ShaderMaterial).set_shader_parameter("underside_deep_color", color)
	var mat := shafts.material as ShaderMaterial
	mat.set_shader_parameter("water_level", water.global_position.y)
	if water.sun:
		# the shafts lean along the sunlight and get weaker with a low or dim sun
		var dir := water.sun.global_basis.z.normalized()
		mat.set_shader_parameter("sun_direction", dir)
		mat.set_shader_parameter("sun_strength", water.sun.light_energy * clampf(dir.y * 1.5, 0.0, 1.0))
		((bubbles.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("sun_direction", dir)
