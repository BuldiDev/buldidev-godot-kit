class_name WaterSplash
extends Node3D
## Water splash by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
##
## Put it under anything that hits the water: at the bow of a boat, under a crate that can fall
## in. When it goes into the water fast enough it throws up a splash, and leaves a spot of foam
## on the water (with OceanWater.crest_foam_linger above 0).
##
## How it works: every physics tick it reads the water height where it stands and works out how
## fast it's going into the water: how fast the depth below the surface grows. A falling crate
## goes in at its falling speed; a boat's bow goes in when it drops into a trough or runs into
## the face of a wave. Faster = bigger splash. Call splash() to make one from code (a cannonball).
##
## A splash is made of layers, each with its own timing, which is what makes it feel alive:
## - a crown: a ring of water that shoots up, flares out and falls back tearing into pieces;
## - a ring of foam spreading on the water;
## - drops flying out of it (particles), of many sizes and lifetimes;
## - a jet: a few big drops shooting straight up a moment later, when the crown closes.
## With bow_wave above 0 it also draws a sheet of water peeling off each side of a moving hull,
## and moving_spray throws drops from it all the time.
## The crown, ring and bow wave are drawn by water_splash_sheet.gdshader, the drops by
## water_splash_drops.gdshader.

const DROPS_SHADER := preload("water_splash_drops.gdshader")
const SHEET_SHADER := preload("water_splash_sheet.gdshader")
## Crowns and rings that can be on screen at once for one node.
const POOL := 3
## Delay of the jet after the impact (s).
const JET_DELAY := 0.14

@export var water: OceanWater
@export_group("When")
## Speed into the water (m/s) of the smallest splash: slower, nothing happens.
@export var min_speed: float = 1.0
## Speed into the water (m/s) of the biggest splash.
@export var full_speed: float = 6.0
## How far above or below the surface the node still counts as touching it (m).
@export var reach: float = 0.6
## Least time between two splashes (s).
@export var cooldown: float = 0.35
@export_group("Splash")
## Radius of the crown of the biggest splash (m); 0 = no crown, no foam ring and no jet.
@export var crown_size: float = 1.2
## How long the crown lasts (s); the foam ring lasts twice as long.
@export var crown_time: float = 0.9
## Drops of the smallest and of the biggest splash.
@export var drops: Vector2i = Vector2i(24, 140)
## How high the biggest splash throws its drops (m).
@export var splash_height: float = 3.0
## How far out the drops fly, compared to how high (1 = as far as high).
@export var splash_width: float = 0.6
## How far from the node the drops start (m): about the object's half width, so they come out
## from around it and not from inside it.
@export var spawn_radius: float = 0.5
## Drops also start anywhere along this length behind the node (its +Z, m): along the front of
## a hull instead of only at the tip of the bow. 0 = all from the node.
@export var spawn_length: float = 0.0
## Size of a drop (m).
@export var drop_size: float = 0.12
@export var drop_color: Color = Color(0.96, 1.0, 1.0)
## Part of the object's own speed the drops keep (a moving boat throws them forwards).
@export_range(0.0, 1.0) var inherit_velocity: float = 0.4
## Only throw drops to the sides (a boat's bow): 0 = all around, 1 = only left and right.
@export_range(0.0, 1.0) var sideways: float = 0.0
## Foam spot left by the biggest splash (radius, m); 0 = none.
@export var foam_radius: float = 2.6
@export_group("Moving")
## Length of the sheet of water peeling off each side of the hull while it moves (m), starting
## at this node and going back along its +Z; 0 = none. Put the node at the bow.
@export var bow_wave: float = 0.0
## Half width of the hull where the bow wave starts (m).
@export var bow_wave_width: float = 0.8
## Half width of the hull at its widest (m): the bow wave follows the hull's side as it widens
## from bow_wave_width to this. 0 = the hull is as wide all along (a box).
@export var bow_wave_beam: float = 0.0
## How far behind the bow the hull gets to its widest (m).
@export var bow_wave_entry: float = 2.0
## Speed (m/s) at which the bow wave is full size: as high, as wide and as long as it gets.
@export var bow_wave_speed: float = 6.0
## Length of the bow wave when the hull barely moves, compared to bow_wave: it stretches back
## to its full length as the speed grows to bow_wave_speed. 1 = always as long.
@export_range(0.0, 1.0) var bow_wave_short: float = 0.4
## Drops thrown per meter traveled while the node moves through the water (a bow's steady
## spray); 0 = none. Faster = more drops each second.
@export var moving_spray: float = 0.0
## Speed (m/s) at which the steady spray throws its biggest drops, highest and farthest.
@export var spray_speed: float = 8.0
## How big the steady spray is when slow (x) and at spray_speed (y), as a splash strength:
## 0 = smallest splash, 1 = biggest.
@export var spray_strength: Vector2 = Vector2(0.05, 0.5)
@export_group("")
## Most drops in the air at once, all splashes of this node together.
@export var max_drops: int = 320

