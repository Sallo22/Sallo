shader_type sky;
uniform vec3 zenith : source_color = vec3(0.13,0.37,0.65);
uniform vec3 rim : source_color = vec3(1.,0.67,0.44);
uniform float daylight = 1.;
uniform sampler2D clouds : repeat_enable,filter_linear_mipmap;
void sky(){
	vec3 ray = EYEDIR;
	vec3 sun = normalize(vec3(-0.49,0.16,-0.86));
	float h = max(0.,ray.y);
	float proximity = max(dot(ray,sun),0.);
	vec3 col = mix(rim,zenith,smoothstep(0.,0.72,pow(h,0.72)));
	vec2 uv = ray.xz/(h+0.07)*vec2(0.12,0.29);
	uv.x += TIME*0.0014;
	float f = texture(clouds,uv).r*0.65 + texture(clouds,uv*2.7).r*0.35;
	float density = smoothstep(0.47,0.64,f)*smoothstep(0.,0.09,h);
	col = mix(col,mix(vec3(0.045,0.067,0.14),mix(vec3(1.0,0.69,0.5),vec3(0.64,0.62,0.69),h),daylight),density*0.82);
	col += vec3(1.,0.42,0.15)*pow(proximity,13.)*0.39*daylight;
	col += vec3(1.,0.72,0.42)*pow(proximity,320.)*0.55*daylight;
	col += smoothstep(0.9997,0.99981,proximity)*vec3(3.,2.8,2.);
	COLOR = col;
}
