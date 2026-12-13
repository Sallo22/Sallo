shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float water;
uniform float wet;
uniform float clock;
uniform float sweep;
uniform float velocity;
float hash(vec2 p) { return fract(52.982*fract(dot(p,vec2(.06711056,.00583715)))); }
float droplets(vec2 p,float scale,float rate) {
	vec2 cell=p*scale;
	float column=hash(vec2(floor(cell.x),2.3));
	cell.y-=rate*clock*(.17+1.63*pow(column,5.));
	vec2 tile=floor(cell);
	float rnd=hash(tile);
	vec2 local=fract(cell)-.5;
	local.x-=(hash(tile+28.)-.5)*.49;
	local.y-=(hash(tile+62.)-.5)*.27;
	local.y*=.82-.43*pow(column,4.);
	float bead=1.-smoothstep(.056,.118,length(local)*(.75+rnd*.85));
	float light=1.-smoothstep(.022,.058,length(local+vec2(.021,.039)));
	return (bead*.57+light*.61)*step(.47,rnd);
}
void fragment(){
	vec2 p=(UV-vec2(.5,1.))*vec2(2.84,-1.34);
	float a=abs(atan(p.x,p.y)-sweep);
	float wiped=(1.-smoothstep(.022,.44,a))*step(.15,length(p))*(1.-smoothstep(1.09,1.19,length(p)));
	float drops=droplets(vec2(p.x,-p.y),21.,.85)+droplets(vec2(p.x,-p.y),45.,.67);
	float spread=pow(smoothstep(.71,1.45,length(p)),2.);
	float runoff=droplets(vec2(p.x,-p.y*.18),39.,2.2+velocity);
	ALBEDO=vec3(.69,.86,.98);
	ALPHA=clamp(water*(.049+drops*.67+spread*.1)+wet*(.11+spread*.37)*runoff,0.,.77)*(1.-wiped);
}
