import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Storm012,createBotNickname,STORM_CONFIG,hasFormedZone,isStormExposed} from './storm012.mjs';
import {WEAPON_BALANCE,damageAtDistance,falloffFactor,botWeaponRange,zombieDamage} from './combat_balance012.mjs';
import {GameService,VERSION} from './game.mjs';

test('all authoritative storm phases nest on valid land and finish at zero radius',()=>{
  const storm=new Storm012(72,{heightAt:()=>2,safeAt:(x,z)=>Math.max(Math.abs(x),Math.abs(z))<250});
  storm.start(0);const states=new Set(),phases=new Set();let previous=storm.currentRadius;
  for(let i=0;i<4600;i++) {
    const now=i*.25;storm.step(.25,now);states.add(storm.state);phases.add(storm.phase);
    assert.ok(storm.currentRadius<=previous+.001);
    if(storm.state==='WARNING') {
      assert.ok(Math.hypot(storm.center[0]-storm.nextCenter[0],storm.center[1]-storm.nextCenter[1])+storm.nextRadius<=storm.currentRadius+.001);
      assert.ok(storm.valid(storm.nextCenter));
    }
    if(now<STORM_CONFIG.grace_seconds) {assert.equal(storm.state,'WAITING');assert.equal(storm.isOutside([999,2,999]),false);}
    previous=storm.currentRadius;
  }
  assert.deepEqual([...states],['WAITING','WARNING','SHRINKING','PAUSED','FINAL_PHASE']);
  assert.equal(phases.size,9);assert.equal(storm.currentRadius,0);
  assert.equal(storm.isOutside([storm.center[0],2,storm.center[1]]),true);
  storm.stop(1150);assert.equal(storm.snapshot().state,'FINISHED');
  assert.deepEqual(storm.step(.25,1151,new Map([[2,{alive:true,position:[200,2,200]}]])),[]);
});

test('storm is exclusive to Battle Royale and emits only authentic outside targets',()=>{
  for(const mode of ['explore','zombies','pvp']) {
    const storm=new Storm012(1,{mode,config:{grace_seconds:0}});storm.start(0);
    assert.equal(storm.snapshot().enabled,false);
    assert.deepEqual(storm.step(.5,999,{2:{alive:true,position:[999,0,999]}}),[]);
  }
  const storm=new Storm012(1,{heightAt:()=>2,safeAt:()=>true,config:{grace_seconds:0,initial_radius:80,radii:[30],warnings:[.1],shrinks:[1],damage:[7]}});
  storm.start(0);const events=[];
  const players=new Map([[2,{alive:true,health:100,shield:100,protectedUntil:1000,position:[230,2,230]}],[3,{alive:false,position:[230,2,230]}],[4,{alive:true,position:[NaN,2,0]}]]);
  for(let i=0;i<11;i++) events.push(...storm.step(.1,i*.1,players));
  assert.equal(events.length,1);assert.equal(events[0].target,2);assert.equal(events[0].damage,7);assert.equal(events[0].reason,'storm');
  assert.equal(players.get(2).health,100,'clock returns damage without mutating the player registry');
});

test('exposure begins with the first real zone and never targets ship passengers',()=>{
  const storm=new Storm012(91,{heightAt:()=>2,safeAt:()=>true,config:{grace_seconds:1,initial_radius:80,radii:[30,10],warnings:[1,1],shrinks:[1,1],pauses:[1,1],damage:[7,9]}});
  const far=[355,110,0],players=new Map([[2,{alive:true,position:far}],[3,{alive:true,position:far}]]),actors=new Map([[2,{flight_state:'ship'}],[3,{flight_state:'ground'}]]);
  storm.start(0);
  assert.equal(storm.snapshot().zone_formed,false);
  assert.equal(isStormExposed(far,storm.snapshot()),false,'ship route beyond the island is harmless during grace');
  assert.deepEqual(storm.step(.5,.5,players,actors),[]);
  assert.equal(storm.guidance(far,.5).urgent,undefined);
  storm.step(.5,1,players,actors);
  assert.equal(storm.state,'WARNING');assert.equal(hasFormedZone(storm.snapshot()),true);
  assert.equal(storm.snapshot().reveal_progress,0,'formation gate does not depend on cosmetic reveal');
  assert.equal(isStormExposed(far,storm.snapshot(),'battle_royale','ship'),false);
  assert.equal(isStormExposed(far,storm.snapshot(),'battle_royale','ground'),true);
  let events=storm.step(.5,1.5,players,actors);
  assert.deepEqual(events.map(event=>event.target),[3],'authority receives flight state separately from player registry');
  for(const [now,state] of [[2,'SHRINKING'],[3,'PAUSED'],[4,'WARNING'],[5,'SHRINKING'],[6,'FINAL_PHASE']]) {
    storm.step(.5,now,players,actors);assert.equal(storm.state,state);
    assert.equal(storm.isOutside(far),true,`real ${state} exposure remains enabled`);
    assert.equal(storm.isOutside(far,0,'ship'),false,`ship remains protected during ${state}`);
    const center=[storm.center[0],2,storm.center[1]];
    assert.equal(storm.isOutside(center),false,`inside ${state} zone is safe`);
  }
  actors.get(2).flight_state='fall';
  events=storm.step(.5,6.5,players,actors);
  assert.deepEqual(events.map(event=>event.target),[2,3],'jumping restores genuine storm exposure');
  assert.equal(isStormExposed(far,storm.snapshot(),'pvp'),false);
  assert.equal(isStormExposed([NaN,0,0],storm.snapshot()),false);
  assert.equal(hasFormedZone({...storm.snapshot(),zone_formed:false}),false);
  storm.stop(7);assert.equal(isStormExposed(far,storm.snapshot()),false);
});

