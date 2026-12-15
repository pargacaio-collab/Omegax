import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
import {StageAuthority011,ITEMS} from './stage011.mjs';
const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function setup(mode='explore',world=flat){
  const game=new GameService({weapons,world}),out=new Map();let owner=0,code='';
  function join(nick,now=0,profile={}){const id=game.connect(message=>out.get(id)?.push(message),now);out.set(id,[]);game.receive(id,{type:'hello',action:owner?'join':'create',code,version:VERSION,game_mode:mode,profile:{nick,...profile}},now);if(!owner){owner=id;code=game.roomFor(id).code;}return id;}
  return {game,out,join,send(id,m,now){game.receive(id,m,now);},start(id,now=1){startLoaded(game,id,now);}};
}
function grant(s,id,item,count=1,slot=2){const room=s.game.roomFor(id);room.stage.inventories.get(id).slots[slot]=room.stage.stack(item,count);return room.stage.inventories.get(id);}
function action(s,id,type,data={},now=2){s.send(id,{type:'stage_action',action:{type,...data}},now);}
function last(s,id,type){return s.out.get(id).findLast(m=>m.type===type);}

test('011 handshake, five skin IDs and replacement emotes are validated by authority',()=>{
  const s=setup(),a=s.join('Alice',0,{skin:'kuro',emote:'shuffle_011'}),b=s.join('Bruno',0,{skin:'maino'});s.start(a);
  assert.equal(last(s,a,'joined').features_011,true);assert.equal(last(s,a,'joined').version,'0.1.6-r2');
  assert.equal(s.game.actor(a).profile.skin,'kuro');assert.equal(s.game.actor(b).profile.skin,'maino');
  s.send(a,{type:'profile',profile:{skin:'injected_model'}},2);assert.equal(s.game.actor(a).profile.skin,'kuro');
  s.send(a,{type:'emote',emote:'disco_011'},2.4);assert.equal(s.game.actor(a).emote,'disco_011');
  s.send(a,{type:'emote',emote:'wave'},3);assert.equal(s.game.actor(a).emote,'disco_011');
});
test('match clock is random per match, progresses continuously and is correct for late join',()=>{
  const old=Math.random,starts=[];
  try{for(const fraction of [0,.2,.4,.6,.8,.999]){Math.random=()=>fraction;const s=setup(),a=s.join('Clock');s.start(a,10);const room=s.game.roomFor(a);starts.push(s.game.clock(room,10).hours);const before=s.game.clock(room,20).hours;s.send(a,{type:'set_time',hours:3},20);assert.equal(s.game.clock(room,20).hours,before);const b=s.join('Late',25);assert.deepEqual(last(s,b,'joined').clock,s.game.clock(room,25));assert.ok(s.game.clock(room,60).elapsed===50);}}finally{Math.random=old;}
  assert.equal(new Set(starts).size,6);
});
test('shield absorbs first and trusted sniper headshots can exceed the combined 200 resistance',()=>{
  const s=setup('pvp'),a=s.join('Alice'),b=s.join('Bruno');s.start(a);const target=s.game.actor(b);target.protectedUntil=0;target.shield=100;
  let hit=s.game.damageActor(target,40,2,s.game.actor(a),'rifle');assert.equal(target.health,100);assert.equal(target.shield,60);assert.equal(hit.hit_kind,'shield');
  hit=s.game.damageActor(target,80,3,s.game.actor(a),'shotgun');assert.equal(target.shield,0);assert.equal(target.health,80);assert.equal(hit.shield_damage,60);assert.equal(hit.health_damage,20);assert.equal(hit.shield_broken,true);
  target.health=100;target.shield=100;hit=s.game.damageActor(target,276,4,s.game.actor(a),'sniper');assert.equal(hit.killed,true);assert.equal(hit.damage,200);assert.equal(hit.hit_kind,'elimination');
});
test('mini/big/medkit apply only at completion, cap correctly and preserve the other vital',()=>{
  const s=setup(),a=s.join('Consumer');s.start(a);const actor=s.game.actor(a);actor.protectedUntil=0;
  grant(s,a,'mini_shield',3);action(s,a,'use',{slot:2},2);assert.equal(actor.shield,0);s.game.tick(3.99);assert.equal(actor.shield,0);s.game.tick(4);assert.equal(actor.shield,25);
  action(s,a,'use',{slot:2},4.1);s.game.tick(6.1);assert.equal(actor.shield,50);action(s,a,'use',{slot:2},6.2);assert.equal(last(s,a,'stage_event').data.kind,'action_rejected');
  grant(s,a,'big_shield');action(s,a,'use',{slot:2},7);s.game.tick(12);assert.equal(actor.shield,100);
  actor.health=20;grant(s,a,'medkit');action(s,a,'use',{slot:2},13);s.game.tick(20.9);assert.equal(actor.health,20);s.game.tick(21);assert.equal(actor.health,100);assert.equal(actor.shield,100);
});
test('damage, movement and outgoing shot/reload/equip/emote interrupt consumption on authority',()=>{
  for(const priority of ['damage','movement','shot','reload','equip','emote']){
    const s=setup('explore'),a=s.join('Consumer');s.start(a);const actor=s.game.actor(a),room=s.game.roomFor(a);actor.protectedUntil=0;grant(s,a,'big_shield');action(s,a,'use',{slot:2},2);
    if(priority==='damage')s.game.damageActor(actor,1,2.5,null,'zombie');
    if(priority==='movement')actor.position=[1,.05,0];
    if(priority==='shot')s.send(a,{type:'shot',direction:[0,0,-1],sequence:1,generation:0},2.5);
    if(priority==='reload'){actor.magazines.rifle=20;s.send(a,{type:'reload',generation:0},2.5);}
    if(priority==='equip')s.send(a,{type:'equip',weapon_id:'melee',revision:1},2.5);
    if(priority==='emote')s.send(a,{type:'emote',emote:'robot_011'},2.5);
    s.game.tick(8);assert.equal(actor.shield,0,priority);assert.equal(room.stage.inventories.get(a).slots[2].count,1,priority);assert.equal(room.stage.actions.has(a),false,priority);
  }
});
test('ammunition is finite, correct by caliber and unowned weapons cannot be equipped',()=>{
  const s=setup('explore'),a=s.join('Shooter');s.start(a);const actor=s.game.actor(a),inventory=s.game.roomFor(a).stage.inventories.get(a);
  s.send(a,{type:'equip',weapon_id:'sniper',revision:1},2);assert.equal(actor.weapon_id,'rifle');
  actor.magazines.rifle=0;inventory.reserves.medium=7;s.send(a,{type:'reload',generation:0},3);s.game.tick(5);assert.equal(actor.magazines.rifle,7);assert.equal(inventory.reserves.medium,0);
  actor.magazines.rifle=0;assert.equal(s.game.reload(actor,6),false);assert.equal(actor.reloadUntil,0);
});
test('two identical weapons retain independent magazines across selections, shooting and drops',()=>{
  const s=setup('explore'),a=s.join('Shooter');s.start(a);const actor=s.game.actor(a),inventory=grant(s,a,'rifle',1,2);inventory.slots[2].magazine=9;actor.magazines.rifle=5;
  action(s,a,'select',{slot:2},2);assert.equal(inventory.slots[1].magazine,5);assert.equal(actor.magazines.rifle,9);
  s.send(a,{type:'shot',direction:[0,0,-1],sequence:1,generation:0},2.1);assert.equal(actor.magazines.rifle,8);
  action(s,a,'select',{slot:1},2.6);assert.equal(inventory.slots[2].magazine,8);assert.equal(actor.magazines.rifle,5);
  action(s,a,'drop',{slot:1},3);const dropped=[...s.game.roomFor(a).stage.drops.values()].at(-1);assert.equal(dropped.magazine,5);assert.equal(actor.weapon_id,'melee');assert.equal(inventory.slots[2].magazine,8);
});
test('chest races, pickup distance and explicit full-inventory swaps cannot duplicate loot',()=>{
  const s=setup('pvp'),a=s.join('Alice'),b=s.join('Bruno');s.start(a);const room=s.game.roomFor(a),chest=[...room.stage.chests.values()].at(-1);
  action(s,a,'open_chest',{id:chest.id},2);assert.equal(chest.opened,false);s.game.actor(a).position=[...chest.position];s.game.actor(b).position=[...chest.position];
  action(s,a,'open_chest',{id:chest.id},3);assert.equal(chest.opened,true);assert.equal(room.stage.drops.size,4);action(s,b,'open_chest',{id:chest.id},3.1);assert.equal(room.stage.drops.size,4);
  const drop=[...room.stage.drops.values()].find(d=>room.stage.item(d.item).kind==='weapon');s.game.actor(b).position=[200,0,200];action(s,b,'pickup',{id:drop.id},4);assert.ok(room.stage.drops.has(drop.id));
  const inventory=room.stage.inventories.get(a);/* inventário cheio: 6 slots com as 6 armas originais (0.1.9 tem 9 armas) */inventory.slots=['melee','rifle','smg','shotgun','sniper','heavy'].map(id=>room.stage.stack(id));inventory.selected=inventory.slots.findIndex(s=>s.id==='rifle');s.game.actor(a).position=[...drop.position];
  action(s,a,'pickup',{id:drop.id},4.1);assert.ok(room.stage.drops.has(drop.id));const count=room.stage.drops.size;action(s,a,'pickup',{id:drop.id,slot:inventory.slots.findIndex(s=>s.id==='smg')},4.2);assert.equal(room.stage.drops.has(drop.id),false);assert.equal(room.stage.drops.size,count);
});
test('stage snapshots keep inventories private while exposing the same chest/drop state',()=>{
  const s=setup(),a=s.join('Alice'),b=s.join('Bruno');s.start(a);grant(s,a,'mini_shield',3);s.game.tick(2);
  const sa=last(s,a,'stage_state').data,sb=last(s,b,'stage_state').data;assert.ok(sa.inventory.some(slot=>slot.id==='mini_shield'));assert.ok(!sb.inventory.some(slot=>slot.id==='mini_shield'));assert.deepEqual(sa.chests,sb.chests);
});
test('grenades collide/bounce, detonate after the fuse and obey walls and allied damage rules',()=>{
  const wall={...flat,block:(origin,direction,range)=>{const t=direction[0]>0?(1-origin[0])/direction[0]:Infinity;return t>=0&&t<range?{distance:t,hit:true,normal:[-1,0,0]}:{distance:range,hit:false,normal:[0,1,0]};}};
  const domain=new StageAuthority011({weapons,world:wall,seed:1});const actor={position:[0,0,0],health:100,shield:0,alive:true,damage_revision:0};domain.ensurePlayer(2,actor);domain.inventories.get(2).slots[2]=domain.stack('grenade',2);
  assert.equal(domain.action(2,{type:'throw_grenade',direction:[1,0,0]},0).ok,true);let events=[];for(let now=.025;now<2.99;now+=.025)events.push(...domain.step(.025,now));assert.equal(events.length,0);const grenade=[...domain.grenades.values()][0];assert.ok(grenade.position[0]<1);events=domain.step(.025,3);assert.equal(events[0].kind,'explosion');assert.equal(domain.grenades.size,0);
  const s=setup('explore'),a=s.join('Alice'),b=s.join('Bruno');s.start(a);const room=s.game.roomFor(a);s.game.actor(a).position=[0,0,0];s.game.actor(b).position=[1,0,0];for(const target of room.members.values())target.protectedUntil=0;s.game.actor(b).profile.squad_id=a;
  s.game.explode(room,{position:[1,1,0],radius:7.5,damage:100,owner:a},2);assert.equal(s.game.actor(b).health,100);assert.ok(s.game.actor(a).health<100);
});
test('markers update in place, align to terrain, reach accepted allies only and cancel',()=>{
  const s=setup(),a=s.join('Alice'),b=s.join('Bruno'),enemy=s.join('Enemy');s.start(a);s.send(a,{type:'squad_invite',target:b},2);const invite=last(s,b,'squad_invite').data;s.send(b,{type:'squad_respond',invitation:invite.id,accept:true},2.1);
  s.send(a,{type:'marker',position:[12,99,7]},3);assert.deepEqual(last(s,b,'marker').data.position,[12,.05,7]);assert.equal(last(s,enemy,'marker'),undefined);
  s.send(a,{type:'marker',position:[18,-99,9]},3.5);assert.equal(s.game.actor(a).marker.position[0],18);assert.equal(s.game.social.markersFor(s.game.actor(a),3.6).length,1);
  s.send(a,{type:'marker',cancelled:true},3.6);assert.equal(last(s,b,'marker').data.cancelled,true);assert.equal(s.game.actor(a).marker,undefined);assert.equal(last(s,enemy,'marker'),undefined);
});
test('item catalogue invariants preserve exact shield/cosmetic rarity distinctions',()=>{
  assert.equal(ITEMS.mini_shield.rarity,'rare');assert.equal(ITEMS.mini_shield.shield,25);assert.equal(ITEMS.mini_shield.limit,50);assert.equal(ITEMS.big_shield.shield,50);assert.equal(ITEMS.medkit.health,100);assert.equal(ITEMS.grenade.rarity,'uncommon');
});
