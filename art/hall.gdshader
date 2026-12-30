shader_type canvas_item;
render_mode unshaded;

uniform float seconds = 0.0;
uniform float power = 0.0;
uniform float online = 0.0;
uniform float gaze = 0.0;
uniform float blink = 0.0;

void fragment() {
	vec2 px = UV * vec2(1672., 940.);
	vec3 src = texture(TEXTURE, UV).rgb;
	// The old dot-matrix monitor tracks the players, including while the game is zoomed.
	vec2 eye = px - vec2(836., 115.);
	if (dot(eye,eye) < 50.*50. && abs(eye.x) < 48.0 && eye.y > -9.0 && eye.y < 32.) {
		vec2 uv = UV;
		uv.x -= floor(gaze * 5.) / 1672.;
		vec3 display = texture(TEXTURE,uv).rgb;
		if (display.r > display.b * 1.15 && online > 0.) {
			display = mix(display, vec3(display.b,display.r,display.r * .92), online);
		}
		if (eye.y > 2.0 + 30. * (1.0-blink)) {
			display = texture(TEXTURE,vec2(uv.x, (90. + mod(px.y,8.))/940.)).rgb;
		}
		src = display;
	}
	if (px.x > 286. && px.x < 387. && px.y > 498. && px.y < 656.) {
		if (src.r > src.b * 1.42 && src.g > 0.36) {
			float stay = (px.y < 527.) ? .74 + .23*sin(seconds * 4.) : .14;
			src *= mix(stay,1., power);
		}
	}
	// Gentle fluctuations are confined to emissive glass and deep-background light.
	if (src.g > .64 && src.b > .68 && src.r < .52) {
		src *= .97 + .05 * sin(seconds * 2.1 + floor(px.x * .018));
	}
	if (px.y > 566. && px.x > 407. && px.x < 953.) {
		src *= 1. + .045 * sin(seconds * 1.45 + px.x * .024);
	}
	COLOR = vec4(src,1.);
}
