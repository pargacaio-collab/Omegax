// Reuses the actual exported doors, room passages, collision geometry and terrain.
// The graph is immutable for a world and shared by its rooms; no bot is relocated.
import {coastContains} from './coastline012.mjs';
const distance=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1],a[2]-b[2]);
export class BotNavigation012 {
 constructor(world){this.world=world;this.points=[];this.edges=[];this.built=false;}
 clear(from,to){
  const dx=to[0]-from[0],dz=to[2]-from[2],horizontal=Math.hypot(dx,dz);
  if(horizontal<.001)return true;
  const side=[-dz/horizontal*.28,0,dx/horizontal*.28],samples=Math.max(1,Math.ceil(horizontal/.75));
  // Match physical walking around windows, raised foundations and terrain.
  // Sparse long segments can clear an opening that a grounded actor cannot.
  let previous=from;
  for(let i=1;i<=samples;i++){
   const t=i/samples,p=[from[0]+dx*t,0,from[2]+dz*t];p[1]=this.world.height(p[0],p[2])+.05;
   if(Math.max(Math.abs(p[0]),Math.abs(p[2]))>267||!coastContains(p[0],p[2],8)||!Number.isFinite(p[1])||Math.abs(p[1]-previous[1])>Math.max(.45,horizontal/samples*.9))return false;
   const delta=p.map((v,n)=>v-previous[n]),length=Math.hypot(...delta),direction=delta.map(v=>v/(length||1));
   for(const offset of [[0,0,0],side,side.map(v=>-v)]){
    const origin=previous.map((v,n)=>v+offset[n]+(n===1?.7:0));
    const hit=this.world.block(origin,direction,length);
    if(hit.hit&&hit.distance<length-.005)return false;
    // 0.2.1: também no sentido contrário (um raio colado numa parede fina não a vê).
    const back=origin.map((v,n)=>v+direction[n]*length),reverse=this.world.block(back,direction.map(v=>-v),length);
    if(reverse.hit&&reverse.distance<length-.005)return false;
   }
   previous=p;
  }
  return true;
 }
 build(){
  if(this.built)return;this.built=true;
  this.points=(this.world.navPoints||[]).map(p=>[...p]);
  if(!this.points.length)return;
  for(let x=-240;x<=240;x+=24)for(let z=-240;z<=240;z+=24)if((!this.world.navExclude||!this.world.navExclude(x,z))&&(!this.world.safe||this.world.safe(x,z)))this.points.push([x,this.world.height(x,z)+.05,z]);
  this.edges=this.points.map(()=>[]);
  for(let i=0;i<this.points.length;i++){
   const nearby=this.points.map((point,id)=>({id,d:distance(point,this.points[i])})).filter(v=>v.id!==i&&v.d<120).sort((a,b)=>a.d-b.d).slice(0,16);
   for(const item of nearby){if(this.edges[i].some(v=>v.id===item.id)||!this.clear(this.points[i],this.points[item.id]))continue;
    this.edges[i].push(item);this.edges[item.id].push({id:i,d:item.d});
   }
  }
 }
 path(from,to){
  if(![from,to].every(point=>Array.isArray(point)&&point.length===3&&point.every(Number.isFinite)))return [];
  if(this.clear(from,to))return [[...to]];
  this.build();if(!this.points.length)return [];
  const points=[...this.points,from,to],start=points.length-2,end=start+1,extra=new Map([[start,[]],[end,[]]]);
  for(const id of [start,end]){
   const nearby=this.points.map((point,index)=>({id:index,d:distance(point,points[id])})).filter(v=>v.d<130).sort((a,b)=>a.d-b.d).slice(0,24);
   for(const item of nearby)if(this.clear(points[id],points[item.id])){extra.get(id).push(item);if(!extra.has(item.id))extra.set(item.id,[]);extra.get(item.id).push({id,d:item.d});}
  }
  const cost=new Map([[start,0]]),previous=new Map(),open=new Map([[start,distance(from,to)]]),closed=new Set();
  while(open.size){
   let current=-1,score=Infinity;for(const[id,value]of open)if(value<score){current=id;score=value;}
   if(current<0)return [];
   open.delete(current);if(current===end){const path=[],seen=new Set();for(let id=end;id!==start;id=previous.get(id)){if(!Number.isSafeInteger(id)||!points[id]||seen.has(id))return [];seen.add(id);path.unshift([...points[id]]);}return path;}
   closed.add(current);
   for(const edge of [...(this.edges[current]||[]),...(extra.get(current)||[])]){
    if(closed.has(edge.id)||!Number.isSafeInteger(edge.id)||!points[edge.id]||!Number.isFinite(edge.d)||edge.d<0)continue;const next=cost.get(current)+edge.d;
    if(!Number.isFinite(next)||next>=(cost.get(edge.id)??Infinity))continue;cost.set(edge.id,next);previous.set(edge.id,current);open.set(edge.id,next+distance(points[edge.id],to));
   }
  }
  return [];
 }
}
