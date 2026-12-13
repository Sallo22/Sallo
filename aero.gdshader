shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 enamel : source_color;
uniform vec3 livery : source_color;
uniform float sport;
uniform sampler2D clouds : repeat_enable,filter_linear_mipmap;
varying vec3 p;
void vertex(){p = VERTEX;}
float band(float x, float center, float radius, float blur){
	return 1.0-smoothstep(radius-blur,radius+blur,abs(x-center));
}
void fragment(){
	float u = UV.x;
	float x = abs(p.x);
	float y = p.y;
	float a = abs(UV.y);
	vec3 world_ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
	float sky = smoothstep(-0.15,0.36,world_ray.y);
	float cloud = texture(clouds,world_ray.xz*0.65+world_ray.y).r;
	float edge = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	float base = -0.34 - 0.52*sport*smoothstep(0.15,0.89,u) + 0.32*pow(u,7.0);
	float trim = -1.10 + 0.62*pow(u,2.4);
	float low = smoothstep(2.04,2.14,a);
	float apron = (1.0-smoothstep(-1.07,-1.03,y))*smoothstep(0.17,0.78,u);
	float mask = (1.0-smoothstep(1.48-0.23*u,1.50-0.23*u,a)) * smoothstep(0.017,0.086,u+0.09*a) * (1.0-smoothstep(0.84,0.855,u+0.15*pow(a,2.)));
	float strip = band(y,trim,0.101+0.076*u,0.012);
	float topstrip = band(y,1.31-0.86*u,0.148,0.015)*(1.0-smoothstep(0.07,0.38,u));
	vec3 shell = mix(enamel,livery,max(topstrip,strip));
	shell = mix(shell,vec3(0.043,0.056,0.071),max(low,apron));
	float visor = band(y,base+0.13,0.45,0.028)*smoothstep(0.8,0.98,u);
	shell = mix(shell,vec3(0.016,0.024,0.036),visor);
	float window = mask*(1.0-visor);
	float mullion = smoothstep(0.016,0.032,abs(u-0.185+0.09*a));
	vec3 horizon = mix(vec3(0.009,0.018,0.031),vec3(0.115,0.202,0.295),sky*0.9);
	horizon *= 0.33+0.67*mullion;
	float skyline = smoothstep(0.0,0.009,world_ray.y-0.19*fract(sin(floor((world_ray.x+world_ray.z)*49.0))*953.7));
	horizon *= (0.63+0.37*skyline)*(0.65+0.66*cloud);
	horizon += vec3(0.35,0.29,0.28)*band(world_ray.y,0.10,0.032,0.03);
	float vent = band(y,-1.176,0.123,0.013)*smoothstep(0.90,0.966,u);
	shell += vec3(0.066)*vent*smoothstep(0.28,0.75,sin(y*143.0));
	float center = base+0.082+0.235*(x-0.94);
	float span = smoothstep(0.54,0.62,x)*(1.0-smoothstep(1.26,1.36,x))*smoothstep(0.862,0.943,u);
	float light = span*max(band(y,center,0.025+0.019*x,0.013),band(x,0.655,0.027,0.011)*band(y,center-0.073,0.081,0.022));
	light = max(light,0.9*span*band(y,center-0.122,0.019,0.013));
	float halo = span*exp(-abs(y-center)*10.0);
	ALBEDO = mix(shell,horizon,window);
	METALLIC = mix(0.31,0.52,window);
	ROUGHNESS = mix(0.27,0.12,window);
	EMISSION = vec3(0.76,0.93,1.0)*(light*3.1+halo*0.26)+window*(horizon*0.46+edge*0.11);
}
