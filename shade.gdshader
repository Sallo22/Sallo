shader_type spatial;
render_mode cull_disabled,unshaded,depth_draw_never,shadows_disabled;
uniform float opacity = 0.55;
void fragment(){
	vec2 delta = (UV-vec2(0.5))*2.;
	float q = dot(delta,delta);
	ALBEDO = vec3(.018,.012,.021);
	ALPHA = opacity*pow(max(0.,1.-q),2.);
}
