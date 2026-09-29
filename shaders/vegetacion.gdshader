// Arboles, arbustos y pasto repartidos con MultiMesh (scripts/vegetacion.gd).
//
// Las mallas llegan normalizadas: base en y = 0 y altura 1, asi que VERTEX.y
// es la fraccion de altura. Con eso se mece la copa con el viento y el pie
// queda quieto. El color de cada instancia (COLOR) varia un poco el tono de
// cada planta para que el bosque no se vea clonado.

shader_type spatial;
render_mode cull_disabled;

uniform sampler2D textura : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tinte : source_color = vec4(1.0);
uniform float corte : hint_range(0.0, 1.0) = 0.4;
uniform float viento = 0.25;          // metros de vaiven en la punta, por metro de alto
uniform float rapidez = 1.2;
uniform float translucidez = 0.35;    // luz que pasa a traves de las hojas

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float alto = length(MODEL_MATRIX[1].xyz);           // la escala vertical de la instancia
	float h = clamp(VERTEX.y, 0.0, 1.0);
	float fase = TIME * rapidez + base.x * 0.043 + base.z * 0.061;
	float rafaga = 0.6 + 0.4 * sin(TIME * 0.37 + base.x * 0.002);
	vec3 d = vec3(sin(fase), 0.0, cos(fase * 0.83)) * viento * alto * h * h * rafaga;
	// Del mundo al espacio de la malla (la instancia esta escalada).
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * d);
}

void fragment() {
	vec4 c = texture(textura, UV) * tinte;
	ALBEDO = c.rgb * COLOR.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = corte;
	ALPHA_ANTIALIASING_EDGE = corte;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = ALBEDO * translucidez;
}
