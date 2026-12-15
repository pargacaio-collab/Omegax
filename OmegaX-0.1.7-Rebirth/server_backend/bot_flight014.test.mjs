import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,createWorld,VERSION} from './game.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
const distance=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]));
function setup(world=flat){
 const game=new GameService({weapons:data.weapons,world}),human=game.connect(()=>{},0);
 game.receive(human,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'Brain014',skin:'kuro'}},0);
 const room=game.roomFor(human);startLoaded(game,human,1);
 const bot=[...room.members.values()].find(a=>a.bot),actor=room.battle.actors.get(bot.id),inventory=room.stage.inventories.get(bot.id),battle=room.battle;
 battle.phase='active';battle.storm.stop(1);battle.initialFactions=0;actor.flight_state='ground';actor.nextThink=0;bot.position=[0,.05,0];bot.protectedUntil=0;room.members.get(human).position=[200,.05,200];battle.actors.get(human).flight_state='ground';room.stage.chests.clear();room.stage.drops.clear();
 return {game,room,bot,actor,inventory,battle,human};
}
function grant(f,id,slot=0,magazine){f.inventory.slots[slot]=f.room.stage.stack(id,1,magazine);f.game.stageAction(f.bot,{type:'select',slot},2);}

test('014 armed bots collect matching finite ammo and shields, then consume minis before big shields',()=>{
 const f=setup();grant(f,'rifle',0,4);f.inventory.reserves.medium=0;
 f.room.stage.spawnDrop(f.room.stage.stack('ammo_medium',30),[1,0,0],0,[1,0,0]);
 f.battle.bot(f.actor,f.bot,.1,3);assert.equal(f.inventory.reserves.medium,30);assert.equal(f.room.stage.drops.size,0);
 f.inventory.slots[1]=f.room.stage.stack('big_shield',1);f.inventory.slots[2]=f.room.stage.stack('mini_shield',2);f.actor.nextThink=0;
 f.battle.bot(f.actor,f.bot,.1,4);assert.equal(f.room.stage.actions.get(f.bot.id)?.item,'mini_shield');
 f.room.stage.step(.1,6.1);assert.equal(f.bot.shield,25);assert.equal(f.inventory.slots[2].count,1);
});

test('014 a full inventory upgrades its weakest weapon through real pickup and keeps the incoming magazine',()=>{
 const f=setup();f.bot.shield=100;grant(f,'rifle',0,1);f.inventory.slots[1]=f.room.stage.stack('smg',1,0);f.inventory.slots[2]=f.room.stage.stack('mini_shield',6);f.inventory.slots[3]=f.room.stage.stack('big_shield',3);f.inventory.slots[4]=f.room.stage.stack('medkit',3);f.inventory.slots[5]=f.room.stage.stack('grenade',4);
 f.room.stage.spawnDrop(f.room.stage.stack('sniper',1,3),[1,0,0],0,[1,0,0]);f.battle.bot(f.actor,f.bot,.1,3);
 assert.ok(f.inventory.slots.some(stack=>stack.id==='sniper'&&stack.magazine===3));assert.ok(!f.inventory.slots.some(stack=>stack.id==='smg'));
 assert.ok([...f.room.stage.drops.values()].some(drop=>drop.item==='smg'&&drop.magazine===0));assert.equal(f.bot.weapon_id,'sniper');assert.equal(f.bot.magazines.sniper,3);
 const before=f.inventory.slots.map(stack=>stack.id);f.actor.nextThink=0;f.battle.bot(f.actor,f.bot,.1,3.5);assert.deepEqual(f.inventory.slots.map(stack=>stack.id),before,'does not trade back for rejected weaker gun');
});

