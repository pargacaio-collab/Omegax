// 0.1.6+: clientes reais confirmam o mapa (world_ready) ao receber match_start.
// Integração HTTP + WebSocket reais, sem chamar GameService diretamente.
import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {setTimeout as delay} from 'node:timers/promises';

const PORT=18099, ORIGIN=`http://127.0.0.1:${PORT}`, URL_WS=`ws://127.0.0.1:${PORT}/play`;
const DIR=fileURLToPath(new URL('./',import.meta.url));
const LOG='/tmp/omega009-ws-integration.log';
const profile=(nick,skin='mr_shadow')=>({nick,profile_id:`qa_${nick}`,skin,wrap:'classic',melee:'classic',emote:'shuffle_011'});
const logs=[];
const entry=(label,value)=>logs.push(`${label} ${JSON.stringify(value)}`);
const isType=type=>message=>message.type===type;

class Client {
  constructor(label){this.label=label;this.messages=[];this.waiters=[];this.ws=new WebSocket(URL_WS);
    this.ws.addEventListener('message',event=>{
      const message=JSON.parse(event.data),index=this.messages.length;this.messages.push(message);if(message&&message.type==='match_start'&&message.load_token)this.send({type:'world_ready',load_token:message.load_token});
      if(['joined','error','match_start','feed','chat','marker','squad_invite','shot'].includes(message.type))entry(this.label,message);
      for(const waiter of [...this.waiters])if(index>=waiter.since&&waiter.check(message)){clearTimeout(waiter.timer);this.waiters.splice(this.waiters.indexOf(waiter),1);waiter.resolve(message);}
    });
  }
  async open(){await once(this.ws,'open');return this;}
  mark(){return this.messages.length;}
  send(message){this.ws.send(JSON.stringify(message));}
  wait(check,since=0,timeout=2200){
    const found=this.messages.slice(since).find(check);if(found)return Promise.resolve(found);
    return new Promise((resolve,reject)=>{
      const waiter={check,since,resolve};
      waiter.timer=setTimeout(()=>{this.waiters.splice(this.waiters.indexOf(waiter),1);reject(new Error(`${this.label}: mensagem esperada ausente; recebidos ${this.messages.slice(since).map(m=>m.type).join(', ')}`));},timeout);
      this.waiters.push(waiter);
    });
  }
  async close(){
    for(const waiter of this.waiters){clearTimeout(waiter.timer);}this.waiters=[];
    if(this.ws.readyState===WebSocket.CLOSED)return;
    this.ws.close();await Promise.race([once(this.ws,'close'),delay(350)]);
  }
}

