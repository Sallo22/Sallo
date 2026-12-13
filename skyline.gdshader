shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float night=0.;
varying vec3 world;
varying vec3 facing;
varying vec3 tint;
void vertex(){
	world=VERTEX;
	facing=NORMAL;
	tint=COLOR.rgb;
}
float random2(vec2 uv) {return fract(52.982*fract(dot(uv,vec2(.06711056,.00583715))));}
void fragment(){
	float xwall=step(.51,abs(facing.x));
	vec2 p=vec2(mix(world.x,world.z,xwall),world.y);
	float id=abs(floor(mix(world.z,world.x,xwall)));
	float base=random2(vec2(id,id+4.));
	vec2 uv=p/vec2(2.4+base,3.8);
	vec2 unit=fract(uv);
	float inside=step(.135,unit.x)*step(.18,unit.y)*step(unit.y,.83);
	float random=random2(floor(uv));
	vec3 brick=mix(vec3(.185,.228,.292),vec3(.454,.386,.362),base)*(.7+.3*xwall);
	brick*=.8+.43*tint;
	float lights=smoothstep(.86,.95,random);
	vec3 pane=mix(vec3(.08,.14,.192),vec3(.29,.326,.37),random);
	vec3 day=mix(brick,pane,inside)+vec3(.105,.068,.035)*step(.06,unit.y)*step(unit.y,.09);
	vec3 lit=mix(brick*.37,mix(pane*.39,vec3(.98,.61,.27),lights),inside);
	vec3 col=mix(day,lit,night);
	col*=.64+.36*smoothstep(0.,38.,p.y);
	ALBEDO=col;
}
