// Original Omega X shoreline. Identical to scripts/coastline_012.gd.
const BAYS=[[-.42,.21,13],[2.94,.25,15],[1.28,.22,12]];
export function coastRadius(angle){
 let r=1/Math.hypot(Math.cos(angle)/282,Math.sin(angle)/276);
 r+=4*Math.sin(3*angle+.2)+3*Math.sin(5*angle+.6)+2*Math.cos(7*angle-.3);
 for(const [center,width,depth]of BAYS){const d=Math.atan2(Math.sin(angle-center),Math.cos(angle-center));r-=depth*Math.exp(-((d/width)**2));}
 return Math.max(256,Math.min(285,r));
}
export const coastDistance=(x,z)=>Math.hypot(x,z)-coastRadius(Math.atan2(z,x));
export const coastContains=(x,z,margin=0)=>coastDistance(x,z)<=-Math.max(0,margin);
export const oceanFatal=p=>Array.isArray(p)&&p.length===3&&p.every(Number.isFinite)&&((coastDistance(p[0],p[2])>=0&&p[1]<=-1.799)||Math.max(Math.abs(p[0]),Math.abs(p[2]))>900||p[1]<-80);