test('WebSocket 0.0.9: lobby, combate e esquadrão pela rede real',{timeout:24000},async t=>{
  const clients=[];
  const child=spawn(process.execPath,['server.mjs'],{cwd:DIR,env:{...process.env,PORT:String(PORT)},stdio:['ignore','pipe','pipe']});
  let exited=false;child.on('exit',(code,signal)=>{exited=true;entry('SERVER_EXIT',{code,signal});});
  child.stdout.on('data',chunk=>logs.push(`SERVER ${chunk}`));child.stderr.on('data',chunk=>logs.push(`SERVER_ERROR ${chunk}`));
  const connect=async label=>{const client=new Client(label);clients.push(client);await client.open();return client;};
  let alpha,beta,gamma,room,aid,bid;
  let matchStartedAt=0;
  try {
    await t.test('health real e nick obrigatório rejeitam perfil ausente ou inválido',async()=>{
      let health;
      for(let attempt=0;attempt<70;attempt++){
        if(exited)throw new Error('Servidor encerrou antes do /health.');
        try{const response=await fetch(`${ORIGIN}/health`);health=await response.json();break;}catch{await delay(35);}
      }
      assert.equal(health?.version,'0.1.6-r2');assert.equal(health.max_players,32);assert.ok(health.game_modes.includes('pvp'));
      entry('HEALTH',health);
      const missing=await connect('missing');
      missing.send({type:'hello',action:'create',version:'0.1.6-r2',game_mode:'pvp'});
      const error=await missing.wait(m=>m.type==='error'||m.type==='joined');assert.equal(error.type,'error','Um cliente sem nick não pode entrar.');
      await missing.close();
      const invalid=await connect('invalid');invalid.send({type:'hello',action:'create',version:'0.1.6-r2',profile:profile('x')});
      assert.match((await invalid.wait(isType('error'))).message,/nick/i);await invalid.close();
    });
    await t.test('PVP configurado com dois humanos rejeita terceiro e permanece sem zumbis',async()=>{
      const host=await connect('pvp_host');host.send({type:'hello',action:'create',version:'0.1.6-r2',game_mode:'pvp',pvp_options:{max_players:2},profile:profile('PvpHost')});
      const joined=await host.wait(isType('joined'));assert.equal(joined.capacity,2);assert.equal(joined.zombie_snapshot.enemies.length,0);
      const guest=await connect('pvp_guest');guest.send({type:'hello',action:'join',version:'0.1.6-r2',code:joined.room_code,profile:profile('PvpGuest')});await guest.wait(isType('joined'));
      const overflow=await connect('pvp_overflow');overflow.send({type:'hello',action:'join',version:'0.1.6-r2',code:joined.room_code,profile:profile('PvpOverflow')});
      assert.match((await overflow.wait(isType('error'))).message,/máximo de 2/i);
      await Promise.all([host.close(),guest.close(),overflow.close()]);
    });
    await t.test('exploração replica skins, rejeita nick duplicado e só dono inicia',async()=>{
      alpha=await connect('alpha');alpha.send({type:'hello',action:'create',version:'0.1.6-r2',game_mode:'explore',profile:profile('QaAlpha','martin')});
      const joined=await alpha.wait(isType('joined'));room=joined.room_code;aid=joined.peer_id;
      assert.equal(joined.match_started,false);assert.equal(joined.game_mode,'explore');assert.equal(joined.owner,aid);
      assert.equal(joined.social.profiles[0].skin,'martin');
      gamma=await connect('gamma');gamma.send({type:'hello',action:'join',version:'0.1.6-r2',code:room,profile:profile('qaalpha')});
      assert.match((await gamma.wait(isType('error'))).message,/nick.*uso/i);
      beta=await connect('beta');beta.send({type:'hello',action:'join',version:'0.1.6-r2',code:room,profile:profile('QaBeta','tuneco')});
      const other=await beta.wait(isType('joined'));bid=other.peer_id;
      assert.equal(other.count,2);assert.equal(other.social.profiles.find(p=>p.id===bid).skin,'tuneco');
      await alpha.wait(m=>m.type==='snapshot'&&m.count===2);
      await gamma.close();
      const am=alpha.mark();beta.send({type:'start_match'});await delay(100);
      assert.equal(alpha.messages.slice(am).filter(isType('match_start')).length,0);
      alpha.send({type:'start_match'});await alpha.wait(isType('match_start'),am);await beta.wait(isType('match_start'));
      matchStartedAt=Date.now();
    });
    await t.test('emote ativo cancela ao mover; chat é limitado; marcador não vaza sem equipe',async()=>{
      const am=alpha.mark();alpha.send({type:'emote',emote:'fusion_011'});
      const active=await beta.wait(m=>m.type==='social'&&m.data.profiles.find(p=>p.id===aid)?.active_emote==='fusion_011');
      assert.equal(active.data.profiles.find(p=>p.id===aid).emote,'shuffle_011','Equipar emote e executá-lo têm estados distintos.');
      alpha.send({type:'move',p:[.4,.05,0],yaw:0,pitch:0,motion:1,locomotion:1,generation:0,aiming:false});
      await beta.wait(m=>m.type==='social'&&m.data.profiles.find(p=>p.id===aid)?.active_emote==='');
      const bm=beta.mark();alpha.send({type:'chat',text:'A'.repeat(230)+'\n'});alpha.send({type:'chat',text:'spam descartado'});
      const chat=await beta.wait(isType('chat'),bm);assert.equal(chat.data.text.length,180);await delay(100);
      assert.equal(beta.messages.slice(bm).filter(isType('chat')).length,1);
      const markers=beta.mark();alpha.send({type:'marker',position:[14,999,7]});alpha.send({type:'marker',position:[14,0,7]});
      await alpha.wait(m=>m.type==='marker'&&m.data.position[0]===14,am);await delay(120);
      assert.equal(beta.messages.slice(markers).filter(isType('marker')).length,0);
      const snapshot=await alpha.wait(m=>m.type==='snapshot'&&m.states.some(s=>s.id===aid&&s.position[0]===.4),am);
      assert.equal(snapshot.states.find(s=>s.id===aid).emote,'');
    });
    await t.test('headshots da arma inicial geram kill feed/XP e morte aguarda clique de respawn',async()=>{
      await delay(Math.max(0,1650-(Date.now()-matchStartedAt)));
      const bm=beta.mark(),am=alpha.mark();alpha.send({type:'equip',weapon_id:'rifle',revision:1});
      await alpha.wait(m=>m.type==='weapon'&&m.weapon.weapon_id==='rifle',am);
      const aim=[-6.4,.26,-6],length=Math.hypot(...aim);for(let sequence=1;sequence<=3;sequence++){alpha.send({type:'shot',generation:0,sequence,direction:aim.map(v=>v/length)});await delay(400);}
      const shot=await beta.wait(m=>m.type==='shot'&&m.event.shooter===aid&&m.event.killed,bm);
      assert.equal(shot.event.target,bid);assert.equal(shot.event.headshot,true);assert.equal(shot.event.killed,true);
      const feed=await beta.wait(m=>m.type==='feed'&&m.data.kind==='kill',bm);
      assert.equal(feed.data.killer,'QaAlpha');assert.equal(feed.data.victim,'QaBeta');assert.equal(feed.data.weapon_id,'rifle');
      const social=await alpha.wait(m=>m.type==='social'&&m.data.profiles.find(p=>p.id===aid)?.kills===1,am);
      assert.equal(social.data.profiles.find(p=>p.id===aid).xp,100);
      beta.send({type:'respawn'});await delay(3250);
      const latest=beta.messages.filter(isType('snapshot')).at(-1).states.find(s=>s.id===bid);
      assert.equal(latest.alive,false,'Esperar ou clicar antes do prazo não agenda renascimento automático.');assert.equal(latest.generation,0);
      const before=beta.mark();beta.send({type:'respawn'});
      const spawned=await beta.wait(m=>m.type==='snapshot'&&m.states.some(s=>s.id===bid&&s.alive&&s.generation===1),before);
      assert.equal(spawned.states.find(s=>s.id===bid).health,100);
    });
    await t.test('saída e entrada tardia atualizam peers e preservam partida iniciada',async()=>{
      const am=alpha.mark();await beta.close();await alpha.wait(m=>m.type==='snapshot'&&m.count===1,am);
      gamma=await connect('late_gamma');gamma.send({type:'hello',action:'join',version:'0.1.6-r2',code:room,profile:profile('QaGamma')});
      const joined=await gamma.wait(isType('joined'));assert.equal(joined.match_started,true);assert.equal(joined.count,2);
      assert.ok(joined.states.some(s=>s.id===aid&&s.profile.kills===1));
      await alpha.wait(m=>m.type==='snapshot'&&m.count===2&&m.states.some(s=>s.id===joined.peer_id),am);
      await alpha.close();await gamma.close();
    });
    await t.test('exploração exige aceitar convite; aliados recebem marca e não recebem dano',async()=>{
      const delta=await connect('delta'),epsilon=await connect('epsilon');
      delta.send({type:'hello',action:'create',version:'0.1.6-r2',game_mode:'explore',profile:profile('QaDelta')});
      const dj=await delta.wait(isType('joined'));
      epsilon.send({type:'hello',action:'join',version:'0.1.6-r2',code:dj.room_code,profile:profile('QaEpsilon')});
      const ej=await epsilon.wait(isType('joined')),started=Date.now();
      delta.send({type:'start_match'});await epsilon.wait(isType('match_start'));
      delta.send({type:'squad_invite',target:ej.peer_id});
      const invitation=await epsilon.wait(isType('squad_invite'));
      assert.notEqual(ej.social.profiles.find(p=>p.id===dj.peer_id).squad_id,ej.social.profiles.find(p=>p.id===ej.peer_id).squad_id);
      epsilon.send({type:'squad_respond',invitation:invitation.data.id,accept:true});
      await delta.wait(m=>m.type==='social'&&m.data.profiles.find(p=>p.id===ej.peer_id)?.squad_id===dj.peer_id);
      const em=epsilon.mark();delta.send({type:'marker',position:[23,-100,17]});
      const marker=await epsilon.wait(isType('marker'),em);assert.equal(marker.data.peer_id,dj.peer_id);assert.equal(marker.data.position[0],23);assert.ok(marker.data.position[1]>=0);
      await delay(Math.max(0,1600-(Date.now()-started)));
      const dm=delta.mark();delta.send({type:'equip',weapon_id:'rifle',revision:1});await delta.wait(m=>m.type==='weapon'&&m.weapon.weapon_id==='rifle',dm);
      const aim=[-6,.26,-6],length=Math.hypot(...aim);delta.send({type:'shot',generation:0,sequence:1,direction:aim.map(v=>v/length)});
      const shot=await epsilon.wait(m=>m.type==='shot'&&m.event.shooter===dj.peer_id,em);
      assert.equal(shot.event.damage,0);assert.equal(shot.event.hits.length,0,'Proteção de aliado persiste depois do fim da invulnerabilidade de spawn.');
      const snap=await epsilon.wait(m=>m.type==='snapshot'&&m.states.some(s=>s.id===ej.peer_id&&s.health===100),em);
      assert.equal(snap.states.find(s=>s.id===ej.peer_id).alive,true);
    });
  } finally {
    await Promise.allSettled(clients.map(client=>client.close()));
    if(!exited){const closed=once(child,'exit');child.kill('SIGTERM');await Promise.race([closed,delay(1200)]);if(!exited)child.kill('SIGKILL');}
    await writeFile(LOG,logs.join('\n')+'\n');
  }
});
