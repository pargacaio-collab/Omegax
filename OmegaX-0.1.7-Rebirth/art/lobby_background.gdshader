shader_type canvas_item;
render_mode unshaded;

float star(vec2 p) {
	vec2 cell=floor(p);vec2 f=fract(p)-0.5;
	float h=fract(sin(dot(cell,vec2(127.1,311.7)))*43758.5453);
	return smoothstep(0.032,0.0,length(f))*step(0.91,h)*(0.45+0.55*sin(TIME*0.7+h*40.0));
}
void fragment() {
	vec2 p=UV;float t=TIME*0.025;
	vec3 color=mix(vec3(0.027,0.017,0.09),vec3(0.21,0.065,0.35),smoothstep(0.0,1.0,1.0-p.y));
	float glow=exp(-length((p-vec2(0.5,0.57))*vec2(2.0,1.0))*3.1);
	color+=vec3(0.19,0.055,0.30)*glow;
	float cloud=sin(p.x*5.0+t)*sin(p.y*7.0-t)+sin(p.x*11.0+p.y*6.0-t);
	color+=vec3(0.06,0.02,0.10)*smoothstep(0.2,1.4,cloud)*(1.0-p.y);
	color+=vec3(0.65,0.45,1.0)*star(p*vec2(84.0,48.0))*0.6;
	float ridge=0.77+0.03*sin(p.x*15.0)+0.025*sin(p.x*37.0);
	color=mix(color,vec3(0.023,0.018,0.067),smoothstep(ridge,ridge+0.003,p.y)*0.75);
	float back_ridge=0.66+0.045*sin(p.x*10.0+2.0)+0.02*sin(p.x*29.0);
	color=mix(color,vec3(0.065,0.025,0.13),smoothstep(back_ridge,back_ridge+0.003,p.y)*(1.0-smoothstep(ridge,ridge+0.003,p.y))*0.65);
	vec2 grid=abs(fract(vec2((p.x-0.5)/(max(0.03,p.y-0.43))*4.0,1.0/max(0.03,p.y-0.43)*1.4))-0.5);
	float line=(1.0-smoothstep(0.012,0.03,min(grid.x,grid.y)))*smoothstep(0.62,0.98,p.y);
	color+=vec3(0.13,0.04,0.22)*line*0.6;
	float vignette=smoothstep(0.7,0.12,length((p-0.5)*vec2(0.8,1.0)));
	COLOR=vec4(color*(0.65+0.35*vignette),1.0);
}