var _particles: GPUParticles3D
var _depth: float = INF
var _wait: float = 0.0
var _prev := Vector3.INF
var _velocity := Vector3.ZERO
## No splashes right after the start: objects are still settling on the water.
var _settle: float = 0.5
## Drops of the steady spray owed but not thrown yet (only whole drops are thrown).
var _spray_due: float = 0.0
## Crowns and foam rings (top level, so they stay where they were thrown) and their ages
## (0-1, 1 = free).
var _crowns: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _crown_age := PackedFloat32Array()
var _ring_age := PackedFloat32Array()
## Jets waiting for their moment: x, y, z = where, w = seconds left; and their strengths.
var _jets: Array[Vector4] = []
var _jet_strength := PackedFloat32Array()
## Bow wave sheets (left and right), how big they are now (0-1) and the water height there.
var _bow: Array[MeshInstance3D] = []
var _bow_strength: float = 0.0
var _bow_surface: float = 0.0


func _ready() -> void:
	_build_drops()
	if crown_size > 0.0:
		var crown_mesh := _grid_mesh(32, 6, _sheet_material(0), AABB(Vector3(-8, -1, -8), Vector3(16, 10, 16)))
		var ring_mesh := _grid_mesh(40, 2, _sheet_material(1), AABB(Vector3(-8, -1, -8), Vector3(16, 2, 16)))
		for i in POOL:
			_crowns.append(_sheet_instance(crown_mesh))
			_rings.append(_sheet_instance(ring_mesh))
			_crown_age.append(1.0)
			_ring_age.append(1.0)
	if bow_wave > 0.0:
		var wide := maxf(bow_wave_width, bow_wave_beam) + 4.0
		var bow_mesh := _grid_mesh(24, 5, _sheet_material(2), AABB(Vector3(-wide, -1, -1), Vector3(wide * 2.0, 4, bow_wave + 2)))
		for s: float in [-1.0, 1.0]:
			var m := MeshInstance3D.new()
			m.mesh = bow_mesh
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var beam := bow_wave_beam if bow_wave_beam > 0.0 else bow_wave_width
			m.set_instance_shader_parameter(&"hull", Vector3(bow_wave_width, beam, bow_wave_entry))
			m.set_instance_shader_parameter(&"size", bow_wave)
			m.set_instance_shader_parameter(&"side", s)
			m.set_instance_shader_parameter(&"seed", randf() * 50.0)
			m.visible = false
			add_child(m, false, Node.INTERNAL_MODE_BACK)
			_bow.append(m)


