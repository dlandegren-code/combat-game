// Cliffs, snow mounds and mountain ranges. The pack paints these with a Unity triplanar shader
// (one texture on top, another down the sides) and ships them with UVs collapsed into a single
// atlas cell, so a plain material leaves them one flat colour. This is that triplanar, in world
// space: `top_tex` on whatever faces up, `side_tex` everywhere else, blended over `blend`.
shader_type spatial;

uniform sampler2D top_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D side_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 top_tint : source_color = vec4(1.0);
uniform vec4 side_tint : source_color = vec4(1.0);
// World units per texture repeat.
uniform float tiling = 6.0;
// How far round from straight up the top texture reaches, and how soft its edge is.
uniform float top_from : hint_range(-1.0, 1.0) = 0.45;
uniform float blend : hint_range(0.01, 1.0) = 0.2;

varying vec3 world_p;
varying vec3 world_n;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri(sampler2D tex, vec3 p, vec3 w) {
	vec3 x = texture(tex, p.zy / tiling).rgb;
	vec3 y = texture(tex, p.xz / tiling).rgb;
	vec3 z = texture(tex, p.xy / tiling).rgb;
	return x * w.x + y * w.y + z * w.z;
}

void fragment() {
	vec3 w = pow(abs(world_n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 side = tri(side_tex, world_p, w) * side_tint.rgb;
	vec3 top = texture(top_tex, world_p.xz / tiling).rgb * top_tint.rgb;
	float t = smoothstep(top_from, top_from + blend, world_n.y);
	ALBEDO = mix(side, top, t);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