test('production battle damage handoff protects the ship and restores exposure after jumping',()=>{
  const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
  const world={height:()=>2,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
  const game=new GameService({weapons:data.weapons,world}),human=game.connect(()=>{},0);
  game.receive(human,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'StormTransport',skin:'kuro'}},0);
  const room=game.roomFor(human);startLoaded(game,human,1);
  const battle=room.battle,passenger=room.members.get(human);
  battle.storm=new Storm012(1,{heightAt:()=>2,safeAt:()=>true,config:{grace_seconds:0,initial_radius:80,radii:[30],warnings:[30],damage:[7]}});battle.storm.start(1);
  for(const actor of battle.actors.values())actor.nextThink=Infinity;
  for(let tick=0;tick<4;tick++)battle.step(.25,1+tick*.25);
  assert.equal(battle.storm.snapshot().zone_formed,true);
  assert.equal(battle.storm.isOutside(passenger.position),true,'real ship route is beyond the formed zone');
  assert.equal(passenger.health,100,'production battle passes its actor table to storm damage');
  assert.equal(battle.jump(human,2,true),true);
  for(let tick=0;tick<4;tick++)battle.step(.25,2+tick*.25);
  assert.equal(passenger.health,93,'falling actor receives actual outside storm damage');
  battle.cleanup();
});

test('safe zone guidance starts before closure and chooses walkable terrain',()=>{
  const storm=new Storm012(91,{heightAt:()=>2,safeAt:()=>true,config:{grace_seconds:0,initial_radius:250,radii:[30],warnings:[60]}});
  storm.start(0);storm.step(.1,0);const actor=[230,2,230],guide=storm.guidance(actor,.1);
  assert.equal(storm.state,'WARNING');assert.equal(guide.urgent,true);
  assert.ok(storm.valid([guide.target[0],guide.target[2]]));
  assert.deepEqual(actor,[230,2,230],'guidance never relocates an actor');
});

test('weapon bases agree with Godot and all distances share central falloff',()=>{
  const catalog=readFileSync(new URL('../scripts/weapon_catalog.gd',import.meta.url),'utf8');
  const entries=[...catalog.matchAll(/"(\w+)": \{"name": "[^"]+", "capacity": \d+, "damage": ([\d.]+), "interval": ([\d.]+), "reload_time": [\d.]+,\s+"range": ([\d.]+)/g)];
  assert.equal(entries.length,9); // 0.1.9: + rifle de precisão, escopeta tática, SMG compacta
  for(const [,id,damage,interval,range] of entries) {
    assert.deepEqual(WEAPON_BALANCE[id],{damage:Number(damage),range:Number(range),interval:Number(interval)});
    assert.equal(damageAtDistance(id,1),Number(damage));assert.equal(damageAtDistance(id,Number(range)+1),0);
    assert.equal(falloffFactor(id,Infinity),0);assert.equal(damageAtDistance(id,-1),0);
    if(id!=='melee') assert.ok(damageAtDistance(id,Number(range))<Number(damage));
  }
  assert.ok(botWeaponRange('smg')<botWeaponRange('rifle'));
  assert.ok(botWeaponRange('rifle','easy')<botWeaponRange('rifle','normal'));
  assert.ok(botWeaponRange('rifle','normal')<botWeaponRange('rifle','hard'));
  assert.deepEqual(Array.from({length:10},(_,i)=>zombieDamage(i+1)),[3,4,5,6,7,8,9,10,11,12]);
});

test('names remain unique even under repeated random choices and reserve human identities',()=>{
  const reserved=new Set(['ku robr'.replace(' ',''),'loki br'.replace(' ','')]);
  const names=Array.from({length:25},()=>createBotNickname(()=>.1,reserved));
  assert.equal(new Set(names.map(n=>n.toLowerCase())).size,25);
  assert.equal(reserved.size,27);assert.ok(names.every(n=>!/^Bot\s*\d/.test(n)));
});
