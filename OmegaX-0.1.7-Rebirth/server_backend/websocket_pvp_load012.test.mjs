// 0.1.6+: clientes reais confirmam o mapa (world_ready) ao receber match_start.
// Production Node process +32 actual WebSocket sockets; this does not simulate32 phones.
import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import net from 'node:net';
import {setTimeout as delay} from 'node:timers/promises';
import {WebSocket} from 'ws';
class SocketClient {
  constructor(url){this.messages=[];this.socket=new WebSocket(url);this.socket.on('message',bytes=>{const m=JSON.parse(bytes.toString());this.messages.push(m);if(m&&m.type==='match_start'&&m.load_token)this.send({type:'world_ready',load_token:m.load_token});});}
  async open(){await once(this.socket,'open');return this;}
  send(message){this.socket.send(JSON.stringify(message));}
  async wait(predicate,timeout=8000,since=0){const end=Date.now()+timeout;while(Date.now()<end){const found=this.messages.slice(since).find(predicate);if(found)return found;await delay(15);}throw new Error(`Missing expected message; received ${this.messages.map(m=>m.type).slice(-15).join(',')}`);}
  // 0.1.9: o jogo envia 'leave' ao sair; só a queda abrupta guarda a vaga para reconexão.
  async close(){if(this.socket.readyState===WebSocket.CLOSED)return;if(this.socket.readyState===WebSocket.OPEN)this.socket.send(JSON.stringify({type:'leave'}));this.socket.close();await Promise.race([once(this.socket,'close'),delay(1000)]);}
}
async function availablePort(){const probe=net.createServer();probe.listen(0,'127.0.0.1');await once(probe,'listening');const port=probe.address().port;await new Promise(resolve=>probe.close(resolve));return port;}
test('production WebSocket PVP:32 connected sockets,16 teams, safe spawns, capacity, disconnect team victory',{timeout:30000},async()=>{
  const port=await availablePort(),output=[],clients=[];
  const server=spawn(process.execPath,['server.mjs'],{cwd:new URL('.',import.meta.url),env:{...process.env,PORT:String(port)},stdio:['ignore','pipe','pipe']});
  server.stdout.on('data',bytes=>output.push(bytes.toString()));server.stderr.on('data',bytes=>output.push(bytes.toString()));
  try{
    let ready=false;
    for(let attempt=0;attempt<150;attempt++){
      if(server.exitCode!==null)throw new Error('Production server exited: '+output.join(''));
      try{const health=await fetch(`http://127.0.0.1:${port}/health`);if(health.ok){const data=await health.json();assert.equal(data.version,'0.1.6-r2');assert.equal(data.max_players,32);ready=true;break;}}catch{}
      await delay(20);
    }
    assert.ok(ready,'production server listened');
    const url=`ws://127.0.0.1:${port}/play`;
    async function join(index,code=''){
      const client=await new SocketClient(url).open();clients.push(client);
      client.send({type:'hello',action:code?'join':'create',code,version:'0.1.6-r2',game_mode:'pvp',pvp_options:{max_players:32,team_mode:'auto',team_count:16},profile:{nick:`Socket_${index.toString().padStart(3,'0')}`}});
      return client;
    }
    const host=await join(0);host.joined=await host.wait(m=>m.type==='joined');const code=host.joined.room_code;
    for(let index=1;index<32;index++){const client=await join(index,code);client.joined=await client.wait(m=>m.type==='joined');assert.equal(client.joined.capacity,32);assert.equal(client.joined.game_mode,'pvp');assert.equal(client.joined.pvp_options.team_count,16);}
    const active=clients.slice();assert.equal(active.length,32);
    const full=await host.wait(m=>m.type==='snapshot'&&m.states.length===32);assert.equal(new Set(full.states.map(s=>s.id)).size,32);
    const overflow=await join(32,code);await overflow.wait(m=>m.type==='error'&&/32/.test(m.message));await overflow.close();
    host.send({type:'start_match'});await Promise.all(active.map(client=>client.wait(m=>m.type==='match_start')));
    const teamState=(await host.wait(m=>m.type==='pvp_state'&&m.data.phase==='active')).data;assert.equal(teamState.participants.length,32);
    const byTeam=new Map();for(const participant of teamState.participants){if(!byTeam.has(participant.team_id))byTeam.set(participant.team_id,[]);byTeam.get(participant.team_id).push(participant.id);}
    assert.equal(byTeam.size,16);assert.ok([...byTeam.values()].every(team=>team.length===2));
    const started=(await host.wait(m=>m.type==='snapshot'&&m.states.length===32&&m.states.every(s=>s.generation>0))).states;
    const teams=new Map(teamState.participants.map(p=>[p.id,p.team_id]));
    for(let a=0;a<started.length;a++){
      assert.equal(started[a].health,100);assert.equal(started[a].shield,0);assert.equal(started[a].respawns_left,0);assert.equal(started[a].can_respawn,false);
      for(let b=0;b<a;b++)if(teams.get(started[a].id)!==teams.get(started[b].id))assert.ok(Math.hypot(started[a].position[0]-started[b].position[0],started[a].position[2]-started[b].position[2])>=23.98,'enemy spawns remain separated by24m');
    }
    assert.ok(active.every(client=>!client.messages.some(m=>m.type==='battle_state')),'PVP sends no BR storm or bot simulation');
    const keep=byTeam.get(teams.get(host.joined.peer_id));const survivors=active.filter(client=>keep.includes(client.joined.peer_id));assert.equal(survivors.length,2);
    await Promise.all(active.filter(client=>!keep.includes(client.joined.peer_id)).map(client=>client.close()));
    const results=await Promise.all(survivors.map(client=>client.wait(m=>m.type==='match_result'&&m.data.global_finished===true)));
    assert.ok(results.every(message=>message.data.won&&message.data.mode==='pvp'&&message.data.xp>=500));assert.equal(results[0].data.match_id,results[1].data.match_id);
    const finished=(await host.wait(m=>m.type==='pvp_state'&&m.data.phase==='finished')).data;assert.equal(finished.winner_team,teams.get(host.joined.peer_id));
    await delay(250);assert.ok(survivors.every(client=>client.messages.filter(m=>m.type==='match_result').length===1),'each teammate receives one reward receipt');
    assert.ok(!output.join('').includes('Falha ao processar uma ação'),'production authority reported no action failures');
    console.log('LOAD012:32 real WebSocket sockets;16 teams;33rd rejected; separated authoritative spawns; team disconnect victory verified.');
  }finally{await Promise.allSettled(clients.map(client=>client.close()));server.kill('SIGTERM');await Promise.race([once(server,'exit'),delay(2000)]);if(server.exitCode===null)server.kill('SIGKILL');}
});

