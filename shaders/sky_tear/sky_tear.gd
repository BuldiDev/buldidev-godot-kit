class_name SkyTear
extends Node3D
## Sky tear by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
##
## Draws lines across the sky, rips the sky along them like paper and shows a second sky
## through the gaps. The first sky is the one the scene already has, whatever it is: the
## tears are drawn over it by the Rift child (sky_tear.gdshader), only while there are any.
## This node:
## 1. Collects each line, either drawn point by point (begin_stroke, add_stroke_point,
##    end_stroke) or given whole (tear_along, tear_between), smooths it and sends it to
##    the shader.
## 2. Plays each tear's animation: the line is written, charges up, the rip runs along it,
##    the gap springs open. heal() brings the two flaps back together until they join,
##    then the line is unwritten, from its end back to its start, and disappears.
## 3. Throws scraps of sky from the rip's head while it runs (Shreds child, shred.gdshader).
## 4. Sends the lines to the materials of the objects that live behind the sky
##    (behind_materials), so they only show through the gaps.
##
## Every point of a line is a direction from the camera, not a position: the sky is
## infinitely far, so only where you look matters. With a mouse, use
## Camera3D.project_ray_normal(mouse_position).
##
## Up to MAX_TEARS tears at the same time. They can cross: the gaps merge.
##
## The second sky and the look of the tears are set on this node (Skies and Look groups),
## which writes them into the Rift's material. Finer settings are in that material.

## A line has started: the pen has moved after begin_stroke(), or tear_along() was called.
signal stroke_started
## A line is complete and the paper gives way: a good moment for a camera shake or a sound.
signal tear_started
signal tear_opened
## A tear has closed and its line has faded.
signal tear_closed

enum State { DRAWING, WRITING, CHARGING, RIPPING, OPENING, OPEN, HEALING, RETRACTING, FADING }

## Tears the shader can draw at once (MAX_TEARS in sky_tear.gdshader).
const MAX_TEARS := 6
## Points of one line the shader can read (POINTS_PER_TEAR in sky_tear.gdshader).
const POINTS_PER_TEAR := 32
## Longest arc between two points of the line the shader reads (degrees): a straight line gets
## a point this often.
const MAX_ARC := 20.0
## The line the shader reads stays this close to the drawn one (degrees).
const LINE_TOLERANCE := 0.05
## Width of the gap while the rip is still running, as a part of the full width.
const RIP_GAP := 0.3
## A line too short to tear fades out in this time (s).
const FADE_TIME := 0.45

## Materials of the objects that live behind the sky: behind_sky.gdshader, or your own
## shader that includes sky_tear.gdshaderinc. They get the lines too, so those objects only
## show through the gaps until they come out.
@export var behind_materials: Array[ShaderMaterial] = []
## The flaps of a tear are shaded as if lit by this light. Empty = lit from above.
@export var sun: DirectionalLight3D

@export_group("Skies")
## The sky behind the tears: a panorama image. Empty = the built-in nebula.
@export var second_sky: Texture2D:
	set(value):
		second_sky = value
		_apply_look()
## Brightness of the second sky.
@export_range(0.0, 8.0) var second_sky_energy: float = 1.0:
	set(value):
		second_sky_energy = value
		_apply_look()
## Turns the second sky around the vertical (degrees): choose what shows behind a tear.
@export_range(-180.0, 180.0) var second_sky_rotation: float = 0.0:
	set(value):
		second_sky_rotation = value
		_apply_look()
## The second sky keeps turning slowly at this speed (degrees per second).
@export var second_sky_spin: float = 0.6:
	set(value):
		second_sky_spin = value
		_apply_look()

@export_group("Look")
## Light that leaks from the tears: the rim of the edges, the rays, the flash.
@export var rift_color: Color = Color(0.75, 0.35, 1.0):
	set(value):
		rift_color = value
		_apply_look()
## How bright that light is on the torn edges.
@export_range(0.0, 4.0) var edge_glow: float = 0.55:
	set(value):
		edge_glow = value
		_apply_look()
## How strong the rays over the first sky are.
@export_range(0.0, 2.0) var rays: float = 0.2:
	set(value):
		rays = value
		_apply_look()
