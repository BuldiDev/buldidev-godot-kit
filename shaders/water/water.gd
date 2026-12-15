@tool
class_name OceanWater
extends Node3D
## Ocean water by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
##
## What this node does:
## 1. Builds the water mesh: a flat grid at sea level made of square rings around the camera,
##    dense close and coarser far away, and moves it with the camera.
## 2. Turns the `waves` you set in the inspector into the numbers the shader needs and sends
##    them, together with how far each wave has traveled (from wave_time) and every CalmZone,
##    to the shader each frame.
## 3. Sends the wakes of every WaterTrail (water_trail.gd) to the shader, which draws them
##    as foam.
## 4. If crest_foam_linger is above 0, keeps a texture that remembers where crests folded
##    (crest_foam_memory.gdshader), so their foam stays on the water after they pass.
##    Splashes (WaterSplash, water_splash.gd) can add foam to it with add_foam().
## 5. Answers get_height(): the water height at any point, computed with the same wave math
##    as the shader, so a floating object sits exactly on the water you see.
##
## Words used here (see also the top of water.gdshader):
## - Flat point: where a vertex sits on the flat grid before the waves move it. Gerstner waves
##   move points sideways as well as up, so the water above a point comes from another flat
##   point nearby.
## - k (wave number) = 2*PI / wavelength. Angular speed = sqrt(9.8 * k), the real speed of
##   deep water waves: long waves travel faster.
##
## For multiplayer, let the server drive wave_time and send it to the clients.
## The surface doesn't cast shadows: the shadow pass renders from the sun, and the ring
## blending computed from there would put dark patches on the water.

## Waves the shader can draw (MAX_WAVES in water.gdshader).
const MAX_WAVES := 8
const GRAVITY := 9.8
## Calm zones the shader can read (MAX_CALM_ZONES in water.gdshader).
const MAX_CALM_ZONES := 64
## Steps get_height() takes to find the flat point the waves push above a given point.
const INVERSION_STEPS := 6
## Group every CalmZone joins on its own.
const CALM_ZONE_GROUP := &"calm_zone"
## Trail points the shader can read, all trails together (MAX_TRAIL_POINTS in water.gdshader).
const MAX_TRAIL_POINTS := 128
## Trails the shader can read (MAX_TRAILS in water.gdshader).
const MAX_TRAILS := 16
## Foam spots add_foam() can add in one frame (MAX_FOAM_STAMPS in crest_foam_memory.gdshader).
const MAX_FOAM_STAMPS := 16
## How fast remembered crest foam spreads into the water around it (per second).
const CREST_FOAM_SPREAD := 0.6
## Fewest cells per ring side the grid works with (see _cells()).
const MIN_CELLS := 48
## UV of the grid vertices that are not trim (see _build_mesh()).
const NO_TRIM := Vector2(1e6, 1e6)
const CREST_FOAM_SHADER := preload("crest_foam_memory.gdshader")

## Waves of each sea state (same format as `waves`): Calm, Lively, Rough.
const SEA_STATES: Array[Array] = [
	[Vector4(30.0, 24.0, 0.14, 0.16), Vector4(75.0, 14.0, 0.09, 0.14), Vector4(-15.0, 8.0, 0.05, 0.12),
			Vector4(125.0, 5.0, 0.025, 0.1)],
	[Vector4(30.0, 32.0, 0.45, 0.28), Vector4(75.0, 19.0, 0.28, 0.24), Vector4(-15.0, 11.0, 0.16, 0.2),
			Vector4(125.0, 7.0, 0.08, 0.14), Vector4(50.0, 4.5, 0.04, 0.1)],
	[Vector4(30.0, 48.0, 1.1, 0.3), Vector4(65.0, 28.0, 0.65, 0.26), Vector4(-10.0, 16.0, 0.35, 0.2),
			Vector4(115.0, 9.0, 0.16, 0.12), Vector4(45.0, 5.5, 0.07, 0.08)],
]

## Grid step in the ring closest to the camera (m).
@export var finest_step: float = 0.5:
	set(value):
		finest_step = maxf(value, 0.01)
		_rebuild_grid()
