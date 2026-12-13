// Estado social de uma sala. Identidades locais não substituem uma conta autenticada.
const SKINS=['mr_shadow','tuneco','martin','kuro','maino'];
export const GLIDER_COLORS=Object.freeze(['violet','cyan','ember','gold','jade','rose','ice','prism']);
const EMOTES=['shuffle_011','robot_011','moonwalk_011','disco_011','sync_011','hiphop_011','festival_011','fusion_011'];
const clean = (value, length=180) => String(value ?? '').replace(/[\u0000-\u001f\u007f]/g,'').trim().slice(0,length);
export class RoomSocial009 {
  constructor(service) { this.service=service; this.invites=new Map(); this.serial=0; }
  profile(actor, input={}) {
    if(!input || typeof input!=='object' || Array.isArray(input))input={};
    const nick=clean(input.nick ?? actor.profile?.nick ?? '',20);
    if(!/^[\p{L}\p{N}_]{3,20}$/u.test(nick)) return 'Use um nick de 3 a 20 letras, números ou _.';
    const room=this.service.roomFor(actor.id);
    if([...room.members.values()].some(other=>other.id!==actor.id&&other.profile?.nick.toLocaleLowerCase()===nick.toLocaleLowerCase())) return 'Este nick já está em uso nesta sala.';
    if(actor.profile && actor.profile.nick!==nick) return 'O nick deste perfil é permanente.';
    if(actor.profile&&Object.hasOwn(input,'glider_color')&&!GLIDER_COLORS.includes(input.glider_color))return 'Cor de planador inválida.';
    if(!actor.profile) actor.profile={id:actor.id,profile_id:clean(input.profile_id || `local_${actor.id}`,64),nick,skin:'mr_shadow',wrap:'classic',melee:'classic',glider_color:'violet',emote:'',active_emote:'',emote_revision:0,squad_id:actor.id,kills:0,zombie_kills:0,xp:0,level:Math.max(1,Math.min(100000,Number.isSafeInteger(input.level)?input.level:1)),account_level:Math.max(1,Math.min(100000,Number.isSafeInteger(input.level)?input.level:1)),online:true};
    actor.profile.glider_color=GLIDER_COLORS.includes(input.glider_color)?input.glider_color:GLIDER_COLORS.includes(actor.profile.glider_color)?actor.profile.glider_color:'violet';
    for(const key of ['skin','wrap','melee','emote']) {
      const id=clean(input[key] ?? actor.profile[key],40);
      if(key==='skin'&&!SKINS.includes(id))continue;if(key==='emote'&&id!==''&&!EMOTES.includes(id))continue;
      if(/^[A-Za-z_][A-Za-z_0-9]*$/.test(id) || (key==='emote'&&id==='')) actor.profile[key]=id;
    }
    return '';
  }
  profiles(room) { return [...room.members.values()].map(a=>({...a.profile})); }
  snapshot(room) { return {profiles:this.profiles(room),invites:[...this.invites.values()].filter(i=>room.members.has(i.from)&&room.members.has(i.to))}; }
  broadcast(room) { this.service.sendRoom(room,{type:'social',data:this.snapshot(room)});for(const actor of room.members.values())this.service.emit(actor.id,{type:'marker_state',data:this.markersFor(actor,this.service.peers.get(actor.id)?.lastSeen||0)}); }
  same(a,b) {return a.id!==b.id&&a.profile?.squad_id===b.profile?.squad_id;}
  members(actor) {return [...this.service.roomFor(actor.id).members.values()].filter(a=>a.profile.squad_id===actor.profile.squad_id);}
  feed(room, data) {this.service.sendRoom(room,{type:'feed',data});}
  command(actor, message, now) {
    const service=this.service,room=service.roomFor(actor.id),type=message.type;
    if(type==='profile') {
      const error=this.profile(actor,message.profile);if(error) service.error(actor.id,error);else this.broadcast(room);
    } else if(type==='chat') {
      const text=clean(message.text);if(!text||now-(actor.lastChat??-100)<.7)return;
      actor.lastChat=now;service.sendRoom(room,{type:'chat',data:{peer_id:actor.id,nick:actor.profile.nick,text,channel:'room'}});
    } else if(type==='emote') {
      const emote=clean(message.emote,40);
      if(!(emote===''||EMOTES.includes(emote))||!actor.alive||actor.downed||(emote!==''&&now-(actor.lastEmote??-100)<.25))return;
      service.cancelStageUse(actor,now);actor.lastEmote=now;actor.emote=emote;actor.emote_revision=(actor.emote_revision??0)+1;actor.profile.active_emote=emote;actor.profile.emote_revision=actor.emote_revision;
      this.broadcast(room);
    } else if(type==='marker') {
      if(message.cancelled===true){delete actor.marker;for(const other of this.members(actor))service.emit(other.id,{type:'marker',data:{peer_id:actor.id,nick:actor.profile.nick,squad_id:actor.profile.squad_id,cancelled:true}});return;}
      const position=message.position,half=service.world.halfExtent??288;
      if(!Array.isArray(position)||position.length!==3||!position.every(Number.isFinite)||Math.abs(position[0])>half||Math.abs(position[2])>half||Math.abs(position[1])>200||now-(actor.lastMarker??-100)<.4)return;
      actor.lastMarker=now;
      const data={peer_id:actor.id,nick:actor.profile.nick,squad_id:actor.profile.squad_id,position:[position[0],service.world.height(position[0],position[2])+.05,position[2]],expires:now+120};actor.marker=data;
      for(const other of this.members(actor)) service.emit(other.id,{type:'marker',data});
    } else if(type==='squad_invite') {
	  if(room.game_mode==='pvp'||room.game_mode==='battle_royale'&&room.started)return;
      const target=room.members.get(message.target);
      if(!target||target.id===actor.id||this.same(actor,target)||this.members(actor).length>=4||this.members(target).length!==1)return;
      if([...this.invites.values()].some(i=>i.from===actor.id&&i.to===target.id&&i.expires>now))return;
      const invitation={id:++this.serial,from:actor.id,to:target.id,nick:actor.profile.nick,expires:now+30};
      this.invites.set(invitation.id,invitation);service.emit(target.id,{type:'squad_invite',data:invitation});this.broadcast(room);
    } else if(type==='squad_respond') {
      if(room.game_mode==='battle_royale'&&room.started)return;const invitation=this.invites.get(message.invitation);if(!invitation||invitation.to!==actor.id)return;
      this.invites.delete(invitation.id);const sender=room.members.get(invitation.from);
      if(message.accept&&invitation.expires>=now&&sender&&this.members(sender).length<4&&this.members(actor).length===1)actor.profile.squad_id=sender.profile.squad_id;
      this.broadcast(room);
    } else if(type==='respawn') service.respawn(actor,now);
    else if(type==='revive') {
      const target=room.members.get(message.target);
      if(!target?.downed||!actor.alive||actor.downed||!this.same(actor,target)||Math.hypot(...actor.position.map((v,i)=>v-target.position[i]))>3)return;
      if(target.reviveAt>now&&target.reviver===actor.id)return;
      target.reviver=actor.id;target.reviveAt=now+4;
    }
  }
  markersFor(actor,now){return this.members(actor).filter(other=>other.marker&&other.marker.expires>now).map(other=>structuredClone(other.marker));}
  award(actor,zombie=false) {actor.profile[zombie?'zombie_kills':'kills']++;actor.profile.xp+=zombie?25:100;actor.profile.level=(actor.profile.account_level||1)+Math.floor(actor.profile.xp/500);}
  stopEmote(actor) {if(actor.profile.active_emote){actor.emote='';actor.profile.active_emote='';actor.profile.emote_revision++;this.broadcast(this.service.roomFor(actor.id));}}
  remove(actor) {for(const [id,invite] of this.invites)if(invite.from===actor.id||invite.to===actor.id)this.invites.delete(id);}
  tick(now) {for(const [id,invite] of this.invites)if(invite.expires<now)this.invites.delete(id);}
}
