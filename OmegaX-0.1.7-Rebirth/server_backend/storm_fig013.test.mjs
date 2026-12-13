import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
import {STORM_CONFIG} from './storm012.mjs';

const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const flat={height:()=>0,halfExtent:288,figs:[{id:1,position:[40,0,0]}],block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function fixture(mode='battle_royale'){
 const game=new GameService({weapons,world:flat}),messages=new Map();
 const join=(nick,code='')=>{const id=game.connect(m=>messages.get(id)?.push(m),0);messages.set(id,[]);game.receive(id,{type:'hello',action:code?'join':'create',code,version:VERSION,game_mode:mode,battle_options:{bot_count:0},profile:{nick,skin:'kuro'}},0);return id;};
 const id=join('TreeCamper'),room=game.roomFor(id),enemy=join('SafeSurvivor',room.code);
 startLoaded(game,id,1);
 for(const actor of room.members.values()){
  actor.position=actor.id===id?[40,0,0]:[0,0,0];actor.protectedUntil=9999;actor.shield=100;
  if(room.battle)room.battle.actors.get(actor.id).flight_state='ground';
 }
 game.tick(1);room.world.amounts.clear();
 return {game,room,id,enemy,actor:game.actor(id),messages};
}
function phase(f,index,center=[0,0]){
 const storm=f.room.battle.storm;
 Object.assign(storm,{state:'PAUSED',phase:index,center,currentRadius:20,nextCenter:center,nextRadius:20,until:Infinity,damageTick:0});
}
function second(f,start=1){for(let i=1;i<=4;i++)f.game.tick(start+i*.25);}

test('real room health loses the full escalating storm tick under a healthy fig, bypassing shield and protection',()=>{
 assert.deepEqual(STORM_CONFIG.damage,[2,3,5,8,12,18,24,32]);
 for(const [index,damage]of STORM_CONFIG.damage.entries()){
  const f=fixture();phase(f,index+1);f.actor.health=80;second(f);
  assert.equal(f.actor.health,80-damage,`phase ${index+1} cannot regenerate storm damage`);
  assert.equal(f.actor.shield,100);assert.equal(f.room.world.figs[0].state,'healthy');
  const hit=f.messages.get(f.id).findLast(m=>m.type==='stage_event'&&m.data.kind==='storm_damage');
  assert.equal(hit.data.health_damage,damage);assert.equal(hit.data.shield_damage,0);
 }
});

test('camping under a healthy fig in the first storm phase ends in authoritative elimination',()=>{
 const f=fixture();phase(f,1);f.actor.health=20;
 for(let i=1;i<=40;i++)f.game.tick(1+i*.25);
 assert.equal(f.actor.health,0);assert.equal(f.actor.alive,false);
 assert.equal(f.room.world.figs[0].state,'healthy');
 assert.equal(f.room.battle.phase,'finished');assert.equal(f.game.actor(f.enemy).alive,true);
});

test('fig regeneration remains 2HP/s in safe BR, BR grace and modes without a storm',()=>{
 for(const mode of ['battle_royale','explore','zombies','pvp']){
  const f=fixture(mode);if(f.room.battle)phase(f,1,[40,0]);
  f.actor.health=50;second(f);assert.equal(f.actor.health,52,mode);assert.equal(f.actor.shield,100);
 }
 const grace=fixture();grace.actor.health=50;second(grace);assert.equal(grace.actor.health,52);
});

test('client claims cannot disable storm damage or grant fig regeneration outside the circle',()=>{
 const f=fixture();phase(f,4);f.actor.health=80;
 f.game.receive(f.id,{type:'storm_state',data:{enabled:false,radius:9999,damage_per_second:0}},1.1);
 f.game.receive(f.id,{type:'set_storm',radius:9999,damage:[0]},1.1);
 f.game.receive(f.id,{type:'battle_action',action:{type:'set_storm',radius:9999,invulnerable:true}},1.1);
 second(f);assert.equal(f.actor.health,72);assert.equal(f.room.battle.storm.currentRadius,20);
});
