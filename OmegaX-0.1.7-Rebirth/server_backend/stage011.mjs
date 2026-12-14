import {readFileSync} from 'node:fs';
import {coastContains} from './coastline012.mjs';
// Authoritative Stage 1 domain; no client supplies health, damage or loot results.
export const ZOMBIE_AMMO_DROP_CHANCE=.62;
// 0.2.0: zumbi corrompido (Floresta Corrompida, Battle Royale) larga munição com esta chance.
export const CORRUPTED_AMMO_DROP_CHANCE=.55;
export const ZOMBIE_AMMO_IDS=['ammo_light','ammo_medium','ammo_shells','ammo_heavy','ammo_belt'];
export const AMMO = {rifle:'medium',smg:'light',shotgun:'shells',sniper:'heavy',heavy:'belt',dmr:'medium',tactical_shotgun:'shells',compact_smg:'light'};
export const RARITIES = {melee:'common',rifle:'uncommon',smg:'rare',shotgun:'epic',sniper:'legendary',heavy:'epic',dmr:'epic',tactical_shotgun:'rare',compact_smg:'uncommon'};
export const ITEMS = {
  mini_shield:{kind:'consumable',rarity:'rare',stack:6,duration:2,shield:25,limit:50,drop_count:3},
  big_shield:{kind:'consumable',rarity:'rare',stack:3,duration:5,shield:50,limit:100,drop_count:1},
  medkit:{kind:'consumable',rarity:'rare',stack:3,duration:8,health:100,drop_count:1},
  grenade:{kind:'grenade',rarity:'uncommon',stack:6,fuse:3,radius:7.5,damage:100,drop_count:2},
  // 0.1.9: Granada de Impulso, sem dano; lança quem estiver no raio.
  impulse_grenade:{kind:'grenade',rarity:'rare',stack:4,fuse:1.2,radius:6,damage:0,impulse:17,drop_count:2},
  ammo_light:{kind:'ammo',rarity:'common',caliber:'light',stack:500,drop_count:40},
  ammo_medium:{kind:'ammo',rarity:'common',caliber:'medium',stack:500,drop_count:30},
  ammo_shells:{kind:'ammo',rarity:'common',caliber:'shells',stack:100,drop_count:8},
  ammo_heavy:{kind:'ammo',rarity:'common',caliber:'heavy',stack:100,drop_count:5},
  ammo_belt:{kind:'ammo',rarity:'common',caliber:'belt',stack:500,drop_count:40}
};
const RESERVES={light:105,medium:90,shells:18,heavy:10,belt:120};
const FALLBACK=[[5,0,-42],[-65,0,-40],[-119,0,-102],[122,0,-30],[158,0,-13],[-104,0,126],[85,0,142],[-150,0,23],[139,0,-90],[32,0,18],[-32,0,24],[26,0,-14]];
export const WEAPON_WEIGHTS=Object.freeze({rifle:1,smg:1,shotgun:1,sniper:1,heavy:1,melee:1,dmr:1,tactical_shotgun:1,compact_smg:1});
export const GRENADE_IDS=Object.freeze(['grenade','impulse_grenade']);
export const CONSUMABLE_WEIGHTS=Object.freeze({mini_shield:3,big_shield:2,medkit:2,grenade:2,impulse_grenade:1.5});
const WEAPONS=WEAPON_WEIGHTS;
const LOOT_BOUNDS=JSON.parse(readFileSync(new URL('./loot_ground_bounds_015.json',import.meta.url),'utf8')).items;
const CHEST_POINTS=JSON.parse(readFileSync(new URL('./chest_points_012.json',import.meta.url),'utf8'));
const CAPS={light:500,medium:500,belt:500,shells:100,heavy:100};
const WEIGHTS={rifle:4.3,smg:4.3,shotgun:4.3,sniper:4.3,heavy:4.3,melee:4.3,dmr:4.3,tactical_shotgun:4.3,compact_smg:4.3,mini_shield:20,big_shield:12,medkit:12,grenade:15,impulse_grenade:8};
export const FIXED_CHEST_ANCHORS = Object.freeze({
 '1_1':[[-30,-18],[38,-12],[0,70]],'2_1':[[150,-12],[224,25]],
 '2_2':[[135,105],[190,175]],'1_2':[[12,216],[-26,145]],
 '0_2':[[-138,112],[-194,178]],'0_1':[[-150,8],[-224,-22]],
 '0_0':[[-144,-118],[-194,-180]],'1_0':[[-15,-148],[25,-222]],
 '2_0':[[143,-118],[191,-182]]
});
const regionFor = p => Math.hypot(p[0],p[2])<90 ? '1_1' : ['2_1','2_2','1_2','0_2','0_1','0_0','1_0','2_0'][Math.floor(((Math.atan2(p[2],p[0])+Math.PI/8)%(Math.PI*2)+Math.PI*2)%(Math.PI*2)/(Math.PI/4))];
export function selectFixedChests(candidates) {
 const selected=[],houses=new Set();
 for(const candidate of candidates){
  if(candidate.kind==='custom'||candidate.kind==='poi'){selected.push(candidate);continue;}
  if(candidate.kind!=='house'||houses.has(candidate.house_id||0))continue;
  houses.add(candidate.house_id||0);selected.push(candidate);
 }
 for(const [region,anchors]of Object.entries(FIXED_CHEST_ANCHORS))for(const anchor of anchors){
  let best=null,nearest=Infinity;
  for(const candidate of candidates){
   if(candidate.kind==='house'||candidate.kind==='custom'||candidate.kind==='poi'||candidate.region!==region)continue;
   if(selected.some(other=>distance(candidate.position,other.position)<24))continue;
   const score=(candidate.position[0]-anchor[0])**2+(candidate.position[2]-anchor[1])**2;
   if(score<nearest){nearest=score;best=candidate;}
  }
  if(best)selected.push(best);
 }
 // 0.1.9: 28 + os baús fixos dos 6 locais novos (mesmo limite de LootLayout012.TOTAL_MAX).
 return (selected.length?selected:candidates).slice(0,40);
}
const copy=x=>structuredClone(x), finite=p=>Array.isArray(p)&&p.length===3&&p.every(Number.isFinite);
const distance=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]));
const integer=x=>Number.isSafeInteger(x)?x:-999;
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x));
const plus=(a,b)=>a.map((v,i)=>v+b[i]);
const norm=v=>{const size=Math.hypot(...v);return v.map(n=>n/(size||1));};
const fail=error=>({ok:false,error,events:[]});
export class StageAuthority011 {
  constructor({weapons,world,seed=0,mode='explore',positions=null}={}) {
    this.weapons=weapons;this.world=world;this.seed=seed>>>0;this.rng=this.seed||0x9e3779b9;this.mode=mode;
    this.chests=new Map();this.drops=new Map();this.grenades=new Map();this.inventories=new Map();this.states=new Map();this.actions=new Map();
    this.revision=0;this.nextDrop=1;this.nextGrenade=1;this.now=0;this.waveReceipts=new Set();this.eliminationReceipts=new Map();
    const candidates = positions === null ? (world?.lootCandidates?.length ? world.lootCandidates : CHEST_POINTS) : positions.map(position => ({position,kind:'custom'}));
    const valid = candidates.map((candidate,index) => ({...candidate,id:index+1,position:[...candidate.position],region:candidate.region??regionFor(candidate.position),yaw:Number(candidate.yaw)||0}))
      .filter(candidate=>finite(candidate.position)&&Math.abs(candidate.position[0])<=280&&Math.abs(candidate.position[2])<=280);
    for (const candidate of selectFixedChests(valid)) this.chests.set(candidate.id,{...copy(candidate),position:[candidate.position[0],candidate.indoor?candidate.position[1]:this.height(candidate.position[0],candidate.position[2],candidate.position[1]),candidate.position[2]],opened:false});
  }
  random(){let x=this.rng;x^=x<<13;x^=x>>>17;x^=x<<5;this.rng=x>>>0;return this.rng/4294967296;}
  height(x,z,fallback=0){const h=this.world?.height(x,z);return Number.isFinite(h)?h:fallback;}
  item(id){if(Object.hasOwn(this.weapons,id))return {...this.weapons[id],kind:'weapon',stack:1,rarity:RARITIES[id],drop_count:1,caliber:AMMO[id]||''};return Object.hasOwn(ITEMS,id)?ITEMS[id]:null;}
  stack(id,count=1,magazine,rarity){const item=this.item(id);if(!item||count<=0)return {};const s={id,count:clamp(Math.floor(count),1,item.stack),rarity:rarity??item.rarity};if(item.kind==='weapon')s.magazine=Number.isFinite(magazine)?clamp(Math.floor(magazine),0,item.capacity):item.capacity;return s;}
  ensurePlayer(id,state){if(!this.inventories.has(id)){const inventory=this.mode==='battle_royale'?{slots:Array.from({length:6},()=>({})),reserves:{light:0,medium:0,shells:0,heavy:0,belt:0},selected:0}:{slots:[this.stack('melee'),this.stack('rifle'),{},{},{},{}],reserves:{...RESERVES},selected:1};if(this.mode!=='battle_royale')inventory.slots[0].permanent_tool=true;this.inventories.set(id,inventory);}if(state){state.shield??=0;state.damage_revision??=0;this.states.set(id,state);}}
  removePlayer(id){this.inventories.delete(id);this.states.delete(id);this.actions.delete(id);this.eliminationReceipts.delete(id);}
  hasWeapon(id,weapon){return (weapon==='melee'&&this.mode!=='battle_royale')||!!this.inventories.get(id)?.slots.some(s=>s.id===weapon);}
  takeAmmo(id,weapon,needed){const inventory=this.inventories.get(id),caliber=AMMO[weapon];if(!inventory||!caliber||needed<=0)return 0;const amount=Math.min(needed,inventory.reserves[caliber]||0);inventory.reserves[caliber]-=amount;if(amount)this.revision++;return amount;}
  canUse(id,a){const item=ITEMS[id];return item?.kind==='consumable'&&a.health>0&&(Object.hasOwn(item,'health')?a.health<100:a.shield<item.limit);}
  success(events=[]){this.revision++;return {ok:true,events};}
  addItem(inventory,stack,preferred=-1){
    const item=this.item(stack.id);if(!item||stack.count<=0)return {accepted:0,remaining:stack.count,dropped:{}};
    let remaining=stack.count,dropped={};const original=remaining;
    if(item.kind==='ammo'){const count=Math.min(remaining,Math.max(0,item.stack-inventory.reserves[item.caliber]));inventory.reserves[item.caliber]+=count;return {accepted:count,remaining:remaining-count,dropped};}
    if(item.stack>1)for(const slot of inventory.slots){if(slot.id!==stack.id||(slot.rarity??item.rarity)!==(stack.rarity??item.rarity))continue;const count=Math.min(remaining,item.stack-slot.count);slot.count+=count;remaining-=count;if(!remaining)break;}
    for(let index=0;index<6&&remaining;index++){if(inventory.slots[index].id)continue;const count=Math.min(remaining,item.stack);inventory.slots[index]=this.stack(stack.id,count,stack.magazine,stack.rarity);remaining-=count;}
    if(remaining&&preferred>=0&&preferred<6&&!inventory.slots[preferred].permanent_tool){dropped=copy(inventory.slots[preferred]);const count=Math.min(remaining,item.stack);inventory.slots[preferred]=this.stack(stack.id,count,stack.magazine,stack.rarity);remaining-=count;}
    return {accepted:original-remaining,remaining,dropped};
  }
  remove(inventory,slot,count=1){if(!inventory.slots[slot]?.id||count<=0)return {};const item=copy(inventory.slots[slot]);item.count=Math.min(count,item.count);inventory.slots[slot].count-=item.count;if(inventory.slots[slot].count<=0)inventory.slots[slot]={};return item;}
  spawnDrop(stack,position,now,origin,surfaceResolved=false){if(!stack.id||this.drops.size>=128||!finite(position))return;
    const grounded=[...position],base=this.height(position[0],position[2],position[1]),top=position[1]+.25,bottom=Math.min(base-.4,top-.01),range=top-bottom;
    const hit=surfaceResolved?null:this.world.block([position[0],top,position[2]],[0,-1,0],range);
    if(!surfaceResolved)grounded[1]=(hit?.hit&&hit.normal?.[1]>.45&&hit.distance<range-.001?Math.max(base,top-hit.distance):base)+.025;
    const id=this.nextDrop++;this.drops.set(id,{id,item:stack.id,count:stack.count,rarity:stack.rarity,position:grounded,origin:finite(origin)?[...origin]:[...grounded],born:now,...(stack.magazine!==undefined?{magazine:stack.magazine}:{})});return id;}