## Color of the drawn line and of the spark.
@export var line_color: Color = Color(1.0, 0.82, 0.5):
	set(value):
		line_color = value
		_apply_look()
## Thickness of the drawn line (degrees).
@export_range(0.02, 1.0) var line_width: float = 0.16:
	set(value):
		line_width = value
		_apply_look()
## Shape of the ends of a tear: below 1 round, above 1 long thin points.
@export_range(0.3, 4.0) var tip_sharpness: float = 1.7:
	set(value):
		tip_sharpness = value
		_apply_look()
## How far the rip strays from the line you drew, as a part of the gap's width.
@export_range(0.0, 0.5) var edge_wander: float = 0.14:
	set(value):
		edge_wander = value
		_apply_look()
## Width of the band of bare paper on the torn edges, as a part of the gap's width. 0 = none.
@export_range(0.0, 1.0) var paper_edge: float = 0.22:
	set(value):
		paper_edge = value
		_apply_look()
## Color of that bare paper, and of the back of the scraps.
@export var paper_color: Color = Color(0.94, 0.92, 0.86):
	set(value):
		paper_color = value
		_apply_look()
## Printed face of the scraps: set it close to the main color of your first sky.
@export var shred_color: Color = Color(0.3, 0.5, 0.85):
	set(value):
		shred_color = value
		_apply_look()

@export_group("Line")
## A new point is taken when the pen has moved this far (degrees).
@export_range(0.1, 5.0) var point_spacing: float = 0.6
## Shorter lines than this (degrees) don't tear: they fade out.
@export var min_length: float = 5.0
## The line stops growing here (degrees).
@export var max_length: float = 150.0

@export_group("Tear")
## Half width of the gap at its widest, as a part of the line's length.
@export var width_ratio: float = 0.11
## Limits of that half width (degrees), whatever the line's length.
@export var min_width: float = 1.5
@export var max_width: float = 6.5

@export_group("Timing")
## Time (s) to write a line given with tear_along() or tear_between().
@export var write_time: float = 0.35
## The complete line glows brighter for this long (s) before the sky rips.
@export var charge_time: float = 0.3
## Time (s) the rip takes to run from one end of the line to the other.
@export var rip_time: float = 0.5
## Time (s) the gap takes to spring open after that.
@export var open_time: float = 0.9
## Time (s) the two flaps take to come together and join.
@export var heal_time: float = 0.6
## Time (s) the line then takes to be unwritten, from its end back to its start.
@export var retract_time: float = 0.45
## A tear closes by itself after this many seconds open. 0 = stays open until heal().
@export var auto_heal: float = 0.0

@export_group("Shreds")
## Scraps of sky thrown by one tear. They are the particles of the Shreds child in
## sky_tear.tscn: change their look, fall and lifetime there. 0 = none.
@export var shred_count: int = 70
## How far from the camera they fly (m). Keep it inside the camera's far plane.
@export var shred_distance: float = 150.0


## One line and the state of its tear.
class Tear:
	var state: State = State.DRAWING
	var raw := PackedVector3Array()      # the line as it was drawn
	var points := PackedVector3Array()   # the line the shader reads: few points, more where it bends
	var along := PackedFloat32Array()    # how far along the line each of those points is (0..1)
	var length := 0.0                    # radians
	var rip_seed := 0.0                  # a different rip for every line
	var time := 0.0                      # seconds in the current state
	var head := 1.0                      # the line is visible up to here (0..1)
	var ink := 1.0
	var spark := 1.0
	var spark_at := 1.0                  # where the spark is along the line (0..1)
	var rip := 0.0
	var widen := 0.0
	var burst := 0.0
	var born := 0                        # order of creation
	var ink_from := 1.0                  # ink when the current state began
	var widen_from := 0.0

	func enter(new_state: State) -> void:
		state = new_state
		time = 0.0
		ink_from = ink
		widen_from = widen

	## Direction of the point at `along` (0..1) of the line.
	func direction_at(where: float) -> Vector3:
		where = clampf(where, 0.0, 1.0)
		var i := 0
		while i < points.size() - 2 and along[i + 1] < where:
			i += 1
		var span := along[i + 1] - along[i]
		var k := (where - along[i]) / span if span > 0.0 else 0.0
		return points[i].slerp(points[i + 1], clampf(k, 0.0, 1.0)).normalized()


