import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';

const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,safe:()=>true,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function fixture(mode='battle_royale',bots=3){
 const game=new GameService({weapons:data.weapons,world:flat}),out=new Map();let owner=0,code='';
 const join=nick=>{const id=game.connect(message=>out.get(id)?.push(structuredClone(message)),0);out.set(id,[]);game.receive(id,{type:'hello',action:owner?'join':'create',code,version:VERSION,game_mode:mode,battle_options:{bot_count:bots},profile:{nick}},0);owner||=id;code=game.roomFor(owner).code;return id;};
 const humans=[join('FirstHuman'),join('SecondHuman'),join('ThirdHuman')];
 startLoaded(game,owner,1);const room=game.roomFor(owner);
 if(room.battle){room.battle.phase='active';for(const actor of room.battle.actors.values())actor.flight_state='ground';}
 for(const actor of room.members.values()){
  actor.position=[(actor.id%11)*3,0,0];actor.protectedUntil=0;actor.weapon_id='rifle';actor.magazines.rifle=17;
  const inventory=room.stage.inventories.get(actor.id);
  inventory.slots=[room.stage.stack('rifle',1,23,'epic'),room.stage.stack('shotgun',1,4),room.stage.stack('mini_shield',5),room.stage.stack('medkit',2),room.stage.stack('grenade',4),room.stage.stack('sniper',1,2,'legendary')];
  inventory.selected=0;inventory.reserves={light:61,medium:173,shells:18,heavy:8,belt:43};
 }
 return {game,room,out,humans};
}

test('P2 private spectator slots follow the real living killer and cannot mutate match inventory',()=>{
 const f=fixture(),[viewer,killer]=f.humans,battle=f.room.battle;
 for(const id of [0,-1,999999,...f.humans]){const packet=battle.snapshot(10,id);assert.equal(packet.spectator_target,0);assert.deepEqual(packet.spectator_inventory,{});}
 f.game.eliminate(f.game.actor(viewer),f.game.actor(killer),10,'rifle');
 const actor=f.game.actor(killer),inventory=f.room.stage.inventories.get(killer);actor.reloadUntil=14.5;
 const packet=battle.snapshot(10,viewer),observed=packet.spectator_inventory;
 assert.equal(packet.spectator_target,killer);assert.equal(observed.actor_id,killer);assert.equal(observed.inventory.slots.length,6);
 assert.deepEqual(observed.inventory.slots.map(s=>s.id),['rifle','shotgun','mini_shield','medkit','grenade','sniper']);
 assert.equal(observed.inventory.slots[0].rarity,'epic');assert.equal(observed.inventory.slots[5].rarity,'legendary');assert.equal(observed.inventory.slots[0].magazine,17);assert.equal(observed.ammo,17);
 assert.equal(observed.inventory.slots[2].count,5);assert.equal(observed.inventory.slots[4].count,4);assert.equal(observed.inventory.reserves.medium,173);assert.equal(observed.reloading,true);assert.equal(observed.reload_remaining,4.5);
 assert.ok(packet.participants.every(p=>!('inventory'in p)&&!('slots'in p)&&!('reserves'in p)));
 observed.inventory.slots[0].magazine=999;observed.inventory.slots[2].count=999;observed.inventory.reserves.medium=0;
 assert.equal(inventory.slots[0].magazine,23);assert.equal(inventory.slots[2].count,5);assert.equal(inventory.reserves.medium,173);
 inventory.selected=5;inventory.slots[2].count=4;inventory.reserves.heavy=7;actor.weapon_id='sniper';actor.magazines.sniper=1;actor.reloadUntil=0;
 const next=battle.snapshot(11,viewer).spectator_inventory;assert.equal(next.inventory.selected,5);assert.equal(next.inventory.slots[5].magazine,1);assert.equal(next.inventory.slots[2].count,4);assert.equal(next.inventory.reserves.heavy,7);assert.equal(next.reloading,false);
 assert.deepEqual(battle.snapshot(11,killer).spectator_inventory,{});
 for(const output of f.out.values())output.length=0;f.game.broadcast012(f.room,11,true);
 assert.equal(f.out.get(viewer).find(m=>m.type==='battle_state').data.spectator_inventory.actor_id,killer);
 assert.deepEqual(f.out.get(killer).find(m=>m.type==='battle_state').data.spectator_inventory,{});
});

