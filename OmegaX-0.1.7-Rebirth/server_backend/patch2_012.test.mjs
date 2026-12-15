import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,createWorld,VERSION} from './game.mjs';
import {flightVelocity012} from './battle012.mjs';
import {WorldRules012} from './world012.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const distance=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function setup(world=flat){
 const game=new GameService({weapons:data.weapons,world}),events=[];
 const human=game.connect(m=>events.push(m),0);
 game.receive(human,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'HouseNav',skin:'kuro'}},0);
 const room=game.roomFor(human);startLoaded(game,human,1);
 const bot=[...room.members.values()].find(a=>a.bot),actor=room.battle.actors.get(bot.id);
 actor.flight_state='ground';bot.position=[0,.05,0];bot.protectedUntil=0;
 return {game,room,bot,actor,human,events,battle:room.battle};
}

test('Patch2 bots traverse all nine actual house doors in both directions without wall crossing or teleport',()=>{
 const world=createWorld(data),f=setup(world);let longest=0;
 for(const [index,floor] of data.floors.entries()){
  const point=(x,z)=>{const c=Math.cos(floor.yaw),s=Math.sin(floor.yaw),wx=floor.origin[0]+c*x+s*z,wz=floor.origin[2]-s*x+c*z;return [wx,world.height(wx,wz)+.05,wz];};
  const inside=point(.475,floor.size[1]*.16+1.1),outside=point(0,-floor.size[1]*.5-7);
  for(const reverse of [false,true]){
   f.bot.position=[...(reverse?outside:inside)];const goal=reverse?inside:outside;
   Object.assign(f.actor,{navPath:[],navGoal:null,navRetry:0,stuck:0,navDistance:Infinity,navProgressAt:0});
   let reached=false;
   for(let tick=0;tick<400;tick++){
    const before=[...f.bot.position];f.battle.moveBot(f.actor,f.bot,goal,.1,index*100+tick*.1);
    assert.ok(f.battle.navigation.clear(before,f.bot.position),`house${index} collision`);
    longest=Math.max(longest,distance(before,f.bot.position));
    if(distance(f.bot.position,goal)<.5){reached=true;break;}
   }
   assert.ok(reached,`house ${index} ${reverse?'entry':'exit'} route reached`);
  }
 }
 assert.ok(longest<.8,`bounded actual movement ${longest}`);
});

test('Patch2 locomotion continues between brain ticks and elevated visual waypoints cannot trap bots',()=>{
 const f=setup();f.actor.nextThink=100;f.actor.resource={type:'open_chest',id:99,position:[30,.05,0]};f.actor.lastSeenAt=-100;
 const samples=[];
 for(let tick=0;tick<6;tick++){const before=[...f.bot.position];f.battle.bot(f.actor,f.bot,.1,tick*.1);samples.push(distance(before,f.bot.position));}
 assert.ok(samples.every(d=>d>.3&&d<.5),JSON.stringify(samples));
 f.bot.position=[1,.05,0];Object.assign(f.actor,{navPath:[[1,.4,0],[10,.05,0]],navGoal:[10,.05,0],navRetry:100});
 f.battle.moveBot(f.actor,f.bot,[10,.05,0],.1,10);
 assert.ok(f.bot.position[0]>1.3);
});

test('Patch2 bot resource decisions retain valid targets and safe patrol never exits the future circle',()=>{
 const f=setup();f.room.members.get(f.human).position=[240,.05,240];
 const chest=[...f.room.stage.chests.values()][0];chest.position=[35,.05,0];
 f.actor.resource={type:'open_chest',id:chest.id,position:chest.position};
 for(let tick=0;tick<20;tick++){f.battle.bot(f.actor,f.bot,.1,tick*.1+2);assert.equal(f.actor.resource?.id,chest.id);}
 f.actor.resource=null;f.room.stage.chests.clear();f.room.stage.drops.clear();f.battle.storm.state='WARNING';f.battle.storm.nextCenter=[0,0];f.battle.storm.nextRadius=50;f.battle.storm.until=500;
 for(let tick=0;tick<30;tick++){f.actor.patrol=null;f.battle.bot(f.actor,f.bot,.1,tick*.1+10);assert.ok(Math.hypot(f.actor.patrol[0],f.actor.patrol[2])<42);}
});

test('Patch2 accepted reload has one real spatial event for spectators and rejected repeat stays silent',()=>{
 const f=setup();f.bot.weapon_id='rifle';f.bot.magazines.rifle=0;
 const inventory=f.room.stage.inventories.get(f.bot.id);inventory.slots[0]={id:'rifle',magazine:0,count:1,rarity:1};inventory.selected=0;inventory.reserves.medium=60;
 const before=f.events.length;
 assert.equal(f.game.reload(f.bot,20),true);assert.equal(f.game.reload(f.bot,20.1),false);
 const sounds=f.events.slice(before).filter(e=>e.type==='stage_event'&&e.data.kind==='reload_started');
 assert.equal(sounds.length,1);assert.equal(sounds[0].data.player,f.bot.id);assert.deepEqual(sounds[0].data.position,f.bot.position);assert.equal(sounds[0].data.weapon_id,'rifle');
});

test('Patch2 flight velocity shares smooth acceleration and brake, and explicit empty forest stays empty',()=>{
 const config={fall_horizontal:10,glide_horizontal:16,fall_speed:36,fall_gravity:18,glide_speed:6,horizontal_accel:18,glide_brake:30};
 const a=flightVelocity012([0,-36,0],[1,0],true,.1,config);
 assert.deepEqual(a,[1.8,-33,0]);
 let velocity=[0,-1,0];for(let n=0;n<10;n++)velocity=flightVelocity012(velocity,[1,0],false,.1,config);
 assert.equal(velocity[0],10);assert.ok(Math.abs(velocity[1]+19)<1e-9);
 assert.equal(new WorldRules012({...flat,figs:[]}).snapshot().figs.length,0);
});
