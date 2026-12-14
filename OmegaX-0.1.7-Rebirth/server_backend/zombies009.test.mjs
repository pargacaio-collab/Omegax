import test from 'node:test';
import assert from 'node:assert/strict';
import {ZombieService009,MAX_ZOMBIES_009,AMBIENT_ZOMBIES_009} from './zombies009.mjs';

function setup(mode='explore',world={}) {
  const map={height:()=>0,block:(_origin,_direction,range)=>({distance:range,hit:false}),halfExtent:288,...world};
  const room={game_mode:mode,members:new Map([[2,{id:2,position:[0,0,0],alive:true}]])};
  return {world:map,room,zombies:new ZombieService009(map,room)};
}

function run(zombies,seconds,start=0) {
  let now=start;
  for(let index=0;index<Math.ceil(seconds*10);index++) {now+=0.1;zombies.step(0.1,now);}
  return now;
}

test('exploração mantém oito zumbis ambientes com snapshot compatível e posições exteriores',()=>{
  const {zombies}=setup();
  zombies.step(0.1,0.1);
  const state=zombies.snapshot();
  // 0.2.1: a horda corrompida da floresta também existe no modo livre (corrupted020.test.mjs).
  const ambient=state.enemies.filter(enemy=>!enemy.corrupted);
  assert.equal(ambient.length,AMBIENT_ZOMBIES_009);
  assert.equal(zombies.aliveCount(false),8);
  assert.equal(state.mode,'explore');
  assert.ok(Number.isInteger(state.sequence));
  for(const enemy of ambient) {
    assert.ok(enemy.id>0);
    assert.equal(enemy.hp,enemy.health);
    assert.ok(enemy.max_hp>=enemy.hp);
    assert.ok(enemy.position.every(Number.isFinite));
    assert.ok(Math.hypot(enemy.position[0],enemy.position[2])>=12);
    assert.equal(enemy.alive,true);
    assert.ok([0,1,2].includes(enemy.state));
    assert.equal(enemy.spawned_at,0.1);
  }
});

test('PVP nunca cria zumbis e mudar de modo remove os inimigos existentes',()=>{
  const {zombies,room}=setup('pvp');
  run(zombies,30);
  assert.equal(zombies.enemies.size,0);
  assert.equal(zombies.snapshot().mode,'pvp');
  room.game_mode='explore';
  zombies.step(0.1,30.1);
  assert.equal(zombies.aliveCount(false),8);
  room.game_mode='pvp';
  assert.deepEqual(zombies.step(0.1,30.2),[]);
  assert.equal(zombies.enemies.size,0);
  assert.equal(zombies.snapshot().kills,0);
});

test('spawn rejeita o centro de casas com telhado e procura um ponto livre',()=>{
  const house={min:50,max:70};
  const {zombies}=setup('explore',{
    spawnPoints:[[60,0,60]],
    block:(origin,direction,range)=>Math.abs(direction[1])>0.8 && origin[0]>=house.min && origin[0]<=house.max && origin[2]>=house.min && origin[2]<=house.max
      ? {distance:2,hit:true} : {distance:range,hit:false}
  });
  zombies.step(0.1,0.1);
  assert.ok(zombies.aliveCount()>0);
  for(const enemy of zombies.enemies.values()) {
    assert.ok(enemy.position[0]<house.min || enemy.position[0]>house.max || enemy.position[2]<house.min || enemy.position[2]>house.max,
      'Um zumbi não pode nascer embaixo do telhado da casa.');
  }
});

test('spawn recusa mapas sem solo válido e volumes completamente bloqueados',()=>{
  const invalid=setup('explore',{height:()=>NaN});
  invalid.zombies.step(0.1,0.1);
  assert.equal(invalid.zombies.enemies.size,0);
  const blocked=setup('explore',{block:()=>({distance:0,hit:true})});
  blocked.zombies.step(0.1,0.1);
  assert.equal(blocked.zombies.enemies.size,0);
});

test('zumbis atacam apenas jogadores vivos próximos, respeitando cadência e obstáculos',()=>{
  const {zombies,room,world}=setup();
  zombies.step(0.1,0.1);
  const enemy=zombies.enemies.values().next().value;
  enemy.position=[20,0.02,20];
  enemy.nextAttack=0;
  room.members.get(2).position=[21,0,20];
  const first=zombies.step(0.1,1);
  assert.equal(first.length,1);
  assert.equal(first[0].target,2);
  assert.equal(first[0].zombie_id,enemy.id);
  assert.ok(first[0].damage>0);
  assert.equal(zombies.step(0.1,1.2).length,0);
  world.block=()=>({distance:0.2,hit:true});
  assert.equal(zombies.step(0.1,2.3).length,0,'Uma parede impede dano através de construções.');
  world.block=(_o,_d,range)=>({distance:range,hit:false});
  assert.equal(zombies.step(0.1,2.4).length,1);
  room.members.get(2).alive=false;
  assert.equal(zombies.step(0.1,4).length,0);
});

