shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
uniform float wetness = 0.;
uniform sampler2D noise_tex : repeat_enable,filter_linear_mipmap;
void fragment(){
	vec2 pane = UV*vec2(1.6,1.);
	float edge = min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
	float glow = pow(1.-abs(dot(NORMAL,VIEW)),3.);
	float film = texture(noise_tex,pane*vec2(2.,0.035)).r;
	float ceiling = 1.-smoothstep(0.002,0.018,abs(UV.y-0.18+VIEW.y*0.38));
	vec2 rain_uv = pane * vec2(23.,17.);
	rain_uv.y -= TIME*(0.74+0.33*sin(floor(rain_uv.x)*47.));
	vec2 d = fract(rain_uv)-vec2(0.5);
	float drops = (1.-smoothstep(0.024,0.1,length(d*vec2(1.65,0.65))))*step(0.6,fract(sin(dot(floor(rain_uv),vec2(53.3,18.1)))*1342.));
	ALBEDO = mix(vec3(0.27,0.42,0.54),vec3(0.92,0.93,0.94),clamp(drops*wetness+ceiling,0.,1.));
	ALPHA = clamp(0.065+glow*0.24+film*0.055+ceiling*0.18+wetness*drops*0.41+0.18*exp(-edge*34.),0.,0.68);
}
