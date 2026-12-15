import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const world={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function setup(mode='pvp') {
  const game=new GameService({weapons,world}),output=new Map();
  let owner=0,code='';
  const join=(nick,options={})=>{
    const id=game.connect(m=>output.get(id)?.push(m));output.set(id,[]);
    game.receive(id,{type:'hello',action:owner?'join':'create',code,version:VERSION,game_mode:mode,pvp_options:{max_players:2},profile:{nick,profile_id:'local_'+nick,skin:'martin',emote:'sync_011',...options}},0);
    if(!owner){owner=id;code=game.peers.get(id).room;}const room=game.roomFor(id);if(room){room.stage.inventories.get(id).slots=Object.keys(weapons).map(weapon=>room.stage.stack(weapon));room.stage.inventories.get(id).selected=room.stage.inventories.get(id).slots.findIndex(stack=>stack.id==='rifle');}
    return id;
  };
  return {game,output,join,start(id){startLoaded(game,id,1);},send(id,message,time=2){game.receive(id,message,time);}};
}
test('009 anuncia recursos, espera host e X1 limita a dois jogadores',()=>{
  const s=setup(),a=s.join('Alice'),b=s.join('Bruno'),c=s.join('Carlos');
  const joined=s.output.get(a).find(m=>m.type==='joined');
  assert.equal(joined.features_009,true);assert.equal(joined.match_started,false);assert.equal(joined.game_mode,'pvp');
  assert.match(s.output.get(c).at(-1).message,/cheia/);assert.equal(s.game.roomFor(a).members.size,2);
  s.start(b);assert.equal(s.game.roomFor(a).started,false);
  s.send(a,{type:'shot',generation:0,sequence:1,direction:[0,0,-1]},.5);assert.equal(s.game.actor(a).magazines.rifle,30);
  s.start(a);assert.equal(s.game.roomFor(a).started,true);assert.ok(s.output.get(b).some(m=>m.type==='match_start'));
});
test('nick duplicado na sala é rejeitado e o nick de perfil não pode mudar',()=>{
  const s=setup('explore'),a=s.join('Caio'),b=s.join('caio');
  assert.match(s.output.get(b).at(-1).message,/nick/);
  s.send(a,{type:'profile',profile:{nick:'Outro'}});assert.equal(s.game.actor(a).profile.nick,'Caio');
});
test('emote selecionado não inicia dança; movimento cancela emote ativo replicado',()=>{
  const s=setup(),a=s.join('Alice'),b=s.join('Bruno');s.start(a);
  assert.equal(s.game.actor(a).profile.active_emote,'');
  s.send(a,{type:'emote',emote:'fusion_011'});
  assert.equal(s.game.actor(a).profile.active_emote,'fusion_011');
  assert.ok(s.output.get(b).some(m=>m.type==='social'&&m.data.profiles.some(p=>p.id===a&&p.active_emote==='fusion_011')));
  const actor=s.game.actor(a);s.send(a,{type:'move',p:actor.position,yaw:0,pitch:0,motion:1,generation:actor.generation},2.2);
  assert.equal(actor.profile.active_emote,'');
});
test('chat é limpo, limitado e isolado; marcador chega apenas à equipe aceita',()=>{
  const s=setup('explore'),a=s.join('Alice'),b=s.join('Bruno'),c=s.join('Carlos');
  s.send(a,{type:'chat',text:'Olá\u0000 equipe'},2);
  assert.equal(s.output.get(b).findLast(m=>m.type==='chat').data.text,'Olá equipe');
  const before=s.output.get(b).filter(m=>m.type==='chat').length;s.send(a,{type:'chat',text:'spam'},2.1);
  assert.equal(s.output.get(b).filter(m=>m.type==='chat').length,before);
  s.send(a,{type:'squad_invite',target:b},3);const invite=s.output.get(b).findLast(m=>m.type==='squad_invite').data;
  s.send(c,{type:'squad_respond',invitation:invite.id,accept:true},3.1);assert.notEqual(s.game.actor(a).profile.squad_id,s.game.actor(b).profile.squad_id);
  s.send(b,{type:'squad_respond',invitation:invite.id,accept:true},3.2);
  s.send(a,{type:'marker',position:[13,50,-25]},4);
  assert.equal(s.output.get(b).findLast(m=>m.type==='marker').data.position[1],.05);
  assert.ok(!s.output.get(c).some(m=>m.type==='marker'));
});
test('aliados aceitos não causam dano e reviver exige proximidade e quatro segundos',()=>{
  const s=setup('explore'),a=s.join('Alice'),b=s.join('Bruno'),enemy=s.join('Carlos');s.start(a);
  s.send(a,{type:'squad_invite',target:b});const invite=s.output.get(b).findLast(m=>m.type==='squad_invite').data;
  s.send(b,{type:'squad_respond',invitation:invite.id,accept:true},2.1);
  for(const [id,p] of [[a,[0,.05,0]],[b,[0,.05,-2]],[enemy,[0,.05,-8]]]){const actor=s.game.actor(id);actor.position=p;actor.protectedUntil=0;}
  s.send(a,{type:'shot',direction:[0,0,-1],sequence:1,generation:0},3);assert.equal(s.game.actor(b).health,100);
  const target=s.game.actor(b),attacker=s.game.actor(enemy);attacker.position=[0,.05,-4];s.send(enemy,{type:'equip',weapon_id:'sniper',revision:1},3.9);
  s.send(enemy,{type:'shot',direction:[0,0,1],sequence:1,generation:0},4);
  assert.equal(target.downed,true);assert.equal(target.alive,true);
  s.send(a,{type:'revive',target:b},4.1);s.send(a,{type:'revive',target:b},6);s.game.tick(8);assert.equal(target.downed,true);s.game.tick(8.2);
  assert.equal(target.downed,false);assert.equal(target.health,40);
});
test('morte aguarda clique, feed e XP são autoritativos; headshot sniper é letal',()=>{
  const s=setup('explore'),a=s.join('Alice'),b=s.join('Bruno');s.start(a);
  for(const [id,p] of [[a,[0,.05,0]],[b,[0,.05,-8]]]){s.game.actor(id).position=p;s.game.actor(id).protectedUntil=0;}
  const shooter=s.game.actor(a);s.send(a,{type:'equip',weapon_id:'sniper',revision:1},1.9);
  s.send(a,{type:'shot',direction:[0,.045,-Math.sqrt(1-.045**2)],sequence:1,generation:0},2);
  const hit=s.output.get(a).findLast(m=>m.type==='shot').event;
  assert.equal(hit.headshot,true);assert.equal(hit.killed,true);assert.equal(shooter.profile.kills,1);assert.equal(shooter.profile.xp,100);
  s.send(b,{type:'respawn'},2.5);assert.equal(s.game.actor(b).alive,false);
  s.game.tick(50);assert.equal(s.game.actor(b).alive,false);
  s.send(b,{type:'respawn'},51);assert.equal(s.game.actor(b).alive,true);assert.equal(s.game.actor(b).generation,1);
  assert.ok(s.output.get(a).some(m=>m.type==='feed'&&m.data.kind==='kill'&&m.data.killer==='Alice'));
});
test('dono que sai do lobby transfere permissão de iniciar ao jogador restante',()=>{
  const s=setup('explore'),a=s.join('Alice'),b=s.join('Bruno');
  s.game.disconnect(a);
  assert.equal(s.game.roomFor(b).owner,b);
  assert.equal(s.output.get(b).findLast(m=>m.type==='snapshot').owner,b);
  s.start(b);assert.equal(s.game.roomFor(b).started,true);
  assert.ok(s.output.get(b).some(m=>m.type==='match_start'));
});