## Cells per side of each ring (multiple of 4, at least 48): half of them fall in the hole of
## the inner ring. Other values are rounded up.
@export var cells_per_level: int = 128:
	set(value):
		cells_per_level = value
		_rebuild_grid()
## Number of rings: the detailed sea is finest_step * cells_per_level * 2^(levels-1) wide.
@export_range(1, 12) var levels: int = 6:
	set(value):
		levels = maxi(value, 1)
		_rebuild_grid()
## How far the flat border past the last ring goes (m), out to the horizon.
@export var horizon_distance: float = 1500.0:
	set(value):
		horizon_distance = value
		_rebuild_grid()
## Sea state: picks a ready set of `waves` in one go (Custom = keep your own).
## Choosing one overwrites `waves`; change them afterwards to fine tune.
@export_enum("Custom", "Calm", "Lively", "Rough") var sea_state: int = 2:
	set(value):
		sea_state = value
		if value > 0:
			waves = Array(SEA_STATES[value - 1], TYPE_VECTOR4, &"", null)
## Summed waves, at most MAX_WAVES: x = direction in degrees on the XZ plane, y = wavelength
## (m), z = height (m), w = steepness 0-1 (how sharp the crest gets). Keep the sum of the
## steepness values below 1, or where crests add up they fold into loops.
@export var waves: Array[Vector4] = [
	Vector4(30.0, 32.0, 0.45, 0.28),
	Vector4(75.0, 19.0, 0.28, 0.24),
	Vector4(-15.0, 11.0, 0.16, 0.2),
	Vector4(125.0, 7.0, 0.08, 0.14),
	Vector4(50.0, 4.5, 0.04, 0.1),
]:
	set(value):
		waves = value
		if is_node_ready():
			_push_waves()
## Light the sun glint, sparkles and crest glow follow. Empty = keep the shader's sun_direction.
@export var sun: DirectionalLight3D
## Waves move in the editor too, not only in the game.
@export var animate_in_editor: bool = true
## Seconds the foam of a folding crest stays on the water after the crest has passed, thinning
## out into patches (0 = off: foam only while the crest folds). See crest_foam_memory.gdshader.
@export_range(0.0, 20.0, 0.1, "suffix:s") var crest_foam_linger: float = 0.0:
	set(value):
		crest_foam_linger = value
		if is_node_ready():
			_setup_foam_memory()
## Side of the square of sea around the camera where crest foam stays (m). Past it foam is only
## on the folding crests.
@export var crest_foam_area: float = 256.0:
	set(value):
		crest_foam_area = maxf(value, 1.0)
## Texels per side of that square: crest_foam_area / crest_foam_resolution = meters per texel.
@export var crest_foam_resolution: int = 512:
	set(value):
		crest_foam_resolution = clampi(value, 16, 4096)
		if is_node_ready():
			_setup_foam_memory()

@onready var surface: MeshInstance3D = $Surface

## Wave clock (s).
var wave_time: float = 0.0
var _mat: ShaderMaterial
## Per wave: direction (x, y), wave number k, angular speed.
var _shape: Array[Vector4] = []
## Per wave: height and steepness.
var _size: Array[Vector2] = []
## Per calm zone: the two rows of the transform from world (x, z) to zone space (where the zone
## is a circle of radius 1), plus calm and softness in w. See the calm zone uniforms in the shader.
var _calm_x := PackedVector4Array()
var _calm_z := PackedVector4Array()
var _calm_count: int = 0
## Trail points for the shader, see the trail uniforms in water.gdshader.
var _trail := PackedVector4Array()
var _trail_end := PackedInt32Array()
var _trail_bounds := PackedVector4Array()
var _trail_count: int = 0
## Last calm zones sent, to send them again only when something changed.
var _calm_sent_x := PackedVector4Array()
var _calm_sent_z := PackedVector4Array()
var _camera_below: bool = false
## Crest foam memory: two textures taking turns (one reads the other), their materials, which
## one draws next, and the center of the last one drawn.
var _memory: Array[SubViewport] = []
var _memory_mat: Array[ShaderMaterial] = []
var _memory_turn: int = 0
var _memory_center := Vector2.ZERO
## Foam spots added with add_foam() since the memory was last drawn.
var _stamps := PackedVector4Array()
## True while set_grid() changes several grid settings at once.
var _hold_grid: bool = false


