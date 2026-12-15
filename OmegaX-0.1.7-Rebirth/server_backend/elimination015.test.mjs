import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION,createWorld} from './game.mjs';
import {StageAuthority011} from './stage011.mjs';
import {GLIDER_COLORS} from './social009.mjs';
import {BotNavigation012} from './bot_navigation012.mjs';
import {coastContains} from './coastline012.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function stageFixture(mode='battle_royale',world=flat){
 const stage=new StageAuthority011({weapons:data.weapons,world,mode,positions:[],seed:15});
 const actor={id:2,generation:3,alive:true,health:100,position:[0,.05,0],damage_revision:0};stage.ensurePlayer(2,actor);
 return {stage,actor,inventory:stage.inventories.get(2)};
}
function load(stage,inventory){
 inventory.slots=[stage.stack('rifle',1,7,'epic'),stage.stack('rifle',1,19),stage.stack('melee'),stage.stack('mini_shield',5),stage.stack('grenade',4),stage.stack('medkit',2)];
 inventory.reserves={light:499,medium:437,shells:87,heavy:93,belt:321};inventory.selected=0;
}
function signature(stacks){return stacks.map(s=>JSON.stringify({id:s.item??s.id,count:s.count,rarity:s.rarity,...(s.magazine!==undefined?{magazine:s.magazine}:{})})).sort();}
function setup(mode='explore',bots=0){
 const game=new GameService({weapons:data.weapons,world:flat}),out=new Map();let owner=0,code='';
 function join(nick,profile={}){const id=game.connect(m=>out.get(id)?.push(structuredClone(m)),0);out.set(id,[]);game.receive(id,{type:'hello',action:owner?'join':'create',code,version:VERSION,game_mode:mode,battle_options:{bot_count:bots},profile:{nick,...profile}},0);owner||=id;code=game.roomFor(owner).code;return id;}
 return {game,out,join,start(){startLoaded(game,owner,1);return game.roomFor(owner);}};
}

test('015 elimination conserves every exact slot and all reserves beyond the normal drop cap, once per generation',()=>{
 const {stage,actor,inventory}=stageFixture();load(stage,inventory);
 const expected=[...structuredClone(inventory.slots),...Object.entries(inventory.reserves).map(([key,count])=>({id:'ammo_'+key,count,rarity:'common'}))];
 for(let n=0;n<128;n++)stage.spawnDrop(stage.stack('grenade',1),[15,0,15],0);
 actor.alive=false;assert.equal(stage.onPlayerEliminated(2,3,10,'life_3').length,1);
 const drops=[...stage.drops.values()].filter(d=>d.elimination_id==='life_3');assert.equal(drops.length,11);assert.deepEqual(signature(drops),signature(expected));
 assert.equal(stage.drops.size,139);assert.ok(inventory.slots.every(s=>!s.id));assert.ok(Object.values(inventory.reserves).every(n=>n===0));
 assert.deepEqual(stage.onPlayerEliminated(2,3,11,'different_event_same_life'),[]);assert.equal(stage.drops.size,139);
 actor.generation=4;actor.alive=true;inventory.slots[0]=stage.stack('sniper',1,2);assert.deepEqual(stage.onPlayerEliminated(2,4,12),[]);
 actor.alive=false;assert.equal(stage.onPlayerEliminated(2,4,13,'life_4').length,1);assert.equal(stage.drops.size,140);assert.equal(stage.eliminationReceipts.size,1);
});

test('015 failed construction leaves the complete inventory, prior world drops and receipt untouched',()=>{
 const {stage,actor,inventory}=stageFixture();load(stage,inventory);actor.alive=false;
 const before=structuredClone(inventory),create=stage.createTransferDrop.bind(stage);let count=0;
 stage.createTransferDrop=(...args)=>++count===4?null:create(...args);
 assert.deepEqual(stage.onPlayerEliminated(2,3,10),[]);assert.deepEqual(inventory,before);assert.equal(stage.drops.size,0);assert.equal(stage.nextDrop,1);assert.equal(stage.eliminationReceipts.size,0);
 stage.createTransferDrop=create;assert.equal(stage.onPlayerEliminated(2,3,10).length,1);assert.equal(stage.drops.size,11);
});