func _physics_process(delta: float) -> void:
	if water == null or delta <= 0.0:
		return
	var p := global_position
	if _prev != Vector3.INF:
		_velocity = (p - _prev) / delta
	_prev = p
	_wait -= delta
	_settle -= delta
	var surface := water.get_height(p, 2)
	var depth := surface - p.y
	if _depth != INF and absf(depth) < reach and _wait <= 0.0 and _settle <= 0.0:
		var speed := (depth - _depth) / delta
		if speed >= min_speed:
			splash(clampf((speed - min_speed) / maxf(full_speed - min_speed, 0.01), 0.0, 1.0))
	_depth = depth
	var touching := absf(depth) < reach
	var flat_speed := Vector2(_velocity.x, _velocity.z).length()
	if moving_spray > 0.0 and touching:
		_spray_due += flat_speed * delta * moving_spray
		if _spray_due >= 1.0:
			var n := int(_spray_due)
			_spray_due -= n
			var k := clampf(flat_speed / maxf(spray_speed, 0.01), 0.0, 1.0)
			_throw(n, lerpf(spray_strength.x, spray_strength.y, k), surface)
	# the bow wave grows and shrinks smoothly with the speed
	var target := clampf(flat_speed / maxf(bow_wave_speed, 0.01), 0.0, 1.0) if touching else 0.0
	_bow_strength = lerpf(_bow_strength, target, 1.0 - exp(-4.0 * delta))
	_bow_surface = surface


func _process(delta: float) -> void:
	var life := maxf(crown_time, 0.05)
	for i in _crowns.size():
		_crown_age[i] = _age(_crowns[i], _crown_age[i], delta / life)
		_ring_age[i] = _age(_rings[i], _ring_age[i], delta / (life * 2.0))
		# the ring lies on the water: follow it up and down
		if _ring_age[i] < 1.0 and water:
			var r := _rings[i]
			r.global_position.y = water.get_height(r.global_position, 1)
	for i in range(_jets.size() - 1, -1, -1):
		var j := _jets[i]
		j.w -= delta
		_jets[i] = j
		if j.w <= 0.0:
			_jet(Vector3(j.x, j.y, j.z), _jet_strength[i])
			_jets.remove_at(i)
			_jet_strength.remove_at(i)
	for m in _bow:
		m.visible = _bow_strength > 0.03
		if m.visible:
			m.set_instance_shader_parameter(&"strength", _bow_strength)
			# longer the faster the hull goes
			m.set_instance_shader_parameter(&"size", bow_wave * lerpf(bow_wave_short, 1.0, _bow_strength))
			# the sheet starts at the water, whatever the hull does
			m.global_position.y = _bow_surface - 0.05


## Throws a splash now, on the water below the node. strength: 0 = smallest, 1 = biggest.
func splash(strength: float) -> void:
	if water == null:
		return
	_wait = cooldown
	var p := global_position
	var surface := water.get_height(p, 2)
	var s := clampf(strength, 0.0, 1.0)
	var at := Vector3(p.x, surface, p.z)
	_throw(int(round(lerpf(drops.x, drops.y, s))), s, surface)
	if not _crowns.is_empty():
		var size := crown_size * lerpf(0.45, 1.0, s)
		_start_sheet(_crowns, _crown_age, at, size, s)
		_start_sheet(_rings, _ring_age, at, size, s)
		_jets.append(Vector4(at.x, at.y, at.z, JET_DELAY))
		_jet_strength.append(s)
	if foam_radius > 0.0:
		water.add_foam(at, foam_radius * lerpf(0.4, 1.0, s), lerpf(0.6, 1.0, s))


## Throws count drops of a splash of strength s (0-1) from the water at height surface.
## Most drops are small and fast, a few are big and slow: that mix is what reads as water.
func _throw(count: int, s: float, surface: float) -> void:
	var p := global_position
	var top := splash_height * lerpf(0.25, 1.0, s)
	var carry := Vector3(_velocity.x, 0.0, _velocity.z) * inherit_velocity
	# sideways: left and right of the node's forward (-Z)
	var right := global_basis.x
	right = Vector3(right.x, 0.0, right.z).normalized() if right.length() > 0.01 else Vector3.RIGHT
	var back := global_basis.z
	back = Vector3(back.x, 0.0, back.z).normalized() if back.length() > 0.01 else Vector3.BACK
	for i in count:
		var angle := randf() * TAU
		var out := Vector3(cos(angle), 0.0, sin(angle))
		if sideways > 0.0:
			var side := right * (1.0 if randf() < 0.5 else -1.0)
			out = out.lerp(side, sideways).normalized()
		# r near 0: a big slow drop; near 1: a small fast one
		var r := randf()
		# a drop thrown up at v reaches v^2 / 2g: the fastest reach `top`
		var up := sqrt(2.0 * 9.8 * top) * lerpf(0.35, 1.0, sqrt(r))
		var velocity := out * up * splash_width * randf_range(0.5, 1.3) + Vector3(0.0, up, 0.0) + carry
		var start := Vector3(p.x, surface, p.z) + out * spawn_radius * randf_range(0.6, 1.0) \
				+ back * spawn_length * randf() * randf()
		var size := drop_size * lerpf(1.8, 0.45, r) * lerpf(0.7, 1.2, s)
		_emit(start, velocity, size, randf_range(0.45, 1.0))


