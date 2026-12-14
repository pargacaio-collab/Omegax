// 0.2.0: zumbis corrompidos da Floresta Corrompida no Battle Royale online.
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {ZombieService009,CORRUPTED_CENTER_020,CORRUPTED_RADIUS_020,CORRUPTED_ALIVE_020,CORRUPTED_TOTAL_020,CORRUPTED_HP_020,CORRUPTED_DAMAGE_020,CORRUPTED_LEASH_020} from './zombies009.mjs';
import {StageAuthority011,CORRUPTED_AMMO_DROP_CHANCE} from './stage011.mjs';
import {createWorld} from './game.mjs';

const flat={height:()=>0,block:(_o,_d,range)=>({distance:range,hit:false}),halfExtent:288};
function setup(position,mode='battle_royale'){
  const room={game_mode:mode,members:new Map([[2,{id:2,position,alive:true}]])};
  return {room,zombies:new ZombieService009(flat,room)};
}
const run=(zombies,seconds,start=0)=>{let now=start;const attacks=[];for(let i=0;i<Math.ceil(seconds*10);i++){now+=0.1;attacks.push(...zombies.step(0.1,now));}return {now,attacks};};
const inZone=p=>Math.hypot(p[0]-CORRUPTED_CENTER_020[0],p[2]-CORRUPTED_CENTER_020[2])<CORRUPTED_RADIUS_020;

test('a floresta corrompida do servidor fica no mesmo lugar do jogo (world_layout.gd)',()=>{
  const layout=readFileSync(new URL('../scripts/world_layout.gd',import.meta.url),'utf8');
  assert.match(layout,/"corrupted_forest".*"at": Vector2\(-55, 134\)/);
  assert.match(layout,/CORRUPTED_ZONE_RADIUS := 42\.0/);
  const rules=readFileSync(new URL('../network/zombie_rules.gd',import.meta.url),'utf8');
  for(const [name,value] of [['CORRUPTED_ALIVE',CORRUPTED_ALIVE_020],['CORRUPTED_TOTAL',CORRUPTED_TOTAL_020],['CORRUPTED_HP',CORRUPTED_HP_020],['CORRUPTED_DAMAGE',CORRUPTED_DAMAGE_020]])
    assert.match(rules,new RegExp(`const ${name} := ${value}\\b`));
});

test('no Battle Royale nasce uma horda corrompida dentro da floresta, e só nela',()=>{
  const {zombies}=setup([150,0,-150]);
  zombies.step(0.1,0.1);
  const state=zombies.snapshot();
  assert.equal(state.enemies.length,CORRUPTED_ALIVE_020);
  for(const enemy of state.enemies){
    assert.equal(enemy.corrupted,true);
    assert.equal(enemy.max_hp,CORRUPTED_HP_020);
    assert.ok(inZone(enemy.position),JSON.stringify(enemy.position));
  }
  // Longe da floresta ninguém é perseguido nem atacado.
  const before=state.enemies.map(e=>e.position.join());
  const {attacks}=run(zombies,8,0.1);
  assert.equal(attacks.length,0);
  assert.deepEqual(zombies.snapshot().enemies.map(e=>e.position.join()),before);
});

test('quem entra na floresta é perseguido e mordido com o dano corrompido; acima (avião) não',()=>{
  const near=[CORRUPTED_CENTER_020[0]+3,0,CORRUPTED_CENTER_020[2]+3];
  const {room,zombies}=setup([near[0],60,near[2]]);
  let result=run(zombies,6);
  assert.equal(result.attacks.length,0,'quem está no alto não vira alvo');
  room.members.get(2).position=near;
  result=run(zombies,20,result.now);
  assert.ok(result.attacks.length>0);
  for(const attack of result.attacks){assert.equal(attack.corrupted,true);assert.equal(attack.damage,CORRUPTED_DAMAGE_020);assert.equal(attack.target,2);}
});

test('a horda não sai da floresta atrás de quem foge, e volta para casa',()=>{
  const near=[CORRUPTED_CENTER_020[0]+2,0,CORRUPTED_CENTER_020[2]];
  const {room,zombies}=setup(near);
  let {now}=run(zombies,6);
  room.members.get(2).position=[CORRUPTED_CENTER_020[0]+CORRUPTED_LEASH_020+30,0,CORRUPTED_CENTER_020[2]];
  ({now}=run(zombies,40,now));
  for(const enemy of zombies.snapshot().enemies) if(enemy.alive) assert.ok(inZone(enemy.position));
});

test('matar um corrompido conta, repõe a horda até o limite e larga munição com a chance definida',()=>{
  const {zombies}=setup([150,0,-150]);
  zombies.step(0.1,0.1);
  const id=zombies.snapshot().enemies[0].id;
  const hit=zombies.damage(id,500,0.2);
  assert.equal(hit.killed,true);assert.equal(hit.corrupted,true);
  let {now}=run(zombies,30,0.2);
  assert.equal(zombies.aliveCount(),CORRUPTED_ALIVE_020);
  // Reposição limitada: depois do total por partida, ninguém mais nasce.
  for(let round=0;round<40;round++){for(const e of zombies.snapshot().enemies)if(e.alive)zombies.damage(e.id,500,now);({now}=run(zombies,25,now));}
  assert.ok(zombies.corruptedSpawned<=CORRUPTED_TOTAL_020);
  assert.equal(zombies.aliveCount(),0);
  const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))),world=createWorld(data);
  let drops=0;const trials=400;
  const stage=new StageAuthority011({world,weapons:data.weapons,mode:'battle_royale',seed:20200});
  for(let i=0;i<trials;i++){
    stage.drops.clear();
    stage.onZombieKilled({killed:true,corrupted:true,position:[-55,2,134]},'rifle',2);
    if(stage.drops.size){drops++;assert.match([...stage.drops.values()][0].item,/^ammo_/);}
    // Zumbi comum no BR continua sem largar nada.
    stage.drops.clear();stage.onZombieKilled({killed:true,position:[-55,2,134]},'rifle',2);assert.equal(stage.drops.size,0);
  }
  assert.ok(Math.abs(drops/trials-CORRUPTED_AMMO_DROP_CHANCE)<0.08,String(drops));
});

test('0.2.1: no modo livre a horda corrompida também mora na floresta (e os comuns seguem iguais)',()=>{
  const {zombies}=setup([0,0,0],'explore');
  zombies.step(0.1,0.1);
  const enemies=zombies.snapshot().enemies;
  const horde=enemies.filter(e=>e.corrupted);
  assert.equal(horde.length,CORRUPTED_ALIVE_020);
  assert.ok(horde.every(e=>inZone(e.position)));
  assert.equal(enemies.length-horde.length,8);
  // Longe da floresta ninguém da horda persegue o jogador.
  const before=horde.map(e=>[...e.position]);
  run(zombies,3,0.1);
  const after=zombies.snapshot().enemies.filter(e=>e.corrupted);
  assert.ok(after.every((e,i)=>inZone(e.position) && Math.hypot(e.position[0]-before[i][0],e.position[2]-before[i][2])<3));
});

test('0.2.1: no modo zumbis (ondas) e no PvP a horda corrompida não entra',()=>{
  for(const mode of ['zombies','pvp']){
    const {zombies}=setup([0,0,0],mode);
    run(zombies,4);
    assert.ok(zombies.snapshot().enemies.every(e=>e.corrupted===false));
  }
});