test('015 partial ammunition and stack pickup retain exact remainders and sequential rival claims cannot duplicate',()=>{
 const {stage,actor,inventory}=stageFixture();inventory.reserves.medium=497;
 stage.ensurePlayer(3,{id:3,generation:0,alive:true,health:100,position:[0,.05,0]});
 stage.spawnDrop({id:'ammo_medium',count:30,rarity:'common'},[0,0,0],0);const ammo=[...stage.drops.values()][0];
 assert.equal(stage.action(2,{type:'pickup',id:ammo.id},2).ok,true);assert.equal(inventory.reserves.medium,500);assert.equal(stage.drops.get(ammo.id).count,27);
 assert.equal(stage.action(3,{type:'pickup',id:ammo.id},2).ok,true);assert.equal(stage.inventories.get(3).reserves.medium,27);assert.equal(stage.action(2,{type:'pickup',id:ammo.id},2).ok,false);
 inventory.slots=[stage.stack('mini_shield',5),...Array.from({length:5},()=>stage.stack('rifle',1,3))];
 stage.spawnDrop(stage.stack('mini_shield',4),[0,0,0],0);const mini=[...stage.drops.values()][0];
 assert.equal(stage.action(2,{type:'pickup',id:mini.id},3).ok,true);assert.equal(inventory.slots[0].count,6);assert.equal(stage.drops.get(mini.id).count,3);
});

test('015 full inventory swap preserves both loaded magazines and rarities when the world is full',()=>{
 const {stage,inventory}=stageFixture();inventory.slots=Array.from({length:6},()=>stage.stack('rifle',1,7,'epic'));
 stage.spawnDrop(stage.stack('sniper',1,2,'legendary'),[0,0,0],0);const incoming=[...stage.drops.values()][0];
 for(let n=1;n<128;n++)stage.spawnDrop(stage.stack('grenade',1),[20,0,20],0);
 assert.equal(stage.action(2,{type:'pickup',id:incoming.id,slot:4},2).ok,true);assert.equal(stage.drops.size,128);
 assert.deepEqual(inventory.slots[4],stage.stack('sniper',1,2,'legendary'));
 assert.ok([...stage.drops.values()].some(d=>d.item==='rifle'&&d.magazine===7&&d.rarity==='epic'));
});

test('015 safe drops settle on real support for indoor, airborne and ocean deaths with stable ballistic snapshots',()=>{
 const world=createWorld(data),cases=[[1.249216,3.276288,-45.23779],[0,110,0],[350,-3,0]];
 for(const position of cases){const {stage,actor,inventory}=stageFixture('battle_royale',world);actor.position=position;inventory.slots[0]=stage.stack('rifle',1,13);actor.alive=false;
  assert.equal(stage.onPlayerEliminated(2,3,10).length,1);const drop=[...stage.drops.values()][0];
  assert.ok(coastContains(drop.position[0],drop.position[2],.5));assert.ok(drop.position.every(Number.isFinite));assert.ok(drop.position[1]>=world.height(drop.position[0],drop.position[2]));
  const final=drop.origin.map((v,i)=>v+drop.initial_velocity[i]*drop.duration-(i===1?.5*drop.gravity*drop.duration**2:0));assert.ok(Math.hypot(...final.map((v,i)=>v-drop.position[i]))<1e-7);
  const before=structuredClone(stage.snapshot(2).drops);stage.step(.1,100);assert.deepEqual(stage.snapshot(2).drops,before);
 }
});

test('015 centralized human and bot elimination syncs the selected magazine and keeps PvP results independent',()=>{
 for(const mode of ['pvp','battle_royale']){const s=setup(mode,mode==='battle_royale'?1:0),a=s.join('Alpha'),b=mode==='pvp'?s.join('Bravo'):null,room=s.start();
  const victim=mode==='pvp'?s.game.actor(b):[...room.members.values()].find(a=>a.bot),inv=room.stage.inventories.get(victim.id);load(room.stage,inv);victim.weapon_id='rifle';victim.magazines.rifle=4;victim.protectedUntil=0;
  s.game.damageHealth(victim,100,5,'storm');assert.equal(victim.alive,false);assert.ok(inv.slots.every(s=>!s.id));
  const drops=[...room.stage.drops.values()].filter(d=>d.owner_id===victim.id);assert.equal(drops.length,11);assert.equal(drops.find(d=>d.item==='rifle'&&d.rarity==='epic').magazine,4);
  s.game.eliminate(victim,s.game.actor(a),6,'rifle');assert.equal([...room.stage.drops.values()].filter(d=>d.owner_id===victim.id).length,11);
  if(mode==='pvp'){room.pvp.step(7);assert.equal(room.finished,true);assert.equal(room.pvp.resultFor(a).won,true);}else assert.equal(room.battle.snapshot(7).participants.find(p=>p.id===victim.id).flight_state,'eliminated');
 }
});