func _ready() -> void:
	surface.mesh = _build_mesh()
	_mat = surface.material_override as ShaderMaterial
	_setup_foam_memory()
	_push_waves()
	_push_calm_zones()
	_push_grid()


## Rebuilds the grid with other cells per ring and another ring count (e.g. low graphics).
func set_grid(cells: int, ring_count: int) -> void:
	# the setters would build the grid once each: build it once, at the end
	_hold_grid = true
	cells_per_level = cells
	levels = ring_count
	_hold_grid = false
	_rebuild_grid()


## Builds the grid again after a grid setting changed (in the inspector or from code). Before
## _ready() there's nothing to rebuild: _ready() builds it.
func _rebuild_grid() -> void:
	if _hold_grid or not is_node_ready():
		return
	surface.mesh = _build_mesh()
	_push_grid()


func _push_grid() -> void:
	_mat.set_shader_parameter("lod_half_cells", _cells() / 2.0)


## The grid is rebuilt on every start: in the editor it's removed before saving, otherwise it
## would be written inside the scene file (several MB).
func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		surface.mesh = null
		# the editor clock is not saved either
		_mat.set_shader_parameter("wave_clock", null)
		_mat.set_shader_parameter("camera_below_water", false)
		_mat.set_shader_parameter("trail_count", 0)
		# the memory texture belongs to this run only
		_mat.set_shader_parameter("crest_foam_memory", null)
		_mat.set_shader_parameter("crest_foam_area", Vector4.ZERO)
		_camera_below = false
		_trail_count = 0
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		surface.mesh = _build_mesh()


func _process(delta: float) -> void:
	_push_calm_zones()
	_push_trails()
	if sun:
		# a DirectionalLight3D shines along its -Z: +Z points towards the sun
		_mat.set_shader_parameter("sun_direction", sun.global_basis.z.normalized())
	var camera := _editor_camera() if Engine.is_editor_hint() else get_viewport().get_camera_3d()
	if animate_in_editor or not Engine.is_editor_hint():
		wave_time += delta
		_push_clock()
	if camera:
		var snap := _coarsest_step()
		var p := camera.global_position
		surface.global_position = Vector3(snappedf(p.x, snap), global_position.y, snappedf(p.z, snap))
		# The underside of the waves is drawn only with the camera underwater. Worked out here
		# once, instead of in every pixel. Checking right where the camera stands is enough:
		# a camera in a trough, lower than a far crest, is still above the water.
		var below := p.y < get_height(p)
		if below != _camera_below:
			_camera_below = below
			_mat.set_shader_parameter("camera_below_water", below)
		_update_foam_memory(p, delta)


## Water height (world y) at world_pos, with the same wave math as wave_offset() in water.gdshader.
## The waves move points sideways, so the water above world_pos is not the flat point at
## world_pos but a nearby one that the waves pushed there. We search for it: start with
## p = world_pos, see where the waves move p, correct p by the difference, repeat `steps`
## times. Then the height of that flat point is the answer.
## Fewer steps are cheaper and off by a few centimeters, fine for small floating things.
## The calm factor is read once at world_pos: the sideways shift is a few decimeters and zones
## fade over meters, so the difference from the shader is invisible.
func get_height(world_pos: Vector3, steps: int = INVERSION_STEPS) -> float:
	var target := Vector2(world_pos.x, world_pos.z)
	var calm := _calm_at(target)
	var p := _flat_point(target, calm, steps)
	var rise := 0.0
	for i in _shape.size():
		rise += _size[i].x * sin(_phase(i, p))
	return global_position.y + rise * calm


## Flat point the waves push to the world point target (x, z): see get_height().
func _flat_point(target: Vector2, calm: float, steps: int) -> Vector2:
	var p := target
	for i in steps:
		p = target - _shift(p) * calm
	return p


