// 0.1.8: o relógio inicia em match_ready (barreira de carregamento) e o drop (liberado 0,35 s após nascer, depois da animação do baú) é pego na posição atual
// do servidor, pois cai/assenta após abrir o baú.
// 0.1.6+: clientes reais confirmam o mapa (world_ready) ao receber match_start.
// Actual WebSocket transport with the production GameService and controlled starting loot.
import test from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {readFileSync} from 'node:fs';
import {setTimeout as delay} from 'node:timers/promises';
import {WebSocketServer} from 'ws';
import {GameService,VERSION} from './game.mjs';
const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const world={height:()=>0,halfExtent:288,block:(_a,_b,distance)=>({distance,hit:false,normal:[0,1,0]})};
class Client {
  constructor(url){this.messages=[];this.waiters=[];this.socket=new WebSocket(url);this.socket.addEventListener('message',event=>{const data=JSON.parse(event.data),index=this.messages.length;this.messages.push(data);if(data&&data.type==='match_start'&&data.load_token)this.send({type:'world_ready',load_token:data.load_token});for(const waiter of [...this.waiters])if(index>=waiter.since&&waiter.check(data)){clearTimeout(waiter.timer);this.waiters.splice(this.waiters.indexOf(waiter),1);waiter.resolve(data);}});}
  async open(){await once(this.socket,'open');return this;}
  mark(){return this.messages.length;}
  send(data){this.socket.send(JSON.stringify(data));}
  wait(check,since=0,timeout=4000){const found=this.messages.slice(since).find(check);if(found)return Promise.resolve(found);return new Promise((resolve,reject)=>{const waiter={check,since,resolve};waiter.timer=setTimeout(()=>{this.waiters=this.waiters.filter(w=>w!==waiter);reject(new Error('Missing packet; received '+this.messages.slice(since).map(m=>m.type).join(',')));},timeout);this.waiters.push(waiter);});}
  async close(){for(const waiter of this.waiters)clearTimeout(waiter.timer);this.waiters=[];if(this.socket.readyState===WebSocket.CLOSED)return;this.socket.close();await Promise.race([once(this.socket,'close'),delay(250)]);}
}

