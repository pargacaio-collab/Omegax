import {startLoaded} from './test_helpers016.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {GameService,VERSION} from './game.mjs';
const data=JSON.parse(readFileSync(new URL('./world.json',import.meta.url)));
const flat={height:()=>0,safe:()=>true,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
function fixture(){
 const game=new GameService({weapons:data.weapons,world:flat}),out=new Map(),ids=[];let code='';
 for(let i=0;i<5;i++){
  const messages=[],id=game.connect(m=>messages.push(structuredClone(m)),0);out.set(id,messages);
  game.receive(id,{type:'hello',action:i?'join':'create',code,version:VERSION,game_mode:'pvp',pvp_options:{max_players:8,team_mode:'ffa'},profile:{nick:'Pvp'+i}},0);
  ids.push(id);code=game.roomFor(ids[0]).code;
 }
 startLoaded(game,ids[0],1);const room=game.roomFor(ids[0]);assert.equal(room.pvp.phase,'active');
 for(const actor of room.members.values()){
  actor.protectedUntil=0;actor.weapon_id='sniper';actor.magazines.sniper=3;
  const inv=room.stage.inventories.get(actor.id);
  inv.slots=[room.stage.stack('rifle',1,19,'epic'),room.stage.stack('sniper',1,5,'legendary'),room.stage.stack('big_shield',2),room.stage.stack('medkit',3),room.stage.stack('grenade',4),room.stage.stack('shotgun',1,4)];inv.selected=1;inv.reserves={medium:117,heavy:8,shells:20,light:61,belt:70};
 }
 return {game,room,out,ids};
}
test('P2 PvP existing stage packets expose only the dead viewer approved target and update real data',()=>{
 const f=fixture(),[viewer,killer,other]=f.ids;
 for(const id of [0,999999,...f.ids])assert.deepEqual(f.game.stageState(f.room,id,10).spectator,{active:false});
 f.game.eliminate(f.game.actor(viewer),f.game.actor(killer),10,'rifle');
 const source=f.game.actor(killer),inventory=f.room.stage.inventories.get(killer);source.health=62;source.shield=48;source.reloadUntil=15;
 f.room.stage.actions.set(killer,{item:'medkit',slot:3,started:10,duration:8,position:[1,0,2],damage_revision:2});
 const s=f.game.stageState(f.room,viewer,11.5).spectator;
 assert.equal(s.active,true);assert.equal(s.peer_id,killer);assert.equal(s.nick,source.profile.nick);assert.equal(s.health,62);assert.equal(s.shield,48);assert.equal(s.kills,1);assert.equal(s.alive,4);
 assert.equal(s.inventory.slots.length,6);assert.equal(s.inventory.selected,1);assert.equal(s.inventory.slots[1].rarity,'legendary');assert.equal(s.inventory.slots[1].magazine,3);assert.equal(s.ammo,3);assert.equal(s.inventory.reserves.medium,117);assert.equal(s.inventory.slots[4].count,4);
 assert.equal(s.reloading,true);assert.equal(s.reload_remaining,3.5);assert.equal(s.action.remaining,6.5);assert.equal('position'in s.action,false);assert.equal('damage_revision'in s.action,false);assert.equal(s.can_replay,false);
 s.inventory.slots[2].count=999;s.inventory.reserves.heavy=0;s.action.item='modified';assert.equal(inventory.slots[2].count,2);assert.equal(inventory.reserves.heavy,8);assert.equal(f.room.stage.actions.get(killer).item,'medkit');
 source.magazines.sniper=2;inventory.slots[2].count=1;source.shield=98;source.reloadUntil=0;f.room.stage.actions.delete(killer);
 const next=f.game.stageState(f.room,viewer,12).spectator;assert.equal(next.ammo,2);assert.equal(next.inventory.slots[2].count,1);assert.equal(next.shield,98);assert.deepEqual(next.action,{});assert.equal(next.reloading,false);
 for(const messages of f.out.values())messages.length=0;f.game.broadcastStage(f.room,12,true);
 assert.equal(f.out.get(viewer).find(m=>m.type==='stage_state').data.spectator.peer_id,killer);
 assert.deepEqual(f.out.get(other).find(m=>m.type==='stage_state').data.spectator,{active:false});
});
test('P2 PvP authoritative stage spectator follows killers, environmental fallback and terminal clearing',()=>{
 const f=fixture(),[viewer,one,two,fallback]=f.ids;
 f.game.eliminate(f.game.actor(viewer),f.game.actor(one),10,'rifle');assert.equal(f.game.stageState(f.room,viewer,10).spectator.peer_id,one);
 f.game.eliminate(f.game.actor(one),f.game.actor(two),11,'rifle');assert.equal(f.game.stageState(f.room,viewer,11).spectator.peer_id,two);
 f.game.fatal(f.game.actor(two),12,'ocean');assert.equal(f.game.stageState(f.room,viewer,12).spectator.peer_id,fallback);
 f.room.pvpSpectatorTargets.delete(viewer);f.game.actor(viewer).knocked_by=one;f.game.actor(one).knocked_by=two;f.game.actor(two).knocked_by=one;assert.equal(f.game.stageState(f.room,viewer,12).spectator.peer_id,fallback);
 f.room.pvp.phase='finished';f.room.finished=true;assert.deepEqual(f.game.stageState(f.room,viewer,13).spectator,{active:false});
});