## 0 closed, 1 fully open (a little above while it springs open): the widest tear.
var open_amount: float = 0.0

var _tears: Array[Tear] = []   # one per slot of the shader, null where the slot is free
var _drawing: Tear             # the one being drawn by hand, if any
var _pen_is_down := false      # begin_stroke() was called and the pen hasn't moved yet
var _pen_down := Vector3.ZERO  # where
var _shred_debt := 0.0         # scraps owed, including fractions
var _births := 0               # tears made so far
var _material: ShaderMaterial  # of the Rift
@onready var _rift: MeshInstance3D = get_node_or_null("Rift")
@onready var _particles: GPUParticles3D = get_node_or_null("Shreds")


func _ready() -> void:
	_tears.resize(MAX_TEARS)
	if _rift:
		_material = _rift.get_active_material(0) as ShaderMaterial
		_rift.visible = false
	if _material == null:
		push_warning("SkyTear: no Rift child to draw the tears. Add sky_tear.tscn to the scene, not the script alone.")
	_apply_look()
	_send()


## Puts the pen on the sky at this direction. The line starts when the pen first moves
## (add_stroke_point): a press and a release in the same place draw nothing and close nothing.
## If MAX_TEARS tears are already there when it moves, the oldest one closes to make room
## and this line is not started.
func begin_stroke(direction: Vector3) -> void:
	if _drawing:
		return
	_pen_down = direction.normalized()
	_pen_is_down = true


func add_stroke_point(direction: Vector3) -> void:
	direction = direction.normalized()
	if _pen_is_down:
		if _pen_down.angle_to(direction) < deg_to_rad(point_spacing):
			return
		# the pen has moved: now it is a line, and it takes its place among the tears
		_pen_is_down = false
		var tear := _new_tear()
		if tear == null:
			return
		tear.raw.append(_pen_down)
		_drawing = tear
		stroke_started.emit()
	if _drawing == null:
		return
	var raw := _drawing.raw
	if raw[raw.size() - 1].angle_to(direction) < deg_to_rad(point_spacing):
		return
	if _line_length(raw) >= deg_to_rad(max_length):
		return
	raw.append(direction)
	_drawing.raw = raw
	_set_line(_drawing, raw)


## Ends the line. Returns true if it tears, false if it was shorter than min_length (it
## fades out).
func end_stroke() -> bool:
	_pen_is_down = false
	if _drawing == null:
		return false
	var tear := _drawing
	_drawing = null
	if tear.raw.size() < 2 or _line_length(tear.raw) < deg_to_rad(min_length):
		tear.spark = 0.0
		tear.enter(State.FADING)
		return false
	_set_line(tear, _smoothed(tear.raw))
	tear.enter(State.CHARGING)
	return true


## Writes a line through these directions and tears along it.
func tear_along(directions: PackedVector3Array) -> void:
	if directions.size() < 2:
		return
	var tear := _new_tear()
	if tear == null:
		return
	for d in directions:
		tear.raw.append(d.normalized())
	_set_line(tear, _smoothed(tear.raw))
	tear.head = 0.0
	tear.spark_at = 0.0
	tear.enter(State.WRITING)
	stroke_started.emit()


## Writes a straight line between two directions and tears along it.
func tear_between(from: Vector3, to: Vector3) -> void:
	tear_along(PackedVector3Array([from, to]))


## Closes every open tear.
func heal() -> void:
	for tear in _tears:
		if tear and (tear.state == State.OPEN or tear.state == State.OPENING):
			tear.enter(State.HEALING)