  lootFootprint(item,id,position,padding=.06){
    const size=LOOT_BOUNDS[item]?.size||[.3,.3,.3],yaw=id*1.7,c=Math.cos(yaw),s=Math.sin(yaw);
    return {position,right:[c,0,-s],back:[s,0,c],half:[size[0]*.5+padding,size[2]*.5+padding],height:size[1]};
  }
  lootOverlaps(a,b){
    const delta=b.position.map((v,i)=>v-a.position[i]),dot=(v,w)=>v.reduce((sum,n,i)=>sum+n*w[i],0);
    if(delta[1]>=a.height+.12||-delta[1]>=b.height+.12)return false;
    for(const axis of [a.right,a.back,b.right,b.back]){
      const ra=Math.abs(dot(axis,a.right))*a.half[0]+Math.abs(dot(axis,a.back))*a.half[1];
      const rb=Math.abs(dot(axis,b.right))*b.half[0]+Math.abs(dot(axis,b.back))*b.half[1];
      if(Math.abs(dot(delta,axis))>=ra+rb)return false;
    }
    return true;
  }
  chestDropPositions(chest,chosen){
    const occupied=[];
    for(const drop of this.drops.values())if(distance(drop.position,chest.position)<6)occupied.push(this.lootFootprint(drop.item,drop.id,drop.position));
    for(const other of this.chests.values()){
      if(distance(other.position,chest.position)>6)continue;
      const yaw=other.yaw||0,c=Math.cos(yaw),s=Math.sin(yaw);
      occupied.push({position:other.position,right:[c,0,-s],back:[s,0,c],half:[.57,.43],height:.8});
    }
    const order=chosen.map((_,i)=>i).sort((a,b)=>{const x=LOOT_BOUNDS[chosen[a]].size,y=LOOT_BOUNDS[chosen[b]].size;return y[0]*y[2]-x[0]*x[2];});
    const planned=Array(chosen.length),directions=[];let budget=1600;
    const pack=depth=>{
      if(depth===order.length)return true;
      const index=order[depth],indoor=chest.kind==='house',desired=indoor?-1+2*index/Math.max(1,chosen.length-1):index*Math.PI*2/chosen.length;
      for(const radius of [1.3,1.58,1.05,1.85,2.1,2.4,2.7])for(let step=0;step<48;step++){
        const offset=step===0?0:Math.ceil(step*.5)*(step%2===1?1:-1),phase=desired+offset*Math.PI*2/48;
        const yaw=(chest.yaw||0)+phase,direction=indoor?[-Math.sin(yaw),0,-Math.cos(yaw)]:[Math.cos(phase),0,Math.sin(phase)];
        if(directions.some(previous=>direction.reduce((sum,n,i)=>sum+n*previous[i],0)>Math.cos(.22)))continue;
        const at=plus(chest.position,direction.map(n=>n*radius));at[1]=this.height(at[0],at[2],at[1])+.025;
        const shape=this.lootFootprint(chosen[index],this.nextDrop+index,at);
        if(occupied.some(other=>this.lootOverlaps(shape,other)))continue;
        if(--budget<=0)return false;
        if(!this.chestLandingClear(chest,shape))continue;
        planned[index]=at;occupied.push(shape);directions.push(direction);
        if(pack(depth+1))return true;
        directions.pop();occupied.pop();
      }
      return false;
    };
    return pack(0)?planned:null;
  }
  chestLandingClear(chest,shape){
    const at=shape.position,{right,back,half,height}=shape;
    if(!finite(at)||Math.abs(at[0])>266||Math.abs(at[2])>266||Math.abs(at[1]-chest.position[1])>.75||!coastContains(at[0],at[2],.5))return false;
    const offset=(center,x,z,y=0)=>plus(center,[right[0]*x+back[0]*z,y,right[2]*x+back[2]*z]);
    for(const x of [-half[0],0,half[0]])for(const z of [-half[1],0,half[1]]){
      const sample=offset(at,x,z);
      if(Math.abs(sample[0])>266||Math.abs(sample[2])>266||!coastContains(sample[0],sample[2],.5)||Math.abs(this.height(sample[0],sample[2],at[1])+.025-at[1])>.16)return false;
    }
    for(const y of [.025,height*.5,height+.025]){
      const center=plus(at,[0,y,0]);let steps=Math.max(2,Math.ceil(half[1]*2/.12));
      for(let n=0;n<=steps;n++){const z=-half[1]+2*half[1]*n/steps;if(this.collision(offset(center,-half[0],z),offset(center,half[0],z)))return false;}
      steps=Math.max(2,Math.ceil(half[0]*2/.12));
      for(let n=0;n<=steps;n++){const x=-half[0]+2*half[0]*n/steps;if(this.collision(offset(center,x,-half[1]),offset(center,x,half[1])))return false;}
    }
    const origin=plus(chest.position,[0,.72,0]);
    for(const x of [-half[0],half[0]])for(const z of [-half[1],half[1]]){
      const corner=offset([0,0,0],x,z,height*.5);let before=plus(origin,corner);
      for(let n=1;n<=12;n++){
        const t=n/12,after=plus(origin.map((v,i)=>v+(at[i]-v)*t+(i===1?.5*10*.92*.92*t*(1-t):0)),corner);
        if(this.collision(before,after))return false;before=after;
      }
    }
    return true;
  }

