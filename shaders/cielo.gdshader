// Cielo del simulador: degradado segun la altura del sol, disco solar con
// halo, capa de nubes procedural que se mueve con el viento y estrellas de
// noche. Lo maneja scripts/cielo.gd segun el clima y la hora elegidos.
//
// Las nubes son una capa plana a `altura_nubes`: cada rayo de la vista se
// proyecta sobre ese plano y se lee ahi un ruido fractal. Cerca del
// horizonte los rayos se alargan mucho y el ruido se deshace, por eso se
// difuminan hacia abajo (como la perspectiva aerea real).

shader_type sky;

uniform vec3 cenit : source_color = vec3(0.22, 0.42, 0.74);
uniform vec3 horizonte : source_color = vec3(0.66, 0.75, 0.86);
uniform vec3 suelo : source_color = vec3(0.26, 0.28, 0.25);
uniform vec3 resplandor : source_color = vec3(1.0, 0.55, 0.25);   // horizonte del lado del sol al atardecer
uniform float fuerza_resplandor = 0.0;

uniform float cobertura : hint_range(0.0, 1.0) = 0.3;
uniform float opacidad : hint_range(0.0, 1.0) = 0.9;
uniform vec3 nube_luz : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 nube_sombra : source_color = vec3(0.55, 0.6, 0.68);
uniform float altura_nubes = 1800.0;
uniform float escala_nubes = 0.00009;
uniform vec2 viento = vec2(6.0, 2.0);

uniform float brillo_sol = 1.0;
uniform float tamano_sol = 1.0;
uniform float estrellas : hint_range(0.0, 1.0) = 0.0;
uniform float cirros : hint_range(0.0, 1.0) = 0.35;     // velo alto y fino

uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * texture(ruido, p).r;
		p = p * 2.07 + vec2(0.137, 0.291);
		a *= 0.5;
	}
	return v / 0.97;
}

float azar(vec3 c) {
	return fract(sin(dot(c, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 sd = LIGHT0_DIRECTION;
	float cs = dot(d, sd);

	// Degradado: el horizonte ocupa una franja fina, el cenit el resto.
	vec3 col = mix(horizonte, cenit, pow(clamp(h, 0.0, 1.0), 0.45));
	// Al atardecer el horizonte del lado del sol se enciende.
	float lado_sol = pow(max(dot(normalize(vec2(d.x, d.z) + 1e-5), normalize(vec2(sd.x, sd.z) + 1e-5)), 0.0), 3.0);
	col = mix(col, resplandor, fuerza_resplandor * lado_sol * exp(-max(h, 0.0) * 9.0));
	if (h < 0.0) {
		col = mix(horizonte, suelo, clamp(-h * 10.0, 0.0, 1.0));
	}

	// Estrellas: una por celda, solo algunas celdas encendidas.
	if (estrellas > 0.0 && h > 0.0) {
		vec3 q = d * 420.0;
		vec3 celda = floor(q);
		float r = azar(celda);
		float punto = smoothstep(0.35, 0.0, length(fract(q) - 0.5));
		col += vec3(step(0.9975, r) * punto * estrellas * (0.5 + 0.5 * azar(celda + 3.1)));
	}

	// Sol (o luna, de noche): disco y halo.
	float sol = 0.0;
	if (LIGHT0_ENABLED) {
		float borde = 0.99990 - 0.00012 * (tamano_sol - 1.0);
		float disco = smoothstep(borde - 0.00004, borde + 0.00002, cs);
		float halo = pow(max(cs, 0.0), 400.0) * 0.8 + pow(max(cs, 0.0), 12.0) * 0.15;
		sol = disco * 30.0 + halo;
		col += LIGHT0_COLOR * sol * brillo_sol;
	}

	// Nubes.
	if (h > 0.0 && cobertura > 0.0) {
		vec2 p = d.xz / max(h, 0.02) * altura_nubes + viento * TIME;
		// Dos escalas: formaciones grandes y el detalle de cada nube.
		float n = fbm(p * escala_nubes) * 0.75 + texture(ruido, p * escala_nubes * 0.23).r * 0.35 - 0.05;
		float umbral = 1.0 - cobertura;
		float dens = smoothstep(umbral - 0.06, umbral + 0.22, n);
		// Las partes gruesas quedan en sombra; los bordes finos dejan pasar la luz.
		float grosor = smoothstep(umbral, umbral + 0.45, n);
		// Sombra propia: cuanta nube hay entre este punto y el sol. Asi el
		// lado de cada nube que da al sol queda claro y el otro gris.
		vec2 hacia_sol = normalize(sd.xz + vec2(1e-4)) * 0.035;
		float n_sol = fbm(p * escala_nubes + hacia_sol) * 0.75 + texture(ruido, (p * escala_nubes + hacia_sol) * 0.23).r * 0.35 - 0.05;
		float sombra = smoothstep(umbral, umbral + 0.35, n_sol);
		vec3 cn = mix(nube_luz, nube_sombra, clamp(max(grosor, sombra * 0.85), 0.0, 1.0));
		cn += LIGHT0_COLOR * brillo_sol * pow(max(cs, 0.0), 8.0) * (1.0 - grosor) * 0.6;
		float lejos = smoothstep(0.0, 0.12, h);
		cn = mix(horizonte, cn, lejos);
		col = mix(col, cn, dens * opacidad * smoothstep(0.0, 0.04, h));
	}
	// Cirros: velo alto, estirado por el viento de altura.
	if (h > 0.0 && cirros > 0.0) {
		vec2 q = d.xz / max(h, 0.03) * 9000.0 + viento * TIME * 3.0;
		float c1 = texture(ruido, q * vec2(0.000012, 0.00005)).r;
		float c2 = texture(ruido, q * vec2(0.00004, 0.00016) + 0.3).r;
		float velo = smoothstep(0.55, 0.85, c1) * (0.6 + 0.4 * c2) * cirros * smoothstep(0.02, 0.25, h);
		col = mix(col, nube_luz * 1.05, velo * 0.55);
	}
	COLOR = col;
}
