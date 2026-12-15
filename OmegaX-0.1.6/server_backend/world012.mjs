// Small deterministic world domain, independent of rendering and client claims.
const add=(a,b)=>a.map((v,i)=>v+b[i]),sub=(a,b)=>a.map((v,i)=>v-b[i]);
const distance=(a,b)=>Math.hypot(...sub(a,b));
export {oceanFatal} from './coastline012.mjs';
import {oceanFatal} from './coastline012.mjs';
export const FIG_HEAL_PER_SECOND = 2;
export function figHealingAllowed(at,storm={}){
 if(!storm.enabled||!storm.active||['WAITING','FINISHED'].includes(storm.state))return true;
 const center=storm.center,radius=Number(storm.current_radius??storm.radius??0);
 return Array.isArray(center)&&center.length===2&&center.every(Number.isFinite)&&Number.isFinite(radius)&&radius>.01&&Math.hypot(at[0]-center[0],at[2]-center[1])<=radius+.001;
}
export class WorldRules012{
 constructor(world){this.world=world;this.revision=0;this.amounts=new Map();this.figs=[];if(Array.isArray(world.figs)){this.figs=world.figs.map(f=>({...structuredClone(f),state:'healthy',health:200,burn_remaining:0}));return;}const sites=[[-48,83],[90,67],[-181,-141],[171,156],[32,-160],[-131,183]];
 for(const [x,z]of sites){for(let i=0;i<33;i++){const angle=i*2.399963,r=Math.sqrt(i)*3,px=x+Math.cos(angle)*r,pz=z+Math.sin(angle)*r,y=world.height(px,pz),p=[px,y,pz];if(!Number.isFinite(y)||oceanFatal(p)||!this.clear(add(p,[0,.8,0]),add(p,[.9,.8,0])))continue;this.figs.push({id:this.figs.length+1,position:p,state:'healthy',health:200,burn_remaining:0});break;}}}
 clear(a,b,allow=0.15){const delta=sub(b,a),d=Math.hypot(...delta);if(d<.001)return true;return this.world.block(a,delta.map(v=>v/d),d).distance>=d-allow;}
 snapshot(){return {revision:this.revision,figs:structuredClone(this.figs)};}
 damage(fig,amount,now,ignite=false){if(fig.state!=='healthy'||amount<=0)return [];fig.health=Math.max(0,fig.health-amount);this.revision++;const e=[{kind:'fig_hit',id:fig.id,position:[...fig.position],health:fig.health}];if(fig.health===0||ignite){fig.state='burning';fig.burn_remaining=12;fig.burn_until=now+12;e.push({kind:'fig_ignited',id:fig.id,position:[...fig.position]});}return e;}
 damageRay(origin,end,amount,now){const v=sub(end,origin),size=Math.hypot(...v);if(size<.001)return [];const d=v.map(n=>n/size);let best=null,nearest=size+.2;
 for(const fig of this.figs){if(fig.state!=='healthy')continue;const c=add(fig.position,[0,3.4,0]);const t=Math.max(0,Math.min(size,sub(c,origin).reduce((n,x,i)=>n+x*d[i],0)));const at=add(origin,d.map(x=>x*t));if(Math.hypot(at[0]-c[0],at[2]-c[2])<=1.05&&at[1]>=fig.position[1]&&at[1]<=fig.position[1]+6.7&&t<nearest){best=fig;nearest=t;}}
 return best?this.damage(best,amount,now):[];}
 explode(origin,radius,amount,now){let events=[];for(const fig of this.figs){const at=add(fig.position,[0,1,0]),d=distance(origin,at);if(d<radius&&this.clear(origin,at,1.3))events.push(...this.damage(fig,amount*(1-d/radius),now,true));}return events;}
 step(delta,players,now,storm={}){delta=Math.min(.25,Math.max(0,delta));const events=[];for(const fig of this.figs){if(fig.state!=='burning')continue;fig.burn_remaining=Math.max(0,fig.burn_until-now);if(!fig.burn_remaining){fig.state='charred';this.revision++;events.push({kind:'fig_charred',id:fig.id,position:[...fig.position]});}}
 for(const a of players){if(!a.alive||a.downed)continue;let heal=false,burn=false;for(const fig of this.figs){const d=distance(a.position,fig.position);if(fig.state==='burning'&&d<5)burn=true;if(fig.state==='healthy'&&d<8&&this.clear(add(a.position,[0,1,0]),add(fig.position,[0,1.5,0]),1.3))heal=true;}
 if(!burn&&(!heal||!figHealingAllowed(a.position,storm)||a.health>=100)){this.amounts.delete(a.id);continue;}const n=(this.amounts.get(a.id)||0)+delta*(burn?6:FIG_HEAL_PER_SECOND),amount=Math.floor(n);this.amounts.set(a.id,n-amount);if(amount)events.push(burn?{kind:'environment_damage',target:a.id,damage:amount,reason:'fire'}:{kind:'environment_heal',target:a.id,amount:Math.min(100-a.health,amount)});}return events;}
}
