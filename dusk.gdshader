shader_type sky;
uniform float night = 0.0;
uniform float rain = 0.0;
float grain(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise2(vec2 uv) {
	vec2 i=floor(uv), f=fract(uv);
	f=f*f*(3.0-2.0*f);
	return mix(mix(grain(i),grain(i+vec2(1.,0.)),f.x),mix(grain(i+vec2(0.,1.)),grain(i+1.),f.x),f.y);
}
void sky(){
	vec3 dir=normalize(EYEDIR);
	float h=max(0.,dir.y);
	vec3 sun=normalize(vec3(-.46,.246,-.94));
	float q=max(0.,dot(dir,sun));
	vec3 lower=mix(vec3(.984,.624,.413),vec3(.173,.21,.405),night);
	vec3 upper=mix(vec3(.228,.494,.679),vec3(.016,.039,.127),night);
	vec3 col=mix(lower,upper,1.-exp(-h*4.4));
	vec2 uv=dir.xz/(h+.082)*vec2(1.43,4.2);
	float cloud=noise2(uv)*.58+noise2(uv*2.35)*.27+noise2(uv*4.91)*.15;
	col=mix(col,mix(vec3(1.,.848,.706),vec3(.28,.225,.412),night),smoothstep(.48,.81,cloud)*.68*smoothstep(.04,.25,h));
	col+=vec3(.39,.207,.086)*pow(q,7.)*(1.-night);
	col+=vec3(.61,.30,.15)*pow(q,142.)*(1.-night);
	col=mix(col,vec3(2.,1.81,1.52),smoothstep(.99934,.99947,q)*(1.-night));
	col+=night*vec3(.73)*step(.9993,grain(floor(dir.xz/(h+.11)*600.)))*smoothstep(.0,.32,h);
	vec3 storm = mix(vec3(.30,.39,.49),vec3(.041,.062,.119),night)*(.57+.59*cloud);
	COLOR=mix(col,storm,rain*.94);
}