## Adds a round spot of foam on the water at world_pos (radius in m, amount 0-1). It stays and
## breaks up like crest foam, so it needs crest_foam_linger above 0 (otherwise nothing happens).
## Used by WaterSplash; call it for anything else that churns the water (a cannonball, a jump).
func add_foam(world_pos: Vector3, radius: float, amount: float = 1.0) -> void:
	if _memory.is_empty() or _stamps.size() >= MAX_FOAM_STAMPS:
		return
	# the foam is stored at flat points: find the one the waves push here
	var target := Vector2(world_pos.x, world_pos.z)
	var p := _flat_point(target, _calm_at(target), 2)
	_stamps.append(Vector4(p.x, p.y, radius, clampf(amount, 0.0, 1.0)))


## Sideways offset the waves give to the flat point p (open sea, before the calm factor).
## Each wave pushes along its direction by (steepness / k) * cos(phase).
func _shift(p: Vector2) -> Vector2:
	var out := Vector2.ZERO
	for i in _shape.size():
		var w := _shape[i]
		out += Vector2(w.x, w.y) * (_size[i].y / w.z * cos(_phase(i, p)))
	return out


## Calm factor at the flat point p: 1 = open sea, lower inside calm zones.
## Moves p into each zone's space (where the zone is a circle of radius 1), checks how far from
## the center it is and fades over the softness band. The calmest zone wins.
## Same math as calm_factor() in water.gdshader.
func _calm_at(p: Vector2) -> float:
	var k := 1.0
	for i in _calm_count:
		var rx := _calm_x[i]
		var rz := _calm_z[i]
		var local := Vector2(rx.x * p.x + rx.y * p.y + rx.z, rz.x * p.x + rz.y * p.y + rz.z)
		var inside := 1.0 - smoothstep(1.0 - rz.w, 1.0, local.length())
		k = minf(k, 1.0 - rx.w * inside)
	return k


## Reads every CalmZone in the scene and sends them to the shader. For each zone we send the
## inverse of its transform (world -> zone space) as two rows, see world_to_disc().
func _push_calm_zones() -> void:
	var zones := get_tree().get_nodes_in_group(CALM_ZONE_GROUP)
	if zones.size() > MAX_CALM_ZONES:
		push_warning("Too many CalmZones (%d): the shader reads %d" % [zones.size(), MAX_CALM_ZONES])
	_calm_count = 0
	_calm_x.resize(MAX_CALM_ZONES)
	_calm_z.resize(MAX_CALM_ZONES)
	for node in zones:
		var zone := node as CalmZone
		if zone == null or _calm_count >= MAX_CALM_ZONES:
			continue
		var t := zone.world_to_disc()
		_calm_x[_calm_count] = Vector4(t.x.x, t.y.x, t.origin.x, zone.calm)
		_calm_z[_calm_count] = Vector4(t.x.y, t.y.y, t.origin.y, zone.softness)
		_calm_count += 1
	for i in range(_calm_count, MAX_CALM_ZONES):
		_calm_x[i] = Vector4.ZERO
		_calm_z[i] = Vector4.ZERO
	# zones rarely move: send them only when something changed
	if _calm_x == _calm_sent_x and _calm_z == _calm_sent_z:
		return
	_calm_sent_x = _calm_x.duplicate()
	_calm_sent_z = _calm_z.duplicate()
	_set_wave_param("calm_row_x", _calm_x)
	_set_wave_param("calm_row_z", _calm_z)
	_set_wave_param("calm_count", _calm_count)


