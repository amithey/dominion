shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
global uniform vec4 weather_state; // rain, snow, blowing sand, gusts
uniform float clock_s;
uniform vec3 centre;
uniform float span;
varying float opacity;
varying vec3 colour;

void vertex() {
	float snow = smoothstep(.02,.28,weather_state.y);
	float sand = smoothstep(.02,.28,weather_state.z);
	float soft = max(snow,sand);
	vec3 velocity = mix(vec3(3.0,-23.0,1.0),vec3(1.3,-2.2,.3),soft);
	velocity += vec3(sand*9.0,0.,weather_state.w);
	vec3 p = INSTANCE_CUSTOM.xyz*span+velocity*clock_s*(.8+INSTANCE_CUSTOM.w*.38);
	p.x += sin(clock_s*2.0+INSTANCE_CUSTOM.z*43.)*soft*.54;
	vec3 cell = fract((p-centre)/span+.5)-.5;
	vec3 pos = centre+cell*span;
	vec3 side = INV_VIEW_MATRIX[0].xyz;
	vec3 up = mix(normalize(-velocity),INV_VIEW_MATRIX[1].xyz,soft);
	float size = (.012+.017*INSTANCE_CUSTOM.w)*clamp(span/42.,.85,2.);
	pos += side*VERTEX.x*size*mix(1.,4.,soft)+up*VERTEX.y*mix(.65,size*4.,soft);
	VERTEX = (inverse(MODEL_MATRIX)*vec4(pos,1.)).xyz;
	float edge = max(abs(cell.x),max(abs(cell.y),abs(cell.z)));
	opacity = (1.-smoothstep(.36,.5,edge))*smoothstep(1.8,9.,distance(pos,CAMERA_POSITION_WORLD));
	opacity *= dot(weather_state.xyz,vec3(.45,.84,.31));
	colour = mix(vec3(.62,.79,.91),vec3(.97),snow);
	colour = mix(colour,vec3(.8,.53,.23),sand);
}
void fragment() {
	ALBEDO = colour;
	ALPHA = opacity*(1.-smoothstep(.05,.51,length(UV-.5)));
}
