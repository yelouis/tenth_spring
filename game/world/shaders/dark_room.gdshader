// dark_room.gdshader — Soft lantern glow for dark interior floors (Item 209 / M271, Decision 143)
// Pure procedural shader (no ROM pixels).
// Clear within 52 px of the player sprite's centre, black from 140 px, rising evenly between, in the 960 x 640 frame.
shader_type canvas_item;

uniform vec2 viewport_size_px = vec2(960.0, 640.0);
uniform vec2 glow_center_px = vec2(480.0, 288.0);
uniform float has_player = 1.0;
uniform float inner_radius_px = 52.0;
uniform float outer_radius_px = 140.0;

void fragment() {
	float alpha = 1.0;
	if (has_player > 0.5) {
		vec2 pos_px = UV * viewport_size_px;
		float d = length(pos_px - glow_center_px);
		alpha = clamp((d - inner_radius_px) / max(0.001, outer_radius_px - inner_radius_px), 0.0, 1.0);
	}
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
