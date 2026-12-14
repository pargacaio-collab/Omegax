// 0.1.9: voltar para uma partida em andamento depois de cair a conexão.
import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
import {GameService,VERSION,RESUME_GRACE} from './game.mjs';import {startLoaded} from './test_helpers016.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))),flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function fixture(mode='pvp'){
  const game=new GameService({weapons:data.weapons,world:flat}),out=new Map();let code='',owner;
  const connect=()=>{const id=game.connect(m=>out.get(id)?.push(structuredClone(m)),0);out.set(id,[]);return id;};
  return {game,out,connect,join(){const id=connect();game.receive(id,{type:'hello',action:code?'join':'create',code,version:VERSION,game_mode:mode,pvp_options:{max_players:4,team_mode:'auto',team_count:2},battle_options:{bot_count:0},profile:{nick:`Human_${id}`}},0);if(!code){owner=id;code=game.roomFor(id).code;}return id;},
    start(now=1){startLoaded(game,owner,now);return game.roomFor(owner);},code:()=>code,
    last(id,type){return [...out.get(id)].reverse().find(m=>m.type===type);}};
}
test('queda no meio da partida guarda o personagem e a reconexão devolve a mesma vaga e estado',()=>{
  const f=fixture(),ids=[f.join(),f.join(),f.join(),f.join()],room=f.start(),game=f.game;
  const token=f.last(ids[1],'joined').resume_token;assert.match(token,/^[0-9a-f]{32}$/);
  assert.notEqual(token,f.last(ids[2],'joined').resume_token);
  const actor=game.actor(ids[1]);actor.health=63;actor.position=[5,0.05,5];
  game.disconnect(ids[1],false,10);
  assert.equal(room.members.has(ids[1]),true);assert.equal(actor.alive,true);assert.equal(actor.away,true);
  assert.equal(room.finished,false);
  game.tick(20);assert.equal(room.members.has(ids[1]),true);
  // Conexão nova com o código secreto: assume o mesmo id, vida e posição.
  const fresh=f.connect();
  game.receive(fresh,{type:'hello',action:'resume',code:f.code(),resume_token:token,version:VERSION},25);
  const joined=f.last(fresh,'joined');
  assert.equal(joined.resumed,true);assert.equal(joined.peer_id,ids[1]);assert.equal(joined.match_started,true);
  assert.equal(actor.away,false);assert.equal(actor.health,63);
  assert.equal(joined.states.find(s=>s.id===ids[1]).health,63);
  // Mensagens da conexão nova agem sobre o jogador antigo; a conexão antiga morreu.
  assert.equal(game.alive(fresh),true);assert.equal(game.alive(ids[1]),false);
  game.receive(fresh,{type:'ping'},26);assert.equal(f.last(fresh,'pong').type,'pong');
  game.disconnect(ids[1],false,27); // fechamento atrasado do socket antigo não derruba ninguém
  assert.equal(actor.away,false);assert.equal(room.members.has(ids[1]),true);
});
test('código errado, partida de outra sala ou prazo esgotado recusam a volta',()=>{
  const f=fixture(),ids=[f.join(),f.join(),f.join(),f.join()],room=f.start(),game=f.game;
  const token=f.last(ids[1],'joined').resume_token;
  const wrong=f.connect();game.receive(wrong,{type:'hello',action:'resume',code:f.code(),resume_token:'0'.repeat(32),version:VERSION},5);
  assert.equal(f.last(wrong,'resume_failed').type,'resume_failed');
  // Enquanto conectado, o mesmo código também assume a vaga (queda que o servidor ainda não percebeu).
  game.disconnect(ids[1],false,10);
  game.tick(10+RESUME_GRACE+0.1);
  assert.equal(room.members.has(ids[1]),false);
  const late=f.connect();game.receive(late,{type:'hello',action:'resume',code:f.code(),resume_token:token,version:VERSION},10+RESUME_GRACE+1);
  assert.equal(f.last(late,'resume_failed').type,'resume_failed');
});
test('sair por vontade própria não guarda vaga; queda antes de a partida começar também não',()=>{
  const f=fixture(),ids=[f.join(),f.join(),f.join(),f.join()],game=f.game,room=game.roomFor(ids[0]);
  game.disconnect(ids[3],false,0.5);assert.equal(room.members.has(ids[3]),false);
  f.start();
  game.receive(ids[2],{type:'leave'},3);assert.equal(room.members.has(ids[2]),false);
});
test('queda quando o servidor ainda não percebeu: a conexão nova assume e a antiga é fechada',()=>{
  const f=fixture(),ids=[f.join(),f.join(),f.join(),f.join()],room=f.start(),game=f.game;
  const token=f.last(ids[0],'joined').resume_token,fresh=f.connect();
  game.receive(fresh,{type:'hello',action:'resume',code:f.code(),resume_token:token,version:VERSION},4);
  assert.equal(f.last(fresh,'joined').peer_id,ids[0]);assert.equal(game.alive(ids[0]),false);
  game.receive(ids[0],{type:'move',position:[90,0,90]},5); // conexão antiga não controla mais
  assert.notDeepEqual(game.actor(ids[0]).position,[90,0,90]);
  assert.equal(room.members.size,4);
});
