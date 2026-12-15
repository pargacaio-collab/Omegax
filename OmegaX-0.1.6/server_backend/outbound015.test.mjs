import test from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {readFileSync,writeFileSync} from 'node:fs';
import {setTimeout as delay} from 'node:timers/promises';
import {WebSocket,WebSocketServer} from 'ws';
import {GameService,VERSION} from './game.mjs';
import {createOutbound015,MAX_MESSAGE_BYTES,MAX_PACKET_BYTES} from './outbound015.mjs';
const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
const flat={height:()=>0,halfExtent:288,block:(_o,_d,distance)=>({distance,hit:false,normal:[0,1,0]})};
class Client{
 constructor(url){this.socket=new WebSocket(url);this.frames=[];this.messages=[];this.pending=null;this.errors=[];
  this.socket.on('message',bytes=>{try{
   assert.ok(bytes.length<=MAX_PACKET_BYTES);const message=JSON.parse(bytes.toString());this.frames.push(message);
   if(message.type!=='message_chunk'){assert.equal(this.pending,null);this.messages.push(message);return;}
   assert.ok(Number.isSafeInteger(message.id)&&message.id>0);assert.ok(message.total>0&&message.total<=64);
   if(message.part===0){assert.equal(this.pending,null);this.pending={id:message.id,total:message.total,parts:[],bytes:0};}
   const pending=this.pending;assert.equal(message.id,pending.id);assert.equal(message.total,pending.total);assert.equal(message.part,pending.parts.length);
   const part=Buffer.from(message.payload,'base64');pending.parts.push(part);pending.bytes+=part.length;assert.ok(pending.bytes<=MAX_MESSAGE_BYTES);
   if(pending.parts.length===pending.total){const assembled=JSON.parse(Buffer.concat(pending.parts).toString('utf8'));assert.notEqual(assembled.type,'message_chunk');this.messages.push(assembled);this.pending=null;}
  }catch(error){this.errors.push(error);}});
 }
 async open(){await once(this.socket,'open');return this;}
 send(message){this.socket.send(JSON.stringify(message));}
 async wait(predicate){for(let n=0;n<400;n++){if(this.errors.length)throw this.errors[0];const found=this.messages.find(predicate);if(found)return found;await delay(5);}throw new Error('Missing logical message: '+this.messages.map(m=>m.type).join(','));}
 async close(){if(this.socket.readyState===3)return;const done=once(this.socket,'close');this.socket.close();await done;}
}
function fullLoad(stage,inventory){inventory.slots=[stage.stack('rifle',1,7,'epic'),stage.stack('sniper',1,2),stage.stack('melee'),stage.stack('mini_shield',6),stage.stack('medkit',3),stage.stack('grenade',6)];inventory.reserves={light:500,medium:500,shells:100,heavy:100,belt:500};}

