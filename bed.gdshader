shader_type spatial;
render_mode diffuse_lambert;
varying vec3 local;
uniform sampler2D gravel : repeat_enable,filter_linear_mipmap;
void vertex(){local=VERTEX;}
void fragment(){
	vec2 p=local.xz;
	vec3 noise=texture(gravel,p*.29).rgb;
	vec3 base=COLOR.rgb*(.62+noise.g*.63);
	float gap=abs(fract(p.y*1.25)-.5);
	float aa=min(.15,fwidth(p.y)*.46);
	float sleeper=1.-smoothstep(.134-aa,.158+aa,gap);
	ALBEDO=mix(base,vec3(.267,.235,.215)*(.61+noise.r*.69),sleeper);
	ROUGHNESS=.88;
}
