// Authoritative transport, flight and bot domain. Bots use the same inventory and combat as humans.
import {knifeInterval,isBackstab} from './knife021.mjs';
import {Storm012,createBotNickname} from './storm012.mjs';
import {BOT_DIFFICULTIES,botWeaponRange} from './combat_balance012.mjs';
import {makeResult} from './rewards012.mjs';
import {oceanFatal} from './world012.mjs';
import {coastContains} from './coastline012.mjs';
import {AMMO} from './stage011.mjs';
import {BotNavigation012} from './bot_navigation012.mjs';
import {combatMoveDirection,accuracyScale} from './bot_tactics019.mjs';
import {impulsePush} from './impulse019.mjs';
const add=(a,b)=>a.map((v,i)=>v+b[i]),sub=(a,b)=>a.map((v,i)=>v-b[i]),dist=(a,b)=>Math.hypot(...sub(a,b)),norm=a=>{const n=Math.hypot(...a)||1;return a.map(v=>v/n);};
const moveToward=(from,to,amount)=>from+Math.max(-amount,Math.min(amount,to-from));
export function flightVelocity012(previous,steer,glide,dt,config) {
 const speed=glide?config.glide_horizontal:config.fall_horizontal,accel=(config.horizontal_accel??18)*dt;
 return [moveToward(previous[0],steer[0]*speed,accel),glide?moveToward(previous[1],-config.glide_speed,(config.glide_brake??30)*dt):Math.max(-config.fall_speed,previous[1]-config.fall_gravity*dt),moveToward(previous[2],steer[1]*speed,accel)];
}
const SKINS=['mr_shadow','tuneco','martin','kuro','maino'];
const DIFFICULTY=BOT_DIFFICULTIES;
export class BattleRules012{
 constructor(service,room,options={}){this.service=service;this.room=room;this.world=service.world;this.stage=room.stage;this.phase='idle';this.navigation=service.world.botNavigation012??=new BotNavigation012(service.world);this.navigation.build();this.storm=new Storm012(room.seed,{heightAt:(x,z)=>this.world.height(x,z),safeAt:(x,z)=>this.world.safe?this.world.safe(x,z):true});this.actors=new Map();this.spectatorTargets=new Map();this.results=new Map();this.events=[];this.difficulty=Object.hasOwn(DIFFICULTY,options.difficulty)?options.difficulty:'normal';this.botCount=Math.min(25,Math.max(0,Math.floor(Number(options.bot_count)||0)));this.config={intro_seconds:3,jump_countdown:5,ship_speed:14,ship_altitude:110,ship_departure_distance:2600,fall_gravity:10,fall_speed:18,glide_speed:3,fall_horizontal:10,glide_horizontal:16,auto_glide_height:30,retract_height:40,horizontal_accel:14,glide_brake:18};}
 random(){return this.stage.random();}
 canStart(){const humans=[...this.room.members.values()].filter(a=>!a.bot);return humans.length>0&&(new Set(humans.map(a=>a.profile.squad_id)).size+this.botCount)>=2;}
 start(now){this.botCount=Math.min(this.botCount,32-[...this.room.members.values()].filter(a=>!a.bot).length);if(this.phase!=='idle'||!this.canStart())return false;this.started=now;this.phase='intro';this.room.matchId=`br_${this.room.seed}_${Math.round(now*1000)}_${Math.floor(this.random()*1e9)}`;this.room.startedAt=now;
 const angle=this.random()*Math.PI*2,side=(this.random()-.5)*144,d=[Math.cos(angle),0,Math.sin(angle)],perp=[-d[2],0,d[0]];
 const start=add(d.map(v=>-355*v),perp.map(v=>v*side)),end=add(d.map(v=>355*v),perp.map(v=>v*side));let altitude=this.config.ship_altitude;
 for(let i=0;i<=20;i++){const t=i/20,x=start[0]+(end[0]-start[0])*t,z=start[2]+(end[2]-start[2])*t;altitude=Math.max(altitude,this.world.height(x,z)+65);}start[1]=end[1]=altitude;
 let drop_progress=.65;for(let sample=185;sample>100;sample--){const progress=sample/200,x=start[0]+(end[0]-start[0])*progress,z=start[2]+(end[2]-start[2])*progress;const ax=start[0]+(end[0]-start[0])*(progress+.005),az=start[2]+(end[2]-start[2])*(progress+.005);if(coastContains(x,z,18)&&coastContains(ax,az,18)&&(!this.world.safe||this.world.safe(x,z))){drop_progress=progress;break;}}
 this.route={start,end,altitude,speed:this.config.ship_speed,position:[...start],progress:0,distance:0,started_at:now+this.config.intro_seconds,drop_progress,drop_position:start.map((v,i)=>v+(end[i]-v)*drop_progress),departure_distance:this.config.ship_departure_distance,ship_visible:true,jump_enabled:false,countdown:this.config.intro_seconds+this.config.jump_countdown};
 const usedNames=new Set([...this.room.members.values()].map(a=>a.profile.nick.toLowerCase()));
 for(let i=0;i<this.botCount;i++){const id=this.service.nextBotId++,a=this.service.newActor(id,100+i,now);a.bot=true;this.service.peers.set(id,{id,send(){},joined:true,is_bot:true,room:this.room.code,lastSeen:now});this.room.members.set(id,a);this.service.social.profile(a,{nick:createBotNickname(()=>this.random(),usedNames),skin:SKINS[i%5]});this.stage.ensurePlayer(id,a);}
 for(const a of this.room.members.values()){a.position=[...start];a.health=100;a.shield=0;a.alive=true;a.downed=false;a.weapon_id='';a.magazines=Object.fromEntries(Object.keys(this.service.weapons).map(id=>[id,0]));a.reloadUntil=0;a.lastShotAt=-100;a.lastShotPosition=null;a.protectedUntil=0;a.generation++;a.lastMove=now;a.respawnsUsed=0;const inv=this.stage.inventories.get(a.id);inv.slots=Array.from({length:6},()=>({}));inv.reserves={light:0,medium:0,shells:0,heavy:0,belt:0};inv.selected=0;this.actors.set(a.id,{id:a.id,flight_state:'ship',velocity:[0,0,0],steer:[0,0],bot:!!a.bot,skin:a.profile.skin,glider_color:a.profile.glider_color,nick:a.profile.nick,kills:0,placement:0,jump_fraction:.12+this.random()*.72,landing:this.landing(a.id),nextThink:now+this.random()*.25,nextShot:now,nextGrenade:now+8,sequence:0,lastSeenAt:-100,lastSeen:null,rejected:new Map(),avoid:a.id%2?1:-1,stuck:0});}
 this.storm.start(now);this.initialFactions=new Set([...this.room.members.values()].map(a=>a.profile.squad_id)).size;this.events.push({kind:'battle_started',match_id:this.room.matchId,total:this.actors.size});this.stage.revision++;return true;}
 landing(id){const candidates=[...this.stage.chests.values()];if(candidates.length){const p=candidates[(Math.floor(this.random()*candidates.length)+id)%candidates.length].position;return [p[0],this.world.height(p[0],p[2])+.05,p[2]];}for(let i=0;i<50;i++){const x=(this.random()-.5)*460,z=(this.random()-.5)*460,p=[x,this.world.height(x,z)+.05,z];if(!oceanFatal(p))return p;}return [0,this.world.height(0,0),0];}
 jump(id,now,automatic=false){const a=this.actors.get(id),state=this.room.members.get(id);if(!a||!state?.alive||a.flight_state!=='ship'||(!automatic&&!this.route.jump_enabled))return false;a.flight_state='fall';a.velocity=[0,-1,0];const elapsed=Math.max(0,now-this.route.started_at),length=dist(this.route.start,this.route.end),distance=elapsed*this.config.ship_speed;state.position=this.route.start.map((v,i)=>v+(this.route.end[i]-v)*distance/length);state.motion=3;this.events.push({kind:'jumped',player:id,position:[...state.position],at:now,automatic});return true;}
 action(id,request,now){const a=this.actors.get(id),state=this.room.members.get(id);if(!a||!state?.alive||this.phase==='finished'||!request||typeof request!=='object')return {ok:false,error:'Participante indisponível.',events:[]};
 if(request.type==='jump'){if(!this.jump(id,now))return {ok:false,error:'Salto ainda indisponível.',events:[]};}
 else if(request.type==='steer'){const d=request.direction;if(!Array.isArray(d)||d.length!==2||!d.every(Number.isFinite)||Math.hypot(...d)>1.05)return {ok:false,error:'Direção inválida.',events:[]};a.steer=d.map(v=>Math.max(-1,Math.min(1,v)));}
 else if(request.type==='land'){
  const p=request.position;if(a.flight_state==='ground')return {ok:true,events:[]};if(!['fall','glide'].includes(a.flight_state)||!Array.isArray(p)||p.length!==3||!p.every(Number.isFinite)||dist(p,state.position)>8||p[1]>state.position[1]+1||oceanFatal(p)||Math.hypot(p[0]-state.position[0],p[2]-state.position[2])>4)return {ok:false,error:'Pouso inválido.',events:[]};
  const support=this.support(p[0],p[2],p[1]);
  if(Math.abs(p[1]-support)>.25||!this.feetClear(state.position,p))return {ok:false,error:'Pouso sem superfície válida.',events:[]};
  state.position=[p[0],support+.05,p[2]];state.motion=0;state.lastMove=now;a.flight_state='ground';a.ground_fall=false;a.velocity=[0,0,0];this.events.push({kind:'landed',player:id,position:[...state.position]});
 }
 else if(request.type==='glider'){if(!['fall','glide'].includes(a.flight_state))return {ok:false,error:'Planador somente durante a queda.',events:[]};const enabled=request.enabled!==false;if(!enabled&&state.position[1]-this.world.height(state.position[0],state.position[2])<this.config.retract_height)return {ok:false,error:'Altura insuficiente para recolher.',events:[]};a.flight_state=enabled?'glide':'fall';this.events.push({kind:'glider_changed',player:id,enabled});}
 else return {ok:false,error:'Ação desconhecida.',events:[]};return {ok:true,events:[]};}
 airborne(id){return ['ship','fall','glide'].includes(this.actors.get(id)?.flight_state);}
 canCombat(id){return this.phase!=='intro'&&this.phase!=='finished'&&this.actors.get(id)?.flight_state==='ground'&&this.room.members.get(id)?.alive;}
 validateMotion(id,p){const a=this.actors.get(id),state=this.room.members.get(id);return !!a&&!!state&&a.flight_state!=='eliminated'&&(!this.airborne(id)||dist(p,state.position)<=3);}
 clear(a,b,padding=.08){const v=sub(b,a),d=Math.hypot(...v);return d<.001||this.world.block(a,v.map(n=>n/d),d).distance>=d-padding;}
 step(delta,now){if(['idle','finished'].includes(this.phase))return this.takeEvents();const dt=Math.max(0,Math.min(.25,delta)),elapsed=now-this.started,c=this.config;
 if(elapsed>=c.intro_seconds){if(this.phase==='intro')this.phase='transport';const length=dist(this.route.start,this.route.end),distance=Math.max(0,(elapsed-c.intro_seconds)*c.ship_speed);this.route.started_at=this.started+c.intro_seconds;this.route.distance=distance;this.route.progress=Math.min(1,distance/length);this.route.position=this.route.start.map((v,i)=>v+(this.route.end[i]-v)*distance/length);this.route.ship_visible=distance<length+this.route.departure_distance;}
 this.route.countdown=Math.max(0,c.intro_seconds+c.jump_countdown-elapsed);this.route.jump_enabled=this.route.countdown<=.001;
 for(const[id,a]of this.actors){const s=this.room.members.get(id);if(!s?.alive){if(a.flight_state!=='eliminated')this.recordElimination(id,now,'combat');continue;}
 if(a.flight_state==='ship'){s.position=[...this.route.position];s.lastMove=now;if(this.route.progress>=this.route.drop_progress)this.jump(id,now,true);else if(this.route.jump_enabled&&a.bot&&this.route.progress>=a.jump_fraction)this.jump(id,now);}
 if(a.ground_fall)this.shortFall(a,s,dt,now);
 else if(['fall','glide'].includes(a.flight_state))this.flight(a,s,dt,now);
 else if(a.bot&&a.flight_state==='ground')this.bot(a,s,dt,now);
 if(a.flight_state!=='ship'&&oceanFatal(s.position))this.service.fatal(s,now,'ocean');}
 if(this.route.progress>=this.route.drop_progress&&!['intro','finished'].includes(this.phase))this.phase='active';
 const damages=this.storm.step(dt,now,this.room.members,this.actors).sort((a,b)=>(this.room.members.get(a.target)?.health||0)-(this.room.members.get(b.target)?.health||0)||Math.hypot(b.position[0]-this.storm.center[0],b.position[2]-this.storm.center[1])-Math.hypot(a.position[0]-this.storm.center[0],a.position[2]-this.storm.center[1]));for(const event of damages){if(this.phase==='finished')break;const hit=this.service.damageHealth(this.room.members.get(event.target),event.damage,now,'storm');if(hit.damage)this.events.push({...event,...hit,kind:'storm_damage'});this.checkVictory(now);}this.checkVictory(now);return this.takeEvents();}
 flight(a,s,dt,now){const c=this.config,at=s.position,floor=this.world.height(at[0],at[2]);if(a.flight_state==='fall'&&at[1]-floor<=c.auto_glide_height){a.flight_state='glide';this.events.push({kind:'glider_changed',player:a.id,enabled:true,automatic:true});}
 if(a.bot){const offset=[a.landing[0]-at[0],0,a.landing[2]-at[2]],d=norm(offset),strength=Math.min(1,Math.hypot(...offset)/5);a.steer=[d[0]*strength,d[2]*strength];if(at[1]-floor<65)a.flight_state='glide';}
 const glide=a.flight_state==='glide',speed=glide?c.glide_horizontal:c.fall_horizontal,previousVelocity=[...a.velocity];a.velocity=flightVelocity012(a.velocity,a.steer,glide,dt,c);let next=add(at,a.velocity.map((v,i)=>(v+previousVelocity[i])*.5*dt));const toFloor=this.world.height(next[0],next[2])+.05;
 const sweep=sub(next,at),distance=Math.hypot(...sweep);if(distance>.001){const hit=this.world.block(add(at,[0,.08,0]),norm(sweep),distance);if(hit.hit&&hit.normal?.[1]>.45&&hit.distance<distance){next=add(at,norm(sweep).map(v=>v*Math.max(0,hit.distance-.03)));next[1]+=.08;a.flight_state='ground';}}
 if(next[1]<=toFloor&&Math.max(Math.abs(next[0]),Math.abs(next[2]))<288){next[1]=toFloor;a.flight_state='ground';}
 if(a.flight_state==='ground'){a.velocity=[0,0,0];s.motion=0;this.events.push({kind:'landed',player:a.id,position:[...next]});}else s.motion=glide?0:3;
 s.position=next;s.lastMove=now;}
 // 0.1.9: Granada de Impulso lança o bot numa queda curta balística.
 applyImpulse(id,center,radius,impulse){const a=this.actors.get(id),s=this.room.members.get(id);if(!a||!s?.alive||s.downed||a.flight_state!=='ground')return false;const push=impulsePush(center,add(s.position,[0,.9,0]),radius,impulse);if(!push[1])return false;a.flight_state='fall';a.ground_fall=true;a.velocity=push;a.landing=[...s.position];return true;}
 shortFall(a,s,dt,now){
  const before=[...s.position],previous=[...a.velocity];a.velocity[1]=Math.max(-this.config.fall_speed,a.velocity[1]-this.config.fall_gravity*dt);
  const next=before.map((v,i)=>v+(a.velocity[i]+previous[i])*.5*dt),support=this.world.height(next[0],next[2]),delta=sub(next,before),range=Math.hypot(...delta),hit=range>.001?this.world.block(add(before,[0,.08,0]),norm(delta),range):null;
  if(hit?.hit&&hit.normal[1]>.45&&hit.distance<range){const at=add(add(before,[0,.08,0]),norm(delta).map(v=>v*hit.distance));next[1]=at[1]+.05;a.flight_state='ground';}
  if(next[1]<=support+.05){next[1]=support+.05;a.flight_state='ground';}
  if(!this.feetClear(before,[next[0],before[1],next[2]])){next[0]=before[0];next[2]=before[2];a.velocity[0]=a.velocity[2]=0;}
  s.position=next;s.lastMove=now;s.motion=3;
  if(a.flight_state==='ground'){a.ground_fall=false;a.velocity=[0,0,0];a.roofGoal=null;s.motion=0;this.events.push({kind:'landed',player:a.id,position:[...next]});}
 }
 recordElimination(id,now,reason='combat'){const a=this.actors.get(id);if(!a||a.flight_state==='eliminated')return;a.flight_state='eliminated';a.velocity=[0,0,0];a.placement=this.aliveCount()+1;a.reason=reason;a.eliminatedAt=now;const state=this.room.members.get(id);if(state){a.glider_color=state.profile.glider_color;a.nick=state.profile.nick;a.kills=state.profile.kills;a.lastPosition=[...state.position];a.weapon_id=state.weapon_id;}if(state)this.results.set(id,{...makeResult(this.room,state,now,false,a.placement),global_finished:false,eliminated:true,killer_id:state.knocked_by||0,killer_nick:this.room.members.get(state.knocked_by)?.profile.nick||'',elimination_position:[...state.position],elimination_id:`${this.room.matchId}:${id}`,eliminated_at:now});this.events.push({kind:'battle_eliminated',player:id,placement:a.placement,reason,match_id:this.room.matchId});}
 aliveCount(){return [...this.actors.keys()].filter(id=>this.room.members.get(id)?.alive).length;}
 checkVictory(now){if(this.phase==='finished'||this.initialFactions<2)return;const live=[...this.actors.keys()].map(id=>this.room.members.get(id)).filter(a=>a?.alive),factions=new Set(live.map(a=>a.profile.squad_id));if(factions.size>1)return;this.phase='finished';this.storm.stop(now);this.finishedAt=now;this.winners=live.map(a=>a.id);for(const a of live){this.actors.get(a.id).placement=1;this.results.set(a.id,makeResult(this.room,a,now,true,1));}this.events.push({kind:'match_finished',result:{match_id:this.room.matchId,mode:'battle_royale',finished:true,global_finished:true,winner_ids:this.winners,total:this.actors.size,duration:now-this.started}});}
 resultFor(id){const r=this.results.get(id);return r?structuredClone({...r,global_finished:this.phase==='finished',winner_ids:this.winners||[],total:this.actors.size}):{};}
 takeEvents(){const events=this.events;this.events=[];return events;}
 spectatorInventory(viewer,now){
  if(!viewer||!this.actors.has(viewer)||this.phase==='finished'||this.room.members.get(viewer)?.alive){this.spectatorTargets.delete(viewer);return {};}
  let target=this.spectatorTargets.get(viewer)??viewer;const seen=new Set();
  while(target&&!seen.has(target)){seen.add(target);if(target!==viewer&&this.actors.has(target)&&this.room.members.get(target)?.alive)break;target=this.results.get(target)?.killer_id||this.room.members.get(target)?.knocked_by||0;}
  if(!target||!this.room.members.get(target)?.alive)target=[...this.actors.keys()].sort((a,b)=>a-b).find(id=>id!==viewer&&this.room.members.get(id)?.alive)||0;
  const inventory=this.stage.inventories.get(target),state=this.room.members.get(target);if(!target||!inventory||!state)return {};
  this.spectatorTargets.set(viewer,target);const slots=structuredClone(inventory.slots),selected=Math.max(0,Math.min(slots.length-1,inventory.selected)),current=slots[selected];
  const ammo=current?.id===state.weapon_id?Number(state.magazines?.[state.weapon_id]??current.magazine??0):Number(current?.magazine??0);if(current?.id&&current.id===state.weapon_id)current.magazine=ammo;
  const reload_remaining=Math.max(0,(state.reloadUntil||0)-now),action=structuredClone(this.stage.actions.get(target)||{});
  if(Object.keys(action).length){action.remaining=Math.max(0,(action.started??now)+(action.duration??0)-now);delete action.position;delete action.damage_revision;}
  return {actor_id:target,inventory:{slots,selected,reserves:{...inventory.reserves}},ammo,reloading:reload_remaining>0,reload_remaining,action};
 }
 snapshot(now=0,viewer=0){const observed=this.spectatorInventory(viewer,now);return {spectator_target:observed.actor_id||0,spectator_inventory:observed,storm:this.storm.snapshot(now),match_id:this.room.matchId||'',phase:this.phase,alive:this.aliveCount(),total:this.actors.size,difficulty:this.difficulty,route:structuredClone(this.route||{}),config:{...this.config},flight_config:{fall_max:this.config.fall_speed,glide_descend:this.config.glide_speed,fall_horizontal:this.config.fall_horizontal,glide_horizontal:this.config.glide_horizontal,auto_glide_height:this.config.auto_glide_height,min_retract_height:this.config.retract_height,gravity:this.config.fall_gravity,horizontal_accel:this.config.horizontal_accel,glide_brake:this.config.glide_brake},server_time:now,participants:[...this.actors.values()].map(a=>{const s=this.room.members.get(a.id),elimination=this.results.get(a.id);return {killer_id:elimination?.killer_id||0,killer_nick:elimination?.killer_nick||'',elimination_id:elimination?.elimination_id||'',elimination_position:[...(elimination?.elimination_position||s?.position||[0,0,0])],eliminated_at:elimination?.eliminated_at||0,id:a.id,position:[...(s?.position||a.lastPosition||[0,0,0])],velocity:[...a.velocity],flight_state:a.flight_state,ground_fall:!!a.ground_fall,motion:s?.motion||0,skin:s?.profile.skin||a.skin,glider_color:s?.profile.glider_color||a.glider_color||'violet',weapon_id:s?.weapon_id||a.weapon_id||'',health:s?.health||0,shield:s?.shield||0,alive:!!s?.alive,yaw:s?.yaw||0,pitch:s?.pitch||0,bot:a.bot,nick:s?.profile.nick||a.nick||'',kills:s?.profile.kills??a.kills??0,placement:a.placement};}),result:this.phase==='finished'?{finished:true,global_finished:true,winner_ids:this.winners||[]}: {},now};}
 botState(a,state,now){if(a.ai_state!==state){a.ai_state=state;a.state_since=now;}}
 botInventory(a,s){this.service.syncStageMagazines(s);return this.stage.inventories.get(a.id);}
 botWeaponScore(stack,inventory,distance=24){
  const weapon=this.service.weapons[stack.id];if(!weapon||stack.id==='melee')return -100;
  const rarity={common:0,uncommon:1,rare:2,epic:3,legendary:4}[stack.rarity??this.stage.item(stack.id)?.rarity]??0;
  const loaded=(stack.magazine||0)>0,reserve=inventory.reserves[AMMO[stack.id]]||0,range=botWeaponRange(stack.id,this.difficulty);
  const fit=distance<=range?18:Math.max(-30,18-(distance-range)*1.5),close=stack.id==='sniper'&&distance<14?-24:0;
  return rarity*12+Math.min(24,weapon.damage*(weapon.pellets||1)/Math.max(.12,weapon.interval)*.12)+fit+close+(loaded?24:reserve>0?8:-45);
 }
 botHasGun(inventory){return inventory.slots.some(stack=>this.service.weapons[stack.id]&&stack.id!=='melee'&&((stack.magazine||0)>0||(inventory.reserves[AMMO[stack.id]]||0)>0));}
 botSelectWeapon(a,s,inventory,now,distance=24){
  const choices=inventory.slots.map((stack,index)=>({stack,index,score:this.botWeaponScore(stack,inventory,distance)})).filter(x=>this.service.weapons[x.stack.id]&&x.stack.id!=='melee'&&((x.stack.magazine||0)>0||(inventory.reserves[AMMO[x.stack.id]]||0)>0));
  for(const choice of choices){if(a.personality==='long_range')choice.score+=choice.stack.id==='sniper'?8:0;if(a.personality==='aggressive'&&['smg','shotgun'].includes(choice.stack.id))choice.score+=8;}choices.sort((x,y)=>y.score-x.score);const best=choices[0];if(best&&(inventory.selected!==best.index||s.weapon_id!==best.stack.id)&&s.reloadUntil<=now)this.service.stageAction(s,{type:'select',slot:best.index},now);
 }
 botLootPlan(drop,inventory,s){
  const item=this.stage.item(drop.item);if(!item)return null;const owned=inventory.slots.filter(stack=>this.service.weapons[stack.id]&&stack.id!=='melee'),hasGun=this.botHasGun(inventory),count=id=>inventory.slots.filter(stack=>stack.id===id).reduce((n,stack)=>n+(stack.count||0),0);
  let utility=0,swap=-1;
  if(item.kind==='ammo'){
   const guns=owned.filter(stack=>AMMO[stack.id]===item.caliber);if(!guns.length)return null;
   const capacity=Math.max(...guns.map(stack=>this.service.weapons[stack.id].capacity)),reserve=inventory.reserves[item.caliber]||0,desired=capacity*(item.caliber==='heavy'?3:3.5);
   if(reserve>=Math.min(item.stack,desired))return null;utility=reserve<capacity?115:58;
  }else if(item.kind==='weapon'){
   if(drop.item==='melee')return null;const incoming={id:drop.item,rarity:drop.rarity??item.rarity,magazine:drop.magazine||0},score=this.botWeaponScore(incoming,inventory),same=owned.find(stack=>stack.id===drop.item);
   if(same&&score<=this.botWeaponScore(same,inventory)+12)return null;
   if(!incoming.magazine&&!(inventory.reserves[AMMO[drop.item]]>0))return null;
   const weakest=owned.map(stack=>({stack,index:inventory.slots.indexOf(stack),score:this.botWeaponScore(stack,inventory)})).sort((x,y)=>x.score-y.score)[0];
   if(owned.length>=2){if(!weakest||score<=weakest.score+12)return null;swap=weakest.index;}
   utility=hasGun?55+Math.max(0,score-(weakest?.score??0)):170;
  }else{
   const limits={mini_shield:6,big_shield:3,medkit:3,grenade:4};if(count(drop.item)>=(limits[drop.item]??item.stack))return null;
   utility=drop.item==='medkit'?(s.health<65?125:40):drop.item==='mini_shield'?(s.shield<50?110:45):drop.item==='big_shield'?(s.shield<75?90:40):drop.item==='grenade'?48:0;
   if(!utility)return null;
  }
  const room=item.kind==='ammo'||inventory.slots.some(stack=>!stack.id||stack.id===drop.item&&item.stack>1&&(stack.count||0)<item.stack);
  if(!room){
   const values=inventory.slots.map((stack,index)=>({index,stack,value:stack.id==='melee'?Infinity:this.service.weapons[stack.id]?this.botWeaponScore(stack,inventory)+55:stack.id==='medkit'?(s.health<65?125:40):stack.id==='mini_shield'?(s.shield<50?110:45):stack.id==='big_shield'?(s.shield<75?90:40):stack.id==='grenade'?38:0}));
   const weakest=values.filter(x=>x.stack.id!=='melee').sort((x,y)=>x.value-y.value)[0];
   if(swap<0){if(!weakest||utility<=weakest.value+12)return null;swap=weakest.index;}
  }
  return {utility,slot:swap};
 }
 botResources(a,s,inventory,now){
  const armed=this.botHasGun(inventory),previous=a.resource,keyFor=resource=>(resource.type==='pickup'?'drop':'chest')+resource.id;
  let selected=null,best=0;
  for(const drop of this.stage.drops.values()){
   if(a.rejected.get('drop'+drop.id)>now)continue;const distance=dist(s.position,drop.position);if(distance>(armed?(a.personality==='explorer'?60:40):75))continue;
   if(now-drop.born<.35)continue;const plan=this.botLootPlan(drop,inventory,s);if(!plan)continue;const score=plan.utility/(distance+8)*(previous?.type==='pickup'&&previous.id===drop.id?1.4:1);
   if(score>best){best=score;selected={type:'pickup',id:drop.id,position:[...drop.position],slot:plan.slot,utility:plan.utility};}
  }
  for(const chest of this.stage.chests.values()){
   if(chest.opened||a.rejected.get('chest'+chest.id)>now)continue;const distance=dist(s.position,chest.position);if(armed&&distance>(a.personality==='explorer'?70:a.personality==='aggressive'?35:55))continue;
   const score=(armed?(a.personality==='explorer'?48:32):100)/(distance+8)*(previous?.type==='open_chest'&&previous.id===chest.id?1.5:1);
   if(score>best){best=score;selected={type:'open_chest',id:chest.id,position:[...chest.position],slot:-1,utility:armed?32:100};}
  }
  if(previous&&!a.rejected.has(keyFor(previous))){
   const valid=previous.type==='pickup'?this.stage.drops.has(previous.id)&&this.botLootPlan(this.stage.drops.get(previous.id),inventory,s):this.stage.chests.has(previous.id)&&!this.stage.chests.get(previous.id).opened;
   previous.since??=now;if(valid&&now-previous.since<6&&(previous.type==='pickup'||selected?.type!=='pickup'))selected=previous;
  }
  if(selected&&previous&&keyFor(selected)===keyFor(previous)){selected.since=previous.since??now;}else if(selected)selected.since=now;
  a.resource=selected;for(const[key,until]of a.rejected)if(until<=now)a.rejected.delete(key);
 }
 botPerceive(a,s,now,tuning){
  let enemy=null,best=Infinity;const ears=a.heardSignals??=new Map();
  for(const other of this.room.members.values()){
   if(other.id===s.id||!other.alive||this.service.social.same(s,other)||this.actors.get(other.id)?.flight_state!=='ground')continue;
   const distance=dist(s.position,other.position),facing=(-Math.sin(s.yaw)*(other.position[0]-s.position[0])-Math.cos(s.yaw)*(other.position[2]-s.position[2]))/(distance||1);
   const freshShot=Number.isFinite(other.lastShotAt)&&now-other.lastShotAt>=0&&now-other.lastShotAt<1.5,shotRange=other.lastShotWeapon==='melee'?12:70,footstep=other.motion===2&&now-other.lastMove<.7;
   const signal=freshShot?`shot:${other.lastShotAt}`:footstep?`step:${Math.floor(now/2)}`:'';
   const inView=distance<tuning.range&&(distance<6||facing>=Math.cos(tuning.fov*Math.PI/360));
   const audible=signal&&signal!==ears.get(other.id)&&distance<(freshShot?shotRange:12);
   if(!inView&&!audible)continue;
   const clear=this.clear(add(s.position,[0,1.1,0]),add(other.position,[0,1.1,0]));
   if(inView&&clear){const score=distance-(a.target===other.id?8:0);if(score<best){best=score;enemy=other;}}
   if(signal&&signal!==ears.get(other.id)&&distance<(freshShot?shotRange:12)*(clear?1:.55)){
    ears.set(other.id,signal);const source=freshShot?(other.lastShotPosition||other.position):other.position,phase=(other.id*2.399963+Math.floor(now/2))%(Math.PI*2),uncertainty=freshShot?3:1.5;
    a.heard_position=[source[0]+Math.cos(phase)*uncertainty,this.world.height(source[0],source[2])+.05,source[2]+Math.sin(phase)*uncertainty];a.heard_at=now;
   }
  }
  a.target=enemy?.id||0;if(enemy){a.lastSeen=[...enemy.position];a.lastSeenAt=now;if(a.targetBefore!==a.target){a.nextShot=now+tuning.reaction;a.targetBefore=a.target;}}
 }
 botCover(a,s,threat,now){
  if(a.cover_goal&&now<(a.cover_until??0)&&dist(s.position,a.cover_goal)>.6)return a.cover_goal;
  if(a.cover_goal&&now<(a.cover_until??0))return a.cover_goal;
  let cover=null,score=-Infinity;
  for(const radius of [4,7])for(let i=0;i<12;i++){
   const angle=i*Math.PI/6,p=add(s.position,[Math.cos(angle)*radius,0,Math.sin(angle)*radius]);p[1]=this.world.height(p[0],p[2])+.05;
   if(oceanFatal(p)||!this.navigation.clear(s.position,p))continue;
   const blocked=!this.clear(add(p,[0,1,0]),add(threat,[0,1,0])),value=(blocked?100:0)+dist(p,threat)-radius*.4;
   if(value>score){score=value;cover=p;}
  }
  a.cover_goal=cover;a.cover_until=now+4;return cover;
 }
 botHeal(a,s,inventory,now,threatened){
  if(threatened)return false;const priorities=s.health<65?['medkit','mini_shield','big_shield']:['mini_shield','big_shield','medkit'];
  for(const id of priorities){const index=inventory.slots.findIndex(stack=>stack.id===id);if(index<0||!this.stage.canUse(id,s)||id==='medkit'&&s.health>=75)continue;this.botState(a,'heal',now);this.service.stageAction(s,{type:'use',slot:index},now);return this.stage.actions.has(a.id);}
  return false;
 }
 // 0.2.1: zumbi corrompido vivo, visível e a até 24 m do bot (o mais perto).
 botZombie(s){let best=null,bestDistance=24;for(const enemy of this.room.zombies?.enemies?.values?.()||[]){if(!enemy.alive||!enemy.corrupted||!Array.isArray(enemy.position))continue;if(Math.abs(enemy.position[1]-s.position[1])>5)continue;const d=dist(s.position,enemy.position);if(d>=bestDistance||!this.clear(add(s.position,[0,1.1,0]),add(enemy.position,[0,1,0])))continue;best=enemy;bestDistance=d;}return best?{enemy:best,distance:bestDistance}:null;}
 botFightZombie(a,s,weapon,tuning,dt,now){
  const found=this.botZombie(s);if(!found)return false;const {enemy,distance}=found;this.botState(a,'zombie',now);
  const delta=sub(add(enemy.position,[0,1,0]),add(s.position,[0,1.35,0])),desired=Math.atan2(-delta[0],-delta[2]),turn=((desired-s.yaw+Math.PI*3)%(Math.PI*2))-Math.PI;
  s.yaw+=Math.max(-tuning.turn_speed*dt,Math.min(tuning.turn_speed*dt,turn));const pitch=Math.atan2(delta[1],Math.hypot(delta[0],delta[2]));s.pitch=(s.pitch||0)+Math.max(-tuning.turn_speed*dt,Math.min(tuning.turn_speed*dt,pitch-(s.pitch||0)));s.aiming=true;
  const reach=Math.min(24,botWeaponRange(s.weapon_id,this.difficulty));
  if(distance>reach){this.moveBot(a,s,enemy.position,dt,now);return true;}
  if(now>=a.nextShot&&s.reloadUntil<=now&&Math.abs(turn)<.2){const facing=[-Math.sin(s.yaw)*Math.cos(s.pitch),Math.sin(s.pitch),-Math.cos(s.yaw)*Math.cos(s.pitch)],spread=tuning.spread,direction=norm(add(facing,[(this.random()-.5)*spread,(this.random()-.5)*spread,(this.random()-.5)*spread])),fired=this.service.attack(s,direction,++a.sequence,now);if(fired)this.service.sendRoom(this.room,{type:'shot',event:fired});a.nextShot=now+weapon.interval;a.zombieShots=(a.zombieShots||0)+1;}
  if(s.magazines[s.weapon_id]<=0)this.service.reload(s,now);
  // Zumbi bate de perto: recua andando de costas.
  if(distance<6){const away=[s.position[0]-enemy.position[0],0,s.position[2]-enemy.position[2]],length=Math.hypot(away[0],away[2]);if(length>.01){const yaw=s.yaw;this.moveBot(a,s,add(s.position,[away[0]/length*3,0,away[2]/length*3]),dt*.6,now);s.yaw=yaw;return true;}}
  s.motion=0;a.velocity=[0,0,0];return true;
 }
 bot(a,s,dt,now){
  if(s.downed)return;a.personality??=['aggressive','defensive','explorer','long_range'][Math.abs(a.id+this.room.seed)%4];a.rejected??=new Map();
  const inventory=this.botInventory(a,s),tuning=DIFFICULTY[this.difficulty],guidance=this.storm.guidance(s.position,now,tuning.speed);
  if(guidance.urgent){this.botState(a,'storm',now);this.service.cancelStageUse(s,now);s.aiming=false;this.moveBot(a,s,guidance.target,dt,now);return;}
  if(s.position[1]-this.world.height(s.position[0],s.position[2])>1.2){this.botState(a,'roof_exit',now);this.moveBot(a,s,a.landing||s.position,dt,now);return;}
  if(now>=a.nextThink){a.nextThink+=(Math.floor((now-a.nextThink)/.25)+1)*.25;this.botPerceive(a,s,now,tuning);this.botResources(a,s,inventory,now);const visible=this.room.members.get(a.target);this.botSelectWeapon(a,s,inventory,now,visible?dist(s.position,visible.position):24);}
  const target=this.room.members.get(a.target),visible=target?.alive&&this.clear(add(s.position,[0,1.1,0]),add(target.position,[0,1.1,0])),weapon=this.service.weapons[s.weapon_id],hasGun=this.botHasGun(inventory);
  if(this.stage.actions.has(a.id)){this.botState(a,'heal',now);s.motion=0;a.velocity=[0,0,0];if(visible&&dist(s.position,target.position)<24){this.service.cancelStageUse(s,now);}else return;}
  const cautious=a.personality==='defensive',retreat=s.health<(cautious?55:a.personality==='aggressive'?28:40)||!hasGun||s.reloadUntil>now;
  if(retreat&&(visible||a.cover_goal&&now<(a.cover_until??0)&&a.lastSeen&&now-a.lastSeenAt<6)){
   this.botState(a,s.reloadUntil>now?'reload':'retreat',now);s.aiming=false;const threat=visible?target.position:a.lastSeen,cover=this.botCover(a,s,threat,now);
   if(cover&&dist(s.position,cover)>.65)this.moveBot(a,s,cover,dt,now);else{s.motion=0;a.velocity=[0,0,0];}
   if(s.magazines[s.weapon_id]<=0)this.service.reload(s,now);
   if(cover&&!this.clear(add(s.position,[0,1.1,0]),add(threat,[0,1.1,0])))this.botHeal(a,s,inventory,now,false);
   return;
  }
  if(visible&&weapon&&s.weapon_id!=='melee'&&hasGun){
   this.botState(a,'combat',now);const distance=dist(s.position,target.position),delta=sub(add(target.position,[0,1.05,0]),add(s.position,[0,1.35,0])),desired=Math.atan2(-delta[0],-delta[2]),turn=((desired-s.yaw+Math.PI*3)%(Math.PI*2))-Math.PI;
   s.yaw+=Math.max(-tuning.turn_speed*dt,Math.min(tuning.turn_speed*dt,turn));const pitch=Math.atan2(delta[1],Math.hypot(delta[0],delta[2]));s.pitch=(s.pitch||0)+Math.max(-tuning.turn_speed*dt,Math.min(tuning.turn_speed*dt,pitch-(s.pitch||0)));s.aiming=true;
   if(a.combatTarget!==target.id){a.combatTarget=target.id;a.combatSince=now;}
   const spread=tuning.spread*accuracyScale(now-a.combatSince-tuning.reaction,target.motion===2);
   if(now>=a.nextShot&&distance<botWeaponRange(s.weapon_id,this.difficulty)&&Math.abs(turn)<.18){const facing=[-Math.sin(s.yaw)*Math.cos(s.pitch),Math.sin(s.pitch),-Math.cos(s.yaw)*Math.cos(s.pitch)],direction=norm(add(facing,[(this.random()-.5)*spread,(this.random()-.5)*spread,(this.random()-.5)*spread])),knife=s.weapon_id==='melee',heavy=knife&&isBackstab(s.position,target.position,target.yaw),fired=this.service.attack(s,direction,++a.sequence,now,knife,heavy);if(fired)this.service.sendRoom(this.room,{type:'shot',event:fired});a.nextShot=now+(knife?knifeInterval(heavy):weapon.interval);}
   if(s.magazines[s.weapon_id]<=0)this.service.reload(s,now);
   if(now>=a.nextGrenade&&distance>10&&distance<24&&inventory.slots.some(stack=>stack.id==='grenade')&&![...this.room.members.values()].some(other=>other.alive&&this.service.social.same(s,other)&&other.id!==s.id&&dist(other.position,target.position)<9)){const lob=norm(add(norm(delta),[0,.2,0]));this.service.stageAction(s,{type:'throw_grenade',item:'grenade',direction:lob},now);a.nextGrenade=now+8;}
   // 0.1.9: esquiva em zigue-zague + distância ideal da arma (avança atirando ou recua);
   // inimigo fraco e bot saudável: pressiona para finalizar.
   if(now>=(a.nextStrafeFlip??0)){a.strafeSign=-(a.strafeSign??a.avoid??1);a.nextStrafeFlip=now+.7+this.random()*1.1;}
   const pushWeak=(target.health+(target.shield||0))<60&&(s.health+(s.shield||0))>=80;
   const move=combatMoveDirection(sub(target.position,s.position),s.weapon_id,a.personality,a.strafeSign,pushWeak);
   if(move[0]||move[2])this.moveBot(a,s,add(s.position,[move[0]*3,0,move[2]*3]),dt*.8,now);else{s.motion=0;a.velocity=[0,0,0];}return;
  }
  // 0.2.1: sem inimigo à vista, o bot enfrenta zumbis corrompidos próximos.
  if(!visible&&weapon&&s.weapon_id!=='melee'&&hasGun&&this.botFightZombie(a,s,weapon,tuning,dt,now))return;
  s.aiming=false;
  if(this.botHeal(a,s,inventory,now,now-a.lastSeenAt<4))return;
  if(weapon&&s.weapon_id!=='melee'&&s.magazines[s.weapon_id]<weapon.capacity*.45&&(inventory.reserves[AMMO[s.weapon_id]]||0)>0&&now-a.lastSeenAt>3){this.service.reload(s,now);this.botState(a,'reload',now);}
  const resource=a.resource;
  if(resource){
   const key=(resource.type==='pickup'?'drop':'chest')+resource.id,remaining=dist(s.position,resource.position);
   if(a.progressKey!==key||remaining<(a.progressDistance??Infinity)-.75){a.progressKey=key;a.progressDistance=remaining;a.progressAt=now;}else if(now-(a.progressAt??now)>24){a.rejected.set(key,now+30);a.resource=null;a.nextThink=now;return;}
   if(!hasGun||now-a.lastSeenAt>4){
    this.botState(a,'loot',now);
    if(remaining<2.65){
     this.service.syncStageMagazines(s);const drop=resource.type==='pickup'?this.stage.drops.get(resource.id):null,plan=drop?this.botLootPlan(drop,inventory,s):null;
     if(drop&&!plan){a.resource=null;a.nextThink=now;return;}
     // With spare slots the shared stage fills those first. Release the weaker
     // weapon through its real drop action before upgrading a two-gun loadout.
     if(drop&&plan?.slot>=0&&inventory.slots.some(stack=>!stack.id)){
      const released=this.stage.action(a.id,{type:'drop',slot:plan.slot},now);
      if(!released.ok){a.rejected.set(key,now+8);a.resource=null;a.nextThink=now;return;}
      this.service.stageEvents(this.room,released.events,now);
     }
     const response=this.stage.action(a.id,{type:resource.type,id:resource.id,slot:plan?.slot??resource.slot??-1},now);
     if(response.ok){this.service.stageEvents(this.room,response.events,now);this.botSelectWeapon(a,s,inventory,now);this.service.syncStageMagazines(s,true);}else if(!drop||now-drop.born>=.35)a.rejected.set(key,now+8);
     a.resource=null;a.nextThink=now;
    }else this.moveBot(a,s,resource.position,dt,now);return;
   }
  }
  const search=a.lastSeen&&now-a.lastSeenAt<8?a.lastSeen:a.heard_position&&now-(a.heard_at??-100)<6?a.heard_position:null;
  if(search&&dist(s.position,search)>1.5){this.botState(a,'investigate',now);this.moveBot(a,s,search,dt,now);return;}
  this.botState(a,'patrol',now);const storm=this.storm,restricted=!['WAITING','FINISHED'].includes(storm.state),inside=p=>!restricted||Math.hypot(p[0]-storm.nextCenter[0],p[2]-storm.nextCenter[1])<Math.max(1,storm.nextRadius-8);
  if(!a.patrol||dist(a.patrol,s.position)<3||!inside(a.patrol)||now-(a.patrolSince??now)>35){
   const candidates=[];for(let x=-216;x<=216;x+=108)for(let z=-216;z<=216;z+=108){const p=[x,this.world.height(x,z)+.05,z];if(dist(s.position,p)>10&&inside(p)&&(!this.world.safe||this.world.safe(x,z)))candidates.push(p);}
   candidates.sort((x,y)=>dist(x,s.position)-dist(y,s.position));a.patrol=candidates.length?candidates[Math.floor(this.random()*Math.min(a.personality==='explorer'?9:5,candidates.length))]:[storm.nextCenter[0],this.world.height(...storm.nextCenter)+.05,storm.nextCenter[1]];a.patrolSince=now;
  }
  this.moveBot(a,s,a.patrol,dt,now);
 }
 support(x,z,feetY){
  if(this.world.supportHeight)return this.world.supportHeight(x,z,feetY);
  const base=this.world.height(x,z),top=feetY+.55,bottom=Math.min(base-.3,feetY-1),range=top-bottom,hit=this.world.block([x,top,z],[0,-1,0],range);
  return hit.hit&&hit.normal?.[1]>.45&&hit.distance<range-.001?Math.max(base,top-hit.distance):base;
 }
 feetClear(from,to){
  const dx=to[0]-from[0],dz=to[2]-from[2],horizontal=Math.hypot(dx,dz),side=horizontal>.001?[-dz/horizontal*.28,0,dx/horizontal*.28]:[0,0,0];
  return [[0,0,0],side,side.map(v=>-v)].every(offset=>this.clear(add(add(from,offset),[0,.7,0]),add(add(to,offset),[0,.7,0]),.005));
 }
 roofExit(from,target){
  let best=null,score=Infinity;
  for(const radius of [3,6,9,12,15])for(let i=0;i<24;i++){
   const angle=i*Math.PI/12,p=add(from,[Math.cos(angle)*radius,0,Math.sin(angle)*radius]);
   if(this.world.safe&&!this.world.safe(p[0],p[2])||this.support(p[0],p[2],from[1])>from[1]-1.2||!this.feetClear(from,p))continue;
   const value=radius+Math.hypot(p[0]-target[0],p[2]-target[2])*.15;if(value<score){best=p;score=value;}
  }return best;
 }
 moveBot(a,s,target,dt,now){
  const at=s.position;
  if(at[1]-this.world.height(at[0],at[2])>1.2){
   if(!a.roofGoal||Math.hypot(a.roofGoal[0]-at[0],a.roofGoal[2]-at[2])<.2)a.roofGoal=this.roofExit(at,target);
   const exit=a.roofGoal;if(!exit){a.velocity=[0,0,0];s.motion=0;return;}
   const d=norm([exit[0]-at[0],0,exit[2]-at[2]]),step=Math.min(DIFFICULTY[this.difficulty].speed*dt,Math.hypot(exit[0]-at[0],exit[2]-at[2])),next=add(at,d.map(v=>v*step)),support=this.support(next[0],next[2],at[1]);
   if(support-at[1]>.45){a.roofGoal=null;s.motion=0;return;}
   if(at[1]-support>.6){next[1]=at[1];if(!this.feetClear(at,next)){a.roofGoal=null;return;}a.flight_state='fall';a.ground_fall=true;a.velocity=[d[0]*2,-1,d[2]*2];a.landing=[next[0],this.world.height(next[0],next[2])+.05,next[2]];s.motion=3;}
   else{next[1]=support+.05;if(!this.feetClear(at,next)){a.roofGoal=null;return;}a.velocity=sub(next,at).map(v=>v/Math.max(dt,.001));s.motion=2;}
   s.position=next;s.lastMove=now;const desired=Math.atan2(-d[0],-d[2]),turn=((desired-s.yaw+Math.PI*3)%(Math.PI*2))-Math.PI;s.yaw+=Math.max(-4*dt,Math.min(4*dt,turn));return;
  }
  a.roofGoal=null;
  const goalChanged=!a.navGoal||dist(a.navGoal,target)>3;
  if(goalChanged){a.navGoal=[...target];a.navPath=[];a.navRetry=0;a.progressDistance=Infinity;a.progressAt=now;}
  let path=a.navPath||[];
  if(!path.length&&now>=(a.navRetry??0)){path=this.navigation.path(at,target);a.navPath=path;a.navRetry=now+2;}
  while(path.length&&Math.hypot(at[0]-path[0][0],at[2]-path[0][2])<.3){path.shift();a.navDistance=Infinity;}
  // A room exit remains active until crossed; visibility alone never discards it.
  let destination=path[0]||target;
  if(path.length>1&&this.navigation.clear(at,path[1])){path.shift();a.navDistance=Infinity;destination=path[0];}
  const remaining=Math.hypot(at[0]-destination[0],at[2]-destination[2]);
  if(remaining<.15){s.motion=0;a.velocity=[0,0,0];return;}
  const direction=norm([destination[0]-at[0],0,destination[2]-at[2]]),step=Math.min(DIFFICULTY[this.difficulty].speed*dt,Math.hypot(destination[0]-at[0],destination[2]-at[2]));
  let moved=false;
  // Keep a chosen short detour long enough to pass a trunk, rather than alternate
  // left/right every frame. Never use it to bypass walls or reset the goal.
  const angles=path.length?[0]:a.detourUntil>now?[a.detourAngle,0]:[0,.52*a.avoid,1.04*a.avoid,1.57*a.avoid,2.1*a.avoid,-.52*a.avoid,-1.04*a.avoid];
  for(const angle of angles){
   const c=Math.cos(angle),n=Math.sin(angle),v=[direction[0]*c-direction[2]*n,0,direction[0]*n+direction[2]*c],next=add(at,v.map(x=>x*step));const support=this.support(next[0],next[2],at[1]);next[1]=support+.05;
   if(support-at[1]>.45||oceanFatal(next))continue;
   if(at[1]-support>.6){next[1]=at[1];if(!this.feetClear(at,next))continue;a.flight_state='fall';a.ground_fall=true;a.velocity=[v[0]*2,-1,v[2]*2];a.landing=[next[0],support+.05,next[2]];s.position=next;s.motion=3;s.lastMove=now;return;}
   if(!this.navigation.clear(at,next))continue;
   s.position=next;if(!s.aiming){const desired=Math.atan2(-v[0],-v[2]),turn=((desired-s.yaw+Math.PI*3)%(Math.PI*2))-Math.PI;s.yaw+=Math.max(-4*dt,Math.min(4*dt,turn));}
   s.motion=2;s.lastMove=now;a.velocity=sub(next,at).map(x=>x/Math.max(dt,.001));moved=true;
   if(angle!==0&&(a.detourUntil??0)<=now){a.detourAngle=angle;a.detourUntil=now+1.2;}break;
  }
  if(!moved){s.motion=0;a.velocity=[0,0,0];}
  const goalDistance=dist(s.position,destination);
  if(goalDistance<(a.navDistance??Infinity)-.2){a.navDistance=goalDistance;a.navProgressAt=now;a.stuck=0;}
  else if(now-(a.navProgressAt??now)>1.5)a.stuck+=dt;
  if(a.stuck>2&&now>=(a.navRetry??0)){a.navPath=[];a.navRetry=0;a.navDistance=Infinity;a.navProgressAt=now;a.stuck=0;}
 }
 cleanup(){for(const[id,a]of this.actors)if(a.bot){this.stage.removePlayer(id);this.room.members.delete(id);this.service.peers.delete(id);}this.actors.clear();this.phase='idle';}
}