test('WebSocket 011: authoritative Stage 1 packets',{timeout:30000},async t=>{
  const game=new GameService({weapons,world}),server=new WebSocketServer({port:0,host:'127.0.0.1'}),clients=[],errors=[];
  const now=()=>performance.now()/1000;
  server.on('connection',socket=>{const id=game.connect(message=>{if(socket.readyState===1)socket.send(JSON.stringify(message));},now());socket.on('message',bytes=>{try{game.receive(id,JSON.parse(bytes.toString()),now());}catch(error){errors.push(error);}});socket.on('close',()=>game.disconnect(id));});
  await once(server,'listening');const url=`ws://127.0.0.1:${server.address().port}`,timer=setInterval(()=>game.tick(now()),20);
  const connect=async(nick,code='')=>{const client=await new Client(url).open();clients.push(client);client.send({type:'hello',action:code?'join':'create',code,version:VERSION,game_mode:'explore',profile:{nick,skin:nick==='QaAlpha'?'kuro':'maino',emote:'shuffle_011'}});client.joined=await client.wait(m=>m.type==='joined');return client;};
  const action=(client,type,data={})=>client.send({type:'stage_action',action:{type,...data}});
  let alpha,beta,gamma,room,aid,bid;
  try {
    await t.test('capabilities, shared clock, late join and manual-time rejection',async()=>{
      alpha=await connect('QaAlpha');aid=alpha.joined.peer_id;beta=await connect('QaBeta',alpha.joined.room_code);bid=beta.joined.peer_id;room=game.roomFor(aid);room.zombies.mode='pvp';
      assert.equal(alpha.joined.features_011,true);assert.equal(alpha.joined.version,'0.1.6-r2');assert.equal(alpha.joined.social.profiles[0].skin,'kuro');
      alpha.send({type:'start_match'});await beta.wait(m=>m.type==='match_start');const start=await beta.wait(m=>m.type==='match_ready');assert.ok(start.clock.started);
      await delay(550);gamma=await connect('QaGamma',room.code);assert.ok(gamma.joined.clock.elapsed>.4);assert.ok(gamma.joined.match_started);
      const original=room.clock.initial_hours;alpha.send({type:'set_time',hours:3});await delay(40);assert.equal(room.clock.initial_hours,original);
    });
    await t.test('consumable waits for completion and priority shooting cancels a later use',async()=>{
      const inventory=room.stage.inventories.get(aid),actor=game.actor(aid);inventory.slots[2]=room.stage.stack('mini_shield',3);inventory.slots[3]=room.stage.stack('grenade',2);inventory.slots[4]=room.stage.stack('rifle',1,9);
      actor.position=[0,.05,0];actor.protectedUntil=0;game.actor(bid).position=[0,.05,-6];game.actor(bid).protectedUntil=0;game.actor(bid).shield=100;game.broadcast(room,now());game.broadcastStage(room,now(),true);
      const mark=alpha.mark(),bm=beta.mark();action(alpha,'use',{slot:2});await alpha.wait(m=>m.type==='stage_state'&&m.data.action.item==='mini_shield',mark);assert.equal(actor.shield,0);
      await beta.wait(m=>m.type==='stage_event'&&m.data.kind==='consume_started'&&m.data.player===aid,bm);
      const completed=await alpha.wait(m=>m.type==='stage_state'&&m.data.shield===25,mark);assert.equal(completed.data.inventory[2].count,2);
      const next=alpha.mark();action(alpha,'use',{slot:2});await alpha.wait(m=>m.type==='stage_state'&&m.data.action.item==='mini_shield',next);alpha.send({type:'shot',direction:[1,0,0],generation:0,sequence:1});
      await alpha.wait(m=>m.type==='stage_event'&&m.data.kind==='action_cancelled',next);assert.equal(room.stage.actions.has(aid),false);assert.equal(actor.shield,25);assert.equal(inventory.slots[2].count,2);
    });
    await t.test('shield hit confirmation and identical weapon magazines travel through JSON',async()=>{
      let mark=alpha.mark();action(alpha,'select',{slot:4});await alpha.wait(m=>m.type==='weapon'&&m.weapon.ammo===9,mark);
      await delay(400);const bm=beta.mark();alpha.send({type:'shot',direction:[0,0,-1],generation:0,sequence:2});const shot=await beta.wait(m=>m.type==='shot'&&m.event.hits.some(hit=>hit.target===bid),bm);
      const hit=shot.event.hits.find(hit=>hit.target===bid);assert.equal(hit.shield_damage,weapons.rifle.damage);assert.equal(hit.health_damage,0);assert.equal(hit.hit_kind,'shield');
      await beta.wait(m=>m.type==='stage_state'&&m.data.shield===100-weapons.rifle.damage,bm);assert.equal(game.actor(bid).health,100);
      mark=alpha.mark();action(alpha,'select',{slot:1});await alpha.wait(m=>m.type==='weapon'&&m.weapon.ammo===29,mark);const state=await alpha.wait(m=>m.type==='stage_state'&&m.data.selected===1,mark);assert.equal(state.data.inventory[4].magazine,8);
    });
    await t.test('chest opens once, ground item pickup is real, inventories remain private',async()=>{
      const chest=[...room.stage.chests.values()].at(-1);game.actor(aid).position=[...chest.position];game.actor(bid).position=[...chest.position];const am=alpha.mark(),bm=beta.mark();
      action(alpha,'open_chest',{id:chest.id});action(beta,'open_chest',{id:chest.id});const opened=await alpha.wait(m=>m.type==='stage_state'&&m.data.chests.some(c=>c.id===chest.id&&c.opened),am);assert.equal(opened.data.drops.length,4);
      await beta.wait(m=>m.type==='stage_state'&&m.data.chests.some(c=>c.id===chest.id&&c.opened),bm);assert.equal(room.stage.drops.size,4);
      await delay(800);const drop=opened.data.drops[0];game.actor(aid).position=[...room.stage.drops.get(drop.id).position];const before=alpha.mark();action(alpha,'pickup',{id:drop.id});const picked=await alpha.wait(m=>m.type==='stage_state'&&m.data.inventory[5].id,before);assert.equal(picked.data.inventory[5].id,drop.item);
      assert.equal(room.stage.drops.has(drop.id),false);const other=beta.messages.filter(m=>m.type==='stage_state').at(-1);assert.ok(other.data.inventory.every(slot=>slot.id!=='mini_shield'&&slot.id!=='grenade'));
    });
    await t.test('grenade replica, fuse, detonation and removal are authoritative',async()=>{
      const am=alpha.mark(),bm=beta.mark();action(alpha,'throw_grenade',{direction:[1,.05,0]});const thrown=await beta.wait(m=>m.type==='stage_state'&&m.data.grenades.length===1,bm);assert.ok(thrown.data.grenades[0].fuse>2.5);
      const explosion=await beta.wait(m=>m.type==='stage_event'&&m.data.kind==='explosion',bm,6000);assert.equal(explosion.data.owner,aid);assert.equal(explosion.data.radius,7.5);
      const cleared=await alpha.wait(m=>m.type==='stage_state'&&m.data.grenades.length===0,am);assert.equal(cleared.data.inventory[3].count,1);assert.equal(room.stage.grenades.size,0);
    });
    await t.test('accepted allies share updated markers and cancellation; opponents receive none',async()=>{
      alpha.send({type:'squad_invite',target:bid});const invite=await beta.wait(m=>m.type==='squad_invite');beta.send({type:'squad_respond',invitation:invite.data.id,accept:true});await alpha.wait(m=>m.type==='social'&&m.data.profiles.find(p=>p.id===bid)?.squad_id===aid);
      const bm=beta.mark(),gm=gamma.mark();alpha.send({type:'marker',position:[12,99,7]});const marker=await beta.wait(m=>m.type==='marker'&&!m.data.cancelled,bm);assert.deepEqual(marker.data.position,[12,.05,7]);
      await delay(420);const update=beta.mark();alpha.send({type:'marker',position:[18,-99,9]});await beta.wait(m=>m.type==='marker'&&m.data.position?.[0]===18,update);assert.equal(game.social.markersFor(game.actor(aid),now()).length,1);
      const cancelled=beta.mark();alpha.send({type:'marker',cancelled:true});await beta.wait(m=>m.type==='marker'&&m.data.cancelled,cancelled);await delay(50);assert.ok(!gamma.messages.slice(gm).some(m=>m.type==='marker'));assert.equal(game.actor(aid).marker,undefined);
    });
    assert.deepEqual(errors,[]);
  } finally {clearInterval(timer);await Promise.allSettled(clients.map(client=>client.close()));await new Promise(resolve=>server.close(resolve));}
});
