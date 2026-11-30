shader_type canvas_item;
render_mode unshaded;

// Red: land coverage from Natural Earth (public domain), https://www.naturalearthdata.com/
// Green: illustrative cloud bands. Both channels wrap at the date line.
uniform sampler2D surface_map : repeat_enable, filter_linear;

void fragment() {
	vec2 pixel_uv = fwidth(UV);
	float radius = 0.66;
	vec2 disc = (UV - vec2(0.84, 0.97)) * vec2(pixel_uv.y / pixel_uv.x, -1.0) / radius;
	float distance_from_center = length(disc);
	float edge_width = pixel_uv.y / radius;
	float outside = max(distance_from_center - 1.0, 0.0);
	float sunward = clamp(0.55 + dot(disc, vec2(0.22, 0.34)), 0.18, 1.0);
	float glow = exp(-outside * 27.0) * sunward;
	vec3 light_blue = vec3(0.31, 0.63, 0.91);
	vec4 result = vec4(light_blue, glow * 0.37);

	if (distance_from_center < 1.0 + edge_width) {
		vec3 normal = normalize(vec3(disc, sqrt(max(0.0, 1.0 - dot(disc, disc)))));
		// Tilt the polar axis and view slightly north of the equator.
		vec2 axis = mat2(vec2(0.966, -0.259), vec2(0.259, 0.966)) * normal.xy;
		vec2 meridian = mat2(vec2(0.951, -0.309), vec2(0.309, 0.951)) * vec2(axis.y, normal.z);
		vec2 map_uv = vec2(0.58 + atan(axis.x, meridian.y) / TAU,
				0.5 - asin(clamp(meridian.x, -1.0, 1.0)) / PI);
		map_uv.y = clamp(map_uv.y, 0.001, 0.999);
		float land = texture(surface_map, map_uv - vec2(TIME / 120.0, 0.0)).r;
		float cloud = texture(surface_map, map_uv - vec2(TIME / 112.5, 0.0)).g;
		vec3 sun = normalize(vec3(0.53, 0.64, 0.53));
		float sunlight = dot(normal, sun);
		float day = smoothstep(-0.16, 0.9, sunlight);
		vec3 ocean = mix(vec3(0.014, 0.031, 0.080), vec3(0.048, 0.146, 0.300), day);
		vec3 terrain = mix(vec3(0.036, 0.063, 0.130), vec3(0.23, 0.44, 0.59), day);
		float glint = pow(max(dot(normal, normalize(sun + vec3(0.0, 0.0, 1.0))), 0.0), 20.0);
		ocean += vec3(0.025, 0.06, 0.09) * glint;
		vec3 surface = mix(ocean, terrain, land);
		surface = mix(surface, mix(vec3(0.11, 0.15, 0.24), vec3(0.59, 0.73, 0.85), day), cloud * 0.62);
		float limb = pow(1.0 - normal.z, 3.0) * sunward;
		surface = mix(surface, light_blue, limb * 0.85);
		float coverage = 1.0 - smoothstep(1.0 - edge_width, 1.0 + edge_width, distance_from_center);
		result = mix(result, vec4(surface, 1.0), coverage);
	}
	COLOR = result;
}
