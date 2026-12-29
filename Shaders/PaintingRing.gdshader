shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear;
uniform vec4 glow_color : source_color = vec4(1.0,1.0, 1.0, 1.0);
uniform float glow_width : hint_range(0.001, 1.0) = 0.1;
uniform float glow_power : hint_range(0.1, 8.0) = 8.0;
uniform float glow_strength : hint_range(0.0, 20.0) = 20.0;
// Opacity of the sphere body away from the glow. 0 = fully invisible.
uniform float body_opacity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Depth of the scene behind this sphere pixel (the plane)
	float scene_raw = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, scene_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float scene_depth = -view_pos.z;

	// Depth of this sphere pixel
	float surface_depth = -VERTEX.z;

	// Positive means the plane is behind the sphere surface here
	float dist = scene_depth - surface_depth;

	// 1 where the sphere meets the plane, fading to 0 over glow_width
	float t = clamp(1.0 - dist / glow_width, 0.0, 1.0);
	if (dist < 0.0) {
		t = 0.0;
	}
	float glow = pow(t, glow_power);

	// Glow is the only visible part; the rest is transparent
	ALBEDO = vec3(0.0);
	EMISSION = glow_color.rgb * glow * glow_strength;
	ALPHA = clamp(glow + body_opacity * (1.0 - glow), 0.0, 1.0);
}