test('014 partially filled loadout upgrades through a real drop while keeping two ranged weapons',()=>{
 const f=setup();f.bot.shield=100;grant(f,'rifle',0,1);f.inventory.slots[1]=f.room.stage.stack('smg',1,0);
 f.room.stage.spawnDrop(f.room.stage.stack('sniper',1,3),[1,0,0],0,[1,0,0]);f.battle.bot(f.actor,f.bot,.1,3);
 assert.equal(f.inventory.slots.filter(stack=>f.game.weapons[stack.id]&&stack.id!=='melee').length,2);
 assert.ok(f.inventory.slots.some(stack=>stack.id==='sniper'&&stack.magazine===3));assert.ok([...f.room.stage.drops.values()].some(drop=>drop.item==='smg'));assert.equal(f.bot.weapon_id,'sniper');assert.equal(f.bot.magazines.sniper,3);
});

test('014 wall hearing stores a bounded fixed investigation point without selecting or tracking the hidden actor',()=>{
 const wall={...flat,block:(o,d,range)=>Math.abs(d[0])>.05?{hit:true,distance:Math.min(1,range),normal:[1,0,0]}:flat.block(o,d,range)},f=setup(wall),enemy=f.room.members.get(f.human);
 enemy.position=[20,.05,0];enemy.lastShotAt=3;enemy.lastShotPosition=[...enemy.position];enemy.lastShotWeapon='rifle';
 f.battle.bot(f.actor,f.bot,.1,3.1);assert.equal(f.actor.target,0);assert.equal(f.actor.ai_state,'investigate');const heard=[...f.actor.heard_position];assert.ok(distance(heard,enemy.position)<=3.01);
 enemy.position=[30,.05,0];f.actor.nextThink=0;f.battle.bot(f.actor,f.bot,.1,3.4);assert.deepEqual(f.actor.heard_position,heard);
 f.actor.nextThink=0;f.battle.bot(f.actor,f.bot,.1,10);assert.equal(f.actor.ai_state,'patrol');
});

test('014 threatened retreat holds one cover goal and storm interrupts a real consume',()=>{
 const f=setup();grant(f,'rifle');f.bot.health=20;const enemy=f.room.members.get(f.human);enemy.position=[0,.05,-15];
 f.battle.bot(f.actor,f.bot,.1,3);assert.equal(f.actor.ai_state,'retreat');const cover=[...f.actor.cover_goal];
 for(let i=1;i<9;i++)f.battle.bot(f.actor,f.bot,.1,3+i*.1);assert.deepEqual(f.actor.cover_goal,cover);
 enemy.position=[200,.05,200];f.inventory.slots[1]=f.room.stage.stack('medkit',1);f.game.stageAction(f.bot,{type:'use',slot:1},5);assert.ok(f.room.stage.actions.has(f.bot.id));
 f.battle.storm.guidance=()=>({urgent:true,target:[30,.05,0]});const before=[...f.bot.position];f.battle.bot(f.actor,f.bot,.1,5.1);
 assert.equal(f.room.stage.actions.has(f.bot.id),false);assert.equal(f.actor.ai_state,'storm');assert.ok(distance(before,f.bot.position)>0);assert.ok(distance(before,f.bot.position)<.6);
});

test('014 jumps originate at the moving ship at request time and retain a continuous initial velocity',()=>{
 const f=setup();f.actor.flight_state='ship';f.battle.route.jump_enabled=true;const at=f.battle.route.started_at+12.37,length=distance(f.battle.route.start,f.battle.route.end),expected=f.battle.route.start.map((v,i)=>v+(f.battle.route.end[i]-v)*12.37*f.battle.config.ship_speed/length);
 assert.equal(f.battle.jump(f.bot.id,at,true),true);assert.ok(distance(f.bot.position,expected)<1e-8);assert.deepEqual(f.actor.velocity,[0,-1,0]);
 const before=[...f.bot.position];f.battle.flight(f.actor,f.bot,.1,at+.1);assert.ok(distance(before,f.bot.position)<2);
});

