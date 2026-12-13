shader_type spatial;
uniform vec3 tint : source_color;
uniform float offset_id;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	float side = step(7.495,abs(local.x));
	vec2 p = vec2(mix(local.x,local.z,side),local.y);
	vec2 uv = p/vec2(2.59,3.1);
	vec2 id = floor(uv);
	vec2 q = abs(fract(uv)-0.5);
	float noise = fract(sin(dot(id+offset_id,vec2(115.34,33.897)))*7241.43);
	float grout = smoothstep(0.469,0.49,max(q.x,q.y));
	float win = 1.-smoothstep(0.294,0.307,max(q.x*0.90,q.y));
	float frame = 1.-smoothstep(0.308,0.338,max(q.x*0.90,q.y));
	float mullion = smoothstep(0.01,0.029,q.x);
	float header = smoothstep(0.06,0.31,fract(uv.y));
	float stone = texture(grain,p*0.04).r;
	vec3 facade = tint*(0.50+stone*0.68)*(1.-0.29*grout);
	facade *= mix(1.,0.74,step(1.0,mod(id.x+offset_id,4.0)));
	vec3 glass = mix(vec3(0.019,0.032,0.052),vec3(0.117,0.18,0.245),noise);
	vec3 wall = mix(facade,vec3(0.224,0.25,0.26),frame);
	ALBEDO = mix(wall,glass*(1.16-0.38*header),win*mullion);
	EMISSION = vec3(1.0,0.588,0.236)*win*mullion*step(0.797,noise)*(0.64+0.34*step(0.96,noise));
	ROUGHNESS = 0.9-0.62*win;
}
