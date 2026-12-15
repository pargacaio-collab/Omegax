// Mesmo contorno de OmegaCoast012. Sem TIME/câmera: a divisão praia/mar é estável.
float omega_coast_radius(float a) {
 vec2 d=vec2(cos(a),sin(a));
 float r=1.0/length(d/vec2(282.0,276.0));
 r+=4.0*sin(3.0*a+0.2)+3.0*sin(5.0*a+0.6)+2.0*cos(7.0*a-0.3);
 float b=atan(sin(a+0.42),cos(a+0.42))/0.21;
 r-=13.0*exp(-b*b);
 b=atan(sin(a-2.94),cos(a-2.94))/0.25;
 r-=15.0*exp(-b*b);
 b=atan(sin(a-1.28),cos(a-1.28))/0.22;
 r-=12.0*exp(-b*b);
 return clamp(r,256.0,285.0);
}
float omega_coast_distance(vec2 p) {
 return length(p)-omega_coast_radius(atan(p.y,p.x));
}
