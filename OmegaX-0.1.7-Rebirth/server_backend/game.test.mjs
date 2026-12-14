import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,createWorld,rayCapsule,PUBLIC_ROOM,VERSION} from './game.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url),'utf8'));
const flat={height:()=>0,block:(_o,_d,r)=>({distance:r,hit:false,normal:[0,1,0]})};
function setup(world=flat,options={}){
  const service=new GameService({weapons:data.weapons,world,...options});
  const output=new Map();
  const connect=(action='create',code='',now=0)=>{
    const messages=[];const id=service.connect(m=>messages.push(m),now);output.set(id,messages);
    service.receive(id,{type:'hello',action,code,version:VERSION,profile:{nick:'Jogador_'+id,profile_id:'test_'+id}},now);const room=service.roomFor(id);if(room){room.started=true;room.stage.inventories.get(id).slots=Object.keys(data.weapons).map(weapon=>room.stage.stack(weapon));room.stage.inventories.get(id).selected=room.stage.inventories.get(id).slots.findIndex(stack=>stack.id==='rifle');}return id;
  };
  return {service,output,connect};
}
function equip(service,id,weapon,revision=1,time=2){service.receive(id,{type:'equip',weapon_id:weapon,revision},time);}
function shoot(service,id,seq,time,dir=[0,0,-1],type='shot'){service.receive(id,{type,direction:dir,sequence:seq,generation:service.actor(id).generation},time);}
function place(service,id,p){service.actor(id).position=p;service.actor(id).protectedUntil=0;}

