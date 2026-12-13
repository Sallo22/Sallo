shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex : repeat_enable,filter_linear_mipmap;
uniform vec3 tint : source_color;
varying vec3 seed_pos;
varying float height;
void vertex(){
	seed_pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	height = VERTEX.y+0.5;
	VERTEX.x += sin(TIME*1.35+seed_pos.z*1.71)*height*0.018;
}
void fragment(){
	vec2 projected = vec2(seed_pos.x*0.58+seed_pos.z,seed_pos.y+seed_pos.x*0.27);
	float clumps = texture(noise_tex,projected*0.082).r;
	float leaf = texture(noise_tex,projected*0.44).r;
	float grain = texture(noise_tex,projected*1.66).r;
	float shade = 0.33*clumps+0.38*leaf+0.29*grain;
	ALPHA = shade;
	ALPHA_SCISSOR_THRESHOLD = 0.432;
	ALBEDO = tint*(0.22+0.85*height)*smoothstep(0.26,0.77,shade)*1.22;
	ROUGHNESS = 0.92;
}