test('015 production outbound transport delivers >64KiB real elimination loot, late join and split UTF-8 without oversized frames',{timeout:10000},async()=>{
 const game=new GameService({weapons,world:flat}),server=new WebSocketServer({port:0,host:'127.0.0.1'}),clients=[],senders=new Map(),errors=[];
 server.on('connection',socket=>{const outbound=createOutbound015(socket),id=game.connect(message=>outbound.send(message),0);senders.set(id,outbound);
  socket.on('message',bytes=>{try{game.receive(id,JSON.parse(bytes.toString()),1);}catch(error){errors.push(error);}});
  socket.on('close',()=>{outbound.dispose();game.disconnect(id);senders.delete(id);});
 });
 await once(server,'listening');const url=`ws://127.0.0.1:${server.address().port}`;
 try{
  const host=await new Client(url).open();clients.push(host);host.send({type:'hello',action:'create',version:VERSION,game_mode:'explore',profile:{nick:'Transport015'}});
  const joined=await host.wait(m=>m.type==='joined'),room=game.roomFor(joined.peer_id);
  for(let n=0;n<32;n++){const id=1000+n,actor={id,alive:false,generation:1,health:0,position:[n%8,.05,Math.floor(n/8)],damage_revision:0};room.stage.ensurePlayer(id,actor);fullLoad(room.stage,room.stage.inventories.get(id));assert.equal(room.stage.onPlayerEliminated(id,1,1,`transport_${id}`).length,1);}
  assert.equal(room.stage.drops.size,352);const expected={type:'stage_state',data:room.stage.snapshot(joined.peer_id)};
  assert.ok(Buffer.byteLength(JSON.stringify(expected))>65536);game.broadcastStage(room,1,true);
  const state=await host.wait(m=>m.type==='stage_state'&&m.data.drops.length===352);assert.deepEqual(state.data.drops,expected.data.drops);
  const late=await new Client(url).open();clients.push(late);late.send({type:'hello',action:'join',code:room.code,version:VERSION,profile:{nick:'Late015'}});
  const lateJoined=await late.wait(m=>m.type==='joined');assert.ok(Buffer.byteLength(JSON.stringify(lateJoined))>65536);assert.deepEqual(lateJoined.stage.drops,state.data.drops);
  await late.wait(m=>m.type==='snapshot');assert.equal(late.messages[0].type,'joined');assert.equal(late.pending,null);
  const text='漢🙂é'.repeat(18000);senders.get(joined.peer_id).send({type:'chat',text});assert.equal((await host.wait(m=>m.type==='chat')).text,text);
  assert.ok(host.frames.filter(m=>m.type==='message_chunk').length>2);assert.deepEqual(errors,[]);assert.deepEqual(host.errors,[]);assert.deepEqual(late.errors,[]);
  const packets=[],fake={readyState:1,send(text,callback){packets.push(JSON.parse(text));callback();},close(){this.readyState=3;}};
  createOutbound015(fake).send(expected);writeFileSync('/tmp/omega015-chunk-fixture.json',JSON.stringify({packets,expected}));
  const framesBefore=host.frames.length,closed=once(host.socket,'close');assert.equal(senders.get(joined.peer_id).send({type:'stage_state',data:'x'.repeat(MAX_MESSAGE_BYTES)}),false);
  assert.equal((await closed)[0],1009);assert.equal(host.frames.length,framesBefore,'oversized logical JSON sends no partial chunk group');
 }finally{await Promise.allSettled(clients.map(client=>client.close()));await new Promise(resolve=>server.close(resolve));}
});

test('015 backpressure sends one frame per callback, coalesces pending snapshots and preserves reliable order',()=>{
 const wire=[],callbacks=[],closed=[];const socket={readyState:1,bufferedAmount:70000,send(text,callback){wire.push(JSON.parse(text));callbacks.push(callback);},close(code){closed.push(code);this.readyState=3;}};
 const outbound=createOutbound015(socket),joined={type:'joined',text:'x'.repeat(90000)};assert.equal(outbound.send(joined),true);assert.equal(wire.length,1);
 outbound.send({type:'stage_state',data:{revision:1}});outbound.send({type:'feed',data:{kind:'kill'}});outbound.send({type:'stage_state',data:{revision:2}});
 assert.equal(wire.length,1);assert.equal(outbound.pendingMessages,3);
 while(callbacks.length)callbacks.shift()();
 assert.deepEqual(closed,[]);const chunks=wire.filter(m=>m.type==='message_chunk');assert.equal(chunks.length,chunks[0].total);
 assert.deepEqual(JSON.parse(Buffer.concat(chunks.map(m=>Buffer.from(m.payload,'base64'))).toString()),joined);
 assert.deepEqual(wire.filter(m=>m.type!=='message_chunk').map(m=>m.type),['feed','stage_state']);assert.equal(wire.at(-1).data.revision,2);assert.equal(outbound.pendingBytes,0);
});

test('015 logical payload, nested chunk and slow-client queue limits reject cleanly',()=>{
 function fake(){return {readyState:1,sent:[],codes:[],send(text){this.sent.push(text);},close(code){this.codes.push(code);this.readyState=3;}};}
 let socket=fake(),sender=createOutbound015(socket);assert.equal(sender.send({type:'joined',data:'x'.repeat(MAX_MESSAGE_BYTES)}),false);assert.deepEqual(socket.codes,[1009]);assert.equal(socket.sent.length,0);
 socket=fake();sender=createOutbound015(socket);assert.equal(sender.send({type:'message_chunk',id:1,part:0,total:1,payload:'e30='}),false);assert.deepEqual(socket.codes,[1008]);
 socket=fake();sender=createOutbound015(socket);for(let n=0;n<129;n++)sender.send({type:'feed',data:{sequence:n}});assert.deepEqual(socket.codes,[1013]);assert.equal(sender.pendingBytes,0);assert.equal(sender.pendingMessages,0);
 socket=fake();sender=createOutbound015(socket);for(let n=0;n<5;n++)sender.send({type:'joined',data:'x'.repeat(MAX_MESSAGE_BYTES-100)});assert.deepEqual(socket.codes,[1013]);assert.equal(socket.sent.length,1);
});