test('códigos curtos, sala particular, limite32 e isolação',()=>{
  const {service,output,connect}=setup();const owner=connect(),code=service.peers.get(owner).room;
  assert.match(code,/^[A-Z2-9]{6}$/);assert.notEqual(code,PUBLIC_ROOM);
  const members=[owner];for(let i=0;i<31;i++)members.push(connect('join',code));
  const overflow=connect('join',code);assert.equal(service.roomFor(owner).members.size,32);
  assert.match(output.get(overflow).at(-1).message,/cheia/);
  const stranger=connect();assert.notEqual(service.peers.get(stranger).room,code);
  assert.equal(output.get(stranger).findLast(m=>m.type==='snapshot').states.length,1);
  for(const id of members)assert.equal(output.get(id).findLast(m=>m.type==='snapshot').states.length,32);
});
test('sala pública permanece vazia e permite nova entrada',()=>{
  const {service,connect}=setup();const a=connect('public');assert.equal(service.peers.get(a).room,PUBLIC_ROOM);
  service.disconnect(a);assert.ok(service.rooms.has(PUBLIC_ROOM));assert.equal(service.rooms.get(PUBLIC_ROOM).members.size,0);
  const b=connect('public');assert.equal(service.roomFor(b).members.size,1);
});
test('sala particular persiste sem criador e é removida só após último sair',()=>{
  const {service,connect}=setup();const a=connect(),code=service.peers.get(a).room,b=connect('join',code);
  service.disconnect(a);assert.ok(service.rooms.has(code));assert.equal(service.roomFor(b).members.size,1);
  service.disconnect(b);assert.ok(!service.rooms.has(code));
});
test('versão, entrada inválida, duplicada e limite de serviço são recusados',()=>{
  const {service,output,connect}=setup(flat,{maxRooms:2,maxConnections:4});
  const a=connect();service.receive(a,{type:'hello',action:'public',version:VERSION},0);
  assert.match(output.get(a).at(-1).message,/já/);
  const b=connect('join','BAD');assert.match(output.get(b).at(-1).message,/não encontrada/);
  const c=connect();assert.match(output.get(c).at(-1).message,/Serviço cheio/);
  const messages=[];const d=service.connect(m=>messages.push(m),0);
  service.receive(d,{type:'hello',action:'public',version:'0.0.4'},0);assert.match(messages.at(-1).message,/Atualize/);
  assert.throws(()=>service.connect(()=>{},0),/cheio/);
});
test('movimento autoritativo aceita válido e recusa teleport, NaN, limite e geração antiga',()=>{
  const {service,connect}=setup();const id=connect(),a=service.actor(id);
  const move={type:'move',p:[0.3,0.05,0],yaw:0.6,pitch:-0.1,motion:1,generation:0,aiming:true};
  service.receive(id,move,.1);assert.deepEqual(a.position,move.p);assert.equal(a.aiming,true);
  for(const m of [{...move,p:[100,0,0]},{...move,p:[0,NaN,0]},{...move,p:[0,20,0]},{...move,p:[253,0,0]},{...move,generation:1}]){
    service.receive(id,m,.2);assert.deepEqual(a.position,move.p);
  }
});
test('mags separadas, recarga cancelada na troca e revisão monotônica',()=>{
  const {service,connect,output}=setup();const id=connect();shoot(service,id,1,2);assert.equal(service.actor(id).magazines.rifle,29);
  service.receive(id,{type:'reload',request_id:1,generation:0},2.5);assert.equal(output.get(id).at(-1).type,'reload_ack');
  assert.equal(output.get(id).at(-1).request_id,1);assert.ok(service.actor(id).reloadUntil>2.5);
  equip(service,id,'smg',1,2.6);assert.equal(service.actor(id).reloadUntil,0);assert.equal(service.actor(id).magazines.smg,35);
  equip(service,id,'rifle',2,2.7);assert.equal(service.actor(id).magazines.rifle,29);
  equip(service,id,'sniper',1,2.8);assert.equal(service.actor(id).weapon_id,'rifle');
  assert.equal(output.get(id).at(-1).weapon.equip_revision,2);
  service.tick(10);assert.equal(service.actor(id).magazines.rifle,29);
});
test('reserva inicial finita completa recarga por arma e auto recarga vazio',()=>{
  const {service,connect}=setup();const id=connect();equip(service,id,'shotgun',1);
  for(let i=0;i<6;i++)shoot(service,id,i,2+i);
  const a=service.actor(id);assert.equal(a.magazines.shotgun,0);assert.ok(a.reloadUntil>7);
  const end=a.reloadUntil;service.tick(end-.01);assert.equal(a.magazines.shotgun,0);
  service.tick(end+.01);assert.equal(a.magazines.shotgun,6);assert.equal(a.reloadUntil,0);
});
test('dano e morte são definidos no servidor, respawn preserva arma e renova geração',()=>{
  const {service,connect,output}=setup();const shooter=connect(),target=connect('join',service.peers.get(shooter).room);
  place(service,shooter,[0,.05,0]);place(service,target,[0,.05,-8]);equip(service,shooter,'sniper',1);
  shoot(service,shooter,1,2);const victim=service.actor(target);
  assert.equal(victim.health,0);assert.equal(victim.alive,false);assert.equal(victim.respawnAt,5);
  const event=output.get(shooter).findLast(m=>m.type==='shot').event;assert.equal(event.damage,100);assert.equal(event.killed,true);
  assert.equal(event.weapon_id,'sniper');assert.equal(service.actor(shooter).magazines.sniper,4);
  service.tick(4.9);assert.equal(victim.alive,false);service.tick(5.1);assert.equal(victim.alive,false);service.receive(target,{type:'respawn'},5.2);assert.equal(victim.alive,true);
  assert.equal(victim.health,100);assert.equal(victim.generation,1);assert.equal(victim.magazines.rifle,30);
  service.receive(target,{type:'shot',direction:[0,0,1],sequence:1,generation:0},6);assert.equal(victim.magazines.rifle,30);
});
test('cadência global impede trocar sniper para arma rápida e repetir sequência',()=>{
  const {service,connect}=setup();const id=connect();equip(service,id,'sniper',1);shoot(service,id,1,2);
  equip(service,id,'smg',2,2.01);shoot(service,id,2,2.02);assert.equal(service.actor(id).magazines.smg,35);
  shoot(service,id,3,3.56);assert.equal(service.actor(id).magazines.smg,34);
  shoot(service,id,3,5);assert.equal(service.actor(id).magazines.smg,34);
});
test('melee tem dano40, cone, alcance e cadência próprios',()=>{
  const {service,connect}=setup();const a=connect(),b=connect('join',service.peers.get(a).room);
  place(service,a,[0,.05,0]);place(service,b,[0,.05,-2]);service.actor(b).yaw=Math.PI;equip(service,a,'melee',1);
  shoot(service,a,1,2,[0,0,-1],'melee');assert.equal(service.actor(b).health,60);
  shoot(service,a,2,2.2,[0,0,-1],'melee');assert.equal(service.actor(b).health,60);
  shoot(service,a,3,2.8,[0,0,1],'melee');assert.equal(service.actor(b).health,60);
  place(service,b,[0,.05,-3]);shoot(service,a,4,3.6,[0,0,-1],'melee');assert.equal(service.actor(b).health,60);
  assert.equal(service.actor(a).magazines.melee,0);
});
test('jogadores de outras salas não recebem tiros, snapshots ou dano',()=>{
  const {service,connect,output}=setup();const a=connect(),b=connect();place(service,a,[0,.05,0]);place(service,b,[0,.05,-5]);
  shoot(service,a,1,2);assert.equal(service.actor(b).health,100);assert.ok(!output.get(b).some(m=>m.type==='shot'));
  service.tick(2.1);assert.equal(output.get(b).findLast(m=>m.type==='snapshot').states.length,1);
});
test('obstáculos bloqueiam tanto tiros quanto melee',()=>{
  const blocked={height:()=>0,block:()=>({distance:.5,normal:[0,0,1],hit:true})};
  const {service,connect,output}=setup(blocked);const a=connect(),b=connect('join',service.peers.get(a).room);
  place(service,a,[0,.05,0]);place(service,b,[0,.05,-1.5]);shoot(service,a,1,2);assert.equal(service.actor(b).health,100);
  assert.equal(output.get(a).findLast(m=>m.type==='shot').event.hit,true);
  equip(service,a,'melee',1,3);shoot(service,a,2,3,[0,0,-1],'melee');assert.equal(service.actor(b).health,100);
});
test('proteção de respawn termina ao atacar e protege vítima por1.5s',()=>{
  const {service,connect}=setup();const a=connect(),b=connect('join',service.peers.get(a).room);
  service.actor(a).position=[0,.05,0];service.actor(b).position=[0,.05,-5];
  shoot(service,a,1,.5);assert.equal(service.actor(b).health,100);assert.equal(service.actor(a).protectedUntil,0);
  shoot(service,a,2,2);assert.equal(service.actor(b).health,75);
});
test('mapa exportado corresponde à malha129² e cápsulas',()=>{
  const world=createWorld(data);assert.equal(data.heights.length,129*129);assert.ok(data.trees.length>120);
  assert.equal(data.version,'0.1.8-r1');assert.equal(data.floors.length,9);
  // A floresta densa pode cobrir as antigas amostras. Confira primeiro a malha
  // isolada e depois os obstáculos do mapa completo, sem confundir copa e chão.
  const terrain=createWorld({...data,trees:[],floors:[],obstacles:[],convexes:[]});
  assert.equal(world.height(0,0),0);
  for(const [x,z] of [[-123,79],[58,90],[200,-180]]){
    const h=terrain.height(x,z);const hit=terrain.block([x,h+5,z],[0,-1,0],10);
    assert.ok(hit.hit);assert.ok(Math.abs(hit.distance-5)<1e-6);assert.ok(hit.normal[1]>0);
  }
  assert.ok(Math.abs(rayCapsule([0,1,5],[0,0,-1],[0,0,0]) -4.67)<1e-6);
  assert.equal(rayCapsule([2,1,5],[0,0,-1],[0,0,0]),Infinity);
  const tree=data.trees[0],hit=world.block([tree[0],tree[1]+1,tree[2]+3],[0,0,-1],5);
  assert.ok(hit.hit);assert.ok(hit.distance<3);
});
test('clientes sem hello são removidos e mensagens excessivas são limitadas',()=>{
  const {service,connect,output}=setup();const messages=[];const pending=service.connect(m=>messages.push(m),0);
  service.tick(11);assert.ok(!service.peers.has(pending));assert.match(messages.at(-1).message,/esgotado/);
  const id=connect();const before=output.get(id).length;
  for(let n=0;n<100;n++)service.receive(id,{type:'ping'},0);
  assert.ok(output.get(id).length-before<=40);
});

