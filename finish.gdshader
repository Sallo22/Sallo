shader_type spatial;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform vec3 pigment : source_color;
uniform int surface_id;
uniform float wet;
varying vec3 world_p;
varying vec3 object_p;
varying vec3 extent;
void vertex(){
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	object_p = VERTEX;
	extent = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
}
float pulse(float d,float w,float e){return 1.-smoothstep(w,w+e,abs(d));}
void fragment(){
	vec3 p = world_p;
	vec3 n = (INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz;
	vec3 r = (INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
	float fresnel = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec2 uv = p.xz+vec2(p.y*0.81,p.y*0.44);
	float a = texture(grain,uv*0.56).r;
	float b = texture(grain,uv*0.07).r;
	vec3 color = pigment;
	float metal = 0.;
	float rough = 0.72;
	vec3 accent = vec3(0.);
	vec3 side = abs(object_p);
	vec3 border = (vec3(0.5)-side)*extent;
	float bevel = 1.-smoothstep(0.001,0.011,min(max(border.x,border.y),min(max(border.y,border.z),max(border.z,border.x))));
	if (surface_id==1){
		// Brushed steel
		float y = p.y*1.6+p.x*0.25+p.z*0.031;
		float grainy = texture(grain,vec2(uv.x*0.01+uv.y*0.013,y)).r;
		float shine = 0.36+0.28*sin(y*5.7)+0.29*pow(0.5+0.5*sin(y*5.7+0.7),8.);
		color *= 0.60+0.4*grainy+0.92*shine;
		metal = 0.64;
		rough = 0.22+grainy*0.12;
		accent = vec3(0.28,0.34,0.43)*(0.11+0.17*shine+0.39*bevel+0.19*fresnel);
	}else if (surface_id==2){
		// Reflected window bands
		vec2 glass = abs(n.x)>0.5 ? vec2(p.z,p.y) : vec2(p.x,p.y);
		float az = r.x*0.43+r.z*0.86;
		float sky = smoothstep(-0.2,0.48,r.y);
		float ray = fract((glass.x+az*5.)*0.48);
		float mullion = smoothstep(0.004,0.035,min(ray,1.-ray));
		vec3 blue = mix(vec3(0.005,0.012,0.024),vec3(0.14,0.22,0.31),sky);
		blue += vec3(0.32,0.25,0.16)*pulse(r.y-0.18,0.009,0.025);
		color *= vec3(0.34,0.45,0.58);
		metal = 0.47;
		rough = 0.135;
		accent = blue*(0.58+0.28*fresnel)*mullion;
	}else if (surface_id==3){
		float wood = texture(grain,vec2(p.x*1.53+p.y*0.19,p.z*0.026+p.y*0.041)).r;
		color *= vec3(0.72,0.62,0.53)*(0.22+wood*0.91)*(0.67+0.42*b);
		color *= 0.67+0.33*smoothstep(0.,0.16,0.5-side.x);
		rough = 0.44;
	}else if(surface_id==4){
		// Deck plates, fasteners, panel relief
		vec2 q = side.xz;
		float seam = max(pulse(q.x-0.481,0.003,0.003),pulse(q.y-0.488,0.002,0.003));
		float screw = length(q-vec2(.445,.454));
		float vent = pulse(q.x-0.33,0.044,0.005)*pulse(q.y-0.32,0.119,0.012)*step(0.1,sin(q.y*302.));
		float area = 1.-smoothstep(7.,20.,length(VERTEX));
		color *= (0.36+0.62*a+0.42*b)*(1.-(0.67*seam+0.67*vent)*area);
		color = mix(color,vec3(0.032,0.038,0.04),area*pulse(screw,0.014,0.002));
		accent = vec3(0.20,0.27,0.37)*(0.07+0.23*bevel+area*pulse(screw,0.008,0.001));
		metal = 0.48; rough = 0.34;
	}else if(surface_id==5){
		// Mottled grass and ballast
		float dirt = texture(grain,uv*0.012).r;
		float fleck = texture(grain,uv*1.93).r;
		color *= max(0.14,0.4+1.23*(b-0.64)+1.08*(dirt-0.62)+0.92*(a-0.62)+0.74*(fleck-0.62));
		color *= 1.-0.42*exp(-abs(p.x+2.55)*0.45);
		rough = 0.99;
	}else if(surface_id==6){
		float water = wet*smoothstep(.57,.72,b);
		color *= 0.21+0.68*a+0.25*b;
		color *= 0.64+0.36*smoothstep(0.01,0.26,min(abs(p.x-1.9),abs(p.x-10.74)));
		rough = mix(0.65,0.124,water);
		metal = 0.13+0.31*water;
		accent = vec3(0.18,0.21,0.27)*water*fresnel;
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = accent;
}
