import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {StageAuthority011,selectFixedChests} from './stage011.mjs';
import {createWorld} from './game.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))),world=createWorld(data);
const make=seed=>new StageAuthority011({world,weapons:data.weapons,mode:'battle_royale',seed});
test('28 permanent chest positions, exactly one per house, independent of loot seed',()=>{
 // 0.1.9: 28 baús originais + 11 dos novos locais do mapa (kind 'poi').
 const baseline=[...make(1).chests.values()];assert.equal(baseline.length,39);assert.equal(baseline.filter(c=>c.kind==='poi').length,11);
 for(const seed of [2,3,1515,99991,2147483646])assert.deepEqual([...make(seed).chests.values()],baseline);
 const houses=new Map();for(const c of baseline.filter(c=>c.kind==='house'))houses.set(c.house_id,(houses.get(c.house_id)||0)+1);
 assert.equal(houses.size,9);assert.ok([...houses.values()].every(n=>n===1));
 assert.equal(new Set(baseline.filter(c=>c.kind!=='house'&&c.kind!=='poi').map(c=>c.region)).size,9);
 assert.ok(baseline.some(c=>c.kind==='mountain'));assert.ok(baseline.some(c=>c.kind==='forest'));
});
test('fixed native export and backend choose the same ids and chest yaw',()=>{
 const points=JSON.parse(readFileSync(new URL('./chest_points_012.json',import.meta.url)));
 assert.deepEqual(points,data.loot_candidates);
 const chosen=selectFixedChests(points.map((c,i)=>({...c,id:i+1})));
 assert.deepEqual([...make(1).chests.keys()],chosen.map(c=>c.id));
 for(const c of chosen.filter(c=>c.kind==='house'))assert.ok(Math.abs(Math.sin(2*(c.yaw-data.floors[c.house_id-1].yaw)))<1e-6);
 const native=JSON.parse(readFileSync(new URL('../docs/validacao-015-p2/chests/fixed-chests.json',import.meta.url)));
 const actual=[...make(1).chests.values()];assert.deepEqual(actual.map(c=>c.id),native.map(c=>c.id));
 for(let i=0;i<actual.length;i++)for(let a=0;a<3;a++)assert.ok(Math.abs(actual[i].position[a]-native[i].position[a])<1e-4);
});
test('opening each real indoor chest emits one synchronized ballistic launch and exact item stacks',()=>{
 const stage=make(1515);let opened=0;
 for(const chest of [...stage.chests.values()].filter(c=>c.kind==='house')){
  stage.ensurePlayer(2,{alive:true,health:100,shield:0,damage_revision:0,position:chest.approach});
  const now=50+opened,result=stage.action(2,{type:'open_chest',id:chest.id},now);assert.ok(result.ok,result.error);
  const event=result.events[0];assert.equal(event.drop_ids.length,4);assert.ok(event.event_id);assert.equal(stage.snapshot(2).now,now);
  for(const id of event.drop_ids){const d=stage.drops.get(id);assert.equal(d.source_chest,chest.id);assert.equal(d.source_event,event.event_id);assert.equal(d.duration,.92);assert.equal(d.gravity,10);assert.equal(d.born,now+.1);assert.ok(d.initial_velocity[1]>0);
   for(let i=0;i<3;i++){const end=d.origin[i]+d.initial_velocity[i]*d.duration-(i===1?.5*d.gravity*d.duration*d.duration:0);assert.ok(Math.abs(end-d.position[i])<1e-8);}
   assert.equal(d.count,stage.item(d.item).drop_count);assert.equal(d.rarity,stage.item(d.item).rarity);
  }
  assert.equal(stage.action(2,{type:'open_chest',id:chest.id},now+.1).ok,false);opened++;
 }
 assert.equal(opened,9);assert.equal(stage.drops.size,36);
});
test('positions remain fixed while chest contents remain random',()=>{
 const results=new Set();for(const seed of [17,25,139,1515,9999]){
  const s=make(seed),c=s.chests.values().next().value;s.ensurePlayer(2,{alive:true,health:100,shield:0,position:c.approach});
  assert.ok(s.action(2,{type:'open_chest',id:c.id},1).ok);results.add(JSON.stringify([...s.drops.values()].map(d=>d.item)));
 }
 assert.ok(results.size>1);
});
