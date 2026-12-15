import test from 'node:test';
import assert from 'node:assert/strict';
import {ZombieService009} from './zombies009.mjs';

function setup(players=1) {
  const world={height:()=>0,halfExtent:288};
  const room={game_mode:'zombies',members:new Map()};
  for(let id=1;id<=players;id++) room.members.set(id,{id,position:[0,0,0],alive:true});
  const zombies=new ZombieService009(world,room);
  let now=0;
  return {zombies,tick(seconds=0.1){
    for(let index=0;index<Math.ceil(seconds*10);index++) {now+=0.1;zombies.step(0.1,now);}
    return now;
  }};
}

test('wave snapshot includes living enemies and queued spawns; neither can start an interval',()=>{
  const {zombies,tick}=setup(32);
  tick(45);
  let state=zombies.snapshot();
  assert.equal(state.wave,1);
  assert.equal(state.alive,18);
  assert.equal(state.pending_spawn,30);
  assert.equal(state.remaining,48);
  assert.equal(state.countdown,0);
  const now=tick();
  for(const enemy of zombies.enemies.values()) zombies.damage(enemy.id,10000,now);
  state=zombies.snapshot();
  assert.equal(state.alive,0);
  assert.equal(state.remaining,30);
  assert.equal(state.countdown,0,'Queued enemies keep the wave active even when none are currently alive.');
  tick(1.2);
  state=zombies.snapshot();
  assert.equal(state.wave,1);
  assert.equal(state.remaining,30);
  assert.ok(state.alive>0);
  assert.equal(state.countdown,0);
  assert.equal(zombies.takeEvents().filter(event=>event.kind==='wave_completed').length,0);
});

test('all ten waves require every living enemy to die and finish exactly once',()=>{
  const {zombies,tick}=setup();
  let completed=0;
  let finished=0;
  for(let expected=1;expected<=10;expected++) {
    for(let guard=0;zombies.wave<expected && guard<150;guard++) tick();
    assert.equal(zombies.wave,expected);
    // Drain the real spawn queue through the normal service capacity and damage paths.
    for(let guard=0;zombies.pendingSpawn>0 && guard<1000;guard++) {
      const now=tick();
      if(zombies.pendingSpawn>0) for(const enemy of zombies.enemies.values()) zombies.damage(enemy.id,10000,now);
    }
    assert.equal(zombies.pendingSpawn,0);
    const survivor=[...zombies.enemies.values()].find(enemy=>enemy.alive);
    assert.ok(survivor,'The final queued enemy is alive before wave clearance.');
    const now=tick();
    for(const enemy of zombies.enemies.values()) if(enemy.id!==survivor.id) zombies.damage(enemy.id,10000,now);
    tick(9);
    const held=zombies.snapshot();
    assert.equal(held.wave,expected);
    assert.equal(held.remaining,1);
    assert.equal(held.countdown,0);
    assert.equal(held.completed,false);
    assert.equal(held.waves_completed,expected-1);
    zombies.damage(survivor.id,10000,tick());
    tick();
    const clear=zombies.snapshot();
    assert.equal(clear.remaining,0);
    assert.equal(clear.waves_completed,expected);
    assert.equal(clear.completed,expected===10);
    assert.equal(clear.countdown>0,expected<10);
    for(const event of zombies.takeEvents()) {
      if(event.kind==='wave_completed') completed++;
      if(event.kind==='match_finished') finished++;
    }
  }
  tick(20);
  assert.equal(zombies.wave,10);
  assert.equal(zombies.snapshot().phase,'finished');
  assert.equal(completed,10);
  assert.equal(finished,1);
  assert.deepEqual(zombies.takeEvents(),[]);
});
