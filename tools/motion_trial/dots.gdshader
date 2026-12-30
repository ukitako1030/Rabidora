shader_type canvas_item;
render_mode unshaded;
uniform int kind;
uniform int shift;
uniform int salt;
bool inside_shape(vec2 p){
	if(kind==0)return dot(p,p)<1.0;
	if(kind==1)return p.y<0.84 && p.y>abs(p.x)*1.82-1.11;
	if(kind==2){
		float a=mod(atan(p.x,-p.y)+PI/5.0,2.0*PI/5.0)-PI/5.0;
		return length(p)*(cos(a)+1.12*abs(sin(a)))<1.2;
	}
	p.y=0.06-p.y;
	float d=dot(p,p)-1.0;
	return d*d*d-p.x*p.x*p.y*p.y*p.y<0.0;
}
void fragment(){
	vec2 pixel=floor(UV*vec2(576.0,324.0));
	bool fg=inside_shape((pixel-vec2(288.0,162.0))/107.0);
	pixel.x+=float(fg ? -shift : shift);
	ivec2 cell=ivec2(floor(pixel/3.0));
	uint h=uint(cell.x)*1597334677u ^ uint(cell.y)*3812015801u ^ uint(salt) ^ (fg ? 987654321u : 0u);
	h=(h^(h>>16u))*0x7feb352du;
	h=(h^(h>>15u))*0x846ca68bu;
	float v=((h^(h>>16u))%100u<29u ? 195.0 : 49.0)/255.0;
	COLOR=vec4(vec3(v),1.0);
}
