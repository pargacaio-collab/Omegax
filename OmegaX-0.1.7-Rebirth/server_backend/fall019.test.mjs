import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';import {GameService,VERSION} from './game.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))),flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
test('0.1.9 fall damage is self-only, bypasses shield, is clamped and ignored before the match',()=>{
  const game=new GameService({weapons:data.weapons,world:flat}),ids=[];let code='';
  for(let n=0;n<2;n++){const id=game.connect(()=>{},0);game.receive(id,{type:'hello',action:code?'join':'create',code,version:VERSION,game_mode:'pvp',pvp_options:{max_players:4,team_mode:'auto',team_count:2},profile:{nick:`Fall_${n}`}},0);if(!code)code=game.roomFor(id).code;ids.push(id);}
  const a=game.actor(ids[0]),b=game.actor(ids[1]);
  game.receive(ids[0],{type:'fall_damage',amount:40},0.5);assert.equal(a.health,100,'nothing before start');
  startLoaded(game,ids[0],1);assert.equal(game.roomFor(ids[0]).started,true);
  a.shield=50;game.receive(ids[0],{type:'fall_damage',amount:30},2);assert.equal(a.health,70);assert.equal(a.shield,50);assert.equal(b.health,100);
  game.receive(ids[0],{type:'fall_damage',amount:9999},3);assert.equal(a.alive,false,'clamped to 100 still lethal at 70hp');
  game.receive(ids[1],{type:'fall_damage',amount:'x'},4);assert.equal(b.health,100,'invalid ignored');
});
