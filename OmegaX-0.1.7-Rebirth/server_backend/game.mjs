// Omega X 0.1.6-r2 Patch. Autoridade de movimento, combate e sala.
import {coastContains} from './coastline012.mjs';
import {PvpRules012,pvpOptions,resolveTeams} from './pvp012.mjs';
import {damageAtDistance,WEAPON_BALANCE,zombieDamage} from './combat_balance012.mjs';
import {KNIFE,knifeInterval,knifeReach,knifeDamage,isBackstab} from './knife021.mjs';
import {BattleRules012} from './battle012.mjs';
import {WorldRules012,oceanFatal} from './world012.mjs';
import {makeResult,respawnLimit} from './rewards012.mjs';
import {RoomSocial009} from './social009.mjs';
import {ZombieService009} from './zombies009.mjs';
import {StageAuthority011, AMMO} from './stage011.mjs';
export const VERSION = '0.1.6-r2';
export const PUBLIC_ROOM = 'PUBLIC';
export const MAX_PLAYERS = 32;
export const BATTLE_CYCLE_SECONDS = 540;
export const DEFAULT_CYCLE_SECONDS = 1200;
export const cycleSecondsFor = mode => mode==='battle_royale' ? BATTLE_CYCLE_SECONDS : DEFAULT_CYCLE_SECONDS;
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const SPAWNS = [[0, 0], [-6, -6], [6, -6], [-6, 6], [6, 6], [0, 11]];
const add = (a,b) => a.map((v,i) => v+b[i]);
const sub = (a,b) => a.map((v,i) => v-b[i]);
const mul = (a,s) => a.map(v => v*s);
const dot = (a,b) => a.reduce((n,v,i) => n+v*b[i],0);
const cross = (a,b) => [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const length = a => Math.hypot(...a);
const norm = a => mul(a,1/(length(a)||1));
const clamp = (x,a,b) => Math.min(b,Math.max(a,x));
const finite = a => Array.isArray(a) && a.length===3 && a.every(Number.isFinite);
const int = n => Number.isSafeInteger(n) && n>=0;
const round = (n,scale=100) => Math.round(n*scale)/scale;

export function rayCapsule(origin,direction,feet,radius=0.33,top=1.50) {
  const p=sub(origin,feet), a=direction[0]**2+direction[2]**2;
  const b=2*(p[0]*direction[0]+p[2]*direction[2]), c=p[0]**2+p[2]**2-radius**2;
  let nearest=Infinity;
  const disc=b*b-4*a*c;
  if(a>1e-8 && disc>=0) for(const t of [(-b-Math.sqrt(disc))/(2*a),(-b+Math.sqrt(disc))/(2*a)]) {
    const h=p[1]+t*direction[1]; if(t>=0&&h>=radius&&h<=top) nearest=Math.min(nearest,t);
  }
  for(const h of [radius,top]) {
    const o=sub(p,[0,h,0]), proj=dot(o,direction), d=proj*proj-dot(o,o)+radius*radius;
    if(d>=0) { const t=-proj-Math.sqrt(d); if(t>=0) nearest=Math.min(nearest,t); }
  }
  return nearest;
}

function rayTriangle(origin,dir,a,b,c,range) {
  const e1=sub(b,a),e2=sub(c,a),p=cross(dir,e2),det=dot(e1,p);
  if(Math.abs(det)<1e-8) return null;
  const inverse=1/det,tv=sub(origin,a),u=dot(tv,p)*inverse;
  if(u<0||u>1) return null;
  const q=cross(tv,e1),v=dot(dir,q)*inverse;
  if(v<0||u+v>1) return null;
  const distance=dot(e2,q)*inverse;
  if(distance<0||distance>range) return null;
  let normal=norm(cross(e1,e2)); if(dot(normal,dir)>0) normal=mul(normal,-1);
  return {distance,normal,hit:true};
}

export function createWorld(data) {
  const samples=data.samples,step=data.step,half=data.half_extent,cells=samples-1;
  // Faces convexas dos frontões são preparadas uma vez, sem bloquear seus cantos vazios.
  const hulls=(data.convexes||[]).map(hull=>{
    const vertices=hull.points,planes=[];
    for(let a=0;a<vertices.length;a++) for(let b=a+1;b<vertices.length;b++) for(let c=b+1;c<vertices.length;c++) {
      let n=cross(sub(vertices[b],vertices[a]),sub(vertices[c],vertices[a]));
      if(length(n)<1e-8) continue;
      n=norm(n);let d=dot(n,vertices[a]);
      const sides=vertices.map(p=>dot(n,p)-d),front=sides.some(s=>s>1e-6),back=sides.some(s=>s< -1e-6);
      if(front&&back) continue;
      if(front) {n=mul(n,-1);d=-d;}
      if(!planes.some(p=>dot(n,p.normal)>1-1e-6&&Math.abs(d-p.distance)<1e-5)) planes.push({normal:n,distance:d});
    }
    return {planes,low:[0,1,2].map(axis=>Math.min(...vertices.map(v=>v[axis]))),high:[0,1,2].map(axis=>Math.max(...vertices.map(v=>v[axis])))};
  }).filter(hull=>hull.planes.length>=4);
  const boxes=(data.obstacles||[]).map(box=>{const axes=box.basis.map(norm),halfSize=box.size.map((value,i)=>value*length(box.basis[i])*.5),extent=[0,1,2].map(i=>axes.reduce((sum,axis,j)=>sum+Math.abs(axis[i])*halfSize[j],0));return {...box,axes,halfSize,extent};});
  // Static broadphase shared by combat, navigation and flight. A short walking
  // probe must not scan every tree/wall in the whole island for all 25 bots.
  function spatialIndex(values,bounds) {
    const buckets=new Map(),cell=16;
    for(const value of values){const [low,high]=bounds(value);for(let x=Math.floor(low[0]/cell);x<=Math.floor(high[0]/cell);x++)for(let z=Math.floor(low[2]/cell);z<=Math.floor(high[2]/cell);z++){const key=x+':'+z;if(!buckets.has(key))buckets.set(key,[]);buckets.get(key).push(value);}}
    return (low,high)=>{const found=new Set();for(let x=Math.floor(low[0]/cell);x<=Math.floor(high[0]/cell);x++)for(let z=Math.floor(low[2]/cell);z<=Math.floor(high[2]/cell);z++)for(const value of buckets.get(x+':'+z)||[])found.add(value);return found;};
  }
  const nearbyTrees=spatialIndex(data.trees||[],tree=>{const radius=.46*tree[3];return [[tree[0]-radius,tree[1],tree[2]-radius],[tree[0]+radius,tree[1]+3.86*tree[3],tree[2]+radius]];}),
    nearbyBoxes=spatialIndex(boxes,box=>[box.origin.map((v,i)=>v-box.extent[i]),box.origin.map((v,i)=>v+box.extent[i])]),
    nearbyHulls=spatialIndex(hulls,hull=>[hull.low,hull.high]);
  const at=(x,z)=>data.heights[z*samples+x];
  function height(x,z) {
    const sx=clamp((x+half)/step,0,cells),sz=clamp((z+half)/step,0,cells);
    const cx=Math.min(cells-1,Math.floor(sx)),cz=Math.min(cells-1,Math.floor(sz)),u=sx-cx,v=sz-cz;
    const a=at(cx,cz),b=at(cx+1,cz),c=at(cx,cz+1),d=at(cx+1,cz+1);
    let result=u+v<=1 ? a+(b-a)*u+(c-a)*v : d+(c-d)*(1-u)+(b-d)*(1-v);
    // 0.2.1: piso e rampas do laboratório, bunker, usina e demais locais novos.
    for(const floor of data.poi_floors||[]) {
      const c=Math.cos(floor.yaw),s=Math.sin(floor.yaw),dx=x-floor.origin[0],dz=z-floor.origin[2];
      const lx=c*dx-s*dz,lz=s*dx+c*dz;
      if(Math.abs(lx)<=floor.half[0]&&Math.abs(lz)<=floor.half[1]) result=Math.max(result,floor.y_end===undefined?floor.y:floor.y+(floor.y_end-floor.y)*clamp((lz+floor.half[1])/(floor.half[1]*2),0,1));
    }
    for(const floor of data.floors||[]) {
      const c=Math.cos(floor.yaw),s=Math.sin(floor.yaw),dx=x-floor.origin[0],dz=z-floor.origin[2];
      const lx=c*dx-s*dz,lz=s*dx+c*dz;
      if(Math.abs(lx)<=floor.size[0]*0.5&&Math.abs(lz)<=floor.size[1]*0.5) result=Math.max(result,floor.origin[1]);
      // The porch bridges the real door sill, but never flattens an explicit ramp.
      const onRamp=(floor.steps||[]).some(r=>{const [x,z,w,d]=r.region;return lx>=x&&lx<=x+w&&lz>=z&&lz<=z+d;});
      if(!onRamp&&Math.abs(lx)<=2.3&&lz>=-floor.size[1]*.5-1.6&&lz<=-floor.size[1]*.5) result=Math.max(result,floor.origin[1]);
      for(const ramp of floor.steps||[]) {
        const [rx,rz,rw,rd]=ramp.region;
        if(lx>=rx&&lx<=rx+rw&&lz>=rz&&lz<=rz+rd) {
          const t=clamp((lz-rz)/rd,0,1);
          result=Math.max(result,floor.origin[1]+ramp.low+(ramp.high-ramp.low)*t);
        }
      }
    }
    return result;
  }
  function block(origin,direction,range) {
    let best={distance:range,normal:[0,1,0],hit:false};const endpoint=add(origin,mul(direction,range)),low=origin.map((v,i)=>Math.min(v,endpoint[i])),high=origin.map((v,i)=>Math.max(v,endpoint[i]));
    let cx=Math.floor((origin[0]+half)/step),cz=Math.floor((origin[2]+half)/step);
    const dx=Math.sign(direction[0]),dz=Math.sign(direction[2]);
    const deltaX=dx===0?Infinity:step/Math.abs(direction[0]);
    const deltaZ=dz===0?Infinity:step/Math.abs(direction[2]);
    let nextX=dx===0?Infinity:((cx+(dx>0?1:0))*step-half-origin[0])/direction[0];
    let nextZ=dz===0?Infinity:((cz+(dz>0?1:0))*step-half-origin[2])/direction[2];
    for(let i=0;i<cells*3&&cx>=0&&cz>=0&&cx<cells&&cz<cells;i++) {
      const x=cx*step-half,z=cz*step-half;
      const a=[x,at(cx,cz),z],b=[x+step,at(cx+1,cz),z],c=[x,at(cx,cz+1),z+step],d=[x+step,at(cx+1,cz+1),z+step];
      for(const triangle of [[a,c,b],[b,c,d]]) {
        const h=rayTriangle(origin,direction,...triangle,best.distance); if(h) best=h;
      }
      if(Math.min(nextX,nextZ)>best.distance||Math.min(nextX,nextZ)>range) break;
      if(nextX<nextZ) {cx+=dx;nextX+=deltaX;} else {cz+=dz;nextZ+=deltaZ;}
    }
    for(const tree of nearbyTrees(low,high)) {
      const size=tree[3],radius=.46*size;if(tree[0]+radius<low[0]||tree[0]-radius>high[0]||tree[2]+radius<low[2]||tree[2]-radius>high[2]||tree[1]+3.86*size<low[1]||tree[1]>high[1])continue;const feet=tree.slice(0,3),distance=rayCapsule(origin,direction,feet,0.46*size,3.4*size);
      if(distance<best.distance) {
        const point=add(origin,mul(direction,distance));
        best={distance,normal:norm([point[0]-feet[0],0,point[2]-feet[2]]),hit:true};
      }
    }
    // Caixas orientadas das casas: mesmas paredes, móveis e telhados do cliente.
    for(const box of nearbyBoxes(low,high)) {
      if(box.origin.some((v,i)=>v+box.extent[i]<low[i]||v-box.extent[i]>high[i]))continue;
      const axes=box.axes,delta=sub(origin,box.origin);
      const p=axes.map(axis=>dot(delta,axis)),d=axes.map(axis=>dot(direction,axis));
      const halfSize=box.halfSize;
      let near=0,far=best.distance,hitNormal=mul(direction,-1),intersects=true;
      for(let axis=0;axis<3;axis++) {
        if(Math.abs(d[axis])<1e-9) {
          if(Math.abs(p[axis])>halfSize[axis]) {intersects=false;break;}
          continue;
        }
        let entry=(-halfSize[axis]-p[axis])/d[axis],exit=(halfSize[axis]-p[axis])/d[axis];
        const sign=d[axis]>0?-1:1;
        if(entry>exit) [entry,exit]=[exit,entry];
        if(entry>near) {near=entry;hitNormal=mul(axes[axis],sign);}
        far=Math.min(far,exit);
        if(near>far||far<0) {intersects=false;break;}
      }
      if(intersects&&near<best.distance) best={distance:near,normal:hitNormal,hit:true};
    }
    for(const {planes} of nearbyHulls(low,high)) {
      let near=0,far=best.distance,hitNormal=mul(direction,-1),intersects=true;
      for(const plane of planes) {
        const denominator=dot(plane.normal,direction),remaining=plane.distance-dot(plane.normal,origin);
        if(Math.abs(denominator)<1e-9) {
          if(remaining<0) {intersects=false;break;}
          continue;
        }
        const t=remaining/denominator;
        if(denominator<0&&t>near) {near=t;hitNormal=plane.normal;}
        else if(denominator>0) far=Math.min(far,t);
        if(near>far||far<0) {intersects=false;break;}
      }
      if(intersects&&near<best.distance) best={distance:near,normal:hitNormal,hit:true};
    }
    return best;
  }
  function supportHeight(x,z,feetY) {
    const base=height(x,z),top=feetY+.55,bottom=Math.min(base-.3,feetY-1.0),range=top-bottom;
    const hit=block([x,top,z],[0,-1,0],range);
    return hit.hit&&hit.normal[1]>.45&&hit.distance<range-.001?Math.max(base,top-hit.distance):base;
  }
  const safe=(x,z)=>{if(!coastContains(x,z,10))return false;const y=height(x,z),slope=Math.max(Math.abs(height(x+1,z)-y),Math.abs(height(x-1,z)-y),Math.abs(height(x,z+1)-y),Math.abs(height(x,z-1)-y));return Number.isFinite(y)&&slope<.9;};
  const navPoints=[];
  for(const floor of data.floors||[]) {
    const depth=floor.size[1],c=Math.cos(floor.yaw),s=Math.sin(floor.yaw);
    const width=floor.size[0],locals=[[0,-depth*.5-4.2],[0,-depth*.5-1],[0,-depth*.5+1.2],[.475,depth*.16-1.1],[.475,depth*.16],[.475,depth*.16+1.1],[0,depth*.30]];
    for(const side of [-1,1])locals.push([side*(width*.5-1.1),-depth*.28],[side*(width*.5-1.1),depth*.33],[side*(width*.5+1.1),-depth*.5-1.3],[side*(width*.5+1.1),depth*.5+1.3]);
    for(const [x,z] of locals) {
      const wx=floor.origin[0]+c*x+s*z,wz=floor.origin[2]-s*x+c*z;
      navPoints.push([wx,height(wx,wz)+.05,wz]);
    }
  }
  for(const point of data.poi_nav_points||[])navPoints.push([...point]);
  // 0.2.1: a malha de pontos dos bots não usa pontos dentro das construções novas.
  const navExclude=(x,z)=>(data.poi_footprints||[]).some(f=>{const c=Math.cos(f.yaw),s=Math.sin(f.yaw),dx=x-f.origin[0],dz=z-f.origin[2],lx=c*dx-s*dz,lz=s*dx+c*dz;return Math.abs(lx)<=f.half[0]+.6&&Math.abs(lz)<=f.half[1]+.6;});
  return {height,block,supportHeight,safe,navPoints,navExclude,halfExtent:half,spawnPoints:data.zombie_spawns||[],figs:data.figs||[],lootCandidates:data.loot_candidates||[]};
}

// 0.1.9: Granada de Impulso (mesmos números de scripts/impulse_grenade_019.gd).
const IMPULSE_GRACE=2.6,IMPULSE_SPEED=19;
// 0.1.9: quem cai da conexão no meio da partida fica no mundo por este tempo e pode voltar.
export const RESUME_GRACE=60;
const resumeToken=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('');
export class GameService {
  constructor({weapons,world,maxRooms=128,maxConnections=768}={}) {
    if(!weapons?.rifle||!world) throw new Error('Armas e mapa são obrigatórios.');
    this.weapons=structuredClone(weapons);for(const[id,tuning]of Object.entries(WEAPON_BALANCE||{}))if(this.weapons[id])Object.assign(this.weapons[id],tuning);this.world=world;this.maxRooms=maxRooms;this.maxConnections=maxConnections;
    this.rooms=new Map([[PUBLIC_ROOM,{code:PUBLIC_ROOM,members:new Map(),started:false}]]);
    this.peers=new Map();this.alias=new Map();this.nextId=2;this.nextBotId=100001;this.social=new RoomSocial009(this);this.lifeSerial=0;
  }
  connect(send,now=0) {
    if(this.peers.size>=this.maxConnections) throw new Error('Serviço cheio. Tente novamente.');
    const id=this.nextId++;
    this.peers.set(id,{id,conn:id,send,room:'',joined:false,connectedAt:now,lastSeen:now,budget:40,budgetTime:now});
    return id;
  }
  // Uma conexão nova que retomou a vaga de outra fala com o id antigo do jogador.
  resolve(conn) {const id=this.alias.get(conn)??conn,p=this.peers.get(id);return p&&p.conn===conn?id:0;}
  alive(conn) {return this.resolve(conn)>0;}
  // A partida conta como "em andamento" para a reconexão (sair agora não é desistência voluntária).
  resumable(room,actor) {return !!(actor&&!actor.bot&&room?.started&&!room.finished&&!room.loading&&((room.battle&&room.battle.phase!=='idle'&&room.battle.phase!=='finished')||room.pvp?.phase==='active'||(room.game_mode==='zombies')));}
  emit(id,message) { const p=this.peers.get(id);if(p) p.send(message); }
  error(id,message) {this.emit(id,{type:'error',message});}
  roomFor(id) {return this.rooms.get(this.peers.get(id)?.room);}
  actor(id) {return this.roomFor(id)?.members.get(id);}
  newMagazines() {return Object.fromEntries(Object.entries(this.weapons).map(([id,w])=>[id,w.capacity]));}
  spawn(slot) {const [sx,sz]=SPAWNS[slot%SPAWNS.length],ring=Math.floor(slot/SPAWNS.length),x=sx+ring*3.2,z=sz-ring*3.2;return [x,this.world.height(x,z)+0.05,z];}
  sendRoom(room,message) {for(const id of room.members.keys())this.emit(id,message);}
  receive(conn,m,now) {
    const id=this.resolve(conn);
    const peer=this.peers.get(id);if(!peer||!m||typeof m!=='object'||!Number.isFinite(now)) return;
    peer.lastSeen=now;
    peer.budget=Math.min(40,peer.budget+Math.max(0,now-peer.budgetTime)*35);peer.budgetTime=now;
    if(peer.budget<1) return;peer.budget--;
    const type=m.type||m.action;
    if(type==='hello'&&m.action==='resume') return this.resume(id,m.code,m.resume_token,m.version,now);
    if(type==='hello') return this.join(id,m.action,m.code,m.version,now,m.profile,m.game_mode,m.battle_options,m.pvp_options);
    if(type==='leave') return this.disconnect(conn,true,now);
    if(type==='ping') return this.emit(id,{type:'pong'});
    const a=this.actor(id);if(!a) return this.error(id,'Entre em uma sala antes de jogar.');
    if(type==='pvp_options'||type==='pvp_assign')return this.pvpCommand(this.roomFor(id),id,m,now);
    if(type==='clock_control')return this.controlClock(this.roomFor(id),id,m.control,now);
    if(type==='world_ready')return this.worldReady(this.roomFor(id),id,m.load_token,now);
    if(type==='start_match')return this.startRoom(this.roomFor(id),id,now);
    if(type==='restart_match'||type==='rematch_request'||type==='play_again')return this.restartRoom(this.roomFor(id),id,now);
    if(['profile','chat','emote','marker','squad_invite','squad_respond','respawn','revive'].includes(type)) return this.social.command(a,m,now);
    if(type==='move') return this.roomFor(id).started?this.move(a,m,now):false;
    if(!this.roomFor(id).started)return;
    if(type==='battle_action'){const room=this.roomFor(id);const response=room.battle?.action(id,m.action,now);if(response&&!response.ok)this.emit(id,{type:'stage_event',data:{kind:'action_rejected',error:response.error}});return;}
    if(this.roomFor(id).finished||this.roomFor(id).battle?.phase==='finished')return;
    if(type==='stage_action') return this.stageAction(a,m.action,now);
    // 0.1.9: dano de queda informado pelo próprio cliente; só pode ferir a si mesmo.
    if(type==='fall_damage'){const amount=Math.max(0,Math.min(100,Math.floor(Number(m.amount)||0)));if(amount>0&&a.alive&&!a.downed&&!this.roomFor(id).battle?.airborne(id))this.damageHealth(a,amount,now,'fall');return;}
    if(this.roomFor(id).battle&&!this.roomFor(id).battle.canCombat(id))return;
    if(type==='equip') {
      this.equip(a,m.weapon_id,m.revision,now);
      return this.emit(id,{type:'weapon',weapon:this.weaponState(a,now)});
    }
    if(type==='reload') {
      if(m.generation===a.generation) this.reload(a,now);
      return this.emit(id,{type:'reload_ack',request_id:m.request_id,weapon:this.weaponState(a,now)});
    }
    if(type==='shot'||type==='melee') {
      if(m.generation!==a.generation) return this.emit(id,{type:'weapon',weapon:this.weaponState(a,now)});
      const event=this.attack(a,m.direction,m.sequence,now,type==='melee',type==='melee'&&m.heavy===true);
      if(event) for(const other of this.roomFor(id).members.keys()) this.emit(other,{type:'shot',event});
      return this.emit(id,{type:'weapon',weapon:this.weaponState(a,now)});
    }
  }
  join(id,action,code,version,now,profile={},gameMode='explore',battleOptions={},pvpConfiguration={}) {
    const peer=this.peers.get(id);
    if(peer.joined) return this.error(id,'Você já está em uma sala.');
    if(version!==VERSION) return this.error(id,'Atualize o jogo e o servidor para a versão 0.1.6.');
    if(action==='public') code=PUBLIC_ROOM;
    else if(action==='create') {
      if(this.rooms.size>=this.maxRooms) return this.error(id,'Serviço cheio. Tente novamente.');
      let found=false;
      for(let tries=0;tries<64;tries++) {
        const bytes=new Uint8Array(6);crypto.getRandomValues(bytes);
        code=Array.from(bytes,b=>ALPHABET[b%ALPHABET.length]).join('');
        if(!this.rooms.has(code)){found=true;break;}
      }
      if(!found) return this.error(id,'Não foi possível gerar uma sala. Tente novamente.');
      this.rooms.set(code,{code,members:new Map(),started:false});
    } else if(action==='join') code=typeof code==='string'?code.trim().toUpperCase():'';
    else return this.error(id,'Opção de sala inválida.');
    const room=this.rooms.get(code);
    if(!room) return this.error(id,'Sala não encontrada. Confira o código.');
    if(!room.members.size){room.owner=id;room.started=false;room.loading=false;room.loadFailed=false;room.loadPending=null;room.loadToken="";room.seed=crypto.getRandomValues(new Uint32Array(1))[0];room.game_mode=['explore','zombies','pvp','battle_royale'].includes(gameMode)?gameMode:'explore';room.battleOptions={difficulty:['easy','normal','hard'].includes(battleOptions?.difficulty)?battleOptions.difficulty:'normal',bot_count:clamp(Math.floor(Number(battleOptions?.bot_count)||0),0,25),max_players:clamp(Math.floor(Number(battleOptions?.max_players)||32),2,32)};room.pvpOptions=pvpOptions(pvpConfiguration);room.pvp=null;room.clock={initial_hours:9,started:false,started_at:0,cycle_enabled:true,cycle_seconds:cycleSecondsFor(room.game_mode)};room.stage=new StageAuthority011({weapons:this.weapons,world:this.world,seed:room.seed,mode:room.game_mode});room.world=new WorldRules012(this.world);room.stageSignatures=new Map();room.stageSentAt=new Map();room.results=new Map();room.resultSent=new Set();room.finished=false;if(room.game_mode==='battle_royale')room.battle=new BattleRules012(this,room,room.battleOptions);}
    if(['battle_royale','pvp'].includes(room.game_mode)&&(room.started||room.loading))return this.error(id,`Partida ${room.game_mode==='pvp'?'PVP':'Battle Royale'} já iniciada. Reconexão/espectador tardio indisponíveis nesta versão.`);
    const capacity=room.game_mode==='pvp'?room.pvpOptions.max_players:room.game_mode==='battle_royale'?room.battleOptions.max_players:MAX_PLAYERS;
    if([...room.members.values()].filter(a=>!a.bot).length>=capacity)return this.error(id,`Sala cheia: máximo de ${capacity} jogadores.`);
    let slot=0;const used=new Set([...room.members.values()].map(a=>a.slot));while(used.has(slot)) slot++;
    const actor=this.newActor(id,slot,now);actor.resumeToken=resumeToken();
    peer.room=code;room.members.set(id,actor);
    const profileError=this.social.profile(actor,profile);
    if(profileError){room.members.delete(id);peer.room='';return this.error(id,profileError);}
    peer.joined=true;room.zombies??=new ZombieService009(this.world,room);room.stage.ensurePlayer(id,actor);
    this.emit(id,this.joinedMessage(room,actor,now));
    this.social.feed(room,{kind:'join',victim:actor.profile.nick,victim_id:id,text:`${actor.profile.nick} entrou no servidor`});
    this.social.broadcast(room);
    this.broadcast(room,now);
  }
  joinedMessage(room,actor,now,resumed=false) {
    const id=actor.id,code=room.code,capacity=room.game_mode==='pvp'?room.pvpOptions.max_players:room.game_mode==='battle_royale'?room.battleOptions.max_players:MAX_PLAYERS;
    return {type:'joined',resumed,resume_token:actor.resumeToken,resume_grace:RESUME_GRACE,room_code:code,peer_id:id,count:room.members.size,locomotion_006:true,
      features_009:true,features_011:true,features_012:true,version:VERSION,game_mode:room.game_mode,battle_options:room.battleOptions,pvp_options:room.pvpOptions,pvp:room.pvp?.snapshot(now)||{},capacity,battle:room.battle?.snapshot(now)||{},world:room.world.snapshot(),result:room.results.get(id)||{},match_started:room.started,owner:room.owner,clock:this.clock(room,now),stage:this.stageState(room,id,now),markers:this.social.markersFor(actor,now),zombie_snapshot:room.zombies.snapshot(),social:this.social.snapshot(room),states:this.states(room,now),weapon:this.weaponState(actor,now)};
  }
  /** 0.1.9: a conexão nova assume o jogador que caiu (mesmo id, mesmo estado, mesma partida). */
  resume(conn,code,token,version,now) {
    const peer=this.peers.get(conn);
    if(!peer||peer.joined) return this.error(conn,'Você já está em uma sala.');
    if(version!==VERSION) return this.error(conn,'Atualize o jogo e o servidor para a versão 0.1.6.');
    const room=typeof code==='string'?this.rooms.get(code.trim().toUpperCase()):null;
    const actor=room&&typeof token==='string'&&/^[0-9a-f]{32}$/.test(token)?[...room.members.values()].find(a=>!a.bot&&a.resumeToken===token):null;
    if(!actor) return this.emit(conn,{type:'resume_failed',message:'A partida terminou ou o tempo para voltar acabou.'});
    const id=actor.id,old=this.peers.get(id);
    if(old&&old.conn!==id)this.alias.delete(old.conn);
    this.peers.delete(conn);
    this.peers.set(id,{...peer,id,conn,room:room.code,joined:true,lastSeen:now});
    if(conn!==id)this.alias.set(conn,id);
    const wasAway=!!actor.away;actor.away=false;actor.awayUntil=0;actor.lastMove=now;
    room.stageSignatures?.delete(id);room.stageSentAt?.delete(id);
    this.emit(id,this.joinedMessage(room,actor,now,true));
    if(wasAway)this.social.feed(room,{kind:'join',victim:actor.profile.nick,victim_id:id,text:`${actor.profile.nick} voltou para a partida`});
    this.social.broadcast(room);this.broadcast(room,now);this.broadcastStage(room,now,true);
    return true;
  }
  disconnect(conn,explicit=false,at=null) {
    const id=this.resolve(conn);if(!id){this.alias.delete(conn);return;}
    const peer=this.peers.get(id);
    const room=this.rooms.get(peer.room),actor=room?.members.get(id);
    const now=at??Math.max(peer.lastSeen,room?.lastBroadcast||0);
    this.alias.delete(conn);
    // Queda de conexão no meio da partida: o personagem fica no mundo e a vaga é guardada.
    if(!explicit&&this.resumable(room,actor)&&(actor.alive||room.game_mode==='zombies')){
      actor.away=true;actor.awayUntil=now+RESUME_GRACE;
      // Vaga guardada: conexão vazia (não envia nada, nenhuma conexão real a resolve).
      this.peers.set(id,{...peer,conn:-id,send:()=>{},away:true});
      this.social.feed(room,{kind:'leave',victim:actor.profile.nick,victim_id:id,text:`${actor.profile.nick} perdeu a conexão`});
      this.social.broadcast(room);
      return;
    }
    this.removeMember(room,id,now);this.peers.delete(id);
  }
  removeMember(room,id,now) {
    if(room){if(room.loading)this.cancelLoad(room,'Um jogador desconectou durante o carregamento. Partida cancelada, sem vitória ou abates.');const actor=room.members.get(id);if(actor?.alive&&((room.battle&&room.battle.phase!=='idle'&&room.battle?.phase!=='finished')||room.pvp?.phase==='active'))this.fatal(actor,now,'disconnect');if(actor){this.social.remove(actor);this.social.feed(room,{kind:'leave',victim:actor.profile.nick,victim_id:id,text:`${actor.profile.nick} saiu do servidor`});}room.stage?.removePlayer(id);room.stageSignatures?.delete(id);room.stageSentAt?.delete(id);room.pvpSpectatorTargets?.delete(id);room.pvp?.kills.set(id,actor?.profile.kills||0);room.members.delete(id);if(room.pvpOptions)delete room.pvpOptions.assignments[id];room.pvp?.step(now);if(room.owner===id)room.owner=[...room.members.values()].find(a=>!a.bot&&!a.away)?.id??room.members.keys().next().value;this.social.broadcast(room);if(![...room.members.values()].some(a=>!a.bot)){room.battle?.cleanup();}if(!room.members.size&&room.code!==PUBLIC_ROOM)this.rooms.delete(room.code);else this.broadcast(room,now);}
  }
  move(a,m,now) {
    const p=m.p||m.position;
    if(!a.alive||a.downed||m.generation!==a.generation||!finite(p)||!Number.isFinite(m.yaw)||!Number.isFinite(m.pitch)||
      !Number.isInteger(m.motion)||m.motion<0||m.motion>3||Math.abs(p[0])>900||Math.abs(p[2])>900)return false;
    const room=this.roomFor(a.id);if(room.battle?.airborne(a.id)){if(!room.battle.validateMotion(a.id,p))return false;a.yaw=m.yaw;a.pitch=clamp(m.pitch,-1.4,1.4);return true;}
    const ground=this.world.height(p[0],p[2]);
    const pose=m.locomotion===undefined?m.motion:m.locomotion;
    if(!Number.isInteger(pose)||pose<0||pose>7)return false;
    const launched=now<(a.impulseUntil??-1),ceiling=launched?20:12;
    if((Math.max(Math.abs(p[0]),Math.abs(p[2]))<287&&(p[1]<ground-.30||p[1]>ground+ceiling))||p[1]<-90||p[1]>ground+ceiling||Math.hypot(p[0]-a.position[0],p[2]-a.position[2])>0.30+clamp(now-a.lastMove,0,0.5)*(launched?IMPULSE_SPEED:pose===7?12:8.2))return false;
    if(room.battle){const from=add(a.position,[0,.65,0]),to=add(p,[0,.65,0]),d=length(sub(to,from));if(d>.01&&this.world.block(from,norm(sub(to,from)),d).distance<d-.15)return false;}
    a.position=p.map(v=>round(v));a.yaw=((m.yaw+Math.PI)%(Math.PI*2)+Math.PI*2)%(Math.PI*2)-Math.PI;
    a.pitch=clamp(m.pitch,-1.4,1.4);a.aiming=!!m.aiming;a.motion=pose;if(pose>0||m.aiming)this.social.stopEmote(a);a.lastMove=now;return true;
  }
  equip(a,id,revision,now) {
    if(!a.alive||a.downed||!Object.hasOwn(this.weapons,id)||!int(revision)||revision<=a.equip_revision||!this.roomFor(a.id).stage.hasWeapon(a.id,id))return false;
    this.cancelStageUse(a,now);
    this.syncStageMagazines(a);const inventory=this.roomFor(a.id).stage.inventories.get(a.id);if(inventory.slots[inventory.selected].id!==id)inventory.selected=inventory.slots.findIndex(stack=>stack.id===id);
    this.finishReload(a,now);a.equip_revision=revision;
    if(id!==a.weapon_id){a.reloadUntil=0;a.weapon_id=id;}this.syncStageMagazines(a,true);
    return true;
  }
  reload(a,now) {
    this.finishReload(a,now);
    const w=this.weapons[a.weapon_id];
    if(!w||!a.alive||a.downed||a.weapon_id==='melee'||a.reloadUntil>now||a.magazines[a.weapon_id]>=w.capacity||!(this.roomFor(a.id).stage.inventories.get(a.id)?.reserves[AMMO[a.weapon_id]]>0))return false;
    this.cancelStageUse(a,now);
    a.reloadUntil=now+w.reload_time;this.sendRoom(this.roomFor(a.id),{type:'stage_event',data:{kind:'reload_started',player:a.id,weapon_id:a.weapon_id,position:[...a.position],event_id:`reload:${a.id}:${a.generation}:${now}`}});return true;
  }
  finishReload(a,now) {
    if(a.alive&&a.reloadUntil>0&&this.weapons[a.weapon_id]&&now>=a.reloadUntil){const needed=this.weapons[a.weapon_id].capacity-a.magazines[a.weapon_id];a.magazines[a.weapon_id]+=this.roomFor(a.id).stage.takeAmmo(a.id,a.weapon_id,needed);a.reloadUntil=0;}
  }
  attack(a,direction,sequence,now,melee=false,heavy=false) {
    if(this.roomFor(a.id)?.battle&&!this.roomFor(a.id).battle.canCombat(a.id))return null;
    if(!a.alive||a.downed||!finite(direction)||!int(sequence)||sequence<=a.lastSequence||length(direction)<0.8||length(direction)>1.2)return null;
    a.lastSequence=sequence;this.finishReload(a,now);this.cancelStageUse(a,now);
    const id=melee?'melee':a.weapon_id,w=this.weapons[id];if(!w)return null;if(!this.roomFor(a.id).stage.hasWeapon(a.id,id)||(id!=='melee'&&this.roomFor(a.id).stage.inventories.get(a.id).slots[this.roomFor(a.id).stage.inventories.get(a.id).selected].id!==id))return null;
    if(id==='melee') melee=true;
    if(now<a.nextAttack||(!melee&&a.reloadUntil>now))return null;
    if(!melee&&a.magazines[id]<=0){this.reload(a,now);return null;}
    heavy=melee&&heavy===true;const combo=melee&&!heavy&&now<(a.knifeComboUntil??-1);if(melee)a.knifeComboUntil=heavy?-1:now+KNIFE.comboWindow;
    a.nextAttack=now+(melee?knifeInterval(heavy):w.interval);a.lastShotAt=now;a.lastShotPosition=[...a.position];a.lastShotWeapon=id;a.protectedUntil=0;this.social.stopEmote(a);
    if(!melee){a.magazines[id]--;if(a.magazines[id]===0)this.reload(a,now);}
    else a.reloadUntil=0;
    direction=norm(direction);
    const crouched=a.motion===5||a.motion===6||a.motion===7;
    const origin=add(a.position,[0,melee?(crouched?0.70:1.05):(crouched?0.85:1.35),0]);
    const event={ok:true,shooter:a.id,target:0,health:0,damage:0,killed:false,origin,end:add(origin,mul(direction,melee?knifeReach(heavy):w.range)),seq:sequence,
      weapon_id:id,hits:[],melee,heavy,backstab:false,hit:false,normal:[0,1,0]};
    const room=this.roomFor(a.id),damages=new Map(),headshots=new Set();let nearest=melee?knifeReach(heavy):w.range;
    const targets=[...room.members.values(),...(room.zombies?.enemies.values()||[])];
    const keyFor=target=>target.zombie?'z'+target.id:target.id;
    if(melee){
      let target=null;
      for(const b of targets){
        if((!b.zombie&&b.id===a.id)||!b.alive||(!b.zombie&&(room.game_mode==='zombies'||this.social.same(a,b))))continue;
        const offset=sub(add(b.position,[0,(b.motion===5||b.motion===6||b.motion===7)?0.70:1.05,0]),origin),distance=length(offset);
        if(distance<=0.0001||distance>nearest||dot(direction,mul(offset,1/distance))<0.60)continue;
        if(this.world.block(origin,mul(offset,1/distance),distance).distance<distance-0.10)continue;
        target=b;nearest=distance;
      }
      if(target){const back=!target.zombie&&isBackstab(a.position,target.position,target.yaw);event.backstab=back;damages.set(keyFor(target),knifeDamage(heavy,back,combo));event.end=add(origin,mul(direction,nearest));event.hit=true;}
      else {const block=this.world.block(origin,direction,nearest);event.end=add(origin,mul(direction,block.distance));event.hit=block.hit;event.normal=block.normal;}
    } else {
      for(let pellet=0;pellet<w.pellets;pellet++){
        let ray=direction;
        if(w.spread>0){
          let side=cross(direction,[0,1,0]);if(length(side)<0.01)side=cross(direction,[1,0,0]);side=norm(side);
          const up=norm(cross(side,direction)),phase=((sequence*73+pellet*137)%360)*Math.PI/180;
          const radius=w.spread*(0.35+0.65*Math.sqrt((pellet+1)/w.pellets));
          ray=norm(add(direction,add(mul(side,Math.cos(phase)*radius),mul(up,Math.sin(phase)*radius))));
        }
        const block=this.world.block(origin,ray,w.range);let distance=block.distance,target=null;
        for(const b of targets){
          if((!b.zombie&&b.id===a.id)||!b.alive||(!b.zombie&&(room.game_mode==='zombies'||this.social.same(a,b))))continue;
          const t=rayCapsule(origin,ray,b.position,id==='shotgun'?.33+(w.hit_radius_bonus||.09):.33,(b.motion===5||b.motion===6||b.motion===7)?0.85:1.50);if(t<distance){distance=t;target=b;}
        }
        if(distance<nearest){nearest=distance;event.end=add(origin,mul(ray,distance));event.hit=!!target||block.hit;event.normal=target?norm(sub(event.end,add(target.position,[0,1,0]))):block.normal;}
        if(target){const head=origin[1]+ray[1]*distance-target.position[1]>=((target.motion===5||target.motion===6||target.motion===7)?.95:1.40);if(head)headshots.add(keyFor(target));damages.set(keyFor(target),(damages.get(keyFor(target))||0)+Math.max(1,Math.round(damageAtDistance(id,distance)*(head?(w.headshot_multiplier||2):1))));}
      }
    }
    for(const [id,damage] of damages){
      if(typeof id==='string'){
        const hit=room.zombies.damage(Number(id.slice(1)),damage,now,headshots.has(id));
        if(hit){this.sendRoom(room,{type:'zombie_event',event:{...hit,shooter:a.id,weapon_id:event.weapon_id}});if(hit.killed){room.stage.onZombieKilled(hit,event.weapon_id,a.id);this.social.award(a,true);this.social.feed(room,{kind:'zombie_kill',killer:a.profile.nick,killer_id:a.id,victim:hit.corrupted?'Zumbi corrompido':'Zumbi',weapon_id:event.weapon_id});this.social.broadcast(room);}}
        continue;
      }
      const target=room.members.get(id),result={...this.damageActor(target,damage,now,a,event.weapon_id,headshots.has(id)),headshot:headshots.has(id)};event.hits.push(result);
      if(!event.target)Object.assign(event,result);
    }
    this.stageEvents(room,room.world?.damageRay(event.origin,event.end,w.damage,now)||[],now);return event;
  }
  clock(room,now) {
    const clock=room.clock||{initial_hours:9,started:false,cycle_enabled:true,cycle_seconds:1200,started_at:0};
    const elapsed=clock.started?Math.max(0,now-clock.started_at):0;
    const anchor=clock.anchor_hours??clock.initial_hours,anchorAt=clock.anchor_at??clock.started_at;
    const advance=clock.started&&clock.cycle_enabled?Math.max(0,now-anchorAt)*24/clock.cycle_seconds:0;
    return {hours:((anchor+advance)%24+24)%24,initial_hours:clock.initial_hours,
      started:clock.started,cycle_enabled:clock.cycle_enabled,cycle_seconds:clock.cycle_seconds,elapsed,revision:clock.revision||0};
  }
  controlClock(room,id,control,now) {
    if(!room||room.owner!==id||!['explore','zombies','pvp'].includes(room.game_mode)||!control||typeof control!=='object'||Array.isArray(control)||Object.keys(control).length>2)return false;
    if('hours' in control&&!Number.isFinite(control.hours)||'cycle_enabled' in control&&typeof control.cycle_enabled!=='boolean')return false;
    if(!('hours' in control)&&!('cycle_enabled' in control))return false;
    const current=this.clock(room,now);room.clock??={initial_hours:9,cycle_enabled:true,cycle_seconds:cycleSecondsFor(room.game_mode),started:false,started_at:now};
    const clock=room.clock;clock.anchor_hours='hours' in control?((control.hours%24)+24)%24:current.hours;clock.anchor_at=now;
    clock.configured=true;if('cycle_enabled' in control)clock.cycle_enabled=control.cycle_enabled;clock.revision=(clock.revision||0)+1;
    this.sendRoom(room,{type:'clock',data:this.clock(room,now)});room.lastClockSend=now;return true;
  }
  damageActor(target,amount,now,killer=null,weapon='',headshot=false) {
    const targetRoom=target?this.roomFor(target.id):null;if(targetRoom?.finished||targetRoom?.battle?.phase==='finished')return {target:target?.id||0,health:target?.health||0,shield:target?.shield||0,damage:0,shield_damage:0,health_damage:0,killed:false,hit_kind:'normal',downed:!!target?.downed};
    let shieldDamage=0,healthDamage=0,killed=false;
    if(killer&&killer.id!==target?.id&&this.social.same(killer,target))return {target:target.id,damage:0,health_damage:0,shield_damage:0,killed:false};
    if(target?.alive&&Number.isFinite(amount)&&amount>0&&amount<=10000&&now>=target.protectedUntil){
      shieldDamage=Math.min(target.shield||0,amount);target.shield=Math.max(0,(target.shield||0)-shieldDamage);
      healthDamage=Math.min(target.health,Math.max(0,amount-shieldDamage));target.health=Math.max(0,target.health-healthDamage);
      if(shieldDamage+healthDamage>0){target.damage_revision=(target.damage_revision||0)+1;this.cancelStageUse(target,now);}
      if(target.health<=0){
        const room=this.roomFor(target.id),ally=this.social.members(target).some(other=>other.id!==target.id&&other.alive&&!other.downed);
        if(!target.downed&&ally&&!['battle_royale','pvp'].includes(room.game_mode)){target.downed=true;target.downedUntil=now+30;target.health=1;target.motion=0;target.aiming=false;target.reloadUntil=0;target.downedBy=killer?.id||0;this.social.feed(room,{kind:'downed',killer:killer?.profile.nick||'Ambiente',victim:target.profile.nick,killer_id:killer?.id||0,victim_id:target.id,weapon_id:weapon});}
        else {this.eliminate(target,killer,now,weapon,headshot);killed=true;}
      }
    }
    return {target:target?.id||0,health:target?.health||0,shield:target?.shield||0,damage:shieldDamage+healthDamage,
      shield_damage:shieldDamage,health_damage:healthDamage,shield_broken:shieldDamage>0&&target.shield===0,
      hit_kind:killed?'elimination':shieldDamage>0?'shield':'normal',killed,downed:!!target?.downed};
  }
  result(room,actor,now,won,placement){return makeResult(room,actor,now,won,placement);}
  pvpCommand(room,id,m,now){if(room.game_mode!=='pvp'||room.owner!==id||room.started)return false;if(m.type==='pvp_options'){const o=pvpOptions(m.options);if(o.max_players<room.members.size)return false;room.pvpOptions=o;}else{if(!room.members.has(m.target)||!Number.isSafeInteger(m.team_id)||m.team_id<1||m.team_id>room.pvpOptions.team_count)return false;room.pvpOptions.assignments[m.target]=m.team_id;}this.sendRoom(room,{type:'pvp_options',data:structuredClone(room.pvpOptions)});return true;}
  damageHealth(target,amount,now,reason='storm'){const room=target?this.roomFor(target.id):null;if(!target?.alive||room?.finished||room?.battle?.phase==='finished'||!Number.isFinite(amount)||amount<=0||amount>200||!Number.isFinite(now))return {target:target?.id||0,damage:0,killed:false};const actual=Math.min(target.health,Math.floor(amount));target.health-=actual;target.damage_revision++;this.cancelStageUse(target,now);const killed=target.health<=0;if(killed)this.eliminate(target,null,now,reason);return {target:target.id,victim_id:target.id,killer_id:0,reason,position:[...target.position],health:target.health,shield:target.shield,damage:actual,health_damage:actual,shield_damage:0,killed};}
  cancelStageUse(actor,now) {
    const room=this.roomFor(actor.id);if(!room?.stage.actions.has(actor.id))return;
    room.stage.actions.delete(actor.id);room.stage.revision++;this.sendRoom(room,{type:'stage_event',data:{kind:'action_cancelled',player:actor.id}});
  }
  syncStageMagazines(actor,restore=false) {
    const inventory=this.roomFor(actor.id).stage.inventories.get(actor.id);if(!inventory)return;
    const stack=inventory.slots[inventory.selected];if(!stack||!Object.hasOwn(this.weapons,actor.weapon_id)||stack.id!==actor.weapon_id)return;
    if(restore&&Number.isFinite(stack.magazine))actor.magazines[stack.id]=clamp(stack.magazine,0,this.weapons[stack.id].capacity);
    else stack.magazine=actor.magazines[stack.id]||0;
  }
  stageAction(actor,action,now) {
    if(!action||typeof action!=='object'||Array.isArray(action)||Object.keys(action).length>8)return;
    const room=this.roomFor(actor.id);this.syncStageMagazines(actor);
    const result=room.stage.action(actor.id,action,now);
    if(result.ok&&['select','pickup','move','drop'].includes(action.type)){const inventory=room.stage.inventories.get(actor.id);if(!inventory.slots[inventory.selected]?.id){const fallback=inventory.slots.findIndex(stack=>Object.hasOwn(this.weapons,stack.id));inventory.selected=Math.max(0,fallback);}const id=inventory.slots[inventory.selected]?.id;if(Object.hasOwn(this.weapons,id)){actor.weapon_id=id;actor.reloadUntil=0;actor.equip_revision++;this.syncStageMagazines(actor,true);}}
    if(result.ok&&['use','throw_grenade'].includes(action.type))actor.reloadUntil=0;
    if(!room.stage.hasWeapon(actor.id,actor.weapon_id)){actor.weapon_id=room.stage.hasWeapon(actor.id,'melee')?'melee':'';actor.reloadUntil=0;actor.equip_revision++;}
    this.stageEvents(room,result.events,now);
    if(!result.ok)this.emit(actor.id,{type:'stage_event',data:{kind:'action_rejected',error:result.error}});
    this.broadcastStage(room,now,true);this.emit(actor.id,{type:'weapon',weapon:this.weaponState(actor,now)});
  }
  stageEvents(room,events,now) {
    for(const event of events){if(event.kind==='explosion')this.explode(room,event,now);this.sendRoom(room,{type:'stage_event',data:event});}
  }
  explode(room,event,now) {
    const origin=event.position,owner=room.members.get(event.owner),radius=event.radius;
    if(event.impulse>0){
      // 0.1.9: Granada de Impulso. Sem dano: libera o deslocamento rápido de quem
      // foi lançado (o próprio cliente se empurra) e lança os bots da partida.
      for(const target of room.members.values()){
        if(!target.alive||target.downed)continue;const at=add(target.position,[0,.9,0]),distance=length(sub(at,origin));
        if(distance>=radius||this.world.block(add(origin,[0,.12,0]),norm(sub(at,origin)),distance).distance<distance-.25)continue;
        if(target.bot)room.battle?.applyImpulse?.(target.id,origin,radius,event.impulse);else target.impulseUntil=now+IMPULSE_GRACE;
      }
      return;
    }
    this.stageEvents(room,room.world?.explode(event.position,event.radius,event.damage,now)||[],now);
    for(const target of room.members.values()){
      if(!target.alive||(target.id!==event.owner&&(room.game_mode==='zombies'||(owner&&this.social.same(owner,target)))))continue;
      const at=add(target.position,[0,.9,0]),distance=length(sub(at,origin));
      if(distance>=radius||this.world.block(add(origin,[0,.12,0]),norm(sub(at,origin)),distance).distance<distance-.25)continue;
      const hit=this.damageActor(target,Math.max(1,Math.round(event.damage*(1-distance/radius))),now,owner,'grenade');this.sendRoom(room,{type:'stage_event',data:{...hit,kind:'damage',owner:event.owner}});
    }
    for(const enemy of room.zombies.enemies.values()){
      if(!enemy.alive)continue;const at=add(enemy.position,[0,.8,0]),distance=length(sub(at,origin));
      if(distance>=radius||this.world.block(add(origin,[0,.12,0]),norm(sub(at,origin)),distance).distance<distance-.25)continue;
      const hit=room.zombies.damage(enemy.id,Math.max(1,Math.round(event.damage*(1-distance/radius))),now);
      if(hit){this.sendRoom(room,{type:'zombie_event',event:{...hit,shooter:event.owner,weapon_id:'grenade',kind:hit.killed?'death':'hit'}});if(hit.killed&&owner){room.stage.onZombieKilled(hit,'grenade',owner.id);this.social.award(owner,true);this.social.feed(room,{kind:'zombie_kill',killer:owner.profile.nick,killer_id:owner.id,victim:hit.corrupted?'Zumbi corrompido':'Zumbi',weapon_id:'grenade'});}}
    }
    this.social.broadcast(room);
  }
  pvpSpectatorState(room,viewer,now) {
    const own=room.members.get(viewer),inactive={active:false};room.pvpSpectatorTargets??=new Map();
    if(room.game_mode!=='pvp'||!room.started||room.finished||room.pvp?.phase!=='active'||!own||own.bot||own.alive){room.pvpSpectatorTargets.delete(viewer);return inactive;}
    const living=[...room.members.values()].filter(a=>!a.bot&&a.alive).map(a=>a.id).sort((a,b)=>a-b),seen=new Set();
    let target=room.pvpSpectatorTargets.get(viewer)??viewer;
    while(target&&!seen.has(target)){seen.add(target);if(target!==viewer&&living.includes(target))break;target=room.members.get(target)?.knocked_by||0;}
    if(!living.includes(target))target=living[0]||0;
    const state=room.members.get(target),inventory=room.stage.inventories.get(target);if(!target||!state||!inventory)return inactive;
    room.pvpSpectatorTargets.set(viewer,target);const slots=structuredClone(inventory.slots),selected=Math.max(0,Math.min(slots.length-1,inventory.selected)),current=slots[selected];
    const ammo=current?.id===state.weapon_id?Number(state.magazines?.[state.weapon_id]??current.magazine??0):Number(current?.magazine??0);if(current?.id&&current.id===state.weapon_id)current.magazine=ammo;
    const reload_remaining=Math.max(0,(state.reloadUntil||0)-now),action=structuredClone(room.stage.actions.get(target)||{});
    if(Object.keys(action).length){action.remaining=Math.max(0,(action.started??now)+(action.duration??0)-now);delete action.position;delete action.damage_revision;}
    return {active:true,phase:'spectating',transition:false,peer_id:target,nick:state.profile.nick,health:state.health,shield:state.shield||0,kills:state.profile.kills||0,weapon_id:state.weapon_id||'',inventory:{slots,selected,reserves:{...inventory.reserves}},ammo,reloading:reload_remaining>0,reload_remaining,action,alive:living.length,can_replay:false};
  }
  stageState(room,id,now) {
    const state=room.stage.snapshot(id);if(room.game_mode==='pvp')state.spectator=this.pvpSpectatorState(room,id,now);return state;
  }
  broadcastStage(room,now,force=false) {
    if(!room.stage)return;
    for(const actor of room.members.values()){
      this.syncStageMagazines(actor);if(actor.bot)continue;
      const state=this.stageState(room,actor.id,now),fingerprint={...state};delete fingerprint.now;
      const signature=JSON.stringify(fingerprint);
      if(force||signature!==room.stageSignatures.get(actor.id)||now-(room.stageSentAt.get(actor.id)??-100)>=1){room.stageSignatures.set(actor.id,signature);room.stageSentAt.set(actor.id,now);this.emit(actor.id,{type:'stage_state',data:state});}
    }
  }
  weaponState(a,now) {
    return {ammo:a.magazines[a.weapon_id]||0,reloading:a.reloadUntil>now,remaining:Math.max(0,a.reloadUntil-now),generation:a.generation,
      sequence:a.lastSequence,weapon_id:a.weapon_id,equip_revision:a.equip_revision,magazines:{...a.magazines},reserves:{...this.roomFor(a.id).stage.inventories.get(a.id)?.reserves}};
  }
  states(room,now) {
    return [...room.members.values()].filter(a=>!a.bot).map(a=>({id:a.id,position:a.position.map(v=>round(v)),yaw:round(a.yaw,1000),motion:a.motion,
      health:a.health,shield:a.shield||0,alive:a.alive,generation:a.generation,respawns_left:(room.finished||room.battle?.phase==='finished'||respawnLimit(room.game_mode)===0)?0:respawnLimit(room.game_mode)<0?-1:Math.max(0,respawnLimit(room.game_mode)-(a.respawnsUsed||0)),can_respawn:!(room.finished||room.battle?.phase==='finished'||respawnLimit(room.game_mode)===0||respawnLimit(room.game_mode)>0&&(a.respawnsUsed||0)>=respawnLimit(room.game_mode)),respawn_remaining:round(Math.max(0,a.respawnAt-now),1000),
      weapon_id:a.weapon_id,pitch:round(a.pitch,1000),aiming:a.aiming,downed:a.downed,downed_remaining:Math.max(0,a.downedUntil-now),revive_remaining:Math.max(0,(a.reviveAt||0)-now),profile:{...a.profile},emote:a.emote,emote_revision:a.emote_revision}));
  }
  broadcast(room,now) {
    const states=this.states(room,now);
    const weapons=[...room.members.values()].filter(a=>!a.bot).map(a=>[a.id,this.weaponState(a,now)]);
    // Estados quantizados e armas determinam o pacote: parado recebe só heartbeat1Hz.
    // Recarga e respawn mudam seus relógios, preservando atualizações10Hz.
    const fingerprint=JSON.stringify([states,weapons]);
    if(fingerprint===room.lastFingerprint&&now-(room.lastBroadcast??-Infinity)<1)return;
    room.lastFingerprint=fingerprint;room.lastBroadcast=now;
    for(const [id,weapon] of weapons)this.emit(id,{type:'snapshot',states,weapon,count:[...room.members.values()].filter(a=>!a.bot).length,owner:room.owner});
  }
  eliminate(target,killer,now,weapon_id='',headshot=false) {
    if(!target?.alive)return;const room=this.roomFor(target.id);if(room?.finished||room?.battle?.phase==='finished')return;target.alive=false;target.downed=false;target.health=0;target.motion=0;target.aiming=false;target.respawnAt=now+3;target.reloadUntil=0;target.reviveAt=0;target.emote='';
    this.syncStageMagazines(target);this.stageEvents(room,room.stage.onPlayerEliminated(target.id,target.generation,now,`${room.matchId||room.code}:${target.id}:${target.generation}`),now);
    if(killer&&killer.id!==target.id)this.social.award(killer,false);
    target.knocked_by=killer?.id||0;target.elimination_reason=weapon_id;this.social.feed(room,{kind:'kill',event_id:++this.lifeSerial,position:[...target.position],reason:weapon_id,killer:killer?.profile.nick||'Ambiente',victim:target.profile.nick,killer_id:killer?.id||0,victim_id:target.id,weapon_id,confirmed:true,headshot:!!headshot,total_kills:killer?.profile.kills||0,match_id:room.matchId||''});this.social.broadcast(room);room.battle?.recordElimination(target.id,now,weapon_id);room.pvp?.record(target.id,now);
  }
  respawn(actor,now) {
    const room=this.roomFor(actor.id),limit=respawnLimit(room.game_mode);if(room.finished||limit===0||limit>=0&&(actor.respawnsUsed||0)>=limit||actor.alive||actor.downed||now<actor.respawnAt)return false;actor.respawnsUsed=(actor.respawnsUsed||0)+1;
    actor.alive=true;actor.health=100;actor.shield=0;actor.damage_revision++;this.roomFor(actor.id).stage.actions.delete(actor.id);actor.position=this.spawn(actor.slot);actor.motion=0;actor.generation++;actor.protectedUntil=now+1.5;actor.lastMove=now;actor.magazines=this.newMagazines();actor.reloadUntil=0;actor.nextAttack=now;actor.aiming=false;actor.emote='';
    if(room.game_mode==='explore'&&room.stage.eliminationReceipts.has(actor.id)){room.stage.inventories.delete(actor.id);room.stage.ensurePlayer(actor.id,actor);actor.weapon_id='rifle';room.stage.revision++;}
    this.social.feed(this.roomFor(actor.id),{kind:'spawn',victim:actor.profile.nick,victim_id:actor.id});this.broadcast(this.roomFor(actor.id),now);return true;
  }
  newActor(id,slot,now){return {id,slot,position:this.spawn(slot),yaw:0,pitch:0,aiming:false,motion:0,health:100,shield:0,damage_revision:0,alive:true,generation:0,lastMove:now,protectedUntil:now+1.5,respawnAt:0,respawnsUsed:0,nextAttack:0,lastSequence:-1,weapon_id:'rifle',magazines:this.newMagazines(),reloadUntil:0,equip_revision:0,downed:false,downedUntil:0,reviveAt:0,emote:'',emote_revision:0};}
  startRoom(room,id,now){
    if(!room||room.owner!==id||room.started||room.loading||room.loadFailed)return false;
    const humans=[...room.members.values()].filter(a=>!a.bot);
    if(room.game_mode==='pvp'&&humans.length<2)return this.error(id,'PvP exige pelo menos dois jogadores.');
    if(room.game_mode==='battle_royale'&&humans.length<2&&!(room.battleOptions.bot_count>0))return this.error(id,'Battle Royale exige adversários ou bots.');
    // Valida equipes antes de todos carregarem o mapa (0.1.8): uma sala só de aliados recusava apenas após o carregamento.
    if(room.battle&&!room.battle.canStart())return this.error(id,'Battle Royale exige pelo menos duas equipes adversárias ou bots.');
    // Equipes PvP inválidas também são recusadas antes do carregamento; depois dele a sala ficaria bloqueada.
    if(room.game_mode==='pvp'){const teams=resolveTeams(room.pvpOptions,humans.map(a=>a.id));if(!teams.ok){this.emit(id,{type:'stage_event',data:{kind:'action_rejected',error:teams.error}});return false;}}
    room.loading=true;room.loadSince=now;room.loadToken=`load_${room.seed}_${Math.round(now*1000)}`;
    room.loadPending=new Set(humans.map(a=>a.id));
    this.sendRoom(room,{type:'match_start',load_token:room.loadToken,clock:this.clock(room,now)});return true;
  }
  worldReady(room,id,token,now){
    if(!room?.loading||token!==room.loadToken||!room.loadPending.has(id))return false;
    room.loadPending.delete(id);if(room.loadPending.size)return true;
    room.loading=false;
    if(!this.activateRoom(room,room.owner,now)){this.cancelLoad(room,'Não foi possível iniciar a partida. Confira participantes e equipes.');return false;}
    this.sendRoom(room,{type:'match_ready',load_token:room.loadToken,clock:this.clock(room,now)});return true;
  }
  cancelLoad(room,message){room.loading=false;room.loadFailed=true;this.sendRoom(room,{type:'error',message});}
  activateRoom(room,id,now){if(room.owner!==id||room.started)return false;if(room.game_mode==='pvp'){room.pvp=new PvpRules012(this,room);const valid=room.pvp.start(now);if(!valid.ok){room.pvp=null;this.emit(id,{type:'stage_event',data:{kind:'action_rejected',error:valid.error}});return false;}this.social.broadcast(room);}if(room.battle&&!room.battle.start(now))return this.error(id,'Battle Royale exige pelo menos duas equipes adversárias ou bots.');room.started=true;room.startedAt=now;room.matchId||=`match_${room.seed}_${Math.round(now*1000)}`;room.clock.started=true;room.clock.cycle_seconds=cycleSecondsFor(room.game_mode);room.clock.started_at=now;room.clock.initial_hours=room.clock.configured&&room.game_mode!=='battle_royale'?room.clock.anchor_hours:[0,6.5,9,13.5,17.75,20.5][Math.floor(Math.random()*6)];room.clock.anchor_hours=room.clock.initial_hours;room.clock.anchor_at=now;room.lastStageStep=now;room.lastZombieStep=now;this.sendRoom(room,{type:'match_start',clock:this.clock(room,now)});this.broadcast012(room,now,true);this.broadcast(room,now);this.broadcastStage(room,now,true);return true;}
  fatal(actor,now,reason){const room=actor?this.roomFor(actor.id):null;if(!actor?.alive||room?.finished||room?.battle?.phase==='finished')return false;actor.health=0;actor.shield=0;actor.damage_revision++;this.cancelStageUse(actor,now);this.eliminate(actor,null,now,reason);return true;}
  finishZombies(room,now,won){if(room.finished)return;room.finished=true;if(!won)room.zombies.finishDefeat();for(const a of room.members.values())room.results.set(a.id,makeResult(room,a,now,won));this.sendRoom(room,{type:'stage_event',data:{kind:'match_finished',mode:'zombies',won,match_id:room.matchId}});}
  broadcast012(room,now,force=false){if(room.pvp&&room.started&&(force||now-(room.lastPvpSend??-100)>=.2)){this.sendRoom(room,{type:'pvp_state',data:room.pvp.snapshot(now)});room.lastPvpSend=now;}if(room.battle&&room.started&&(force||now-(room.lastBattleSend??-100)>=.099)){for(const a of room.members.values())if(!a.bot)this.emit(a.id,{type:'battle_state',data:room.battle.snapshot(now,a.id)});room.lastBattleSend=now;}if(force||now-(room.lastWorldSend??-100)>=1||room.world.revision!==room.worldRevision){this.sendRoom(room,{type:'world_state',data:room.world.snapshot()});room.lastWorldSend=now;room.worldRevision=room.world.revision;}for(const a of room.members.values()){if(a.bot)continue;const result=room.battle?room.battle.resultFor(a.id):room.pvp?room.pvp.resultFor(a.id):room.results.get(a.id)||{};if(!result.finished)continue;const key=String(a.id)+(result.global_finished===false?':personal':':global');if(room.resultSent.has(key))continue;const old=room.results.get(a.id);if(old&&room.resultSent.has(String(a.id)+':personal')){if(old.global_finished||!result.global_finished)continue;for(const field of ['xp','rewards','stats','duration','survival_seconds'])if(Object.hasOwn(old,field))result[field]=old[field];}room.resultSent.add(key);room.results.set(a.id,result);this.emit(a.id,{type:'match_result',data:result});}}
  restartRoom(room,id,now){const actor=room.members.get(id);if(!actor)return false;const terminal=room.finished||room.battle?.phase==='finished';if(!terminal)return this.error(id,'A partida ainda está ativa.');const humans=[...room.members.values()].filter(a=>!a.bot);if(room.owner!==id||humans.length!==1){this.sendRoom(room,{type:'rematch_requested',data:{peer_id:id,nick:actor.profile.nick}});this.emit(id,{type:'stage_event',data:{kind:'action_rejected',error:'Uma nova partida online exige uma nova sala e o aceite dos participantes.'}});return false;}room.battle?.cleanup();room.pvp=null;room.seed=crypto.getRandomValues(new Uint32Array(1))[0];room.stage=new StageAuthority011({weapons:this.weapons,world:this.world,seed:room.seed,mode:room.game_mode});room.world=new WorldRules012(this.world);room.stageSignatures.clear();room.stageSentAt.clear();room.results.clear();room.resultSent.clear();room.matchId='';room.finished=false;room.started=false;room.zombies=new ZombieService009(this.world,room);room.battle=room.game_mode==='battle_royale'?new BattleRules012(this,room,room.battleOptions):null;for(const a of humans){const profile=a.profile,generation=a.generation+1;Object.assign(a,this.newActor(a.id,a.slot,now),{profile,generation});a.profile={...profile,kills:0,zombie_kills:0,xp:0};room.stage.ensurePlayer(a.id,a);}return this.startRoom(room,id,now);}
  tick(now) {
    this.social.tick(now);
    for(const peer of [...this.peers.values()]){
      if(!peer.joined&&now-peer.connectedAt>10){this.error(peer.id,'Tempo para entrar na sala esgotado.');this.disconnect(peer.conn,true,now);}
    }
    // Prazo de volta esgotado (ou partida acabou): libera a vaga como uma saída normal.
    for(const room of [...this.rooms.values()])for(const a of [...room.members.values()])
      if(a.away&&(now>=a.awayUntil||!this.resumable(room,a))){this.removeMember(room,a.id,now);if(this.peers.get(a.id)?.away)this.peers.delete(a.id);}
    for(const room of this.rooms.values()){
      if(!room.members.size)continue;
      if(room.loading){if(now-room.loadSince>180)this.cancelLoad(room,'Um aparelho não concluiu o carregamento. Partida cancelada, sem vitória ou abates.');continue;}
      if(room.loadFailed)continue;
      if(room.started&&!room.finished&&room.battle?.phase!=='finished'&&room.zombies&&room.game_mode!=='pvp'){
        const delta=clamp(now-(room.lastZombieStep??now-.1),0,.25);room.lastZombieStep=now;
        for(const attack of room.zombies.step(delta,now)){
          const target=room.members.get(attack.target);
          if(!target?.alive||target.downed||now<target.protectedUntil)continue;
          this.damageActor(target,attack.corrupted?attack.damage:zombieDamage(room.zombies.wave),now,null,'zombie');
        }
        for(const event of room.zombies.takeEvents()){if(event.kind==='wave_completed')this.stageEvents(room,room.stage.onWaveCompleted(event,now,room.matchId),now);this.sendRoom(room,{type:'zombie_event',event});if(event.kind==='match_finished')this.finishZombies(room,now,true);}
        if(now-(room.lastZombieSend??-100)>=.099){this.sendRoom(room,{type:'zombies',snapshot:room.zombies.snapshot()});room.lastZombieSend=now;}
      }
      if(room.started&&!room.finished&&room.battle?.phase!=='finished'){const elapsed=clamp(now-(room.lastStageStep??now-.1),0,.25);room.lastStageStep=now;if(room.battle)this.stageEvents(room,room.battle.step(elapsed,now),now);for(const event of room.world.step(elapsed,room.members.values(),now,room.battle?.storm.snapshot(now)??{})){const a=room.members.get(event.target);if(event.kind==='environment_damage')this.damageActor(a,event.damage,now,null,'fire');else if(event.kind==='environment_heal'&&a?.alive)a.health=Math.min(100,a.health+event.amount);else this.stageEvents(room,[event],now);}for(const a of room.members.values())if(a.alive&&!room.battle?.airborne(a.id)&&oceanFatal(a.position))this.fatal(a,now,'ocean');this.stageEvents(room,room.stage.step(elapsed,now),now);if(now-(room.lastClockSend??-100)>=1){this.sendRoom(room,{type:'clock',data:this.clock(room,now)});room.lastClockSend=now;}}
      for(const a of room.members.values()){
        this.finishReload(a,now);
        if(a.downed){
          const reviver=room.members.get(a.reviver);
          if(a.reviveAt&&(!reviver?.alive||reviver.downed||!this.social.same(a,reviver)||length(sub(reviver.position,a.position))>3))a.reviveAt=0;
          if(a.reviveAt&&now>=a.reviveAt){a.downed=false;a.health=40;a.downedUntil=0;a.reviveAt=0;a.protectedUntil=now+1;this.social.feed(room,{kind:'revive',killer:reviver.profile.nick,victim:a.profile.nick,killer_id:reviver.id,victim_id:a.id});}
          else if(now>=a.downedUntil)this.eliminate(a,room.members.get(a.downedBy),now,'');
        }
      }
      if(room.game_mode==='zombies'&&room.started&&!room.finished&&[...room.members.values()].every(a=>!a.alive&&(a.respawnsUsed||0)>=2))this.finishZombies(room,now,false);
      room.pvp?.step(now);this.broadcast012(room,now);this.broadcast(room,now);this.broadcastStage(room,now);
    }
  }
}