## Closes the open tear at this direction. Returns false if there is none there.
func heal_at(direction: Vector3) -> bool:
	direction = direction.normalized()
	var nearest: Tear = null
	var nearest_distance := INF
	for tear in _tears:
		if tear == null or (tear.state != State.OPEN and tear.state != State.OPENING):
			continue
		var distance := INF
		for i in tear.points.size() - 1:
			var a := tear.points[i]
			var b := tear.points[i + 1]
			distance = minf(distance, _arc_distance(direction, a, b, a.cross(b).normalized()))
		# inside the gap, more or less: its half width from the line
		if distance < _width(tear) * 1.2 and distance < nearest_distance:
			nearest = tear
			nearest_distance = distance
	if nearest == null:
		return false
	nearest.enter(State.HEALING)
	return true


## Direction of the middle of the newest open tear, or Vector3.ZERO if no tear is open: where
## to send something through.
func last_tear_center() -> Vector3:
	var newest := _newest_open()
	return newest.direction_at(0.5) if newest else Vector3.ZERO


## Which way the newest open tear runs at its middle: a direction at right angles to
## last_tear_center(), or Vector3.ZERO if no tear is open. Lean what comes through this way
## and the part of it that is still behind the sky shows along the gap.
func last_tear_tangent() -> Vector3:
	var newest := _newest_open()
	if newest == null:
		return Vector3.ZERO
	var center := newest.direction_at(0.5)
	var run := newest.direction_at(0.6) - newest.direction_at(0.4)
	return (run - center * run.dot(center)).normalized()


## True when the sky is whole: no tears and no lines.
func is_idle() -> bool:
	for tear in _tears:
		if tear:
			return false
	return true


func _process(delta: float) -> void:
	if is_idle():
		return
	# the quad that draws the tears stays on the camera, so it is never culled
	var camera := get_viewport().get_camera_3d()
	if _rift and camera:
		_rift.global_position = camera.global_position
	_set_parameter(&"light_direction", sun.global_basis.z if sun else Vector3(0.3, 0.8, 0.3))
	open_amount = 0.0
	for slot in MAX_TEARS:
		var tear := _tears[slot]
		if tear == null:
			continue
		if _advance(tear, delta):
			open_amount = maxf(open_amount, tear.widen * tear.rip)
		else:
			_tears[slot] = null
			tear_closed.emit()
	_send()
	if is_idle() and _rift:
		_rift.visible = false


## Moves one tear forward in time. Returns false when it is over.
func _advance(tear: Tear, delta: float) -> bool:
	tear.time += delta
	match tear.state:
		State.WRITING:
			tear.head = minf(tear.time / maxf(write_time, 0.001), 1.0)
			tear.spark_at = tear.head
			if tear.head >= 1.0:
				tear.enter(State.CHARGING)
		State.CHARGING:
			var k := minf(tear.time / maxf(charge_time, 0.001), 1.0)
			tear.head = 1.0
			tear.ink = 1.0 + 1.5 * k * k
			tear.spark = 1.0 - k
			if k >= 1.0:
				tear.rip = 0.0
				tear.spark_at = 0.0
				_place_particles()
				tear.enter(State.RIPPING)
				tear_started.emit()
		State.RIPPING:
			var k := minf(tear.time / maxf(rip_time, 0.001), 1.0)
			# paper gives way in jerks: slow start, then it catches and lets go a few times
			var previous := tear.rip
			tear.rip = clampf(pow(k, 1.5) + 0.05 * sin(k * PI * 5.0) * (1.0 - k), previous, 1.0)
			tear.widen = RIP_GAP
			tear.burst = 1.0 - 0.5 * k
			tear.spark = 1.0
			tear.spark_at = tear.rip
			_throw_shreds(tear, previous, tear.rip)
			if k >= 1.0:
				tear.enter(State.OPENING)
		State.OPENING:
			var x := tear.time / maxf(open_time, 0.001)
			# a spring: past the full width, back, and it settles
			tear.widen = 1.0 - (1.0 - RIP_GAP) * exp(-5.0 * x) * cos(9.0 * x)
			tear.ink = maxf(tear.ink_from * (1.0 - x * 3.0), 0.0)
			tear.spark = maxf(1.0 - x * 5.0, 0.0)
			tear.burst = 0.5 * exp(-5.0 * x)
			if x >= 1.6:
				tear.widen = 1.0
				tear.burst = 0.0
				tear.enter(State.OPEN)
				tear_opened.emit()
		State.OPEN:
			if auto_heal > 0.0 and tear.time >= auto_heal:
				tear.enter(State.HEALING)
		State.HEALING:
			# the two flaps come together along the whole line and join: slow to start, then
			# they snap shut, and the line is left glowing where they met
			var k := minf(tear.time / maxf(heal_time, 0.001), 1.0)
			tear.widen = tear.widen_from * (1.0 - k * k * (3.0 - 2.0 * k))
			tear.head = 1.0
			tear.ink = lerpf(tear.ink_from, 1.3, k)
			tear.spark = 0.0
			tear.burst = 0.0
			if k >= 1.0:
				tear.widen = 0.0
				tear.enter(State.RETRACTING)
		State.RETRACTING:
			# then the line is unwritten: from its end back to where the pen first touched
			# the sky, and there it disappears
			var k := minf(tear.time / maxf(retract_time, 0.001), 1.0)
			tear.head = 1.0 - k
			tear.spark_at = tear.head
			tear.spark = minf(k * 8.0, 1.0)
			if k >= 1.0:
				return false
		State.FADING:
			var k := minf(tear.time / FADE_TIME, 1.0)
			tear.ink = tear.ink_from * (1.0 - k)
			if k >= 1.0:
				return false
	return true


