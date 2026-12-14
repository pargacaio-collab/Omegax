import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
import {KNIFE,knifeDamage,isBackstab} from './knife021.mjs';
// 0.2.1: combate de faca no servidor online (golpe rápido, combo, forte e pelas costas).
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url),'utf8'));
const flat={height:()=>0,block:(_o,_d,r)=>({distance:r,hit:false,normal:[0,1,0]})};
function setup(){
  const service=new GameService({weapons:data.weapons,world:flat});
  const connect=(action='create',code='')=>{const id=service.connect(()=>{},0);service.receive(id,{type:'hello',action,code,version:VERSION,profile:{nick:'Faca_'+id,profile_id:'knife_'+id}},0);const room=service.roomFor(id);room.started=true;room.stage.inventories.get(id).slots=['melee','rifle'].map(w=>room.stage.stack(w));room.stage.inventories.get(id).selected=0;return id;};
  const a=connect(),b=connect('join',service.peers.get(a).room);
  const place=(id,p,yaw)=>{const s=service.actor(id);s.position=p;s.protectedUntil=0;s.yaw=yaw;};
  place(a,[0,.05,0],0);place(b,[0,.05,-1.6],Math.PI);
  service.receive(a,{type:'equip',weapon_id:'melee',revision:1},.5);
  let seq=0;const stab=(time,heavy=false,dir=[0,0,-1])=>service.receive(a,{type:'melee',direction:dir,sequence:++seq,generation:service.actor(a).generation,...(heavy?{heavy:true}:{})},time);
  const heal=()=>{service.actor(b).health=100;service.actor(b).shield=0;};
  return {service,a,b,stab,heal,place};
}
test('regras compartilhadas da faca batem com o cliente',()=>{
  assert.deepEqual([knifeDamage(false,false,false),knifeDamage(false,false,true),knifeDamage(false,true,false),knifeDamage(true,false,false),knifeDamage(true,true,false)],[40,25,90,65,180]);
  assert.equal(isBackstab([0,0,0],[0,0,-1],0),true);
  assert.equal(isBackstab([0,0,0],[0,0,-1],Math.PI),false);
  assert.equal(isBackstab([0,0,0],[0,0,-1],Math.PI/2),false);
});
test('golpe rápido: 40, combo 25 e cadência curta',()=>{
  const {service,b,stab,heal}=setup();
  stab(2);assert.equal(service.actor(b).health,60);
  stab(2.2);assert.equal(service.actor(b).health,60,'cadência bloqueia spam');
  stab(2.5);assert.equal(service.actor(b).health,35,'segundo golpe seguido é combo de 25');
  heal();stab(4);assert.equal(service.actor(b).health,60,'depois da janela o combo zera');
});
test('golpe forte: 65, mais lento e com alcance menor',()=>{
  const {service,b,stab,heal,place}=setup();
  stab(2,true);assert.equal(service.actor(b).health,35);
  heal();stab(2.6,false);assert.equal(service.actor(b).health,100,'após o forte é preciso esperar 1 s');
  stab(3.1,false);assert.equal(service.actor(b).health,60);
  heal();place(b,[0,.05,-2.15],Math.PI);stab(4.5,true);assert.equal(service.actor(b).health,100,'forte não alcança 2,15 m');
  stab(5.6,false);assert.equal(service.actor(b).health,60,'rápido alcança');
});
test('pelas costas: 90 no rápido e 180 no forte',()=>{
  const {service,b,stab,heal,place}=setup();
  place(b,[0,.05,-1.6],0);
  stab(2);assert.equal(service.actor(b).health,10);
  heal();service.actor(b).shield=100;stab(4,true);assert.equal(service.actor(b).shield+service.actor(b).health,20);
});
test('campo heavy inválido é ignorado (golpe rápido)',()=>{
  const {service,a,b}=setup();
  service.receive(a,{type:'melee',direction:[0,0,-1],sequence:1,generation:service.actor(a).generation,heavy:'sim'},2);
  assert.equal(service.actor(b).health,60);
});
