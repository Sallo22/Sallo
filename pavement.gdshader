shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D flecks: repeat_enable,filter_linear_mipmap;
uniform float night=0.;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float band(float x,float edge) {
	float aa=clamp(fwidth(x)*.66,.002,.22);
	return 1.-smoothstep(edge-aa,edge+aa,abs(x));
}
void fragment(){
	vec2 p=world.xz;
	vec3 tex=texture(flecks,p*.28).rgb;
	vec3 slow=texture(flecks,p*.025).rgb;
	float plate=min(abs(fract(p.x/9.)-.5),abs(fract(p.y/12.)-.5));
	float wear=smoothstep(.05,.71,tex.r*.5+slow.g*.5);
	vec3 asphalt=mix(vec3(.172,.198,.232),vec3(.317,.349,.365),slow.g)*(.75+.34*tex.r+.21*slow.r);
	asphalt*=1.-.33*band(plate,.0013);
	float d=length(p-vec2(18.,18.));
	float circle=band(d-11.3,.12)+band(d-10.7,.065);
	float lanes=band(abs(p.x)-6.,.09)*step(-96.,p.y)*step(p.y,89.);
	float shoulders=band(abs(p.x)-41.,.12);
	float markers=band(p.x,.078)*smoothstep(1.6,1.8,mod(p.y,6.));
	float grid=band(p.y-69.,.72)*step(abs(p.x),5.97)*step(1.,mod(floor(p.x*1.38)+floor((p.y-69.)*1.38),2.));
	vec3 paint=mix(vec3(.91,.874,.70),vec3(.978,.38,.085),clamp(circle+shoulders,0.,1.));
	asphalt=mix(asphalt,paint,clamp(circle+shoulders+markers+lanes+grid,0.,1.)*wear);
	float wheel=length(p-vec2(18.5,17.2));
	float rubber=band(wheel-7.18,.068)+band(wheel-7.55,.105)+band(length(p-vec2(16.1,18.1))-8.4,.15);
	rubber+=band(p.x-1.6*sin(.09*p.y),.081)*smoothstep(24.,41.,p.y);
	asphalt*=1.-.34*min(1.,rubber)*wear;
	ALBEDO=asphalt;
	ROUGHNESS=.79-.24*slow.r;
	vec2 light_pos=vec2(abs(p.x)-36.,mod(p.y+15.,30.)-15.);
	EMISSION=vec3(.106,.182,.238)*night*exp(-dot(light_pos,light_pos)*.006);
}
