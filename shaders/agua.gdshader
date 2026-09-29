// Superficie del lago (scripts/terreno.gd): sin textura real, el oleaje
// chico sale de dos capas de ruido que se desplazan a velocidades distintas
// (para que no se note el patron que se repite). El reflejo del cielo y del
// sol lo da el motor solo, con la rugosidad baja y las reflexiones en
// pantalla (Environment.ssr_enabled).

shader_type spatial;
render_mode cull_disabled;

uniform vec4 color_profundo : source_color = vec4(0.035, 0.09, 0.10, 1.0);
uniform vec4 color_bajio : source_color = vec4(0.10, 0.22, 0.22, 1.0);
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float escala = 0.05;
uniform float velocidad = 0.05;
uniform float oleaje = 6.0;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = pos_mundo.xz * escala;
	vec2 d1 = vec2(1.0, 0.6) * TIME * velocidad;
	vec2 d2 = vec2(-0.7, 0.4) * TIME * velocidad;
	float e = 0.015;
	float n_c = (texture(ruido, uv + d1).r + texture(ruido, uv * 1.7 + d2).r) * 0.5;
	float n_x = (texture(ruido, uv + d1 + vec2(e, 0.0)).r + texture(ruido, uv * 1.7 + d2 + vec2(e, 0.0)).r) * 0.5;
	float n_z = (texture(ruido, uv + d1 + vec2(0.0, e)).r + texture(ruido, uv * 1.7 + d2 + vec2(0.0, e)).r) * 0.5;
	vec3 bulto = normalize(vec3((n_x - n_c) * oleaje, (n_z - n_c) * oleaje, 1.0));
	NORMAL_MAP = bulto * 0.5 + 0.5;

	ALBEDO = mix(color_profundo.rgb, color_bajio.rgb, n_c * 0.35);
	ROUGHNESS = 0.06;
	METALLIC = 0.05;
	SPECULAR = 0.6;
}
