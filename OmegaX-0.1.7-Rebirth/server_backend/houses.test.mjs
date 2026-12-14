import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createWorld} from './game.mjs';

const base={samples:2,step:20,half_extent:10,heights:[0,0,0,0],trees:[]};

test('casas rotacionadas sustentam jogadores e rampas sem alterar o chão externo',()=>{
  const world=createWorld({...base,floors:[{origin:[0,1,0],yaw:Math.PI/2,size:[4,4],
    steps:[{region:[-1,-4,2,2],low:-1,high:0}]}]});
  assert.equal(world.height(0,0),1);
  assert.ok(Math.abs(world.height(-3,0)-0.5)<1e-8);
  assert.equal(world.height(0,3),0);
  assert.equal(world.height(-5,0),0);
});

test('paredes orientadas bloqueiam tiros, sem fechar uma abertura que está livre',()=>{
  const a=Math.PI/4,c=Math.cos(a),s=Math.sin(a);
  const world=createWorld({...base,obstacles:[{origin:[0,1,-2],basis:[[c,0,-s],[0,1,0],[s,0,c]],size:[2,2,0.3]}]});
  const hit=world.block([0,1,2],[0,0,-1],10);
  assert.ok(hit.hit&&hit.distance>3&&hit.distance<4);
  assert.ok(hit.normal[2]>0.5);
  const clear=world.block([4,1,2],[0,0,-1],6);
  assert.equal(clear.hit,false);
});

test('raio dentro da parede e raio paralelo mantêm resultados finitos',()=>{
  const world=createWorld({...base,obstacles:[{origin:[0,1,-2],basis:[[1,0,0],[0,1,0],[0,0,1]],size:[2,2,0.3]}]});
  assert.equal(world.block([0,1,-2],[1,0,0],5).distance,0);
  const clear=world.block([0,3,-2],[1,0,0],5);
  assert.equal(clear.hit,false);
  assert.equal(clear.distance,5);
});

test('frontão triangular bloqueia sua face e preserva os cantos vazios',()=>{
  const points=[[-2,2,-2],[2,2,-2],[0,4,-2],[-2,2,-2.2],[2,2,-2.2],[0,4,-2.2]];
  const world=createWorld({...base,convexes:[{points}]});
  const hit=world.block([0,3.2,0],[0,0,-1],5);
  assert.ok(hit.hit&&Math.abs(hit.distance-2)<1e-6);
  assert.ok(hit.normal[2]>0.9);
  assert.equal(world.block([1.8,2.8,0],[0,0,-1],5).hit,false);
});

test('exportação 0.0.9 conserva metros, relevo completo e props da partida',()=>{
  const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url),'utf8'));
  assert.equal(data.version,'0.1.8-r1');
  assert.equal(data.half_extent,288);
  assert.equal(data.step,4.5);
  assert.equal(data.samples,129);
  assert.equal(data.heights.length,129*129);
  assert.equal(data.floors.length,9);
  assert.equal(data.trees.length,725); // Six forest healing clearings, the irregular shoreline and (0.1.9) the six new map locations exclude trees.
  assert.equal(data.props.filter(p=>p.type==='bush').length,257); // 0.1.9: arbustos dentro dos novos locais do mapa saem.
  assert.equal(data.props.filter(p=>p.type==='rock').length,48);
  assert.equal(data.props.filter(p=>p.type==='car').length,18);
  assert.equal(data.convexes.length,21+48+20); // 0.1.9: +17 peças inclinadas/cilíndricas dos novos locais; 0.2.0: +3 (turbina e rampas das entradas).
  const world=createWorld(data);
  assert.equal(world.halfExtent,288);
  assert.equal(world.height(-288,-288),data.heights[0]);
  assert.equal(world.height(288,288),data.heights.at(-1));
  for(const prop of data.props.filter(p=>p.type==='car'||p.type==='rock')) {
    const [x,y,z]=prop.position;
    const hit=world.block([x,y+12,z],[0,-1,0],11.75);
    assert.equal(hit.hit,true,`colisão do ${prop.type} em ${x},${z}`);
    assert.ok(hit.distance<11.75);
  }
});

test('pontos de zumbis exportados ficam fora dos interiores e dos props sólidos',()=>{
  const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url),'utf8'));
  assert.ok(data.zombie_spawns.length>=24);
  for(const [x,y,z] of data.zombie_spawns) {
    assert.ok([x,y,z].every(Number.isFinite));
    assert.ok(Math.abs(x)<280&&Math.abs(z)<280);
    for(const floor of data.floors) {
      const dx=x-floor.origin[0],dz=z-floor.origin[2],c=Math.cos(floor.yaw),s=Math.sin(floor.yaw);
      const lx=c*dx-s*dz,lz=s*dx+c*dz;
      assert.ok(Math.abs(lx)>floor.size[0]/2+2.5||lz< -floor.size[1]/2-6||lz>floor.size[1]/2+2.5);
    }
    for(const prop of data.props.filter(p=>p.type!=='bush')) {
      const radius=prop.type==='car'?3.2:prop.scale[0]*1.25;
      assert.ok(Math.hypot(x-prop.position[0],z-prop.position[2])>=radius);
    }
  }
});
