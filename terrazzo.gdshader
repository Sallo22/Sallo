shader_type spatial;
uniform sampler2D flecks: repeat_enable,filter_linear_mipmap;
varying vec3 world_p;
void vertex(){
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 p = vec2(world_p.x,mod(world_p.z+360.,720.)-360.);
	vec2 uv = fract((p-vec2(11.13,-4.75))/vec2(1.13,0.82));
	vec2 edge = min(uv,1.-uv);
	float seam = smoothstep(0.001,0.007,min(edge.x,edge.y));
	float chip = texture(flecks,p*0.68).r;
	float value=texture(flecks,p*0.13).r;
	float pattern = mod(floor((p.x-11.13)/1.13)+floor((p.y+4.75)/0.82),2.);
	vec3 tile = mix(vec3(0.331,0.314,0.297),vec3(0.397,0.389,0.367),pattern);
	tile *= 0.60+0.38*chip+0.36*value;
	tile *= mix(0.56,1.,seam);
	float ao = clamp(min(9.-abs(p.y-4.),abs(13.45-p.x)+.20),0.,1.0);
	float glass = smoothstep(21.,26.,p.x);
	ALBEDO = tile*(0.66+0.34*ao);
	ROUGHNESS = 0.26+chip*0.22+glass*0.2;
	METALLIC = 0.09;
}
