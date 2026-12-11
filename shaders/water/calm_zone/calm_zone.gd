@tool
class_name CalmZone
extends Node3D
## Calm water area for OceanWater (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit).
## A disc of radius 1 scaled by the node transform, scale x and z differently for an ellipse.
## Overlapping zones: the calmest wins. The disc mesh only shows in the editor.

## How much the waves drop at the center: 0 = nothing, 1 = flat water.
@export_range(0.0, 1.0) var calm: float = 0.8
## Part of the radius, from the edge inwards, where the waves slowly come back to full size.
@export_range(0.01, 1.0) var softness: float = 0.5

@onready var shape: MeshInstance3D = $Shape


func _enter_tree() -> void:
	add_to_group(OceanWater.CALM_ZONE_GROUP)


func _ready() -> void:
	shape.visible = Engine.is_editor_hint()


## Transform from world (x, z) to zone space, where the zone is a circle of radius 1 at the
## origin. It's the inverse of the node's own transform on the XZ plane: a point inside the
## zone, however the zone is moved, rotated or stretched, ends up less than 1 from the center.
func world_to_disc() -> Transform2D:
	var b := global_basis
	var o := global_position
	return Transform2D(Vector2(b.x.x, b.x.z), Vector2(b.z.x, b.z.z), Vector2(o.x, o.z)).affine_inverse()