func _newest_open() -> Tear:
	var newest: Tear = null
	for tear in _tears:
		if tear and (tear.state == State.OPEN or tear.state == State.OPENING) and (newest == null or tear.born > newest.born):
			newest = tear
	return newest


## A tear in a free slot, or null if there is none: then the oldest open tear starts closing.
func _new_tear() -> Tear:
	for slot in MAX_TEARS:
		if _tears[slot] == null:
			var tear := Tear.new()
			tear.born = _births
			_births += 1
			_tears[slot] = tear
			if _rift:
				_rift.visible = true
			return tear
	var oldest: Tear = null
	for tear in _tears:
		if tear.state == State.OPEN and (oldest == null or tear.time > oldest.time):
			oldest = tear
	if oldest:
		oldest.enter(State.HEALING)
	return null


## Takes a drawn line and gets what the shader needs: the few points that are enough to
## follow it (the shader draws an arc between each two, and pays for every arc on every pixel
## of sky, so a straight line gets very few and a bend gets more) and how far along the line
## each of them is.
func _set_line(tear: Tear, line: PackedVector3Array) -> void:
	line = _densified(line)
	tear.points = PackedVector3Array()
	tear.along = PackedFloat32Array()
	# length of the line up to each of its points
	var walked := PackedFloat32Array()
	walked.resize(line.size())
	for i in range(1, line.size()):
		walked[i] = walked[i - 1] + line[i - 1].angle_to(line[i])
	tear.length = walked[line.size() - 1] if line.size() > 0 else 0.0
	if line.size() < 2 or tear.length <= 0.0:
		return
	for i in _key_points(line, walked):
		tear.points.append(line[i])
		tear.along.append(walked[i] / tear.length)
	# from the line itself, so the same line always rips the same way
	tear.rip_seed = fposmod(line[0].x * 91.7 + line[line.size() - 1].y * 57.3, 100.0)


