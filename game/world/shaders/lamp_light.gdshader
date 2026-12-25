// lamp_light.gdshader — a tunnel whose lamps are on: warm pools under the lamps, cold dark between them (Decision 168).
// Pure procedural shader (no ROM pixels). It works on the game's own pixels (4 screen pixels each at play scale), in five steps with a
// checked edge between them, the way the old handhelds drew light. Below dark_below_px the lamps are still dead and it is as dark as ever.
shader_type canvas_item;

const int MAX_LAMPS = 12;

uniform vec2 viewport_size_px = vec2(960.0, 640.0);
uniform vec2 world_offset_px = vec2(0.0);
uniform float game_px = 4.0;
uniform vec2 player_px = vec2(-9999.0);
uniform float player_radius_px = 160.0;
uniform float dark_below_px = 99999.0;
uniform vec4 lamps[MAX_LAMPS]; // x, y (screen px), radius (screen px), strength 0..1
uniform int lamp_count = 0;
uniform vec4 night : source_color = vec4(0.016, 0.024, 0.094, 0.74);
uniform vec4 warm : source_color = vec4(1.0, 0.66, 0.25, 0.17);

float pool(vec2 p, vec2 c, float r) {
	return clamp(1.25 * (1.0 - length((p - c) * vec2(1.0, 1.1)) / max(1.0, r)), 0.0, 1.0);
}

void fragment() {
	vec2 cell = floor((UV * viewport_size_px - world_offset_px) / game_px);
	vec2 p = (cell + 0.5) * game_px + world_offset_px;
	float glow = 0.0;
	for (int i = 0; i < lamp_count; i++) {
		glow = max(glow, pool(p, lamps[i].xy, lamps[i].z) * lamps[i].w);
	}
	float edge = mod(cell.x + cell.y, 2.0) * 0.5;
	float night_a = night.a;
	float own = 0.62;
	if (p.y > dark_below_px) {
		glow = 0.0;
		night_a = 1.0;
		own = 1.0;
	}
	float light = max(glow, own * pool(p, player_px, player_radius_px));
	light = clamp(floor(light * 5.0 + edge) / 5.0, 0.0, 1.0);
	glow = clamp(floor(glow * 5.0 + edge) / 5.0, 0.0, 1.0);
	float dark_a = night_a * (1.0 - light);
	float warm_a = warm.a * glow;
	float a = warm_a + dark_a * (1.0 - warm_a);
	COLOR = vec4((warm.rgb * warm_a + night.rgb * dark_a * (1.0 - warm_a)) / max(a, 0.0001), a);
}
