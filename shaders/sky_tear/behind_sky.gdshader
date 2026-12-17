shader_type spatial;
// Behind the sky (BuldiDev - CC BY 4.0): material for an object that lives on the other side
// of a sky tear. Give the material to the SkyTear node (behind_materials).
//
// The sky is treated as a sheet `sky_distance` meters from the camera, all around it. What
// is further than that is behind the sheet and shows only through the gaps; what is closer
// has come through and shows like any other object. Move a mesh from far to near along the
// direction of a tear and it comes out of it, cut exactly where it crosses the sheet.
//
// For your own shader, include sky_tear.gdshaderinc and do what fragment() does here.

#include "sky_tear.gdshaderinc"

uniform float sky_distance = 150.0;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
// optional maps. In orm_texture green multiplies roughness and blue multiplies metallic, as in glTF
uniform sampler2D normal_texture : hint_normal;
uniform sampler2D orm_texture : hint_default_white;
uniform vec3 emission : source_color = vec3(0.0);
// glow where the object crosses the sheet
uniform vec3 rift_color : source_color = vec3(0.75, 0.35, 1.0);
uniform float crossing_glow = 3.0;
uniform float crossing_width = 2.0;   // meters

varying vec3 world_position;
varying vec3 eye;   // the camera of the view, also while a light's shadow is being drawn

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
}

void fragment() {
	vec3 from_camera = world_position - eye;
	float behind = length(from_camera) - sky_distance;   // above 0: still behind the sheet
	// behind the sheet it shows only through the gaps, and it casts no shadow on this side:
	// only the part that has come through does
	if (behind > 0.0 && (IN_SHADOW_PASS || tear_gap(normalize(from_camera)) > 0.0)) {
		discard;
	}
	vec4 color = albedo * texture(albedo_texture, UV);
	ALBEDO = color.rgb;
	vec3 orm = texture(orm_texture, UV).rgb;
	ROUGHNESS = roughness * orm.g;
	METALLIC = metallic * orm.b;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	EMISSION = emission + rift_color * crossing_glow * exp(-abs(behind) / crossing_width);
}