test('014 elimination snapshots retain killer chain, nickname and actual kills after member departure',()=>{
 const f=setup();f.game.eliminate(f.bot,f.room.members.get(f.human),3,'rifle');const before=f.battle.snapshot(3).participants.find(p=>p.id===f.bot.id);
 assert.equal(before.killer_id,f.human);assert.equal(f.room.members.get(f.human).profile.kills,1);assert.equal(f.battle.snapshot(3).participants.find(p=>p.id===f.human).kills,1);
 f.room.members.delete(f.bot.id);const after=f.battle.snapshot(4).participants.find(p=>p.id===f.bot.id);assert.equal(after.killer_id,f.human);assert.equal(after.nick,before.nick);assert.deepEqual(after.position,before.position);assert.equal(after.alive,false);
});


test('014 late-match house positions escape through walkable exits and reach their real goals',()=>{
 const f=setup(createWorld(data));
 const cases=[{from:[-120.9418,3.715355,-103.5059],to:[-84,.736273,-96]},{from:[1.249216,3.276288,-45.23779],to:[-157.9614,7.852746,18.28312]}];
 for(const [index,scenario]of cases.entries()){
  f.bot.position=[...scenario.from];Object.assign(f.actor,{flight_state:'ground',ground_fall:false,roofGoal:null,navGoal:null,navPath:[],navRetry:0,stuck:0,navDistance:Infinity,navProgressAt:0});let reached=false;
  for(let tick=0;tick<800;tick++){
   const before=[...f.bot.position],falling=f.actor.ground_fall;if(falling)f.battle.shortFall(f.actor,f.bot,.1,tick*.1);else f.battle.moveBot(f.actor,f.bot,scenario.to,.1,tick*.1);
   assert.ok(f.bot.position.every(Number.isFinite));assert.ok(distance(before,f.bot.position)<2.5,'bounded physical walking/falling');
   if(distance(f.bot.position,scenario.to)<.6){reached=true;break;}
  }
  assert.ok(reached,`late-match house ${index} reached ${JSON.stringify(scenario.to)} from ${JSON.stringify(scenario.from)}; stopped ${JSON.stringify(f.bot.position)}`);
 }
});


test('015 patch skips impossible perception rays without losing visible or audible targets',()=>{
 let casts=0;const world={...flat,block:(_o,_d,distance)=>{casts++;return {distance,hit:false,normal:[0,1,0]};}},f=setup(world),enemy=f.room.members.get(f.human);
 const tuning={range:90,fov:120,reaction:.3};casts=0;
 enemy.position=[240,.05,240];f.battle.botPerceive(f.actor,f.bot,3,tuning);assert.equal(casts,0);assert.equal(f.actor.target,0);
 enemy.position=[0,.05,-15];f.battle.botPerceive(f.actor,f.bot,3.1,tuning);assert.equal(casts,1);assert.equal(f.actor.target,enemy.id);
 enemy.position=[20,.05,0];enemy.lastShotAt=3.2;enemy.lastShotPosition=[...enemy.position];enemy.lastShotWeapon='rifle';
 f.battle.botPerceive(f.actor,f.bot,3.3,tuning);assert.equal(casts,2);assert.equal(f.actor.target,0);assert.ok(f.actor.heard_position,'an audible off-screen shot still gets real occlusion testing');
 f.battle.botPerceive(f.actor,f.bot,3.4,tuning);assert.equal(casts,2,'same off-screen sound is not cast again');
});

test('015 patch decisions keep the original staggered quarter-second phase',()=>{
 const f=setup();f.actor.nextThink=1.073;f.bot.shield=100;
 f.battle.bot(f.actor,f.bot,.1,1.5);
 assert.ok(Math.abs(f.actor.nextThink-1.573)<1e-9);
 let decisions=0;f.battle.botPerceive=()=>{decisions++;};
 for(let i=0;i<20;i++)f.battle.bot(f.actor,f.bot,.1,1.6+i*.1);
 assert.equal(decisions,8,'twenty simulation ticks retain four decisions per second');
});