test('P2 authoritative observation traverses human and bot killers, environmental deaths and cyclic metadata',()=>{
 const f=fixture(),[viewer,one,two]=f.humans,battle=f.room.battle,bots=[...battle.actors.values()].filter(a=>a.bot).map(a=>a.id);
 f.game.eliminate(f.game.actor(viewer),f.game.actor(one),10,'rifle');assert.equal(battle.snapshot(10,viewer).spectator_target,one);
 f.game.eliminate(f.game.actor(one),f.game.actor(two),12,'sniper');assert.equal(battle.snapshot(12,viewer).spectator_target,two);assert.equal(battle.snapshot(12,one).spectator_target,two);
 f.game.eliminate(f.game.actor(two),f.game.actor(bots[0]),14,'rifle');assert.equal(battle.snapshot(14,viewer).spectator_target,bots[0]);assert.equal(battle.snapshot(14,viewer).spectator_inventory.inventory.slots.length,6);
 f.game.damageHealth(f.game.actor(bots[0]),100,16,'storm');assert.equal(battle.snapshot(16,viewer).spectator_target,bots[1]);
 battle.spectatorTargets.delete(viewer);battle.results.get(viewer).killer_id=one;battle.results.get(one).killer_id=two;battle.results.get(two).killer_id=one;
 assert.equal(battle.snapshot(17,viewer).spectator_target,bots[1]);
 // The elimination trace may reach the authority before the BR result table.
 battle.results.delete(viewer);f.game.actor(viewer).knocked_by=one;battle.results.delete(one);f.game.actor(one).knocked_by=two;battle.results.delete(two);f.game.actor(two).knocked_by=bots[2];battle.spectatorTargets.delete(viewer);
 assert.equal(battle.snapshot(17.1,viewer).spectator_target,bots[2]);
 battle.phase='finished';const terminal=battle.snapshot(18,viewer);assert.equal(terminal.spectator_target,0);assert.deepEqual(terminal.spectator_inventory,{});
});

test('P2 actual sniper headshot emits one confirmed kill with real IDs and incremented counter',()=>{
 const f=fixture(),[shooter,victim,unrelated]=f.humans,a=f.game.actor(shooter),b=f.game.actor(victim);
 a.position=[0,0,0];b.position=[0,0,-10];f.game.actor(unrelated).position=[50,0,50];
 for(const bot of f.room.members.values())if(bot.bot)bot.position=[100,0,100];
 const inventory=f.room.stage.inventories.get(shooter);inventory.selected=5;a.weapon_id='sniper';a.magazines.sniper=2;
 for(const output of f.out.values())output.length=0;
 const direction=[0,.27,-10],length=Math.hypot(...direction);const shot=f.game.attack(a,direction.map(v=>v/length),1,10);
 assert.equal(shot.hits.length,1);assert.equal(shot.hits[0].headshot,true);assert.equal(shot.hits[0].killed,true);assert.equal(b.alive,false);
 const kills=f.out.get(shooter).filter(m=>m.type==='feed'&&m.data.kind==='kill');assert.equal(kills.length,1);
 assert.equal(kills[0].data.confirmed,true);assert.equal(kills[0].data.headshot,true);assert.equal(kills[0].data.killer_id,shooter);assert.equal(kills[0].data.victim_id,victim);assert.equal(kills[0].data.total_kills,1);
 f.game.eliminate(b,a,11,'sniper',true);assert.equal(f.out.get(shooter).filter(m=>m.type==='feed'&&m.data.kind==='kill').length,1);assert.equal(a.profile.kills,1);
});

