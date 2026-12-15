shader_type spatial;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	float y = local.y;
	float joint = abs(fract((y+.02)*1.55)-.5);
	float band = 1.0-smoothstep(.12,.145,abs(y-.55));
	float rim = smoothstep(1.19,1.26,abs(y));
	float lid = step(1.299,y);
	float grime = 1.0-smoothstep(-1.28,-.74,y);
	vec3 coat = mix(vec3(.52,.48,.39),vec3(.65,.17,.035),band);
	coat *= 1.0-.43*grime;
	coat *= .74+.26*smoothstep(.012,.048,joint);
	float fitting = 1.0-smoothstep(.23,.27,length(local.xz-vec2(.48,.0)));
	ALBEDO = mix(coat,vec3(.071,.084,.091),max(rim*(1.0-lid),lid*fitting));
	ROUGHNESS = .53;
	METALLIC = .28;
}