  // Resolve a safe resting surface once. Drops need no server physics updates.
  dropSurface(position,from=position){
    if(!finite(position)||!finite(from))return null;
    const half=Math.min(this.world?.halfExtent??288,288)-.5;
    position=[clamp(position[0],-half,half),position[1],clamp(position[2],-half,half)];
    const probe=(x,z)=>{
      if(Math.abs(x)>half||Math.abs(z)>half||!coastContains(x,z,.5))return null;
      const base=this.height(x,z,NaN);if(!Number.isFinite(base))return null;
      const top=Math.max(base+.4,from[1]+.3),range=top-base+.4;
      const hit=this.world?.block?.([x,top,z],[0,-1,0],range);
      if(hit?.hit&&(!finite(hit.normal)||hit.normal[1]<=.45))return null;
      const y=(hit?.hit&&hit.normal?.[1]>.45&&hit.distance<range-.001?Math.max(base,top-hit.distance):base)+.025;
      if(!Number.isFinite(y)||y< -1.7)return null;
      const center=[x,y+.2,z];
      for(const direction of [[1,0,0],[-1,0,0],[0,0,1],[0,0,-1],[0,1,0]]){
        const obstruction=this.world?.block?.(center,direction,.24);
        if(obstruction?.hit&&obstruction.distance<.23)return null;
      }
      const settled=[x,y,z];
      if(Math.hypot(x-from[0],z-from[2])<4&&Math.abs(y-from[1])<2&&this.collision(plus(from,[0,.35,0]),plus(settled,[0,.35,0])))return null;
      return settled;
    };
    let result=probe(position[0],position[2]);if(result)return result;
    for(const radius of [.35,.7,1.2,2,3,5,8,12,18,26,38,54,78,110,156,220,312,440]){
      const count=Math.max(12,Math.ceil(radius*Math.PI));
      for(let n=0;n<count;n++){const angle=n*Math.PI*2/count;result=probe(position[0]+Math.cos(angle)*radius,position[2]+Math.sin(angle)*radius);if(result)return result;}
    }
    return null;
  }
  createTransferDrop(stack,position,now,origin,id,metadata={}){
    if(!this.item(stack.id)||!Number.isSafeInteger(stack.count)||stack.count<=0||!finite(position)||!Number.isFinite(now))return null;
    const grounded=this.dropSurface(position,finite(origin)?origin:position);if(!grounded)return null;
    const start=finite(origin)?[...origin]:[...grounded],gravity=14;
    const duration=clamp(.42+Math.sqrt(Math.max(0,start[1]-grounded[1])*2/gravity),.42,4.5);
    const initial_velocity=grounded.map((v,i)=>(v-start[i])/duration+(i===1?.5*gravity*duration:0));
    return {id,item:stack.id,count:stack.count,rarity:stack.rarity??this.item(stack.id).rarity,position:grounded,origin:start,born:now,duration,initial_velocity,gravity,...(stack.magazine!==undefined?{magazine:stack.magazine}:{}),...metadata};
  }
  onPlayerEliminated(id,generation,now,eliminationId=''){
    const actor=this.states.get(id),inventory=this.inventories.get(id);
    if(this.mode==='zombies'||!actor||actor.alive||!inventory||!Number.isSafeInteger(generation)||generation!==actor.generation||!Number.isFinite(now))return [];
    const receipt=this.eliminationReceipts.get(id);if(receipt&&receipt.generation>=generation)return [];
    const stacks=inventory.slots.filter(stack=>stack.id&&!stack.permanent_tool).map(copy);
    for(const [caliber,count]of Object.entries(inventory.reserves))if(count>0)stacks.push({id:'ammo_'+caliber,count,rarity:'common'});
    const anchor=this.dropSurface(actor.position);if(stacks.length&&!anchor)return [];
    const key=eliminationId||`${id}:${generation}`,pending=[];
    for(const [index,stack]of stacks.entries()){
      const angle=index*2.3999632297+(id%31)*.17,radius=.55+.18*(index%4);
      const position=plus(anchor,[Math.cos(angle)*radius,0,Math.sin(angle)*radius]);
      const drop=this.createTransferDrop(stack,position,now,plus(actor.position,[0,.8,0]),this.nextDrop+pending.length,{elimination_id:key,owner_id:id,generation});
      if(!drop)return [];pending.push(drop);
    }
    // Commit only after all entries exist. Transfer never evicts existing loot.
    for(const drop of pending)this.drops.set(drop.id,drop);
    this.nextDrop+=pending.length;inventory.slots=inventory.slots.map(stack=>stack.permanent_tool?copy(stack):{});
    for(const caliber of Object.keys(inventory.reserves))inventory.reserves[caliber]=0;
    inventory.selected=0;this.actions.delete(id);this.eliminationReceipts.set(id,{generation,elimination_id:key});this.revision++;
    return [{kind:'elimination_loot',player:id,generation,elimination_id:key,drop_ids:pending.map(drop=>drop.id)}];
  }

