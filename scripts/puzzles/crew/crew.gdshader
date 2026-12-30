shader_type canvas_item;
render_mode unshaded;

// Artist landmarks are in illustration pixels. Left and right refer to the viewer.
uniform vec2 left_eye;
uniform vec2 right_eye;
uniform vec2 left_brow;
uniform vec2 right_brow;
uniform vec2 mouth;
uniform vec2 medal;
uniform vec2 boot;
uniform vec2 other_boot;
uniform float eye_height;
uniform float mouth_width;
uniform vec4 mood;
uniform int feature = -1;
uniform float strength;
uniform bool right_side;

float patch(vec2 point, vec2 extent, float core) {
	return 1.0 - smoothstep(core, 1.0, length(point / extent));
}

void fragment(){
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 q = p;
	bool right = p.x > (left_eye.x + right_eye.x) * 0.5;
	float side = right ? 1.0 : -1.0;
	bool target = right == right_side;
	vec2 eye = p - (right ? right_eye : left_eye);
	vec2 brow = p - (right ? right_brow : left_brow);
	vec2 lip = p - mouth;

	// Subtle shared changes of gaze, eyebrow lift, cheeks and lip curvature.
	// Both the reference and the puzzle use exactly the same base expression.
	float shift = mood.x;
	if(feature == 0 && target) shift += side * strength * 10.5;
	float iris = (1.0 - smoothstep(17.5,44.0,abs(eye.x - 0.5*shift)))
		* (1.0 - smoothstep(eye_height*0.58,eye_height*1.14,abs(eye.y)));
	q.x -= shift * iris;
	float lid = patch(eye, vec2(53.0, 44.0), 0.28);
	q.y += mood.y * (eye.y / 32.0) * lid;
	float arch = patch(brow, vec2(48.0, 36.0), 0.36);
	q.y += (mood.z + 0.026 * side * brow.x * mood.y) * arch;
	float lips = patch(lip,vec2(mouth_width + 21.0, 47.0),0.4);
	q.y += mood.w * (abs(lip.x) / mouth_width - 0.32) * lips;

	if(feature == 0 && target) {
		// One iris looks away from the common focal point.
		q.y += strength * 2.4 * iris;
	}
	if(feature == 1 && target) {
		// Lift the inner end and lower the tail on just one side.
		q.y += strength * (8.5 - side * brow.x * 0.54) * arch;
	}
	if(feature == 2) {
		// The smile is held. Only one eye opens while the opposite cheek lifts.
		if (target) {
			q.y -= strength * (eye.y * 0.32 + 1.5) * lid;
			q.y += strength * 4.0 * arch;
		} else {
			q.y += strength * (eye.y * 0.50 + 4.0) * lid;
		}
	}
	if(feature == 3) {
		// Use the opposite boot from the same uniform. The cuff hides the join.
		vec2 ankle = p - boot;
		if (abs(ankle.x) < 39.0 + smoothstep(8.0,24.0,ankle.y)*22.0 && ankle.y >= -15.0) {
			float slope = max(0.0,ankle.y) * (strength - 1.0) * 0.28;
			q.x = other_boot.x + ankle.x + (right_side ? 1.0 : -1.0)*slope;
		}
	}
	// Filter the small full-body sprites without blurring the magnified view.
	vec2 uv = q*TEXTURE_PIXEL_SIZE;
	vec2 tap = max(fwidth(UV)-TEXTURE_PIXEL_SIZE,vec2(0.0))*0.34;
	vec2 other = vec2(tap.x,-tap.y);
	vec4 texel = 0.25*(texture(TEXTURE,uv+tap)+texture(TEXTURE,uv-tap)
		+texture(TEXTURE,uv+other)+texture(TEXTURE,uv-other));
	if(feature == 4) {
		// The strap crosses in FRONT of the pin. Its edge obscures the star.
		vec2 v = p - medal;
		float distance_to_strap = abs(dot(v,vec2(0.707107)) - 12.0*(1.35-strength));
		float thickness = 7.1 * strength;
		vec3 leather = mix(vec3(0.09,0.075,0.14),vec3(0.27,0.24,0.32),1.0-smoothstep(thickness-2.7,thickness,distance_to_strap));
		float cover = (1.0-smoothstep(thickness,thickness+0.9,distance_to_strap))*(1.0-smoothstep(24.0,26.0,length(v)));
		texel.rgb = mix(texel.rgb,leather,cover);
	}
	COLOR = texel;
}
