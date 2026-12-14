import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
import {StageAuthority011,AMMO,ITEMS} from './stage011.mjs';
import {WEAPON_BALANCE,damageAtDistance,botWeaponRange} from './combat_balance012.mjs';
import {impulsePush} from './impulse019.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
const NEW=['dmr','tactical_shotgun','compact_smg'];

test('0.1.9 armas novas: mesmo catálogo exportado do Godot, munição da família e curva de dano',()=>{
 for(const id of NEW){
  assert.ok(data.weapons[id],id);
  assert.equal(WEAPON_BALANCE[id].damage,data.weapons[id].damage);assert.equal(WEAPON_BALANCE[id].range,data.weapons[id].range);
  assert.equal(damageAtDistance(id,1),data.weapons[id].damage);assert.equal(damageAtDistance(id,data.weapons[id].range+1),0);
  assert.ok(AMMO[id]);assert.ok(botWeaponRange(id)>0);
 }
 assert.equal(AMMO.dmr,'medium');assert.equal(AMMO.tactical_shotgun,'shells');assert.equal(AMMO.compact_smg,'light');
});

test('0.1.9 Granada de Impulso: lança a selecionada, explode sem dano e empurra para fora',()=>{
 const stage=new StageAuthority011({weapons:data.weapons,world:flat,seed:7,mode:'battle_royale',positions:[]});
 stage.ensurePlayer(2,{id:2,alive:true,health:100,shield:0,damage_revision:0,position:[0,0,0]});
 const inventory=stage.inventories.get(2);inventory.slots[0]=stage.stack('grenade');inventory.slots[1]=stage.stack('impulse_grenade');inventory.selected=1;
 const thrown=stage.action(2,{type:'throw_grenade',direction:[0,0,-1]},1);assert.equal(thrown.ok,true,thrown.error);
 assert.equal(inventory.slots.findIndex(s=>s.id==='impulse_grenade'),-1);assert.ok(inventory.slots.some(s=>s.id==='grenade'));
 let blast=null;for(let i=1;i<=20&&!blast;i++)blast=stage.step(.1,1+.1*i).find(e=>e.kind==='explosion')||null;
 assert.ok(blast);assert.equal(blast.damage,0);assert.equal(blast.impulse,ITEMS.impulse_grenade.impulse);
 const push=impulsePush([0,0,0],[3,.9,0]);assert.ok(push[0]>8&&push[1]>6&&Math.abs(push[2])<1e-9);
 assert.deepEqual(impulsePush([0,0,0],[9,0,0]),[0,0,0]);
});

test('0.1.9 Granada de Impulso no servidor: ninguém perde vida, bot é lançado, humano ganha folga de movimento',()=>{
 const game=new GameService({weapons:data.weapons,world:flat}),out=[];
 const id=game.connect(message=>out.push(structuredClone(message)),0);
 game.receive(id,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'Impulso'}},0);
 startLoaded(game,id,10);
 const room=game.roomFor(id),human=room.members.get(id),bot=[...room.members.values()].find(m=>m.bot);
 for(const a of room.battle.actors.values())a.flight_state='ground';
 human.position=[0,0,0];bot.position=[2,0,0];const before=[human.health,bot.health];
 game.explode(room,{kind:'explosion',owner:id,position:[0,0,0],radius:6,damage:0,impulse:17},20);
 assert.deepEqual([human.health,bot.health],before);
 const flight=room.battle.actors.get(bot.id);assert.equal(flight.flight_state,'fall');assert.equal(flight.ground_fall,true);assert.ok(flight.velocity[0]>5);
 assert.ok(human.impulseUntil>20);
 // Antes, 5 m em 0,4 s seria recusado; com a folga do impulso é aceito.
 human.lastMove=20;const moved=game.move(human,{p:[5,0,0],yaw:0,pitch:0,motion:3,generation:human.generation},20.4);
 assert.equal(moved,true);
 human.impulseUntil=0;human.lastMove=21;assert.equal(game.move(human,{p:[10,0,0],yaw:0,pitch:0,motion:3,generation:human.generation},21.4),false);
});
