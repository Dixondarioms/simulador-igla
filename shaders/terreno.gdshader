// Suelo del terreno procedural con texturas reales (datos/terreno.json).
//
//  - pasto a dos escalas mezcladas, para que no se note el patron repetido;
//  - manchas grandes de musgo y pasto seco (ruido de baja frecuencia);
//  - roca en las pendientes (proyeccion desde los costados: no se estira);
//  - el color de cada vertice (el del terreno procedural) tine el conjunto;
//  - lejos se funde a un color medio: sin eso, a 5 km la textura repetida
//    forma un dibujo (moire) que el ojo no ve en el campo real.

shader_type spatial;
render_mode cull_disabled;

uniform sampler2D pasto : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pasto_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D musgo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roca : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float escala_pasto = 0.11;      // repeticiones por metro (~9 m)
uniform float escala_roca = 0.05;
uniform float mezcla_tinte = 0.45;      // cuanto manda el color del vertice
uniform vec3 color_lejos : source_color = vec3(0.30, 0.37, 0.20);

varying vec3 pos_mundo;
varying vec3 nrm_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nrm_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = pos_mundo.xz;
	vec3 p1 = texture(pasto, uv * escala_pasto).rgb;
	vec3 p2 = texture(pasto, uv * escala_pasto * 0.173 + vec2(0.31, 0.77)).rgb;
	vec3 suelo = mix(p1, p2, 0.4);

	float grande = texture(ruido, uv * 0.00045).r;
	float medio = texture(ruido, uv * 0.0031 + vec2(0.5)).r;
	vec3 m = texture(musgo, uv * escala_pasto * 0.61).rgb;
	suelo = mix(suelo, m * vec3(0.9, 1.0, 0.85), smoothstep(0.62, 0.85, medio) * 0.3);
	// Pasto seco en manchas.
	suelo = mix(suelo, suelo * vec3(1.25, 1.1, 0.75), smoothstep(0.5, 0.8, grande) * 0.5);

	// Roca en las pendientes, proyectada desde el costado.
	float pend = 1.0 - clamp(nrm_mundo.y, 0.0, 1.0);
	vec3 w = abs(nrm_mundo);
	w = w / max(w.x + w.z, 0.001);
	vec3 r = texture(roca, pos_mundo.zy * escala_roca).rgb * w.x + texture(roca, pos_mundo.xy * escala_roca).rgb * w.z;
	suelo = mix(suelo, r, smoothstep(0.18, 0.4, pend));

	// Tinte del terreno procedural y variacion general de brillo.
	suelo *= mix(vec3(1.0), COLOR.rgb * 2.4, mezcla_tinte) * (0.82 + 0.36 * grande);

	float d = length(pos_mundo - CAMERA_POSITION_WORLD);
	float lejos = smoothstep(900.0, 4500.0, d);
	vec3 plano = mix(color_lejos, COLOR.rgb * 1.1, 0.5) * (0.85 + 0.3 * grande);
	vec3 color = mix(suelo, plano, lejos);
	// Un poco menos saturado: el pasto de las fotos tira a verde intenso.
	float gris = dot(color, vec3(0.3, 0.59, 0.11));
	ALBEDO = mix(vec3(gris), color, 0.82) * vec3(1.0, 0.97, 0.92);
	ROUGHNESS = 0.96;
	SPECULAR = 0.2;
}
