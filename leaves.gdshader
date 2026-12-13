shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex : repeat_enable,filter_linear_mipmap;
uniform vec3 tint : source_color;
varying vec3 seed_pos;
varying float height;
void vertex(){
	seed_pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	height = VERTEX.y+0.5;
	float wobble = sin(seed_pos.z*4.3+seed_pos.y*3.42)*cos(seed_pos.x*4.71+seed_pos.y*1.713);
	VERTEX.xyz += NORMAL*(0.057*wobble);
	VERTEX.x += sin(TIME*1.35+seed_pos.z*1.71)*height*0.012;
}
void fragment(){
	vec2 projected = vec2(seed_pos.x*0.58+seed_pos.z,seed_pos.y+seed_pos.x*0.27+0.63*seed_pos.z);
	float clumps = texture(noise_tex,projected*0.082).r;
	float leaf = texture(noise_tex,projected*0.44).r;
	float grain = texture(noise_tex,projected*1.66).r;
	float shade = 0.33*clumps+0.38*leaf+0.29*grain;
	ALPHA = shade;
	float facing = abs(dot(NORMAL,VIEW));
	ALPHA_SCISSOR_THRESHOLD = 0.396+0.136*(1.-facing);
	ALBEDO = tint*(0.37+0.83*height)*smoothstep(0.23,0.74,shade)*1.52;
	EMISSION = tint*vec3(0.16,0.18,0.09)*smoothstep(0.23,0.75,grain);
	ROUGHNESS = 0.92;
}