test('raycast atravessa bordas e diagonais do relevo sem ignorar colina',()=>{
  const world=createWorld({samples:3,step:4,half_extent:4,heights:[0,0,0,0,4,0,0,0,0],trees:[]});
  const hit=world.block([-3.9,1,0],[1,0,0],7.8);
  assert.ok(hit.hit);assert.ok(Math.abs(hit.distance-0.9)<1e-6);
  const reverse=world.block([3.9,1,0],[-1,0,0],7.8);
  assert.ok(reverse.hit);assert.ok(Math.abs(reverse.distance-0.9)<1e-6);
  const above=world.block([-3.9,5,0],[1,0,0],7.8);assert.equal(above.hit,false);
});

test('arma desconhecida e recarga da geração anterior não mudam inventário',()=>{
  const {service,connect,output}=setup();const id=connect();
  service.receive(id,{type:'equip',weapon_id:'__proto__',revision:1},2);assert.equal(service.actor(id).weapon_id,'rifle');
  shoot(service,id,1,2);service.receive(id,{type:'reload',generation:55,request_id:8},3);
  assert.equal(service.actor(id).reloadUntil,0);assert.equal(output.get(id).at(-1).request_id,8);
  assert.equal(output.get(id).at(-1).weapon.generation,0);
});

test('snapshot e ACK propagam pitch, mira, arma e revisão de equipamento',()=>{
  const {service,connect,output}=setup();const id=connect();equip(service,id,'sniper',42);
  service.receive(id,{type:'move',p:[0,.05,0],yaw:.2,pitch:-.3,motion:0,generation:0,aiming:true},2.2);
  service.tick(2.3);const snapshot=output.get(id).findLast(m=>m.type==='snapshot'),a=snapshot.states[0];
  assert.equal(a.weapon_id,'sniper');assert.equal(a.pitch,-.3);assert.equal(a.aiming,true);
  assert.equal(snapshot.weapon.equip_revision,42);assert.equal(snapshot.weapon.magazines.sniper,5);
  assert.ok(Array.isArray(a.position));assert.equal(snapshot.weapon.sequence,-1);
});