test('movimento segue alvos próximos e permanece parado atrás de barreiras sem atravessá-las',()=>{
  const {zombies,room,world}=setup();
  zombies.step(0.1,0.1);
  const enemy=zombies.enemies.values().next().value;
  enemy.position=[30,0.02,30];
  room.members.get(2).position=[40,0,30];
  zombies.step(0.1,1);
  assert.ok(enemy.position[0]>30);
  assert.equal(enemy.state,1);
  const before=[...enemy.position];
  world.block=()=>({distance:0.01,hit:true});
  zombies.step(0.1,1.1);
  assert.deepEqual(enemy.position,before);
  world.block=(_o,_d,range)=>({distance:range,hit:false});
  room.members.get(2).position=[-100,0,-100];
  zombies.step(0.1,1.2);
  assert.equal(enemy.state,0,'Zumbis ambientes não perseguem jogadores do outro lado do mapa.');
});

test('dano é autoritativo, inclui headshot e conserva a morte para sua animação',()=>{
  const {zombies}=setup();
  zombies.step(0.1,0.1);
  const enemy=zombies.enemies.values().next().value;
  const hit=zombies.damage(enemy.id,24,1,true);
  assert.equal(hit.damage,24);
  assert.equal(hit.hp,36);
  assert.equal(hit.headshot,true);
  assert.equal(hit.killed,false);
  const killed=zombies.damage(enemy.id,500,1.1,false);
  assert.equal(killed.damage,36);
  assert.equal(killed.killed,true);
  assert.equal(enemy.state,3);
  assert.equal(enemy.alive,false);
  assert.equal(enemy.death_at,1.1);
  assert.equal(zombies.snapshot().kills,1);
  assert.equal(zombies.damage(enemy.id,20,1.2),null,'Cadáveres não geram kills ou XP duplicados.');
  zombies.step(0.1,1.5);
  assert.ok(zombies.enemies.has(enemy.id));
  zombies.step(0.1,2.1);
  assert.ok(!zombies.enemies.has(enemy.id));
});

test('ondas aguardam preparação, aumentam e não começam a próxima antes de eliminar a atual',()=>{
  const {zombies}=setup('zombies');
  run(zombies,2.5);
  assert.equal(zombies.aliveCount(),0);
  assert.equal(zombies.wave,0);
  let now=run(zombies,8,2.5);
  assert.equal(zombies.wave,1);
  assert.equal(zombies.aliveCount(),8);
  assert.equal(zombies.pendingSpawn,0);
  run(zombies,10,now);
  assert.equal(zombies.wave,1);
  now+=10;
  for(const enemy of zombies.enemies.values()) zombies.damage(enemy.id,1000,now);
  now=run(zombies,6.5,now);
  assert.equal(zombies.wave,1);
  run(zombies,8,now);
  assert.equal(zombies.wave,2);
  assert.equal(zombies.aliveCount(),10);
  assert.ok([...zombies.enemies.values()].every(enemy=>enemy.max_hp===68));
});

test('uma sala cheia continua limitada a dezoito zumbis ativos e mantém a fila pendente',()=>{
  const {zombies,room}=setup('zombies');
  for(let id=3;id<34;id++) room.members.set(id,{id,position:[id%8*2,0,Math.floor(id/8)*2],alive:true});
  run(zombies,60);
  assert.equal(zombies.enemies.size,MAX_ZOMBIES_009);
  assert.equal(zombies.aliveCount(),18);
  assert.equal(zombies.pendingSpawn,30);
  assert.equal(zombies.wave,1);
});

test('exploração repõe uma baixa após o intervalo, sem spawn próximo do jogador',()=>{
  const {zombies,room}=setup();
  zombies.step(0.1,0.1);
  const enemy=zombies.enemies.values().next().value;
  zombies.damage(enemy.id,1000,0.2);
  run(zombies,19,0.2);
  assert.equal(zombies.aliveCount(false),7);
  run(zombies,2,19.2);
  assert.equal(zombies.aliveCount(false),8);
  for(const entry of zombies.enemies.values()) if(!entry.corrupted) assert.ok(distanceXZ(entry.position,room.members.get(2).position)>=12);
});

test('entradas inválidas não causam dano nem geram valores não finitos no snapshot',()=>{
  const {zombies}=setup();
  zombies.step(0.1,0.1);
  for(const amount of [NaN,Infinity,-1,0]) assert.equal(zombies.damage(1,amount,1),null);
  assert.equal(zombies.damage(1,10,NaN),null);
  assert.deepEqual(zombies.step(NaN,1),[]);
  assert.deepEqual(zombies.step(-1,1),[]);
  assert.deepEqual(zombies.step(0.1,Infinity),[]);
  const snapshot=zombies.snapshot();
  snapshot.enemies[0].position[0]=NaN;
  assert.ok(Number.isFinite(zombies.enemies.get(snapshot.enemies[0].id).position[0]));
  assert.ok(!JSON.stringify(zombies.snapshot()).includes('null'));
});

const distanceXZ=(a,b)=>Math.hypot(a[0]-b[0],a[2]-b[2]);