  pick(weights){let choice=this.random()*Object.values(weights).reduce((s,w)=>s+Math.max(0,w),0);for(const [id,w]of Object.entries(weights)){choice-=Math.max(0,w);if(choice<=0)return id;}return Object.keys(weights)[0];}
  drawWeapon(excluded=[]){const eligible=Object.keys(WEAPONS).filter(id=>!excluded.includes(id));return eligible.length?eligible[Math.floor(this.random()*eligible.length)]:'';}
  chestItems(){
    const weapon=this.drawWeapon(),weights={...WEIGHTS,...(this.mode==='zombies'?{mini_shield:15,medkit:18}:{})};
    let secondary=this.pick(weights);if(Object.hasOwn(WEAPONS,secondary))secondary=this.drawWeapon([weapon]);
    const consumable=this.pick(CONSUMABLE_WEIGHTS),caliber=AMMO[weapon]||AMMO[secondary];
    const ammo=caliber?'ammo_'+caliber:ZOMBIE_AMMO_IDS[Math.floor(this.random()*ZOMBIE_AMMO_IDS.length)];
    return [weapon,secondary,consumable,ammo];
  }
  action(id,request,now){
    if(!request||typeof request!=='object'||Array.isArray(request)||!Number.isFinite(now))return fail('Ação inválida.');
    this.now=Math.max(this.now,now);
    const a=this.states.get(id),inventory=this.inventories.get(id),type=request.type;
    if(type==='cancel_use'){const had=this.actions.has(id);this.actions.delete(id);return this.success(had?[{kind:'action_cancelled',player:id}]:[]);}
    if(!a?.alive||a.downed||!inventory)return fail('Ação indisponível neste estado.');
    const slot=integer(request.slot);
    if(type==='open_chest'){
      const chest=this.chests.get(integer(request.id));if(!chest||chest.opened)return fail('Baú indisponível.');if(distance(a.position,chest.position)>3)return fail('Aproxime-se do baú.');
      if(this.drops.size+4>128)return fail('Libere espaço para os quatro itens do baú.');
      if(this.collision(plus(a.position,[0,.9,0]),plus(chest.position,[0,.6,0])))return fail('Baú obstruído.');const randomState=this.rng;
      const chosen=this.chestItems();
      const eventId=`${this.seed}:chest:${chest.id}:${this.revision+1}`,emitted=[];
      const planned=this.chestDropPositions(chest,chosen);if(!planned){this.rng=randomState;return fail('Libere espaço no chão ao redor do baú.');}chest.opened=true;
      chosen.forEach((item,index)=>{
        const position=planned[index];
        const origin=plus(chest.position,[0,.72,0]),dropId=this.spawnDrop(this.stack(item,this.item(item).drop_count),position,now+.1,origin,true),drop=this.drops.get(dropId);
        if(!drop)return;
        drop.duration=.92;drop.gravity=10;
        drop.initial_velocity=drop.position.map((v,i)=>(v-origin[i])/.92+(i===1?4.6:0));
        drop.source_chest=chest.id;drop.source_event=eventId;emitted.push(dropId);
      });
      return this.success([{kind:'chest_opened',id:chest.id,player:id,position:[...chest.position],event_id:eventId,drop_ids:emitted,time:now}]);
    }
    if(type==='pickup'){
      const drop=this.drops.get(integer(request.id));if(!drop)return fail('Item indisponível.');if(now-drop.born<.35||distance(a.position,drop.position)>3||this.collision(plus(a.position,[0,.9,0]),plus(drop.position,[0,.15,0])))return fail('Aproxime-se do item.');
      const nextInventory=copy(inventory);
      const result=this.addItem(nextInventory,{id:drop.item,count:drop.count,magazine:drop.magazine,rarity:drop.rarity},slot);if(!result.accepted)return fail('Inventário cheio. Selecione o slot que deseja trocar.');
      let outgoing=null;if(result.dropped.id){outgoing=this.createTransferDrop(result.dropped,plus(a.position,[.6,0,.4]),now,plus(a.position,[0,1,0]),this.nextDrop);if(!outgoing)return fail('Nenhuma superfície disponível para a troca.');}
      inventory.slots=nextInventory.slots;inventory.reserves=nextInventory.reserves;inventory.selected=nextInventory.selected;
      if(!result.remaining)this.drops.delete(drop.id);else drop.count=result.remaining;
      if(outgoing){this.nextDrop++;this.drops.set(outgoing.id,outgoing);}
      return this.success([{kind:'pickup',player:id,item:drop.item,count:result.accepted}]);
    }
    if(type==='move'){
      const from=integer(request.from),to=integer(request.to);if(this.actions.has(id)||from<0||from>=6||to<0||to>=6||from===to)return fail('Slots inválidos.');
      [inventory.slots[from],inventory.slots[to]]=[inventory.slots[to],inventory.slots[from]];if(inventory.selected===from)inventory.selected=to;else if(inventory.selected===to)inventory.selected=from;return this.success();
    }
    if(type==='drop'){
      if(slot<0||slot>=6||!inventory.slots[slot].id||inventory.slots[slot].permanent_tool||this.drops.size>=128)return fail('Slot indisponível.');
      this.actions.delete(id);const item=this.remove(inventory,slot,inventory.slots[slot].count),p=plus(a.position,[.65,0,.55]);p[1]=this.height(p[0],p[2],p[1])+.16;this.spawnDrop(item,p,now,plus(a.position,[0,1,0]));return this.success([{kind:'drop',player:id,item:item.id}]);
    }
    if(type==='select'){if(slot<0||slot>=6||!inventory.slots[slot].id)return fail('Slot vazio.');this.actions.delete(id);inventory.selected=slot;return this.success();}
    if(type==='use'){
      if(this.actions.has(id)||slot<0||slot>=6||!this.canUse(inventory.slots[slot].id,a))return fail('Este item não pode ser usado agora.');
      const item=inventory.slots[slot].id,duration=ITEMS[item].duration;this.actions.set(id,{kind:'consume',item,slot,started:now,duration,damage_revision:a.damage_revision,position:[...a.position]});return this.success([{kind:'consume_started',player:id,item,duration}]);
    }
    if(type==='throw_grenade'){
      const direction=request.direction,index=this.grenadeSlot(inventory,request.item);if(index<0||this.grenades.size>=32||!finite(direction)||Math.hypot(...direction)<Math.sqrt(.5)||Math.hypot(...direction)>Math.sqrt(2))return fail('Granada indisponível.');
      const ray=norm(direction),origin=plus(a.position,[0,1.35,0]);let target=plus(origin,ray.map(v=>v*.6));const hit=this.collision(origin,target);if(hit)target=plus(hit.position,ray.map(v=>v*-.12));
      const item=inventory.slots[index].id;this.remove(inventory,index);this.actions.delete(id);const grenade=this.nextGrenade++;this.grenades.set(grenade,{id:grenade,owner:id,item,position:target,velocity:plus(ray.map(v=>v*13),[0,4.5,0]),explode_at:now+ITEMS[item].fuse});return this.success([{kind:'grenade_thrown',id:grenade,owner:id,item,position:[...target]}]);
    }
    return fail('Ação desconhecida.');
  }
  // Qual granada: a pedida, a selecionada ou a primeira comum/de impulso.
  grenadeSlot(inventory,wanted){if(GRENADE_IDS.includes(wanted)){const exact=inventory.slots.findIndex(s=>s.id===wanted);if(exact>=0)return exact;}if(GRENADE_IDS.includes(inventory.slots[inventory.selected]?.id))return inventory.selected;for(const item of GRENADE_IDS){const slot=inventory.slots.findIndex(s=>s.id===item);if(slot>=0)return slot;}return -1;}
  collision(from,to){const difference=to.map((v,i)=>v-from[i]),size=Math.hypot(...difference);if(size<1e-6)return null;const direction=difference.map(v=>v/size),hit=this.world.block(from,direction,size);return hit?.hit&&hit.distance<size?{position:plus(from,direction.map(v=>v*hit.distance)),normal:hit.normal}:null;}
  step(delta,now){
    if(!Number.isFinite(delta)||delta<0||!Number.isFinite(now))return [];this.now=now;const events=[];
    for(const [id,use]of this.actions){const a=this.states.get(id),inventory=this.inventories.get(id);if(!a?.alive||a.downed||a.damage_revision!==use.damage_revision||distance(a.position,use.position)>.65||inventory?.slots[use.slot]?.id!==use.item){this.actions.delete(id);events.push({kind:'action_cancelled',player:id});this.revision++;continue;}if(now<use.started+use.duration)continue;
      if(this.canUse(use.item,a)){const item=ITEMS[use.item];if(item.health)a.health=100;else a.shield=Math.min(item.limit,a.shield+item.shield);this.remove(inventory,use.slot);events.push({kind:'consume_completed',player:id,item:use.item,health:a.health,shield:a.shield});}this.actions.delete(id);this.revision++;
    }
    const elapsed=Math.min(delta,.25),steps=Math.max(1,Math.ceil(elapsed/.025)),dt=elapsed/steps;
    for(const [id,g]of this.grenades){for(let step=0;step<steps;step++){g.velocity[1]-=14*dt;const before=g.position,after=plus(before,g.velocity.map(v=>v*dt)),hit=this.collision(before,after);if(hit){const n=norm(hit.normal),dot=g.velocity.reduce((s,v,i)=>s+v*n[i],0);g.position=plus(hit.position,n.map(v=>v*.1));g.velocity=g.velocity.map((v,i)=>(v-2*dot*n[i])*.48);}else{const floor=this.height(after[0],after[2],-1000)+.1;if(after[1]<=floor){after[1]=floor;g.velocity[1]=Math.abs(g.velocity[1])*.42;g.velocity[0]*=.8;g.velocity[2]*=.8;if(Math.abs(g.velocity[1])<.35)g.velocity[1]=0;}g.position=after;}}
      if(now>=g.explode_at){events.push(g.item==='impulse_grenade'?{kind:'explosion',id,owner:g.owner,item:'impulse_grenade',position:[...g.position],radius:6,damage:0,impulse:17}:{kind:'explosion',id,owner:g.owner,position:[...g.position],radius:7.5,damage:100});this.grenades.delete(id);this.revision++;}
    }return events;
  }
  onZombieKilled(event,weapon='rifle',actorId=1){if(event?.corrupted){if(!event.killed||!finite(event.position)||this.random()>=CORRUPTED_AMMO_DROP_CHANCE)return;}else if(this.mode!=='zombies'||!event.killed||!finite(event.position)||this.random()>=ZOMBIE_AMMO_DROP_CHANCE)return;const ammo=ZOMBIE_AMMO_IDS[Math.min(ZOMBIE_AMMO_IDS.length-1,Math.floor(this.random()*ZOMBIE_AMMO_IDS.length))];this.spawnDrop(this.stack(ammo,this.item(ammo).drop_count),event.position,this.now,event.position);this.revision++;}
  onWaveCompleted(event,now,matchId=''){if(this.mode!=='zombies'||event.wave>=10)return [];const key=matchId+':'+event.wave;if(this.waveReceipts.has(key))return [];this.waveReceipts.add(key);const rewards={medium:90,light:120,shells:20,heavy:10,belt:100};for(const[id,inventory]of this.inventories){if(!this.states.get(id)?.alive)continue;for(const[caliber,amount]of Object.entries(rewards))this.addItem(inventory,{id:'ammo_'+caliber,count:amount});}if(event.wave%2===0){let remaining=8;for(const chest of this.chests.values()){if(!remaining)break;if(chest.opened&&![...this.states.values()].some(a=>a.alive&&distance(a.position,chest.position)<18)){chest.opened=false;remaining--;}}}this.revision++;return [{kind:'wave_resupply',wave:event.wave}];}
  snapshot(id){const inventory=this.inventories.get(id),a=this.states.get(id),action=copy(this.actions.get(id)||{});if(action.item){action.remaining=Math.max(0,action.started+action.duration-this.now);delete action.position;delete action.damage_revision;}return {revision:this.revision,seed:this.seed,now:this.now,inventory:copy(inventory?.slots||[]),selected:inventory?.selected||0,reserves:{...inventory?.reserves},health:a?.health??100,shield:a?.shield??0,alive:a?.alive??true,action,chests:copy([...this.chests.values()]),drops:copy([...this.drops.values()]),grenades:[...this.grenades.values()].map(g=>({...copy(g),fuse:Math.max(0,g.explode_at-this.now)}))};}
}
