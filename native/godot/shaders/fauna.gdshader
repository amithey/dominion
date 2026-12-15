shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/fog.gdshaderinc"
uniform float clock_s;
varying vec2 pos;
void vertex(){
	pos = MODEL_MATRIX[3].xz;
	float phase = clock_s+INSTANCE_CUSTOM.r;
	if(UV.x > 3.5) {
		// Butterfly wings rotate about the thorax.
		float angle = sin(phase*19.)*1.03;
		VERTEX.y += abs(VERTEX.x)*sin(angle);
		VERTEX.x *= cos(angle);
	} else if (UV.x>2.5){
		// The neck pivots at the shoulder.
		float pitch = smoothstep(.22,.87,sin(phase*.71))*1.42;
		vec2 d = VERTEX.yz-vec2(1.07,.41);
		VERTEX.yz = vec2(1.07,.41)+mat2(vec2(cos(pitch),sin(pitch)),vec2(-sin(pitch),cos(pitch)))*d;
	} else if(UV.x>.5){
		float side = UV.x>1.5 ? -1.:1.;
		VERTEX.z += side*sin(phase*4.)*(1.-VERTEX.y)*.18*INSTANCE_CUSTOM.g;
	}
}
void fragment(){
	ALBEDO = COLOR.rgb*(1.-fog_at(pos));
	ROUGHNESS = .89;
}
