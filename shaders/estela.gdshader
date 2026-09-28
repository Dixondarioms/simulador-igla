// Cinta de humo que da la cara a la camara que la esta dibujando.
//
// Cada punto de la estela llega dos veces (UV.x = 0 y 1) en el mismo lugar,
// con la tangente en NORMAL y el medio ancho en UV2.x; aqui se separan hacia
// los costados segun donde este la camara. Hacerlo en la GPU (y no al armar
// la malla) permite que la proyeccion, el telescopio y la camara del misil
// la vean bien a la vez.

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform sampler2D banda : source_color, filter_linear_mipmap;

void vertex() {
	vec3 centro = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tangente = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 lado = normalize(cross(tangente, CAMERA_POSITION_WORLD - centro) + vec3(1e-5, 0.0, 0.0));
	// Cerca de la camara, no mas ancho que un par de grados (el humo del
	// disparo taparia media pantalla).
	float ancho = min(UV2.x, length(CAMERA_POSITION_WORLD - centro) * 0.03);
	centro += lado * (UV.x * 2.0 - 1.0) * ancho;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(centro, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(banda, vec2(UV.x, 0.5));
	ALBEDO = COLOR.rgb * t.rgb;
	ALPHA = COLOR.a * t.a;
}