## The same line with a point at least every 2 degrees, so a long straight stretch has
## places where it can be cut.
func _densified(line: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in line.size():
		if i > 0:
			var pieces := ceili(line[i - 1].angle_to(line[i]) / deg_to_rad(2.0))
			for k in range(1, pieces):
				out.append(line[i - 1].slerp(line[i], float(k) / pieces).normalized())
		out.append(line[i])
	return out


## Indices of the points of `line` to keep. From each kept point the next one is as far as
## one arc can go: until the line strays more than LINE_TOLERANCE from the arc, or the arc is
## longer than MAX_ARC. So the points already kept don't move while a line is being drawn.
## If the line bends too much for the shader's room, it is followed less closely, evenly.
func _key_points(line: PackedVector3Array, walked: PackedFloat32Array) -> PackedInt32Array:
	var tolerance := deg_to_rad(LINE_TOLERANCE)
	var keys := _keys_within(line, walked, tolerance)
	for attempt in 6:
		if keys.size() <= POINTS_PER_TEAR:
			return keys
		# how far a line strays from an arc grows with the square of the arc's length
		tolerance *= 1.15 * pow(float(keys.size() - 1) / (POINTS_PER_TEAR - 1), 2.0)
		keys = _keys_within(line, walked, tolerance)
	# still too many: one every so many
	var fewer := PackedInt32Array()
	for i in POINTS_PER_TEAR:
		fewer.append(keys[roundi(float(i) * (keys.size() - 1) / (POINTS_PER_TEAR - 1))])
	return fewer


func _keys_within(line: PackedVector3Array, walked: PackedFloat32Array, tolerance: float) -> PackedInt32Array:
	var last := line.size() - 1
	var keys := PackedInt32Array([0])
	var from := 0
	while from < last:
		var good := from + 1   # an arc to the very next point always fits
		var bad := last + 1    # the nearest point known to be too far, if any
		# twice as far every time while it fits, then close in on the furthest point that does
		var reach := 2
		while from + reach <= last:
			if _fits(line, walked, from, from + reach, tolerance):
				good = from + reach
				reach *= 2
			else:
				bad = from + reach
				break
		if bad > last and good < last:
			if _fits(line, walked, from, last, tolerance):
				good = last
			else:
				bad = last
		while bad - good > 1:
			var middle := (good + bad) / 2
			if _fits(line, walked, from, middle, tolerance):
				good = middle
			else:
				bad = middle
		keys.append(good)
		from = good
	return keys


## True if one arc can stand for the stretch of `line` between the points `from` and `to`.
func _fits(line: PackedVector3Array, walked: PackedFloat32Array, from: int, to: int, tolerance: float) -> bool:
	if walked[to] - walked[from] > deg_to_rad(MAX_ARC):
		return false
	var a := line[from]
	var b := line[to]
	var normal := a.cross(b).normalized()
	for i in range(from + 1, to):
		if _arc_distance(line[i], a, b, normal) > tolerance:
			return false
	return true


## Distance (radians, for small ones) from the direction p to the arc between a and b.
## normal = a.cross(b).normalized(): zero when a and b are the same point.
func _arc_distance(p: Vector3, a: Vector3, b: Vector3, normal: Vector3) -> float:
	var above := p.dot(normal)
	var on_circle := p - normal * above
	if normal != Vector3.ZERO and a.cross(on_circle).dot(normal) >= 0.0 and on_circle.cross(b).dot(normal) >= 0.0:
		return absf(above)
	return minf(p.distance_to(a), p.distance_to(b))


## Rounds the corners of a hand-drawn line (Chaikin, twice), keeping both ends.
func _smoothed(line: PackedVector3Array) -> PackedVector3Array:
	for pass_index in 2:
		if line.size() < 3:
			break
		var out := PackedVector3Array([line[0]])
		for i in line.size() - 1:
			out.append(line[i].slerp(line[i + 1], 0.25))
			out.append(line[i].slerp(line[i + 1], 0.75))
		out.append(line[line.size() - 1])
		line = out
	return line


func _line_length(line: PackedVector3Array) -> float:
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].angle_to(line[i + 1])
	return total


## Half width of a tear's gap at its widest (radians).
func _width(tear: Tear) -> float:
	return clampf(tear.length * width_ratio, deg_to_rad(min_width), deg_to_rad(max_width))