## Packs the points of every WaterTrail for the shader, oldest first: x, z, age 0-1 and the
## half width there (the wake widens as it ages, and is wider where the object went faster).
## A moving trail also gets its object's current position as the newest point, so the wake
## starts right behind it. For each trail the shader also gets where its points end and the
## rectangle around the wake.
func _push_trails() -> void:
	_trail.resize(MAX_TRAIL_POINTS)
	_trail_end.resize(MAX_TRAILS)
	_trail_bounds.resize(MAX_TRAILS)
	var count := 0
	var trails := 0
	for node in get_tree().get_nodes_in_group(WaterTrail.GROUP):
		var trail := node as WaterTrail
		if trail == null or not trail.is_visible_in_tree() or trails >= MAX_TRAILS:
			continue
		var first := count
		var moving := trail.is_moving()
		# Not enough room left: drop the oldest points, never the newest. The wake right behind
		# the object is what everyone looks at; the faded tail can go.
		var room := MAX_TRAIL_POINTS - count - (1 if moving else 0)
		var points := trail.points
		for n in range(maxi(points.size() - room, 0), points.size()):
			var q := points[n]
			var age := trail.age_of(q.w)
			_trail[count] = Vector4(q.x, q.z, age, trail.width_at(q.y, age))
			count += 1
		if moving and count < MAX_TRAIL_POINTS and count > first:
			var p := trail.global_position
			_trail[count] = Vector4(p.x, p.z, 0.0, trail.width_at(trail.speed_factor(), 0.0))
			count += 1
		if count - first < 2:
			count = first  # a single point draws nothing
			continue
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for i in range(first, count):
			var q := _trail[i]
			var reach := q.w * 1.2  # as far as the shader draws around a point
			lo = lo.min(Vector2(q.x - reach, q.y - reach))
			hi = hi.max(Vector2(q.x + reach, q.y + reach))
		_trail_end[trails] = count
		_trail_bounds[trails] = Vector4(lo.x, lo.y, hi.x, hi.y)
		trails += 1
	# no wakes now and none last frame: nothing to send
	if trails == 0 and _trail_count == 0:
		return
	_trail_count = trails
	_mat.set_shader_parameter("trail_points", _trail)
	_mat.set_shader_parameter("trail_end", _trail_end)
	_mat.set_shader_parameter("trail_bounds", _trail_bounds)
	_mat.set_shader_parameter("trail_count", trails)


## Phase of wave i at the flat point p: k * (distance along the wave direction) - speed * time.
func _phase(i: int, p: Vector2) -> float:
	var w := _shape[i]
	return w.z * (w.x * p.x + w.y * p.y) - w.w * wave_time


## Sends how far each wave has traveled (speed * wave_time) to the shaders, wrapped to 0-2*PI.
## The math is done here in 64 bits: the shaders work in 32, and with the raw clock the phase
## would lose precision after a few hours and the waves would jitter.
func _push_clock() -> void:
	var clock := PackedFloat32Array()
	clock.resize(MAX_WAVES)
	for i in _shape.size():
		clock[i] = fposmod(_shape[i].w * wave_time, TAU)
	_set_wave_param("wave_clock", clock)


## Turns each inspector wave (direction in degrees, wavelength, height, steepness) into what
## the math needs: a direction vector, k = 2*PI / wavelength and the speed sqrt(9.8 * k).
func _push_waves() -> void:
	_shape.clear()
	_size.clear()
	var shape := PackedVector4Array()
	var size := PackedVector2Array()
	shape.resize(MAX_WAVES)
	size.resize(MAX_WAVES)
	var total := 0.0
	for w: Vector4 in waves.slice(0, MAX_WAVES):
		var angle := deg_to_rad(w.x)
		var k := TAU / w.y
		_shape.append(Vector4(cos(angle), sin(angle), k, sqrt(GRAVITY * k)))
		_size.append(Vector2(w.z, w.w))
		shape[_shape.size() - 1] = _shape.back()
		size[_size.size() - 1] = _size.back()
		total += w.z
	_set_wave_param("wave_shape", shape)
	_set_wave_param("wave_size", size)
	_set_wave_param("wave_count", _shape.size())
	_push_clock()
	# the waves lift the surface: without a margin the mesh would vanish at the screen edges
	surface.extra_cull_margin = total + 1.0


## Sets a wave, calm zone or clock uniform on the water and on the crest foam memory, which
## repeats the wave math.
func _set_wave_param(param: StringName, value: Variant) -> void:
	_mat.set_shader_parameter(param, value)
	for m in _memory_mat:
		m.set_shader_parameter(param, value)