test('015 late join gets identical surviving world loot and exploration respawn restores a usable starter loadout',()=>{
 const s=setup(),a=s.join('Alpha'),room=s.start(),actor=s.game.actor(a);load(room.stage,room.stage.inventories.get(a));s.game.fatal(actor,2,'test');
 const drops=structuredClone(room.stage.snapshot(a).drops),b=s.join('Bravo');assert.deepEqual(s.out.get(b).find(m=>m.type==='joined').stage.drops,drops);
 assert.equal(s.game.respawn(actor,6),true);assert.equal(actor.weapon_id,'rifle');assert.equal(room.stage.hasWeapon(a,'rifle'),true);assert.deepEqual(room.stage.snapshot(a).drops,drops);
});

test('015 zombies retain human inventory, exact enemy RNG loot and unchanged wave resupply',()=>{
 const {stage,actor,inventory}=stageFixture('zombies');load(stage,inventory);actor.alive=false;const before=structuredClone(inventory);
 assert.deepEqual(stage.onPlayerEliminated(2,3,10),[]);assert.deepEqual(inventory,before);assert.equal(stage.drops.size,0);
 const rolls=[.61,.999];stage.random=()=>rolls.shift();stage.now=12;stage.onZombieKilled({killed:true,position:[0,0,0]});assert.deepEqual([...stage.drops.values()].map(d=>[d.item,d.count]),[['ammo_belt',40]]);
 stage.random=()=>.62;stage.onZombieKilled({killed:true,position:[0,0,0]});assert.equal(stage.drops.size,1);
});

test('015 glider palette defaults old profiles, validates changes and survives authoritative battle snapshots',()=>{
 const s=setup('battle_royale',1),a=s.join('Alpha');assert.equal(s.game.actor(a).profile.glider_color,'violet');
 for(const color of GLIDER_COLORS){assert.equal(s.game.social.profile(s.game.actor(a),{glider_color:color}),'');assert.equal(s.game.actor(a).profile.glider_color,color);}
 assert.ok(s.game.social.profile(s.game.actor(a),{glider_color:'injected'}));assert.equal(s.game.actor(a).profile.glider_color,'prism');
 const room=s.start();assert.equal(room.battle.snapshot(2).participants.find(p=>p.id===a).glider_color,'prism');
 assert.ok([...room.members.values()].filter(a=>a.bot).every(a=>a.profile.glider_color==='violet'));assert.equal(room.stage.snapshot(a).drops.length,0);
});

test('015 malformed navigation input and corrupted edge weights terminate without an open-set loop',()=>{
 const nav=new BotNavigation012(flat);assert.deepEqual(nav.path([NaN,0,0],[0,0,0]),[]);assert.deepEqual(nav.path([0,0,0],[Infinity,0,0]),[]);
 nav.built=true;nav.points=[[1,0,0],[2,0,0]];nav.edges=[[{id:1,d:NaN}],[{id:0,d:-1}]];
 nav.clear=(from,to)=>from[0]===to[0]||Math.abs(from[0]-to[0])===1;
 assert.deepEqual(nav.path([0,0,0],[3,0,0]),[]);
});

test('015 25 bots use live inventories without serializing per-bot stage snapshots',()=>{
 const s=setup('battle_royale',25),a=s.join('Alpha'),room=s.start(),snapshot=room.stage.snapshot.bind(room.stage);let calls=0;
 room.stage.snapshot=(id)=>{calls++;return snapshot(id);};s.game.broadcastStage(room,2,true);
 assert.equal(calls,1);assert.equal(room.stage.inventories.size,26);assert.equal(room.stage.states.size,26);assert.equal(s.game.actor(a).alive,true);
});
