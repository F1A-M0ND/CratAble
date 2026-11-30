// Position is measured in star-grid cells, so each depth layer can keep its own parallax.
float sky_stars(vec2 position, float threshold, float radius, float seconds) {
	vec2 cell = floor(position);
	float seed = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	if (seed < threshold) {
		return 0.0;
	}

	// Keep the brightness and phase independent of the density cutoff.
	float phase = fract(dot(cell, vec2(0.75488, 0.56984)));
	float size_seed = fract(dot(cell, vec2(0.43829, 0.31767)));
	vec2 center = vec2(0.5) + (vec2(phase, size_seed) - 0.5) * 0.28;
	float distance_to_star = length(fract(position) - center);
	float core_radius = radius * mix(0.82, 1.20, size_seed);
	float core = 1.0 - smoothstep(0.0, core_radius, distance_to_star);
	float halo = 1.0 - smoothstep(0.0, core_radius * 2.1, distance_to_star);

	// A 5–7.5 second pulse stays visible at its dimmest and wraps smoothly with TIME.
	float speed = (4.0 + floor(size_seed * 3.0)) / 30.0;
	float wave = 0.5 + 0.5 * sin(TAU * (seconds * speed + phase));
	float brightness = mix(0.26, 0.67, wave * wave) * mix(0.65, 1.0, size_seed);
	return (core + 0.18 * size_seed * halo * wave) * brightness;
}
