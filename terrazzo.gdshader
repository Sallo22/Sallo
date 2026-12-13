shader_type spatial;
uniform sampler2D flecks: repeat_enable,filter_linear_mipmap;
varying vec3 world_p;
void vertex(){world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float rect(vec2 p,vec2 size,float feather){
	vec2 q = abs(p)-size;
	return 1.0-smoothstep(-feather,feather,max(q.x,q.y));
}
void fragment(){
	vec2 p = vec2(world_p.x,mod(world_p.z+360.,720.)-364.);
	vec2 local = (p-vec2(11.13,-8.75))/vec2(1.13,0.82);
	vec2 uv = fract(local);
	float h = fract(sin(dot(floor(local),vec2(33.1,68.3)))*4531.45);
	vec2 edge = min(uv,1.-uv);
	float seam = smoothstep(0.001,0.007,min(edge.x,edge.y));
	float chip = texture(flecks,p*0.68).r;
	float value = texture(flecks,p*0.13).r;
	vec2 scratch = texture(flecks,p*0.86).rg-vec2(0.68);
	vec3 tile = mix(vec3(0.133,0.151,0.164),vec3(0.217,0.225,0.225),h);
	tile *= (0.32+0.60*chip+0.42*value)*mix(0.34,1.,seam);
	vec3 r = normalize((INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz);
	vec2 offset = r.xz/max(r.y,0.075);
	vec2 c = p + offset*4.64+scratch*0.32;
	float ao = smoothstep(0.,1.4,8.94-abs(p.y));
	float gate = smoothstep(0.0,0.7,max(abs(p.x-13.5)-0.58,abs(mod(p.y,1.58)-0.79)-0.066));
	float casing = smoothstep(0.,0.38,abs(p.x-11.2)+max(0.,2.8-abs(p.y)));
	float edgeShade = 0.39+0.61*min(ao,min(casing,gate));
	float window = rect(p+offset*2.08-vec2(11.16,0.),vec2(1.54,2.52),0.94);
	float span = smoothstep(0.,0.68,7.56-abs(c.x-18.7));
	float line = 1.-smoothstep(.032,.19,abs(abs(c.y)-2.08));
	float white = span*line*(0.62+0.38*step(0.18,mod(c.x,2.15)));
	float red = rect(p+offset*3.35-vec2(14.86,2.88),vec2(0.53,0.53),0.42);
	float down = 1.0-smoothstep(0.025,0.17,abs(abs(c.y)-4.4));
	vec3 mirror = vec3(1.,0.79,0.59)*(white*0.58+down*span*0.28);
	mirror += window*vec3(0.21,0.289,0.32) + red*vec3(0.76,0.075,0.046);
	ALBEDO = tile*edgeShade;
	EMISSION = mirror*(0.3+chip*0.51)*seam*edgeShade;
	ROUGHNESS = 0.18+0.15*chip;
	METALLIC = 0.24;
}