// Thirty-two real sockets against the same authority, with positions controlled only by this test.
// The separate production-process case above validates the actual exported terrain and spawn placement.
test('32 live PVP sockets replicate friendly-fire rejection, enemy hit and death, no respawn and disconnects',{timeout:20000},async()=>{
  const {WebSocketServer}=await import('ws');
  const {readFileSync}=await import('node:fs');
  const {GameService,VERSION}=await import('./game.mjs');
  const weapons=JSON.parse(readFileSync(new URL('./world.json',import.meta.url))).weapons;
  const world={height:()=>0,halfExtent:288,block:(_origin,_direction,distance)=>({distance,hit:false,normal:[0,1,0]})};
  const game=new GameService({weapons,world}),server=new WebSocketServer({port:0,host:'127.0.0.1'}),clients=[],errors=[];
  const now=()=>performance.now()/1000;
  server.on('connection',socket=>{
    const id=game.connect(message=>socket.readyState===1&&socket.send(JSON.stringify(message)),now());
    socket.on('message',bytes=>{try{game.receive(id,JSON.parse(bytes.toString()),now());}catch(error){errors.push(error);}});
    socket.on('close',()=>game.disconnect(id));
  });
  await once(server,'listening');
  const timer=setInterval(()=>game.tick(now()),20),url=`ws://127.0.0.1:${server.address().port}`;
  try{
    let code='';
    for(let index=0;index<32;index++){
      const client=await new SocketClient(url).open();clients.push(client);
      client.send({type:'hello',action:index?'join':'create',code,version:VERSION,game_mode:'pvp',pvp_options:{max_players:32,team_mode:'auto',team_count:16},profile:{nick:`Combat_${index.toString().padStart(3,'0')}`}});
      client.joined=await client.wait(message=>message.type==='joined');code=client.joined.room_code;
    }
    const host=clients[0],room=game.roomFor(host.joined.peer_id);
    host.send({type:'start_match'});await Promise.all(clients.map(client=>client.wait(message=>message.type==='match_start')));
    assert.equal(room.members.size,32);assert.equal(room.pvp.teams.size,32);
    const shooter=game.actor(host.joined.peer_id),allyClient=clients[16],ally=game.actor(allyClient.joined.peer_id),enemyClient=clients[1],enemy=game.actor(enemyClient.joined.peer_id);
    assert.equal(shooter.team_id,ally.team_id);assert.notEqual(shooter.team_id,enemy.team_id);
    for(const[index,actor]of [...room.members.values()].entries()){actor.position=[100+index*2,.05,60];actor.protectedUntil=0;}
    shooter.position=[0,.05,0];ally.position=[0,.05,-4];
    const sendShot=async(sequence,expectEnemy)=>{
      const marks=clients.map(client=>client.messages.length);
      host.send({type:'shot',direction:[0,0,-1],sequence,generation:shooter.generation});
      const packets=await Promise.all(clients.map((client,index)=>client.wait(message=>message.type==='shot'&&message.event.seq===sequence,8000,marks[index])));
      assert.ok(packets.every(message=>message.event.shooter===shooter.id));
      assert.ok(packets.every(message=>!message.event.hits.some(hit=>hit.target===ally.id)));
      if(expectEnemy)assert.ok(packets.every(message=>message.event.hits.some(hit=>hit.target===enemy.id&&hit.damage>0)));
      else assert.ok(packets.every(message=>message.event.hits.length===0));
      return packets[0].event;
    };
    await sendShot(1,false);assert.equal(ally.health,100);
    await delay(Math.ceil(game.weapons.rifle.interval*1000)+25);enemy.position=[0,.05,-8];
    const hit=await sendShot(2,true);assert.equal(hit.target,enemy.id);assert.equal(hit.health_damage,game.weapons.rifle.damage);assert.equal(enemy.health,100-game.weapons.rifle.damage);
    const health=enemy.health;
    await Promise.all(clients.map(client=>client.wait(message=>message.type==='snapshot'&&message.states.length===32&&message.states.some(state=>state.id===enemy.id&&state.health===health)&&message.states.some(state=>state.id===ally.id&&state.health===100))));
    for(let sequence=3;enemy.alive&&sequence<10;sequence++){await delay(Math.ceil(game.weapons.rifle.interval*1000)+25);await sendShot(sequence,true);}
    assert.equal(enemy.alive,false);assert.equal(ally.health,100);
    enemyClient.send({type:'respawn'});await delay(100);assert.equal(enemy.alive,false);
    await Promise.all(clients.map(client=>client.wait(message=>message.type==='snapshot'&&message.states.some(state=>state.id===enemy.id&&!state.alive&&state.can_respawn===false&&state.respawns_left===0))));
    await enemyClient.close();
    await host.wait(message=>message.type==='snapshot'&&message.states.length===31&&!message.states.some(state=>state.id===enemy.id));
    assert.equal(room.zombies.enemies.size,0);assert.equal(room.battle,undefined);
    assert.ok(clients.every(client=>!client.messages.some(message=>message.type==='battle_state'||message.type==='zombie_event')));
    assert.ok(clients.every(client=>client.messages.filter(message=>message.type==='zombies').every(message=>!message.enemies?.length)));
    assert.deepEqual(errors,[]);
    console.log('COMBAT012:32 real WebSocket sockets; allied bullets rejected; enemy damage/death and snapshots reach all32; respawn rejected; disconnect replicated; no PVP zombies or Storm.');
  }finally{clearInterval(timer);await Promise.allSettled(clients.map(client=>client.close()));await new Promise(resolve=>server.close(resolve));}
});