## Builds the crest foam memory, or removes it when crest_foam_linger is 0. Two SubViewports
## with a ColorRect each, drawing crest_foam_memory.gdshader: each one reads the other's last
## picture. They are internal children, never saved in the scene.
func _setup_foam_memory() -> void:
	var on := crest_foam_linger > 0.0
	var res := crest_foam_resolution
	if on and _memory.size() == 2 and _memory[0].size == Vector2i(res, res):
		return
	for vp in _memory:
		vp.queue_free()
	_memory.clear()
	_memory_mat.clear()
	_mat.set_shader_parameter("crest_foam_memory", null)
	_mat.set_shader_parameter("crest_foam_area", Vector4.ZERO)
	if not on:
		return
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(res, res)
		vp.disable_3d = true
		# float texture: the foam fades by tiny steps every frame
		vp.use_hdr_2d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.size = Vector2(res, res)
		var m := ShaderMaterial.new()
		m.shader = CREST_FOAM_SHADER
		rect.material = m
		vp.add_child(rect)
		add_child(vp, false, Node.INTERNAL_MODE_BACK)
		_memory.append(vp)
		_memory_mat.append(m)
	_memory_mat[0].set_shader_parameter("previous", _memory[1].get_texture())
	_memory_mat[1].set_shader_parameter("previous", _memory[0].get_texture())
	_memory_turn = 0
	# the memory repeats the wave math: give it what the water already has
	for param: StringName in [&"wave_shape", &"wave_size", &"wave_count", &"wave_clock", &"calm_row_x", &"calm_row_z", &"calm_count"]:
		for m in _memory_mat:
			m.set_shader_parameter(param, _mat.get_shader_parameter(param))


## Draws the next crest foam memory around the camera at world position cam, and points the
## water at it. The square moves by whole texels, so the stored foam never slides or blurs.
func _update_foam_memory(cam: Vector3, delta: float) -> void:
	if _memory.is_empty():
		return
	var res := crest_foam_resolution
	var texel := crest_foam_area / res
	var center := Vector2(snappedf(cam.x, texel), snappedf(cam.z, texel))
	var m := _memory_mat[_memory_turn]
	m.set_shader_parameter("area", Vector4(center.x, center.y, crest_foam_area, 1.0 / res))
	m.set_shader_parameter("previous_center", _memory_center)
	m.set_shader_parameter("camera_xz", Vector2(cam.x, cam.z))
	m.set_shader_parameter("decay", exp(-delta / crest_foam_linger))
	m.set_shader_parameter("spread", 1.0 - exp(-delta * CREST_FOAM_SPREAD))
	# Compatibility may give an 8-bit texture: there small fades round back to the same value
	# and the foam would never go, so take away at least half a step
	var min_step := delta * 0.02
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		min_step = maxf(min_step, 0.6 / 255.0)
	m.set_shader_parameter("min_step", min_step)
	m.set_shader_parameter("crest_foam_start", _mat.get_shader_parameter("crest_foam_start"))
	m.set_shader_parameter("crest_foam_end", _mat.get_shader_parameter("crest_foam_end"))
	var stamps := _stamps.duplicate()
	stamps.resize(MAX_FOAM_STAMPS)
	m.set_shader_parameter("foam_stamps", stamps)
	m.set_shader_parameter("foam_stamp_count", _stamps.size())
	_stamps.clear()
	var vp := _memory[_memory_turn]
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mat.set_shader_parameter("crest_foam_memory", vp.get_texture())
	_mat.set_shader_parameter("crest_foam_area", Vector4(center.x, center.y, crest_foam_area, 1.0))
	_memory_center = center
	_memory_turn = 1 - _memory_turn


## In the editor the grid follows the 3D view's camera: the shader blends the rings from the
## camera that draws, and with the grid stuck at the origin the rings wouldn't match.
## EditorInterface is fetched by name because it doesn't exist in exported games.
func _editor_camera() -> Camera3D:
	if not Engine.has_singleton(&"EditorInterface"):
		return null
	return Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0).get_camera_3d()


## Hides the water inside a boat hull: shape of the inside in the hull's space (half_size: half
## width and half length; taper: how far before the tip it narrows; top: height of the side).
## A zero half_size turns the mask off.
func set_hull(xform: Transform3D, half_size: Vector2, taper: float, top: float) -> void:
	_mat.set_shader_parameter("hull_inverse", Projection(xform.affine_inverse()))
	_mat.set_shader_parameter("hull_half_size", half_size)
	_mat.set_shader_parameter("hull_taper", taper)
	_mat.set_shader_parameter("hull_top", top)


