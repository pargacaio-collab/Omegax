import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {StageAuthority011, WEAPON_WEIGHTS, AMMO, ZOMBIE_AMMO_IDS} from './stage011.mjs';

const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const flat={height:()=>0,block:(_at,_direction,distance)=>({hit:false,distance,normal:[0,1,0]})};
function stage(mode='battle_royale',seed=1505015){
 const value=new StageAuthority011({weapons,world:flat,seed,mode,positions:[[0,0,0]]});
 value.ensurePlayer(2,{id:2,alive:true,health:100,shield:0,position:[0,0,0]});
 return value;
}
for(const mode of ['battle_royale','explore','zombies'])test(`${mode}: six equally likely categories and five balanced useful calibers without replacement`,()=>{
 const value=stage(mode),types=Object.keys(WEAPON_WEIGHTS);
 const primary=Object.fromEntries(types.map(id=>[id,0])),secondary={...primary},ammo=Object.fromEntries(ZOMBIE_AMMO_IDS.map(id=>[id,0]));
 assert.equal(types.length,6);assert.ok(types.includes('melee'));
 for(let index=0;index<60000;index++){
  const items=value.chestItems(),guns=items.filter(id=>weapons[id]);
  assert.equal(items.length,4);assert.ok(items.every(id=>value.item(id)));
  assert.equal(new Set(guns).size,guns.length);
  primary[items[0]]++;if(weapons[items[1]])secondary[items[1]]++;
  ammo[items[3]]++;
  const caliber=AMMO[items[0]]||AMMO[items[1]];
  if(caliber)assert.equal(items[3],'ammo_'+caliber);
 }
 const total=Object.values(secondary).reduce((a,b)=>a+b,0);
 for(const id of types){assert.ok(Math.abs(primary[id]-10000)<450,JSON.stringify(primary));assert.ok(Math.abs(secondary[id]-total/6)<240,JSON.stringify(secondary));}
 for(const count of Object.values(ammo))assert.ok(Math.abs(count-12000)<600,JSON.stringify(ammo));
 console.log('CHEST_BALANCE_SAMPLE',mode,JSON.stringify({primary,secondary,ammo}));
});
test('actual spawning, collection, duplicate receipt and exact counts/rarities survive the fair selection',()=>{
 const value=stage();let knifeCollected=false;
 for(let index=0;index<1200;index++){
  value.chests.get(1).opened=false;value.drops.clear();value.states.get(2).position=[0,0,0];
  const opened=value.action(2,{type:'open_chest',id:1},index*2);
  assert.equal(opened.ok,true);assert.equal(value.drops.size,4);
  const guns=[];
  for(const drop of value.drops.values()){
   assert.equal(drop.count,value.item(drop.item).drop_count);assert.equal(drop.rarity,value.item(drop.item).rarity);
   assert.ok(drop.position.every(Number.isFinite));if(weapons[drop.item])guns.push(drop.item);
  }
  assert.equal(new Set(guns).size,guns.length);assert.equal(value.action(2,{type:'open_chest',id:1},index*2).ok,false);
  if(!knifeCollected)for(const drop of value.drops.values())if(drop.item==='melee'){
   value.states.get(2).position=[...drop.position];assert.equal(value.action(2,{type:'pickup',id:drop.id},index*2+1.5).ok,true);
   knifeCollected=value.inventories.get(2).slots.some(slot=>slot.id==='melee');break;
  }
 }
 assert.ok(knifeCollected);
});
test('capacity and blocked landing plan never consume a chest or partially emit loot',()=>{
 const limited=stage('battle_royale',37);
 for(let id=1;id<=127;id++)limited.drops.set(id,{});
 const random=limited.rng;
 assert.equal(limited.action(2,{type:'open_chest',id:1},0).ok,false);
 assert.equal(limited.chests.get(1).opened,false);assert.equal(limited.drops.size,127);assert.equal(limited.rng,random);
 const blocked=stage('battle_royale',37);blocked.chestDropPositions=()=>null;
 const before=blocked.rng;
 assert.equal(blocked.action(2,{type:'open_chest',id:1},0).ok,false);
 assert.equal(blocked.chests.get(1).opened,false);assert.equal(blocked.drops.size,0);assert.equal(blocked.rng,before);
});
