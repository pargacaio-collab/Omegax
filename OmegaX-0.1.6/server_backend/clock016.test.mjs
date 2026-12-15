import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const world={height:()=>0,halfExtent:288,block:(_origin,_direction,distance)=>({distance,hit:false,normal:[0,1,0]})};
function create(mode){
 const game=new GameService({weapons,world}),messages=new Map();
 function join(nick,now=0,code=''){
  const id=game.connect(message=>messages.get(id)?.push(structuredClone(message)),now);messages.set(id,[]);
  game.receive(id,{type:'hello',action:code?'join':'create',code,version:VERSION,game_mode:mode,battle_options:{bot_count:0},profile:{nick}},now);
  return id;
 }
 const owner=join('ClockHost'),room=game.roomFor(owner),guest=join('ClockGuest',0,room.code);
 return {game,messages,join,owner,guest,room,control(id,control,now){game.receive(id,{type:'clock_control',control},now);}};
}
function approx(actual,expected){assert.ok(Math.abs(actual-expected)<1e-9,`${actual} != ${expected}`);}
for(const mode of ['explore','zombies','pvp']){
 test(`016 ${mode}: host controls exact phase, paused clock survives start, guest cannot forge`,()=>{
  const s=create(mode),{game,room,owner,guest,messages}=s;
  s.control(owner,{hours:13.25,cycle_enabled:false},5);
  assert.equal(game.clock(room,6).hours,13.25);
  assert.equal(messages.get(owner).findLast(m=>m.type==='clock').data.hours,13.25);
  assert.deepEqual(messages.get(owner).findLast(m=>m.type==='clock'),messages.get(guest).findLast(m=>m.type==='clock'));
  game.receive(owner,{type:'start_match'},10);
  assert.equal(room.started,true);
  const paused=game.clock(room,100);
  assert.equal(paused.hours,13.25);assert.equal(paused.cycle_enabled,false);assert.equal(paused.elapsed,90);
  s.control(guest,{hours:1,cycle_enabled:true},100);
  game.receive(guest,{type:'clock',data:{hours:1,cycle_enabled:true,revision:9999}},100);
  assert.deepEqual(game.clock(room,100),paused);
  s.control(owner,{cycle_enabled:true},100);
  approx(game.clock(room,125).hours,13.75);
  s.control(owner,{cycle_enabled:false},125);
  assert.equal(game.clock(room,900).hours,13.75);
  assert.equal(game.clock(room,900).elapsed,890);
  s.control(owner,{hours:23.9},900);s.control(owner,{cycle_enabled:true},1000);
  approx(game.clock(room,1010).hours,.1);
  const before=game.clock(room,1010);
  for(const control of [{},{hours:NaN},{hours:Infinity},{hours:'3'},{cycle_enabled:1},{cycle_enabled:null},{hours:3,a:1,b:2},[]]){
   s.control(owner,control,1010);assert.deepEqual(game.clock(room,1010),before);
  }
 });
}
for(const mode of ['explore','zombies']){
 test(`016 ${mode}: late join receives paused and running authoritative time`,()=>{
  const s=create(mode),{game,room,owner,messages}=s;
  game.receive(owner,{type:'start_match'},10);
  s.control(owner,{hours:6.5,cycle_enabled:false},20);
  const late=s.join('PausedArrival',100,room.code);
  assert.deepEqual(messages.get(late).findLast(m=>m.type==='joined').clock,game.clock(room,100));
  assert.equal(messages.get(late).findLast(m=>m.type==='joined').clock.hours,6.5);
  s.control(owner,{cycle_enabled:true},120);
  const running=s.join('RunningArrival',145,room.code);
  assert.deepEqual(messages.get(running).findLast(m=>m.type==='joined').clock,game.clock(room,145));
  approx(messages.get(running).findLast(m=>m.type==='joined').clock.hours,7);
 });
}
test('016 Battle Royale: host and guest controls rejected, automatic randomized clock continues',()=>{
 const s=create('battle_royale'),{game,room,owner,guest}=s;
 const before=game.clock(room,0);
 s.control(owner,{hours:12,cycle_enabled:false},0);s.control(guest,{hours:12},0);
 assert.deepEqual(game.clock(room,0),before);
 game.receive(owner,{type:'start_match'},10);
 const started=game.clock(room,10);
 assert.equal(started.cycle_enabled,true);assert.equal(started.cycle_seconds,540);
 assert.ok([0,6.5,9,13.5,17.75,20.5].includes(started.hours));
 s.control(owner,{hours:12,cycle_enabled:false},20);
 approx(game.clock(room,145).hours,(started.hours+6)%24);
 assert.equal(game.clock(room,145).cycle_enabled,true);
});