test('sala parada envia só heartbeat1Hz e movimento reaparece no próximo tick',()=>{
  const {service,connect,output}=setup();const id=connect();
  const snapshots=()=>output.get(id).filter(m=>m.type==='snapshot').length;
  const initial=snapshots();
  for(let tick=1;tick<=9;tick++)service.tick(tick/10);
  assert.equal(snapshots(),initial);
  service.tick(1);assert.equal(snapshots(),initial+1);
  service.tick(1.1);assert.equal(snapshots(),initial+1);
  service.receive(id,{type:'move',p:[.3,.05,0],yaw:.2,pitch:0,aiming:false,motion:1,generation:0},1.15);
  service.tick(1.2);assert.equal(snapshots(),initial+2);
  assert.deepEqual(output.get(id).at(-1).states[0].position,[.3,.05,0]);
});

test('recarga e contagem de respawn mantêm snapshots10Hz mesmo parados',()=>{
  const {service,connect,output}=setup();const id=connect();shoot(service,id,1,2);
  service.receive(id,{type:'reload',request_id:1,generation:0},2.1);
  const snapshots=()=>output.get(id).filter(m=>m.type==='snapshot').length;
  let initial=snapshots();
  for(let tick=0;tick<5;tick++)service.tick(2.2+tick*.1);
  assert.equal(snapshots()-initial,5);
  const a=service.actor(id);a.alive=false;a.health=0;a.respawnAt=6;a.reloadUntil=0;
  initial=snapshots();
  for(let tick=0;tick<5;tick++)service.tick(3+tick*.1);
  assert.equal(snapshots()-initial,5);
});


test('locomoção006 mantém protocolo005 e sincroniza sprint/agachamento',()=>{
  const {service,connect}=setup();const id=connect();const actor=service.actor(id);
  const send=(p,locomotion,time)=>service.receive(id,{type:'move',p,yaw:0,pitch:0,motion:locomotion===4?2:0,locomotion,generation:0},time);
  send([0.78,0.05,0],4,0.1);assert.equal(actor.motion,4);assert.equal(actor.position[0],0.78);
  send([0.90,0.05,0],6,0.2);assert.equal(actor.motion,6);
  send([0.91,0.05,0],99,0.3);assert.equal(actor.motion,6);
  service.receive(id,{type:'shot',direction:[0,0,-1],sequence:1,generation:0},2);
  service.receive(id,{type:'move',p:[1.0,0.05,0],yaw:0,pitch:0,motion:1,generation:0},3);
  assert.equal(actor.motion,1); // Clientes antigos continuam aceitos sem campo opcional.

});

test('agachar abaixa a origem e a cápsula de acerto no serviço compatível',()=>{
  const {service,output,connect}=setup();const first=connect(),code=service.peers.get(first).room;const second=connect('join',code);
  place(service,first,[0,0.05,0]);place(service,second,[0,0.05,-5]);
  service.actor(first).motion=6;service.actor(second).motion=6;
  shoot(service,first,1,2);
  const event=output.get(first).filter(m=>m.type==='shot').at(-1).event;
  assert.ok(Math.abs(event.origin[1]-0.90)<0.00001);assert.equal(service.actor(second).health,75);
  assert.equal(rayCapsule([0,1.65,0],[0,0,-1],[0,0,-5],0.33,0.85),Infinity);
});
