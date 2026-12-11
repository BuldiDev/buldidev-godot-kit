@tool
class_name Underwater
extends Node
## Underwater look for OceanWater (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit).
## When the active camera goes below the surface it gets a blue environment (distance fog,
## volumetric fog), light shafts come down from the surface around it, small specks float
## in the water and the screen edges darken. The deeper the camera, the
## darker and bluer the water, and the sunlight turns blue. Back above, everything goes back.
## It works in the editor too: move the editor camera below the surface. Before the scene is
## saved everything it changed (sun color, positions, the water's underside color) is put back,
## so none of it ends up in the scene file.
## Light shafts need volumetric fog: Forward+ only. On Mobile and Compatibility you still get
## the fog, the specks and the vignette.

@export var water: OceanWater
## Environment the camera uses underwater. A copy of it is used, with the fog and background
## colors changed with the depth: the resource itself is never modified.
@export var environment: Environment
## How far below the surface the camera must be to count as underwater (m).
@export var margin: float = 0.0
## Height of the light shafts box center, relative to the water (m).
@export var shafts_depth: float = -18.0
## Water color right under the surface and at depth_range meters down.
@export var shallow_color: Color = Color(0.02, 0.22, 0.55)
@export var deep_color: Color = Color(0.0, 0.06, 0.22)
## Sunlight color underwater: the water soaks up red and yellow first, so the sun's light is
## multiplied by this while the camera is below (the light is restored back above).
@export var light_tint: Color = Color(0.4, 0.72, 1.0)
@export var depth_range: float = 25.0

@onready var shafts: FogVolume = $LightShafts
@onready var vignette: MeshInstance3D = $Vignette
## Optional: a scene made before the specks existed simply has none.
@onready var specks := get_node_or_null(^"Specks") as GPUParticles3D

var _camera: Camera3D
## The camera's own environment before we swapped it, put back when it comes up (or another
## camera takes over). Only meaningful while _swapped is true.
var _camera_env: Environment
var _swapped: bool = false
var _ambient: float
var _env: Environment
## Underside color of the water material before we changed it, put back before saving.
var _underside_color: Variant = null
## Sun color before it was tinted, while the camera is underwater (null = not tinted).
var _sun_color: Variant = null


func _ready() -> void:
	if environment:
		_env = environment.duplicate()
		_ambient = environment.ambient_light_energy


## The camera that draws: the 3D view's in the editor, the game's otherwise. EditorInterface is
## fetched by name because it doesn't exist in exported games.
func _active_camera() -> Camera3D:
	if Engine.is_editor_hint():
		if not Engine.has_singleton(&"EditorInterface"):
			return null
		return Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0).get_camera_3d()
	return get_viewport().get_camera_3d()


func _process(_delta: float) -> void:
	if _env == null:
		return
	var camera := _active_camera()
	if camera != _camera:
		_restore_camera_env()
	_camera = camera
	var under := camera != null and water != null \
			and camera.global_position.y < water.get_height(camera.global_position) - margin
	shafts.visible = under
	vignette.visible = under
	if specks:
		specks.visible = under
	if under and camera and not _swapped:
		# keep the camera's own environment (if it has one) to give it back above the water
		_camera_env = camera.environment
		camera.environment = _env
		_swapped = true
	elif not under:
		_restore_camera_env()
	_tint_sun(under)
	if not under:
		return
	var p := camera.global_position
	shafts.global_position = Vector3(p.x, water.global_position.y + shafts_depth, p.z)
	if specks:
		specks.global_position = p
	# deeper = darker and bluer, for the fog, the background and the surface seen from below
	var k := clampf((water.global_position.y - p.y) / depth_range, 0.0, 1.0)
	var color := shallow_color.lerp(deep_color, k)
	_env.fog_light_color = color
	_env.background_color = color
	_env.ambient_light_energy = _ambient * (1.0 - 0.5 * k)
	var water_mat := water.surface.material_override as ShaderMaterial
	if _underside_color == null:
		_underside_color = water_mat.get_shader_parameter("underside_deep_color")
	water_mat.set_shader_parameter("underside_deep_color", color)
	var mat := shafts.material as ShaderMaterial
	mat.set_shader_parameter("water_level", water.global_position.y)
	if water.sun:
		# the shafts lean along the sunlight and get weaker with a low or dim sun
		var dir := water.sun.global_basis.z.normalized()
		mat.set_shader_parameter("sun_direction", dir)
		mat.set_shader_parameter("sun_strength", water.sun.light_energy * clampf(dir.y * 1.5, 0.0, 1.0))


## Tints the sun while the camera is underwater and puts its color back above.
func _tint_sun(under: bool) -> void:
	var sun := water.sun if water else null
	if sun == null:
		return
	if under and _sun_color == null:
		_sun_color = sun.light_color
		sun.light_color = sun.light_color * light_tint
	elif not under and _sun_color != null:
		sun.light_color = _sun_color
		_sun_color = null


## Gives the camera back the environment it had before going underwater.
func _restore_camera_env() -> void:
	if not _swapped:
		return
	if is_instance_valid(_camera) and _camera.environment == _env:
		_camera.environment = _camera_env
	_camera_env = null
	_swapped = false


func _exit_tree() -> void:
	_put_back()


## Undoes everything this node changes outside itself, and hides and re-centers its parts.
func _put_back() -> void:
	_tint_sun(false)
	_restore_camera_env()
	_camera = null
	if _underside_color != null and water and water.surface:
		(water.surface.material_override as ShaderMaterial).set_shader_parameter("underside_deep_color", _underside_color)
		_underside_color = null
	for part: Node3D in [shafts, specks, vignette]:
		if part:
			part.visible = false
			part.transform = Transform3D.IDENTITY


func _notification(what: int) -> void:
	# put back before the scene is saved; _process sets everything again on the next frame
	if what == NOTIFICATION_EDITOR_PRE_SAVE and is_node_ready():
		_put_back()
