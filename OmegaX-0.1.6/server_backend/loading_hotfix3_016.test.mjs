import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
function setup(){
 const game=new GameService({weapons,world:{height:()=>0,block:(_o,_d,r)=>({distance:r,hit:false,normal:[0,1,0]})}}),messages=new Map();
 function connect(nick,code=''){
  const id=game.connect(m=>messages.get(id)?.push(m),0);messages.set(id,[]);
  game.receive(id,{type:'hello',action:code?'join':'create',code,version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:5},profile:{nick}},0);return id;
 }
 const host=connect('LoadHost3'),room=game.roomFor(host),guest=connect('LoadGuest3',room.code);
 game.receive(host,{type:'start_match'},1);return {game,host,guest,room,messages};
}
test('competition waits for every real participant and rejects stale readiness',()=>{
 const {game,host,guest,room,messages}=setup();
 assert.equal(room.loading,true);assert.equal(room.started,false);
 game.receive(host,{type:'world_ready',load_token:room.loadToken},2);
 game.receive(guest,{type:'world_ready',load_token:'stale'},2);
 game.tick(3);assert.equal(room.started,false);assert.equal(room.results.size,0);
 game.receive(guest,{type:'world_ready',load_token:room.loadToken},4);
 assert.equal(room.started,true);assert.equal(room.loading,false);
 assert.ok(messages.get(host).some(m=>m.type==='match_ready'));
 assert.ok(messages.get(guest).some(m=>m.type==='match_ready'));
});
test('loading disconnect cancels without victory, kill or XP',()=>{
 const {game,guest,room,messages,host}=setup();game.disconnect(guest);game.tick(3);
 assert.equal(room.loadFailed,true);assert.equal(room.started,false);assert.equal(room.results.size,0);
 assert.equal(room.members.get(host).profile.kills,0);assert.equal(room.members.get(host).profile.xp,0);
 assert.ok(messages.get(host).some(m=>m.type==='error'&&m.message.includes('carregamento')));
});
test('loading has a deadline instead of an endless wait',()=>{
 const {game,room,messages,host}=setup();game.tick(182);
 assert.equal(room.loadFailed,true);assert.equal(room.started,false);assert.equal(room.results.size,0);
 assert.ok(messages.get(host).some(m=>m.type==='error'));
});