func _send() -> void:
	var stroke := PackedVector4Array()
	stroke.resize(MAX_TEARS * POINTS_PER_TEAR)
	var bounds := PackedVector4Array()
	var line := PackedVector4Array()
	var state := PackedVector4Array()
	var spark := PackedVector4Array()
	var burst := PackedFloat32Array()
	bounds.resize(MAX_TEARS)
	line.resize(MAX_TEARS)
	state.resize(MAX_TEARS)
	spark.resize(MAX_TEARS)
	burst.resize(MAX_TEARS)
	var used := 0
	for slot in MAX_TEARS:
		var tear := _tears[slot]
		if tear == null:
			continue
		used = slot + 1
		var count := tear.points.size()
		var center := Vector3.ZERO
		for i in count:
			var p := tear.points[i]
			stroke[slot * POINTS_PER_TEAR + i] = Vector4(p.x, p.y, p.z, tear.along[i])
			center += p
		center = center.normalized() if center.length() > 0.001 else Vector3.UP
		var reach := 0.0
		for p in tear.points:
			reach = maxf(reach, p.distance_to(center))
		bounds[slot] = Vector4(center.x, center.y, center.z, reach)
		line[slot] = Vector4(count, tear.length, tear.rip_seed, _width(tear))
		state[slot] = Vector4(tear.head, tear.ink, tear.rip, tear.widen)
		var at := tear.direction_at(tear.spark_at) if count >= 2 else tear.raw[0]
		spark[slot] = Vector4(at.x, at.y, at.z, tear.spark)
		burst[slot] = tear.burst
	_set_parameter(&"stroke", stroke)
	_set_parameter(&"tear_count", used)
	_set_parameter(&"tear_bounds", bounds)
	_set_parameter(&"tear_line", line)
	_set_parameter(&"tear_state", state)
	_set_parameter(&"tear_spark", spark)
	_set_parameter(&"tear_burst", burst)


## Sets a shader parameter on the Rift and on every material behind the sky.
func _set_parameter(parameter: StringName, value: Variant) -> void:
	if _material:
		_material.set_shader_parameter(parameter, value)
	for material in behind_materials:
		if material:
			material.set_shader_parameter(parameter, value)


## Writes the Skies and Look settings into the materials and the scraps.
func _apply_look() -> void:
	_set_parameter(&"b_use_panorama", second_sky != null)
	_set_parameter(&"b_panorama", second_sky)
	_set_parameter(&"b_energy", second_sky_energy)
	_set_parameter(&"b_rotation", deg_to_rad(second_sky_rotation))
	_set_parameter(&"b_spin", deg_to_rad(second_sky_spin))
	_set_parameter(&"rift_color", rift_color)
	_set_parameter(&"rim_glow", edge_glow)
	_set_parameter(&"ray_strength", rays)
	_set_parameter(&"ink_color", line_color)
	_set_parameter(&"ink_width", deg_to_rad(line_width))
	_set_parameter(&"tip_sharpness", tip_sharpness)
	_set_parameter(&"edge_wander", edge_wander)
	_set_parameter(&"edge_paper", paper_edge)
	_set_parameter(&"paper_color", paper_color)
	var scraps := get_node_or_null("Shreds") as GPUParticles3D
	if scraps and scraps.draw_pass_1 and scraps.draw_pass_1.surface_get_material(0) is ShaderMaterial:
		var look: ShaderMaterial = scraps.draw_pass_1.surface_get_material(0)
		look.set_shader_parameter(&"sky_color", shred_color)
		look.set_shader_parameter(&"paper_color", paper_color)


# --- shreds -----------------------------------------------------------------------------

## The scraps live in the world, around where the camera was when the sky ripped.
func _place_particles() -> void:
	var camera := get_viewport().get_camera_3d()
	if _particles and camera:
		_particles.global_position = camera.global_position


## Throws the scraps owed for the stretch of line the rip has just run through.
func _throw_shreds(tear: Tear, from_along: float, to_along: float) -> void:
	if _particles == null or shred_count <= 0 or tear.points.size() < 2:
		return
	_shred_debt += shred_count * (to_along - from_along)
	var origin := _particles.global_position
	while _shred_debt >= 1.0:
		_shred_debt -= 1.0
		var along := randf_range(from_along, to_along)
		var direction := tear.direction_at(along)
		var tangent := (tear.direction_at(along + 0.02) - tear.direction_at(along - 0.02)).normalized()
		var sideways := direction.cross(tangent).normalized()
		# away from the rip on either side, a little toward the camera, never straight
		var velocity := sideways * (1.0 if randf() < 0.5 else -1.0) * randf_range(0.04, 0.16)
		velocity += tangent * randf_range(-0.02, 0.06)
		velocity -= direction * randf_range(0.0, 0.06)
		velocity *= shred_distance
		var at := Transform3D(Basis.IDENTITY, origin + direction * shred_distance)
		_particles.emit_particle(at, velocity, Color.WHITE, Color.WHITE,
				GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)
