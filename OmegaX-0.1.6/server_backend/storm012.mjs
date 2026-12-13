import {coastContains} from './coastline012.mjs';

// Pure authoritative clock. The caller applies returned damage to HP only.
export const STORM_CONFIG = Object.freeze({
  grace_seconds:65, initial_radius:300,
  radii:Object.freeze([245,175,115,70,38,16,5,0]),
  damage:Object.freeze([2,3,5,8,12,18,24,32]),
  warnings:Object.freeze([25,22,20,18,15,12,10,8]),
  shrinks:Object.freeze([42,36,32,28,24,20,16,12]),
  pauses:Object.freeze([12,10,9,8,7,6,4,0]),
});
const FIRST=['Shadow','Kuro','Dark','Luan','Ghost','Vini','Raptor','Purple','N1ght','Zero','Tropa','Caio','Lua','Nexus','Biel','Fox','Rafa','NoScope','Zin','Wolf','Kira','Dudu','Lipe','Ninja','Storm','Akira','Mika','Icaro','Loki','Brabo','Rush','Dante'];
const LAST=['X','BR','FPS','Rush','Zin','Storm','Nexus','Wolf','Plays','K7','GG','Prime','Void','Bolt','Ace','7'];
export function createBotNickname(random, used=new Set()) {
  for(let attempt=0;attempt<256;attempt++) {
    let nick=FIRST[Math.floor(random()*FIRST.length)]+LAST[Math.floor(random()*LAST.length)];
    if(random()<.65) nick+=1+Math.floor(random()*999);
    if(!used.has(nick.toLowerCase())) {used.add(nick.toLowerCase());return nick;}
  }
  let serial=used.size+1,nick=`OmegaRush${serial}`;
  while(used.has(nick.toLowerCase())) nick=`OmegaRush${++serial}`;
  used.add(nick.toLowerCase());return nick;
}
const length=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1]);
const mix=(a,b,t)=>a.map((v,i)=>v+(b[i]-v)*t);
const position=value=>Array.isArray(value)?value:[value?.x,value?.y,value?.z];
export function hasFormedZone(storm,mode='battle_royale') {
  return mode==='battle_royale'&&storm?.enabled!==false&&storm?.active!==false&&Number(storm?.phase??1)>0&&['WARNING','SHRINKING','PAUSED','FINAL_PHASE'].includes(storm?.state)&&storm?.zone_formed!==false&&storm?.zone_visible!==false;
}
export function isStormExposed(value,storm,mode='battle_royale',flightState='ground',margin=0) {
  const at=position(value),center=storm?.center,radius=Number(storm?.current_radius??storm?.radius??300);
  return flightState!=='ship'&&hasFormedZone(storm,mode)&&storm?.exposure_enabled!==false&&at.length===3&&at.every(Number.isFinite)&&Array.isArray(center)&&center.length===2&&center.every(Number.isFinite)&&Number.isFinite(radius)&&Number.isFinite(margin)&&(radius<=.01||length([at[0],at[2]],center)>Math.max(0,radius-margin)+.001);
}
export class Storm012 {
  constructor(seed,{heightAt=null,safeAt=null,mode='battle_royale',config={}}={}) {
    this.config={...structuredClone(STORM_CONFIG),...structuredClone(config)};
    this.heightAt=heightAt;this.safeAt=safeAt;this.seed=Number(seed)>>>0;
    this.enabled=mode==='battle_royale';this.started=false;this.state=this.enabled?'WAITING':'FINISHED';
    this.phase=0;this.center=[0,0];this.currentRadius=Math.max(1,this.config.initial_radius);
    this.nextCenter=[...this.center];this.nextRadius=this.currentRadius;
    this.until=0;this.stateStart=0;this.lastNow=0;this.damageTick=0;this.revision=0;
  }
  random() {this.seed=(this.seed*1664525+1013904223)>>>0;return this.seed/4294967296;}
  start(now) {
    if(!this.enabled||!Number.isFinite(now)) return;
    this.started=true;this.lastNow=now;this.stateStart=now;
    this.until=now+Math.max(0,this.config.grace_seconds);
  }
  stop(now=0) {this.state='FINISHED';this.until=now;this.damageTick=0;this.revision++;}
  duration(key,index) {const values=this.config[key]||[];return Math.max(.01,Number(values[Math.min(index,values.length-1)])||.01);}
  valid(point) {
    if(Math.max(Math.abs(point[0]),Math.abs(point[1]))>250) return false;
    if(this.safeAt&&!this.safeAt(...point)) return false;
    if(!this.heightAt) return true;
    const height=this.heightAt(...point);
    if(!Number.isFinite(height)||height<0||(!this.safeAt&&height<.4)) return false;
    for(const [x,z] of [[4,0],[-4,0],[0,4],[0,-4]]) {
      const at=[point[0]+x,point[1]+z],adjacent=this.heightAt(...at);
      if(this.safeAt&&!this.safeAt(...at)) return false;
      if(!Number.isFinite(adjacent)||Math.abs(adjacent-height)>3.6) return false;
    }
    return true;
  }
  circleValid(point,radius) {
    if(!this.valid(point)) return false;
    const samples=Math.max(32,Math.ceil(Math.PI*2*radius/4));
    for(let i=0;i<samples;i++) {
      const angle=Math.PI*2*i/samples;
      if(!coastContains(point[0]+Math.cos(angle)*radius,point[1]+Math.sin(angle)*radius,10)) return false;
    }
    if(radius<=38) {
      for(let z=-Math.ceil(radius);z<=Math.ceil(radius);z+=4) for(let x=-Math.ceil(radius);x<=Math.ceil(radius);x+=4) {
        if(Math.hypot(x,z)<=radius&&!this.valid([point[0]+x,point[1]+z])) return false;
      }
      for(let i=0;i<32;i++) {
        const angle=Math.PI*2*i/32;
        if(!this.valid([point[0]+Math.cos(angle)*radius,point[1]+Math.sin(angle)*radius])) return false;
      }
    }
    return true;
  }
  pickCenter(radius) {
    const allowance=Math.max(0,this.currentRadius-radius);
    for(let i=0;i<192;i++) {
      const angle=this.random()*Math.PI*2,distance=Math.sqrt(this.random())*allowance*.90;
      const candidate=[this.center[0]+Math.cos(angle)*distance,this.center[1]+Math.sin(angle)*distance];
      if(this.circleValid(candidate,radius)) return candidate;
    }
    if(this.circleValid(this.center,radius)) return [...this.center];
    for(let z=-240;z<=240;z+=4) for(let x=-240;x<=240;x+=4) {
      const candidate=[x,z];
      if(length(candidate,this.center)<=allowance+.001&&this.circleValid(candidate,radius)) return candidate;
    }
    return null;
  }
  warn(now) {
    if(this.phase>=this.config.radii.length) {this.state='FINAL_PHASE';this.until=Infinity;return;}
    this.nextRadius=Math.max(0,Math.min(this.currentRadius,this.config.radii[this.phase]));
    this.nextCenter=this.pickCenter(this.nextRadius);
    while(!this.nextCenter&&this.nextRadius>0) {
      this.nextRadius=Math.max(0,this.nextRadius-4);this.nextCenter=this.pickCenter(this.nextRadius);
    }
    if(!this.nextCenter) this.nextCenter=[...this.center];
    this.phase++;this.state='WARNING';
    this.stateStart=now;this.until=now+this.duration('warnings',this.phase-1);this.revision++;
  }
  step(delta,now,players={},flightStates={}) {
    if(!this.enabled||!this.started||this.state==='FINISHED'||!Number.isFinite(delta)||delta<0||!Number.isFinite(now)) return [];
    this.lastNow=now;
    for(let i=0;i<32&&now>=this.until;i++) {
      const boundary=this.until;
      if(['WAITING','PAUSED'].includes(this.state)) this.warn(boundary);
      else if(this.state==='WARNING') {
        this.fromCenter=[...this.center];this.fromRadius=this.currentRadius;this.state='SHRINKING';
        this.stateStart=boundary;this.until=boundary+this.duration('shrinks',this.phase-1);this.revision++;
      } else if(this.state==='SHRINKING') {
        this.center=[...this.nextCenter];this.currentRadius=this.nextRadius;
        this.state=this.phase>=this.config.radii.length?'FINAL_PHASE':'PAUSED';
        this.stateStart=boundary;this.until=this.state==='FINAL_PHASE'?Infinity:boundary+this.duration('pauses',this.phase-1);this.revision++;
      } else break;
    }
    if(this.state==='SHRINKING') {
      const t=Math.max(0,Math.min(1,(now-this.stateStart)/Math.max(.01,this.until-this.stateStart)));
      this.center=mix(this.fromCenter,this.nextCenter,t);this.currentRadius=this.fromRadius+(this.nextRadius-this.fromRadius)*t;
    }
    if(this.state==='WAITING') return [];
    this.damageTick+=Math.min(delta,.5);
    if(this.damageTick<1) return [];
    const ticks=Math.floor(this.damageTick);this.damageTick-=ticks;
    const entries=players instanceof Map?[...players.entries()]:Object.entries(players),events=[];
    for(const [id,actor] of entries) {
      if(!actor?.alive) continue;
      const at=position(actor.position);
      const flight=(flightStates instanceof Map?flightStates.get(id):flightStates[id])??actor;
      const flightState=typeof flight==='string'?flight:(flight?.flight_state??'ground');
      if(at.length!==3||!at.every(Number.isFinite)||!this.isOutside(at,0,flightState)) continue;
      events.push({kind:'storm_damage',target:Number(id),damage:this.damagePerSecond()*ticks,reason:'storm',position:[...at],phase:this.phase});
    }
    return events;
  }
  damagePerSecond() {const values=this.config.damage;return Math.max(1,values[Math.max(0,Math.min(this.phase-1,values.length-1))]||1);}
  isOutside(value,margin=0,flightState='ground') {
    return isStormExposed(value,this.snapshot(),'battle_royale',flightState,margin);
  }
  guidance(value,now,speed=3) {
    if(!this.enabled||['WAITING','FINISHED'].includes(this.state)) return {};
    const at=position(value),point=[at[0],at[2]],distance=length(point,this.nextCenter),outside=this.isOutside(at);
    const deadline=this.until+(this.state==='WARNING'?this.duration('shrinks',this.phase-1):0),travel=Math.max(0,distance-this.nextRadius+12)/Math.max(1,speed);
    const urgent=outside||(['WARNING','SHRINKING'].includes(this.state)&&distance>this.nextRadius-8&&now>=deadline-travel-12);
    if(!urgent) return {};
    let target=[...this.nextCenter];
    if(distance>1&&this.nextRadius>12) target=mix(this.nextCenter,point,Math.max(0,this.nextRadius-12)/distance);
    if(!this.valid(target)) for(const t of [.25,.5,.75,1]) {const candidate=mix(target,this.nextCenter,t);if(this.valid(candidate)){target=candidate;break;}}
    return {urgent:true,outside,target:[target[0],this.heightAt?this.heightAt(...target)+.05:.05,target[1]]};
  }
  snapshot(now=this.lastNow) {
    const formed=this.enabled&&this.started&&this.phase>0&&['WARNING','SHRINKING','PAUSED','FINAL_PHASE'].includes(this.state);
    return {enabled:this.enabled,active:this.enabled&&this.started&&this.state!=='FINISHED',zone_formed:formed,exposure_enabled:formed,zone_visible:formed,reveal_progress:this.phase===1&&this.state==='WARNING'?Math.max(0,Math.min(1,(now-this.stateStart)/.8)):(['WAITING','FINISHED'].includes(this.state)?0:1),state:this.state,phase:this.phase,
      center:[...this.center],current_radius:this.currentRadius,radius:this.currentRadius,next_center:[...this.nextCenter],next_radius:this.nextRadius,
      remaining:Number.isFinite(this.until)?Math.max(0,this.until-now):0,deadline:Number.isFinite(this.until)?this.until:0,
      damage_per_second:formed?this.damagePerSecond():0,server_time:now,revision:this.revision};
  }
}
