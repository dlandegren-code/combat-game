// The outdoor ground: one base texture and up to three overlays, each laid down in large
// irregular patches where a world-space noise crosses its threshold. Because the patches come from
// noise and every layer tiles at its own size, no square of the field looks like the one next to
// it. WildsDressing builds one of these per biome from its kit's "ground" entry.
//
// The base is also sampled a second time, rotated and at another scale, and blended in by the
// noise, which breaks up the base texture's own repeat.
shader_type spatial;

uniform sampler2D base_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D layer1_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D layer2_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D layer3_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

// World units per repeat of each texture.
uniform float base_tiling = 6.0;
uniform vec3 layer_tiling = vec3(6.0, 6.0, 6.0);
// How much of the ground each overlay covers: 0 none, 1 everywhere. Below 0 switches a layer off.
uniform vec3 layer_cover = vec3(0.35, 0.25, 0.15);
// World units across one noise blob, per overlay.
uniform vec3 layer_patch = vec3(14.0, 9.0, 6.0);
// How soft a patch's edge is.
uniform float softness = 0.08;
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 world_p;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float patch(vec2 p, float size, vec2 offset, float cover) {
	if (cover < 0.0) {
		return 0.0;
	}
	float n = texture(noise_tex, p / size + offset).r;
	// cover 0 -> threshold 1 (nothing), cover 1 -> threshold 0 (everything).
	return smoothstep(1.0 - cover - softness, 1.0 - cover + softness, n);
}

void fragment() {
	vec2 p = world_p.xz;
	vec3 base = texture(base_tex, p / base_tiling).rgb;
	// The same base turned and rescaled, mixed in by a broad noise: kills the repeat.
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec3 base_b = texture(base_tex, (r * p) / (base_tiling * 1.37)).rgb;
	base = mix(base, base_b, texture(noise_tex, p / 23.0 + vec2(0.31, 0.77)).r);
	vec3 c = base;
	c = mix(c, texture(layer1_tex, p / layer_tiling.x).rgb, patch(p, layer_patch.x, vec2(0.13, 0.57), layer_cover.x));
	c = mix(c, texture(layer2_tex, p / layer_tiling.y).rgb, patch(p, layer_patch.y, vec2(0.71, 0.29), layer_cover.y));
	c = mix(c, texture(layer3_tex, p / layer_tiling.z).rgb, patch(p, layer_patch.z, vec2(0.47, 0.93), layer_cover.z));
	// A slow light/dark wash over everything, so even the base is never one flat tone.
	float wash = texture(noise_tex, p / 31.0 + vec2(0.6, 0.2)).r;
	c *= mix(0.88, 1.08, wash);
	ALBEDO = c * tint.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
