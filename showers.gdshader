shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float clock;
uniform float weight;
uniform float flow;
uniform float travel;
float random(float x) {return fract(sin(x*61.267+14.2)*4187.31);}
void vertex(){
	float id=float(INSTANCE_ID);
	float k=random(id+.67);
	vec3 base=vec3(random(id)*44.-22.,fract(random(id+.3)-clock*(.74+k*.54))*16.-5.,fract(random(id+.54)+travel)*46.-29.);
	VERTEX.x+=VERTEX.y*.083;
	VERTEX.z-=VERTEX.y*flow*1.08;
	VERTEX+=base;
}
void fragment(){
	ALBEDO=vec3(.65,.83,1.);
	ALPHA=weight*(.24+.25*UV.y);
}
