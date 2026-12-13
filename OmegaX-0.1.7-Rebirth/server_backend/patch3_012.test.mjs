import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createWorld,GameService,VERSION} from './game.mjs';
import {StageAuthority011,ZOMBIE_AMMO_IDS,ZOMBIE_AMMO_DROP_CHANCE} from './stage011.mjs';
import {flightVelocity012} from './battle012.mjs';
import {coastRadius,coastDistance,coastContains,oceanFatal} from './coastline012.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
const dist=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]));
function setup(world=flat){
 const game=new GameService({weapons:data.weapons,world});const human=game.connect(()=>{},0);
 game.receive(human,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'Patch3',skin:'kuro'}},0);
 const room=game.roomFor(human);startLoaded(game,human,1);
 const bot=[...room.members.values()].find(a=>a.bot),actor=room.battle.actors.get(bot.id);
 actor.flight_state='ground';bot.position=[0,.05,0];bot.protectedUntil=0;
 return {game,room,bot,actor,human,battle:room.battle};
}
test('Patch3 each ammo caliber has the same independent chance and death-height drops settle on ground',()=>{
 const stages=['rifle','heavy'].map(()=>new StageAuthority011({weapons:data.weapons,world:flat,seed:19013,mode:'zombies',positions:[]}));
 const counts=Object.fromEntries(ZOMBIE_AMMO_IDS.map(id=>[id,0]));let drops=0;
 for(let i=0;i<12000;i++){
  for(let n=0;n<2;n++){stages[n].drops.clear();stages[n].onZombieKilled({killed:true,position:[2,1.65,3]},n?'heavy':'rifle',1);}
  const a=[...stages[0].drops.values()][0],b=[...stages[1].drops.values()][0];assert.equal(a?.item,b?.item);
  if(a){counts[a.item]++;drops++;assert.equal(a.position[1],.025);assert.equal(a.origin[1],1.65);}
 }
 assert.equal(ZOMBIE_AMMO_DROP_CHANCE,.62);assert.ok(drops>7100&&drops<7800,JSON.stringify({counts,drops}));
 for(const count of Object.values(counts))assert.ok(Math.abs(count/drops-.2)<.025,JSON.stringify(counts));
});
test('Patch3 canonical drop positions support real platforms rather than floating at victim eye height',()=>{
 const world=createWorld({samples:2,step:20,half_extent:10,heights:[0,0,0,0],trees:[],obstacles:[{origin:[0,3.9,0],basis:[[1,0,0],[0,1,0],[0,0,1]],size:[4,.2,4]}]});
 const stage=new StageAuthority011({weapons:data.weapons,world,seed:2,positions:[]});
 stage.spawnDrop(stage.stack('ammo_light',20),[0,5.5,0],0,[0,5.5,0]);assert.ok(Math.abs([...stage.drops.values()][0].position[1]-4.025)<.001);
});
test('Patch3 airborne prediction shares slower speed, trapezoid displacement and bounded landing confirmation',()=>{
 const f=setup();assert.equal(f.battle.config.fall_speed,18);assert.equal(f.battle.config.glide_speed,3);
 const run=dt=>{let p=[0,1000,0],v=[0,-1,0];for(let i=0;i<6/dt;i++){const old=v;v=flightVelocity012(v,[1,0],i*dt>=3-1e-9,dt,f.battle.config);p=p.map((x,n)=>x+(old[n]+v[n])*.5*dt);}return {p,v};};
 const a=run(.1),b=run(1/60);assert.ok(dist(a.p,b.p)<.7);assert.ok(Math.abs(a.v[1]+3)<.001);
 f.actor.flight_state='fall';f.bot.position=[0,4,0];assert.equal(f.battle.action(f.bot.id,{type:'land',position:[0,3,0]},20).ok,false);
 f.bot.position=[0,2,0];assert.equal(f.battle.action(f.bot.id,{type:'land',position:[0,.05,0]},20).ok,true);assert.equal(f.actor.flight_state,'ground');
 assert.equal(f.battle.action(f.bot.id,{type:'land',position:[0,.05,0]},20.1).ok,true);
});
test('Patch3 bots leave all nine actual roofs through physical short falls without height teleport',()=>{
 const world=createWorld(data),f=setup(world);let maxGroundY=0,maxAirY=0,roofExits=0;
 for(const[index,floor]of data.floors.entries()){
  const x=floor.origin[0],z=floor.origin[2],ground=world.height(x,z),hit=world.block([x,ground+14,z],[0,-1,0],14);
  assert.ok(hit.hit&&hit.normal[1]>.45,`roof${index} support`);const top=ground+14-hit.distance;
  f.bot.position=[x,top+.05,z];Object.assign(f.actor,{flight_state:'ground',ground_fall:false,roofGoal:null,navGoal:null,navPath:[],navRetry:0,stuck:0,navDistance:Infinity});
  const c=Math.cos(floor.yaw),s=Math.sin(floor.yaw),localZ=-floor.size[1]*.5-8,goal=[x+s*localZ,0,z+c*localZ];goal[1]=world.height(goal[0],goal[2])+.05;
  let left=false;
  for(let tick=0;tick<500;tick++){
   const before=[...f.bot.position],air=f.actor.ground_fall;
   if(air)f.battle.shortFall(f.actor,f.bot,.1,tick*.1);else f.battle.moveBot(f.actor,f.bot,goal,.1,tick*.1);
   const dy=Math.abs(f.bot.position[1]-before[1]);if(air)maxAirY=Math.max(maxAirY,dy);else maxGroundY=Math.max(maxGroundY,dy);
   assert.ok(dy<2.45,`roof${index} verticalstep${dy}`);
   if(!f.actor.ground_fall&&f.bot.position[1]-world.height(f.bot.position[0],f.bot.position[2])<.5){left=true;break;}
  }
  assert.ok(left,`roof${index} legitimately reached floor`);roofExits++;
 }
 assert.equal(roofExits,9);assert.ok(maxGroundY<.5,`ground verticalstep ${maxGroundY}`);assert.ok(maxAirY<2.45);
 console.log('PATCH3_ROOF_STATS',JSON.stringify({roofExits,maxGroundY,maxAirY}));
});
test('Patch3 original rounded shoreline has irregular bays and identical ocean permission',()=>{
 const radii=[];for(let n=0;n<360;n++){const a=n*Math.PI/180,r=coastRadius(a);radii.push(r);const x=Math.cos(a)*r,z=Math.sin(a)*r;assert.ok(Math.abs(coastDistance(x,z))<.001);assert.equal(coastContains(Math.cos(a)*(r-12),Math.sin(a)*(r-12),10),true);assert.equal(oceanFatal([Math.cos(a)*(r+2),-2,Math.sin(a)*(r+2)]),true);assert.equal(oceanFatal([Math.cos(a)*(r-2),-2,Math.sin(a)*(r-2)]),false);}
 assert.ok(Math.max(...radii)-Math.min(...radii)>12);assert.equal(oceanFatal([0,-2,0]),false);
});


test('Patch3 unarmed melee bot still seeks a real gun and snapshot exposes current ground motion',()=>{
 const f=setup();f.battle.phase='active';f.battle.storm.stop(1);f.actor.nextThink=0;
 const inv=f.room.stage.inventories.get(f.bot.id);inv.slots[0]=f.room.stage.stack('melee',1);inv.selected=0;f.bot.weapon_id='melee';
 f.room.stage.chests.clear();f.room.stage.drops.clear();f.room.stage.spawnDrop(f.room.stage.stack('rifle',1),[7,0,0],0,[7,0,0]);
 const drop=[...f.room.stage.drops.values()][0];f.battle.bot(f.actor,f.bot,.1,2);
 assert.equal(f.actor.resource?.type,'pickup');assert.equal(f.actor.resource?.id,drop.id);assert.ok(f.bot.position[0]>0,'melee-only actor walks towards actual gun');
 const state=f.battle.snapshot(2).participants.find(p=>p.id===f.bot.id);assert.equal(state.motion,2);
});