test('P2 knockdown and zombie damage do not masquerade as a personal player elimination',()=>{
 const f=fixture('explore',0),[shooter,victim,ally]=f.humans,a=f.game.actor(shooter),b=f.game.actor(victim);
 b.profile.squad_id=99;f.game.actor(ally).profile.squad_id=99;
 for(const output of f.out.values())output.length=0;
 const hit=f.game.damageActor(b,100,10,a,'rifle',true);assert.equal(hit.downed,true);assert.equal(hit.killed,false);assert.equal(a.profile.kills,0);
 assert.equal(f.out.get(shooter).filter(m=>m.type==='feed'&&m.data.kind==='kill').length,0);
 const downed=f.out.get(shooter).find(m=>m.type==='feed'&&m.data.kind==='downed');assert.ok(downed);assert.equal(downed.data.confirmed,undefined);
 const zombies=fixture('zombies',0),owner=zombies.game.actor(zombies.humans[0]);
 for(const output of zombies.out.values())output.length=0;
 // Exercise the existing spawner and real attack/feed path, not a second
 // zombie API or a synthetic player-elimination event.
 owner.position=[0,0,0];owner.weapon_id='sniper';owner.magazines.sniper=2;
 zombies.room.stage.inventories.get(owner.id).selected=5;
 for(const other of zombies.room.members.values())if(other.id!==owner.id)other.position=[50,0,50];
 assert.equal(zombies.room.zombies._spawn([0,0,-14],9,0,[]),true);
 const zombie=[...zombies.room.zombies.enemies.values()][0];assert.ok(zombie);
 const direction=[0,.27,-14],length=Math.hypot(...direction);
 zombies.game.attack(owner,direction.map(v=>v/length),1,10);
 assert.equal(zombie.alive,false);assert.equal(owner.profile.kills,0);
 const messages=zombies.out.get(owner.id);
 assert.ok(messages.some(m=>m.type==='zombie_event'&&m.event.killed));
 assert.ok(messages.some(m=>m.type==='feed'&&m.data.kind==='zombie_kill'));
 assert.equal(messages.filter(m=>m.type==='feed'&&m.data.kind==='kill').length,0);
});


test('P2 observed consumable progress is private, copied, cancellable and follows the approved actor',()=>{
 const f=fixture(),[viewer,killer,other]=f.humans,battle=f.room.battle;
 f.game.eliminate(f.game.actor(viewer),f.game.actor(killer),10,'rifle');
 const action={item:'big_shield',slot:2,started:10,duration:5,position:[1,0,2],damage_revision:8};
 f.room.stage.actions.set(killer,action);
 const observed=battle.snapshot(11.25,viewer).spectator_inventory;
 assert.equal(observed.actor_id,killer);assert.equal(observed.action.item,'big_shield');assert.equal(observed.action.remaining,3.75);
 assert.equal('position'in observed.action,false);assert.equal('damage_revision'in observed.action,false);
 observed.action.item='modified';assert.equal(action.item,'big_shield');assert.deepEqual(action.position,[1,0,2]);
 assert.deepEqual(battle.snapshot(11.25,killer).spectator_inventory,{});assert.deepEqual(battle.snapshot(11.25,other).spectator_inventory,{});
 f.room.stage.actions.delete(killer);assert.deepEqual(battle.snapshot(12,viewer).spectator_inventory.action,{});
 f.game.eliminate(f.game.actor(killer),f.game.actor(other),13,'rifle');
 f.room.stage.actions.set(other,{item:'medkit',slot:3,started:12,duration:8});
 const next=battle.snapshot(14,viewer).spectator_inventory;assert.equal(next.actor_id,other);assert.equal(next.action.item,'medkit');assert.equal(next.action.remaining,6);
});
