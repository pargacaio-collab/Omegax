import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION,cycleSecondsFor} from './game.mjs';
import {StageAuthority011,WEAPON_WEIGHTS} from './stage011.mjs';
import {coastDistance} from './coastline012.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function create(mode='battle_royale') {
 const game=new GameService({weapons:data.weapons,world:flat}),out=[];
 const id=game.connect(message=>out.push(structuredClone(message)),0);
 game.receive(id,{type:'hello',action:'create',version:VERSION,game_mode:mode,battle_options:{bot_count:1},profile:{nick:'ClockUser'}},0);
 startLoaded(game,id,10);
 return {game,id,room:game.roomFor(id),out};
}
test('Patch4 BR starts once at varied periods, progresses in9min and stays shared on menu/snapshots',()=>{
 const periods=new Set(),first=[];
 for(let index=0;index<30;index++){
  const {game,room}=create(),initial=game.clock(room,10);
  periods.add(initial.initial_hours);if(index<5)first.push(initial.initial_hours);
  assert.equal(initial.cycle_seconds,540);assert.ok([0,6.5,9,13.5,17.75,20.5].includes(initial.initial_hours));
  const later=game.clock(room,145);
  assert.ok(Math.abs(later.hours-(initial.initial_hours+6)%24)<1e-7);
  assert.deepEqual(game.clock(room,145),later);
  assert.equal(game.startRoom(room,room.owner,146),false);
  assert.deepEqual(game.clock(room,145),later,'a menu/repeatedstart cannot reset the clock');
 }
 assert.ok(periods.size>=4);
 console.log('PATCH4_NODE_CLOCK_STARTS',JSON.stringify(first),'periods',JSON.stringify([...periods]));
});
test('Patch4 zombie/PVP/exploration duration and client-side time restrictions remain intact',()=>{
 for(const mode of ['explore','pvp','zombies'])assert.equal(cycleSecondsFor(mode),1200);
 const {game,room,id}=create('explore');
 const before=game.clock(room,80);
 game.receive(id,{type:'clock',hours:12,cycle_seconds:1},80);
 assert.deepEqual(game.clock(room,80),before);
});
test('Hotfix chest sample gives every firearm and knife the same chance without repeated weapon types',()=>{
 const stage=new StageAuthority011({weapons:data.weapons,world:flat,seed:4404,mode:'battle_royale',positions:[]});
 stage.ensurePlayer(2,{id:2,alive:true,health:100,shield:0,damage_revision:0,position:[0,0,0]});
 stage.chests.set(1,{id:1,position:[0,0,0],opened:false});
 const counts=Object.fromEntries(Object.keys(WEAPON_WEIGHTS).map(id=>[id,0]));
 for(let index=0;index<10000;index++){
  stage.chests.get(1).opened=false;stage.drops.clear();
  assert.equal(stage.action(2,{type:'open_chest',id:1},index).ok,true);
  assert.equal(stage.drops.size,4);
  const weapon=[...stage.drops.values()][0].item;assert.ok(data.weapons[weapon]);counts[weapon]++;
  const guns=[...stage.drops.values()].filter(drop=>data.weapons[drop.item]).map(drop=>drop.item);
  assert.equal(new Set(guns).size,guns.length);
 }
 // 0.1.9: as 3 armas novas entram com o mesmo peso (continuam equiprováveis).
 assert.deepEqual(WEAPON_WEIGHTS,{rifle:1,smg:1,shotgun:1,sniper:1,heavy:1,melee:1,dmr:1,tactical_shotgun:1,compact_smg:1});
 for(const amount of Object.values(counts))assert.ok(Math.abs(amount-10000/9)<190,JSON.stringify(counts));
 console.log('PATCH4_NODE_WEAPON_SELECTION',JSON.stringify(counts));
});

test('Patch4 two joined players receive the same liveauthoritativeclock and cannot requestlocaltime',()=>{
 const game=new GameService({weapons:data.weapons,world:flat}),messages=[[],[]];
 const a=game.connect(m=>messages[0].push(structuredClone(m)),0);
 game.receive(a,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:0},profile:{nick:'DawnA'}},0);
 const room=game.roomFor(a),b=game.connect(m=>messages[1].push(structuredClone(m)),0);
 game.receive(b,{type:'hello',action:'join',code:room.code,version:VERSION,profile:{nick:'DawnB'}},0);
 startLoaded(game,a,10);
 assert.deepEqual(messages[0].findLast(m=>m.type==='match_start').clock,messages[1].findLast(m=>m.type==='match_start').clock);
 game.tick(145);
 const before=messages[0].findLast(m=>m.type==='clock').data;
 assert.deepEqual(before,messages[1].findLast(m=>m.type==='clock').data);
 assert.equal(before.cycle_seconds,540);
 assert.equal(before.elapsed,135);
 game.receive(b,{type:'clock',hours:12,cycle_seconds:1},145);
 assert.deepEqual(game.clock(room,145),before);
});

test('Patch4 canonical props keep beach footprints open and shared figure/loot exports valid',()=>{
 assert.equal(data.props.length,323); // 0.1.9: props que caíam dentro dos novos locais do mapa saem.
 for(const record of data.props)assert.ok(coastDistance(record.position[0],record.position[2]) < -40,JSON.stringify(record));
 assert.equal(data.figs.length,6);assert.equal(data.loot_candidates.length,112); // 0.1.9: 11 baús dos novos locais; 5 candidatos antigos ficaram dentro deles.
 const points=JSON.parse(readFileSync(new URL('./chest_points_012.json',import.meta.url)));
 assert.deepEqual(points,data.loot_candidates);
});
