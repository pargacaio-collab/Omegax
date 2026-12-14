// 0.2.1: bots online com o mapeamento dos locais novos (laboratório, bunker, usina…).
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createWorld} from './game.mjs';
import {BotNavigation012} from './bot_navigation012.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const chests=JSON.parse(readFileSync(new URL('./chest_points_012.json',import.meta.url)));
const world=createWorld(data);
const nav=new BotNavigation012(world);nav.build();

test('021 server height includes the floors of the new buildings',()=>{
 const indoor=chests.filter(c=>c.indoor);
 assert.equal(indoor.length,3);
 for(const chest of indoor)assert.ok(Math.abs(world.height(chest.position[0],chest.position[2])-chest.position[1])<.02,'height at the indoor chest is the floor');
});

test('021 nav graph has the new site points and none of the grid inside buildings',()=>{
 assert.ok(data.poi_nav_points.length>=40);
 for(const point of data.poi_nav_points)assert.ok(nav.points.some(p=>Math.hypot(p[0]-point[0],p[2]-point[2])<.01));
 const grid=nav.points.slice(nav.points.length-nav.points.filter(p=>Number.isInteger(p[0])&&Number.isInteger(p[2])&&p[0]%24===0&&p[2]%24===0).length);
 assert.ok(grid.every(p=>!world.navExclude(p[0],p[2])),'no grid point inside a building');
});

test('021 bots find a wall-free route from outside to every indoor chest',()=>{
 for(const chest of chests.filter(c=>c.indoor)){
  const goal=[chest.approach[0],world.height(chest.approach[0],chest.approach[2])+.05,chest.approach[2]];
  const start=[goal[0]+(goal[0]>-50?4:0),0,goal[2]+14];start[1]=world.height(start[0],start[2])+.05;
  const path=nav.path(start,goal);
  assert.ok(path.length>0,`route to ${goal}`);
  assert.ok(Math.hypot(path.at(-1)[0]-goal[0],path.at(-1)[2]-goal[2])<1.5,'route ends at the chest approach');
  let previous=start;
  for(const point of path){assert.ok(nav.clear(previous,point),`segment ${previous} -> ${point}`);previous=point;}
 }
});
