// The rose bush of a rest place (world/stretch/rose_bush.gd): the town's toon look (render/shaders/toon_world.gdshader, lit in the same three flat
// steps) on one mesh of everything the bush is made of, a palette of eight flat colours in place of a texture, and the wind.
//
// What a vertex carries (set by world/stretch/rose_bush_mesh.gd): UV.x the palette's index; COLOR.r its weight in the lean (the height above the
// ground squared: nil for the stone, the snow and the trellis, which do not move); COLOR.g its phase in the shiver; COLOR.b 1 for a petal of the
// drift; COLOR.a the weight in the shiver (for a petal: its cycle in twentieths of a second); CUSTOM0 for a petal: where it starts (xyz) and
// where in its cycle the bush's clock finds it at 0 (w).
//
// The wind is the script's (world/stretch/rose_wind.gd): `lean` is the gust's lean as a flat vector in metres for a weight of 1, `across` the
// unit vector across the wind, `shiver` the shiver's metres for a weight of 1 and `clock` the bush's own time. The vertex function below is
// RoseWind.offset, expression for expression. (A petal is turned to the camera with the model's turn taken to be none: the look stands upright.)
shader_type spatial;
render_mode cull_disabled;

uniform vec3 palette[8];
uniform vec3 lean = vec3(0.0);
uniform vec3 across = vec3(0.0, 0.0, 1.0);
uniform float shiver = 0.0;
uniform float clock = 0.0;
uniform vec2 flutter_w = vec2(9.1, 14.3);
// The drift: how long a petal is in the air out of its cycle, how fast it goes downwind and how fast it falls, in metres a second.
uniform float drift_seconds = 5.0;
uniform float drift_speed = 0.28;
uniform float drift_fall = 0.14;
uniform vec3 downwind = vec3(1.0, 0.0, 0.0);

// Below this i a lamp gives nothing.
const float LAMP_REACH = 0.05;

void vertex() {
	if (COLOR.b > 0.5) {
		// a petal of the drift: it goes from where it starts, downwind and down, turning about itself, grows from nothing and is gone again
		float cycle = COLOR.a * 20.0;
		float a = mod(clock + CUSTOM0.w, cycle);
		float k = a / drift_seconds;
		float size = k <= 1.0 ? smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.75, 1.0, k)) : 0.0;
		vec3 centre = CUSTOM0.xyz + downwind * (drift_speed * a) + vec3(0.0, -drift_fall * a, 0.0);
		centre += vec3(sin(a * 2.3 + CUSTOM0.w), 0.0, cos(a * 1.9 + CUSTOM0.w * 1.3)) * 0.05;
		// the corner of the quad (VERTEX is the petal's place plus the corner), turned to the camera
		vec3 corner = VERTEX - CUSTOM0.xyz;
		float turn = a * 1.7 + CUSTOM0.w;
		vec2 turned = vec2(corner.x * cos(turn) - corner.y * sin(turn), corner.x * sin(turn) + corner.y * cos(turn));
		vec3 facing = INV_VIEW_MATRIX[0].xyz * turned.x + INV_VIEW_MATRIX[1].xyz * turned.y;
		VERTEX = centre + facing * size;
		NORMAL = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[2].xyz, 0.0)).xyz;
	} else {
		float ph = COLOR.g * 6.2831853;
		float wave = (sin(clock * flutter_w.x + ph) + 0.6 * sin(clock * flutter_w.y + 1.7 * ph)) / 1.6;
		VERTEX += lean * COLOR.r + across * (shiver * COLOR.a * wave);
	}
}

void fragment() {
	ALBEDO = palette[int(UV.x + 0.5)];
}

void light() {
	float i = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL || i >= LAMP_REACH) {
		float level = i < 0.15 ? 0.35 : (i < 0.55 ? 0.7 : 1.0);
		DIFFUSE_LIGHT += level * LIGHT_COLOR / PI;
	}
}