func _coarsest_step() -> float:
	return finest_step * pow(2.0, levels - 1)


## cells_per_level as the grid can use it. A multiple of 4, so that a ring's edge and its
## hole fall on the vertices of the coarser ring. At least MIN_CELLS: the camera can be up to
## 2 cells off a ring's center, and the blend into the coarser ring keeps 4 cells away from
## both edges of the ring's band (see vertex() in water.gdshader). With 48 cells that leaves
## a blend about 2.4 cells wide; with fewer it gets so narrow that the step can show.
func _cells() -> int:
	return maxi(ceili(cells_per_level / 4.0) * 4, MIN_CELLS)


## Builds the ring grid (a geometry clipmap). Level 0 is a full square of small cells around
## the camera. Each next level is a square frame around it with cells twice as big, and so on:
## lots of triangles close to the camera where you see detail, few far away.
## Each ring follows the camera on its own, in jumps of 2 of its cells (done in the shader),
## so the hole of a ring is one cell wider than the ring inside it: the cells around the hole
## are "trim", with their own vertices, and the shader folds away the ones the inner ring
## covers.
## UV2 = ring cell size and inner edge (negative = no ring outside to blend into), UV = cell
## index for trim cells, NO_TRIM for the rest. See vertex() in water.gdshader.
## Past the last ring, a flat frame stretches the water out to the horizon.
func _build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	var cells := _cells()
	if cells != cells_per_level:
		push_warning("Water: cells_per_level %d is used as %d" % [cells_per_level, cells])
	var half := int(cells / 2.0)
	var hole := int(half / 2.0)
	var step := finest_step
	var lod := Vector2.ZERO
	for level in levels:
		var inner := hole * step if level > 0 else 0.0
		lod = Vector2(step, inner if level < levels - 1 else -1.0)
		# vertex index of each grid point, -1 inside the hole where no cell uses it
		var row := cells + 1
		var index := PackedInt32Array()
		index.resize(row * row)
		for j in range(-half, half + 1):
			for i in range(-half, half + 1):
				var k := (j + half) * row + (i + half)
				if level > 0 and i > -hole and i <= hole and j > -hole and j <= hole:
					index[k] = -1
					continue
				index[k] = verts.size()
				verts.append(Vector3(i * step, 0.0, j * step))
				uvs.append(NO_TRIM)
				uv2s.append(lod)
		for j in range(-half, half):
			for i in range(-half, half):
				if level > 0 and absi(i) <= hole and absi(j) <= hole:
					if i == -hole or i == hole or j == -hole or j == hole:
						# trim cell: its own 4 vertices, tagged with the cell index, so the
						# shader can fold it away without touching its neighbours
						var t := verts.size()
						for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
							verts.append(Vector3((i + corner.x) * step, 0.0, (j + corner.y) * step))
							uvs.append(Vector2(i, j))
							uv2s.append(lod)
						indices.append_array([t, t + 1, t + 2, t + 1, t + 3, t + 2])
					continue
				var k := (j + half) * row + (i + half)
				var a := index[k]
				var b := index[k + 1]
				var c := index[k + row]
				var d := index[k + row + 1]
				# same winding as PlaneMesh: the front face looks up
				indices.append_array([a, b, c, b, d, c])
		step *= 2.0
	# frame out to the horizon: each segment of the outer edge is stretched outwards, using the
	# same vertices as the edge (no T-junctions)
	var edge := half * step * 0.5
	var stretch := horizon_distance / edge
	var corners: Array[Vector3] = [Vector3(-edge, 0, -edge), Vector3(edge, 0, -edge), Vector3(edge, 0, edge), Vector3(-edge, 0, edge)]
	var segments := cells
	for side in 4:
		var from := corners[side]
		var to := corners[(side + 1) % 4]
		var base := verts.size()
		for k in segments + 1:
			var p := from.lerp(to, float(k) / segments)
			verts.append(p)
			verts.append(p * stretch)
			uvs.append_array([NO_TRIM, NO_TRIM])
			# it moves with the last ring, without blending
			uv2s.append_array([lod, lod])
		for k in segments:
			var a := base + k * 2
			indices.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
