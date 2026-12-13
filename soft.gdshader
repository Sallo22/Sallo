shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float opacity=.8;
void fragment(){
	vec2 p=UV*2.-1.;
	float d=dot(p,p);
	ALBEDO=vec3(.024,.024,.036);
	ALPHA=opacity*(1.-smoothstep(.05,1.,d))*.78;
}