## The jet: a few big drops shooting straight up from the middle, after the crown.
func _jet(at: Vector3, s: float) -> void:
	var top := splash_height * lerpf(0.4, 1.3, s)
	for i in int(lerpf(2.0, 6.0, s)):
		var up := sqrt(2.0 * 9.8 * top) * randf_range(0.6, 1.0)
		var wobble := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.4
		_emit(at, Vector3(0.0, up, 0.0) + wobble, drop_size * randf_range(1.6, 2.6), randf_range(0.7, 1.0))


## Throws one drop. life: how long it lives compared to the others (0-1).
func _emit(start: Vector3, velocity: Vector3, size: float, life: float) -> void:
	var color := drop_color.darkened(randf() * 0.08)
	color.a = life
	var flags := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE \
			| GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR
	_particles.emit_particle(Transform3D(Basis.from_scale(Vector3.ONE * size), start), velocity, color, Color(), flags)


## Starts the oldest sheet of a pool at `at`.
func _start_sheet(pool: Array[MeshInstance3D], ages: PackedFloat32Array, at: Vector3, size: float, s: float) -> void:
	var oldest := 0
	for i in ages.size():
		if ages[i] > ages[oldest]:
			oldest = i
	var m := pool[oldest]
	ages[oldest] = 0.0
	m.global_position = at
	m.rotation.y = randf() * TAU
	m.set_instance_shader_parameter(&"size", size)
	m.set_instance_shader_parameter(&"strength", s)
	m.set_instance_shader_parameter(&"seed", randf() * 50.0)
	m.set_instance_shader_parameter(&"age", 0.0)
	m.visible = true


## Moves a sheet's age on by step and hides it when it's done; returns the new age.
func _age(m: MeshInstance3D, age: float, step: float) -> float:
	if age >= 1.0:
		return age
	age = minf(age + step, 1.0)
	m.set_instance_shader_parameter(&"age", age)
	m.visible = age < 1.0
	return age


func _build_drops() -> void:
	_particles = GPUParticles3D.new()
	_particles.amount = max_drops
	_particles.lifetime = 2.0
	_particles.emitting = false
	# drops stay where they were thrown, they don't follow the node
	_particles.local_coords = false
	_particles.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 10, 16))
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ShaderMaterial.new()
	process.shader = DROPS_SHADER
	_particles.process_material = process
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	# flat white blobs, like the foam: lit, they would turn grey on the shaded side
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	_particles.draw_pass_1 = mesh
	add_child(_particles, false, Node.INTERNAL_MODE_BACK)


func _sheet_material(shape: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHEET_SHADER
	m.set_shader_parameter(&"shape", shape)
	m.set_shader_parameter(&"color", drop_color)
	return m


func _sheet_instance(mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.top_level = true
	m.visible = false
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m, false, Node.INTERNAL_MODE_BACK)
	return m


## A flat grid of cols x rows cells with UV from 0 to 1: the sheet shader gives it its shape.
## The bounding box has to be given by hand, since the shape only exists in the shader.
func _grid_mesh(cols: int, rows: int, mat: Material, box: AABB) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in rows + 1:
		for i in cols + 1:
			verts.append(Vector3(float(i) / cols, float(j) / rows, 0.0))
			uvs.append(Vector2(float(i) / cols, float(j) / rows))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			indices.append_array([a, a + 1, a + cols + 1, a + 1, a + cols + 2, a + cols + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	mesh.custom_aabb = box
	return mesh
