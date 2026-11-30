shader_type canvas_item;

uniform vec2 grid_size;

void vertex() {
	// Each instance retains the colors and outline of its original patch of ink.
	// QuadMesh is authored Y-up. Map each tile into the Y-down image on the canvas.
	UV = (round(INSTANCE_CUSTOM.xy * grid_size) + vec2(UV.x, 1.0 - UV.y)) / grid_size;
}
