shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float night=0.0;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec2 p=local.xz;
	float ripple=sin(p.x*.68+p.y*.63+TIME)+sin(p.y*4.8+.79*sin(p.x*1.3)+TIME*1.48)+sin(p.x*.33+p.y*8.-TIME*.83)*.6;
	float horizon=1.-abs(dot(NORMAL,VIEW));
	vec3 hue=mix(vec3(.065,.296,.351),vec3(.249,.502,.536),horizon);
	vec3 sky=mix(vec3(.96,.57,.348),vec3(.21,.261,.494),night);
	hue=mix(hue,vec3(.038,.105,.173),night*.9);
	ALBEDO=hue+sky*(.087*ripple+smoothstep(1.38,2.6,ripple)*.48+pow(horizon,7.)*.6);
}
