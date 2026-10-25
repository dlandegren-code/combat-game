// The Alpine pack's pines: ONE surface carrying both the trunk and the needle cards, told apart
// by vertex colour the way the pack's own Unity shader does it. Measured (tools/probe_alpine_pine):
// blue 1 is a needle card, UV'd across the whole needle texture; blue 0 is trunk, UV'd into one
// cell of the palette atlas. Red runs 0 at the root to ~0.5 at the tip, which is what the sway
// is scaled by, so the trunk stays put and the crown moves.
//
// `snow` lays white on whatever faces up, for the winter biome; 0 leaves the tree as it ships.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D trunk_tex : source_color, filter_linear_mipmap;
uniform vec4 leaf_tint : source_color = vec4(1.0);
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.45;
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 snow_colour : source_color = vec4(0.9, 0.93, 0.98, 1.0);
uniform float sway = 0.06;

varying float leaf;
varying float up;

void vertex() {
	leaf = COLOR.b;
	vec3 world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	up = world_n.y;
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.1 + world_p.x * 0.15 + world_p.z * 0.11;
	VERTEX.x += sin(t) * sway * COLOR.r * COLOR.r * 4.0;
	VERTEX.z += cos(t * 0.8) * sway * 0.6 * COLOR.r * COLOR.r * 4.0;
}

void fragment() {
	vec3 c;
	if (leaf > 0.5) {
		vec4 n = texture(leaf_tex, UV);
		if (n.a < alpha_cut) {
			discard;
		}
		c = n.rgb * leaf_tint.rgb;
	} else {
		c = texture(trunk_tex, UV).rgb;
	}
	// Needle cards are two-sided and their normals point every which way, so "facing up" is
	// judged loosely, and snow sits on the needles more than on the bark.
	float s = smoothstep(-0.1, 0.6, abs(up)) * snow * (leaf > 0.5 ? 1.0 : 0.35);
	ALBEDO = mix(c, snow_colour.rgb, s);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
