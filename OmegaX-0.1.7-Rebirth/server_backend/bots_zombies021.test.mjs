// 0.2.1: no Battle Royale online, bots e zumbis corrompidos se enfrentam.
import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
import {CORRUPTED_CENTER_020,CORRUPTED_HP_020} from './zombies009.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};

function setup(){
 const game=new GameService({weapons:data.weapons,world:flat});const human=game.connect(()=>{},0);
 game.receive(human,{type:'hello',action:'create',version:VERSION,game_mode:'battle_royale',battle_options:{bot_count:1},profile:{nick:'Zumbi021',skin:'kuro'}},0);
 const room=game.roomFor(human);startLoaded(game,human,1);
 const bot=[...room.members.values()].find(a=>a.bot),actor=room.battle.actors.get(bot.id);
 const player=room.members.get(human);player.position=[180,0,-180];
 actor.flight_state='ground';bot.position=[CORRUPTED_CENTER_020[0]+30,.05,CORRUPTED_CENTER_020[2]];bot.protectedUntil=0;
 room.battle.phase='active';room.battle.storm.stop(1);actor.nextThink=0;
 room.stage.chests.clear();room.stage.drops.clear();
 const inv=room.stage.inventories.get(bot.id);inv.slots[0]=room.stage.stack('rifle',1);inv.slots[0].magazine=30;inv.selected=0;inv.reserves.medium=120;
 bot.weapon_id='rifle';bot.magazines.rifle=30;bot.health=100;bot.shield=100;
 return {game,room,bot,actor};
}

test('a horda corrompida também persegue e morde bots em terra',()=>{
 const {room,bot}=setup();
 bot.position=[CORRUPTED_CENTER_020[0]+3,.05,CORRUPTED_CENTER_020[2]];
 let now=1,attacks=[];
 for(let i=0;i<200;i++){now+=.1;attacks.push(...room.zombies.step(.1,now));}
 assert.ok(attacks.some(a=>a.target===bot.id&&a.corrupted),JSON.stringify(attacks.slice(0,3)));
});

test('sem inimigo à vista, o bot mira, atira e derruba zumbis corrompidos',()=>{
 const {room,bot,actor}=setup();
 let now=1;room.zombies.step(.1,now);
 assert.ok(room.zombies.aliveCount()>0);
 let sawZombieState=false;
 for(let i=0;i<400&&room.zombies.kills===0;i++){
  now+=.1;room.zombies.step(.1,now);
  if(!bot.alive)break;
  room.battle.bot(actor,bot,.1,now);
  if(actor.ai_state==='zombie')sawZombieState=true;
 }
 assert.ok(sawZombieState,'o bot entrou no estado de combate com zumbi');
 assert.ok((actor.zombieShots||0)>0,'o bot atirou');
 const damaged=[...room.zombies.enemies.values()].some(e=>e.health<CORRUPTED_HP_020);
 assert.ok(room.zombies.kills>0||damaged,'algum zumbi levou dano');
});

test('o bot não persegue zumbis longe (fora dos 24 m) nem atrás de parede',()=>{
 const {room,bot}=setup();
 room.zombies.step(.1,1);
 const enemy=[...room.zombies.enemies.values()][0];
 for(const other of room.zombies.enemies.values())if(other!==enemy)other.alive=false;
 enemy.position=[bot.position[0]+30,0,bot.position[2]];
 assert.equal(room.battle.botZombie(bot),null);
 enemy.position=[bot.position[0]+10,0,bot.position[2]];
 assert.equal(room.battle.botZombie(bot)?.enemy,enemy);
 const original=room.battle.clear;room.battle.clear=()=>false;
 assert.equal(room.battle.botZombie(bot),null);
 room.battle.clear=original;
});
