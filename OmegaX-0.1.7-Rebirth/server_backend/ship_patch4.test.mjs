import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
import {coastContains} from './coastline012.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function setup(){
 const game=new GameService({weapons:data.weapons,world:flat});const human=game.connect(()=>{},0);
 game.receive(human,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'ShipPatch4',skin:'kuro'}},0);
 const room=game.roomFor(human);startLoaded(game,human,1);
 room.battle.storm.stop(1);room.battle.initialFactions=0; // This fixture tests transport, not victory.
 for(const a of room.battle.actors.values())a.nextThink=Infinity;
 return {game,human,room,battle:room.battle};
}
test('Patch4 automatic ejection uses the final safe land point before the ship leaves the coast',()=>{
 const {battle,human,room}=setup();let jumped=[];
 assert.ok(coastContains(battle.route.drop_position[0],battle.route.drop_position[2],18));
 assert.ok(battle.route.drop_progress>.5&&battle.route.drop_progress<.9);
 for(let t=1;t<61;t+=.1)jumped.push(...battle.step(.1,t).filter(e=>e.kind==='jumped'&&e.player===human));
 assert.equal(jumped.length,1);assert.equal(jumped[0].automatic,true);
 const flightDistance=(jumped[0].at-battle.route.started_at)*battle.config.ship_speed,length=Math.hypot(...battle.route.end.map((v,i)=>v-battle.route.start[i]));
 assert.deepEqual(jumped[0].position,battle.route.start.map((v,i)=>v+(battle.route.end[i]-v)*flightDistance/length));
 assert.ok(Math.hypot(...jumped[0].position.map((v,i)=>v-battle.route.drop_position[i]))<battle.config.ship_speed*.101,'ejection uses current ship position within one authority tick');
 assert.notEqual(battle.actors.get(human).flight_state,'ship');assert.equal(battle.phase,'active');
 assert.equal(battle.route.ship_visible,true);assert.ok(Math.hypot(...battle.route.position.map((v,i)=>v-battle.route.end[i]))>60);
 assert.equal(battle.action(human,{type:'jump'},61).ok,false);
 battle.cleanup();
});
test('Patch4 empty ship follows the same unbroken route until beyond the visible horizon then despawns',()=>{
 const {battle}=setup();let before=[...battle.route.position],largest=0;
 const length=Math.hypot(...battle.route.end.map((v,i)=>v-battle.route.start[i]));
 const despawn=battle.started+battle.config.intro_seconds+(length+battle.route.departure_distance)/battle.config.ship_speed;
 for(let t=1;t<despawn-.1;t+=.1){battle.step(.1,t);largest=Math.max(largest,Math.hypot(...battle.route.position.map((v,i)=>v-before[i])));before=[...battle.route.position];}
 assert.ok(largest<1.401);assert.equal(battle.route.ship_visible,true);
 const packet=battle.snapshot(despawn+.1);assert.equal(packet.route.ship_visible,true,'visibility changes only at an authority tick');
 battle.step(.1,despawn+.1);assert.equal(battle.snapshot(despawn+.1).route.ship_visible,false);
 assert.ok(Math.hypot(battle.route.position[0],battle.route.position[2])>2400);
 assert.ok(Array.isArray(packet.route.drop_position));assert.ok(Number.isFinite(packet.route.started_at));
 battle.cleanup();
});
