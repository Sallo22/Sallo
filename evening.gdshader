shader_type sky;
uniform vec3 zenith : source_color = vec3(0.13,0.37,0.65);
uniform vec3 rim : source_color = vec3(1.,0.67,0.44);
uniform float daylight = 1.;
uniform sampler2D clouds : repeat_enable,filter_linear_mipmap;
void sky(){
	vec3 ray = EYEDIR;
	vec3 sun = normalize(vec3(-0.5,0.207,-0.86));
	float h = max(0.,ray.y);
	float proximity = max(dot(ray,sun),0.);
	vec3 col = mix(rim,zenith,smoothstep(0.,0.72,pow(h,0.72)));
	vec2 uv = ray.xz/(h+0.07)*vec2(0.135,0.315);
	uv.x += TIME*0.0014;
	float f = texture(clouds,uv).r*0.57 + texture(clouds,uv*2.7).r*0.29 + texture(clouds,uv*7.41).r*0.14;
	float density = smoothstep(0.47,0.64,f)*smoothstep(0.,0.09,h);
	col = mix(col,mix(vec3(0.045,0.067,0.14),mix(vec3(1.0,0.548,0.32),vec3(0.39,0.395,0.51),h),daylight),density*0.82);
	col += vec3(1.,0.42,0.15)*pow(proximity,13.)*0.39*daylight;
	col += vec3(1.,0.72,0.42)*pow(proximity,320.)*0.55*daylight;
	col += smoothstep(0.9997,0.99981,proximity)*vec3(3.,2.8,2.);
	float star = fract(sin(dot(floor(ray.xz/(h+0.02)*318.),vec2(38.31,88.551)))*1717.);
	col += vec3(0.81,0.91,1.)*step(0.9988,star)*smoothstep(0.08,0.6,h)*(1.-daylight)*(1.-density);
	COLOR = col;
}
