// Omega X 0.0.9 — simulação autoritativa de zumbis para o servidor WebSocket.
// Sem nós visuais ou dependências externas; a apresentação fica com os clientes.

export const MAX_ZOMBIES_009 = 18;
export const AMBIENT_ZOMBIES_009 = 8;
const SPAWN_INTERVAL = 0.65;
const WAVE_PAUSE = 7;
const ATTACK_RANGE = 1.55;
const ATTACK_INTERVAL = 1.15;
const DEFAULT_SPAWNS = [[-62,0,-42],[64,0,48],[-106,0,98],[112,0,-66],[18,0,80],[-28,0,-90],[140,0,120],[-145,0,-100]];
// 0.2.0: zumbis corrompidos da Floresta Corrompida (só no Battle Royale).
// Os mesmos números estão em network/zombie_rules.gd e scripts/world_layout.gd.
export const CORRUPTED_CENTER_020 = [-55,0,134];
export const CORRUPTED_RADIUS_020 = 42;
export const CORRUPTED_ALIVE_020 = 7;
export const CORRUPTED_TOTAL_020 = 18;
export const CORRUPTED_RESPAWN_020 = 22;
export const CORRUPTED_HP_020 = 110;
export const CORRUPTED_DAMAGE_020 = 9;
export const CORRUPTED_SPEED_020 = 2.35;
export const CORRUPTED_AGGRO_020 = 22;
export const CORRUPTED_LEASH_020 = CORRUPTED_RADIUS_020+12;
const clamp = (n,low,high) => Math.max(low,Math.min(high,n));
const finitePoint = value => Array.isArray(value) && value.length === 3 && value.every(Number.isFinite);
const distanceXZ = (a,b) => Math.hypot(a[0]-b[0],a[2]-b[2]);
const round = (value,scale=100) => Math.round(value*scale)/scale;

export class ZombieService009 {
  constructor(world,room) {
    if(!world || typeof world.height !== 'function' || !room) throw new TypeError('Mapa e sala são obrigatórios.');
    this.world=world;
    this.room=room;
    this.enemies=new Map();
    this.mode=this._requestedMode();
    this.halfExtent=Number.isFinite(world.halfExtent) && world.halfExtent>20 ? world.halfExtent : 288;
    this.spawnPoints=(Array.isArray(world.spawnPoints)?world.spawnPoints:[]).filter(finitePoint).map(point=>[...point]);
    if(!this.spawnPoints.length) this.spawnPoints=DEFAULT_SPAWNS.map(point=>[...point]);
    this.sequence=0;
    this.reset();
  }

  reset() {
    this.enemies.clear();
    this.wave=0;this.maxWaves=10;this.wavesCompleted=0;this.completed=false;this.phase='waiting';this.events=[];
    this.kills=0;
    this.nextId=1;
    this.spawnSerial=0;
    this.countdown=3;
    this.pendingSpawn=0;
    this.spawnClock=0;
    this.ambientClock=0;
    this.started=false;
    this.lastNow=0;
    this.corruptedClock=0;
    this.corruptedSpawned=0;
    this.sequence++;
  }

  _requestedMode() {
    return ['explore','zombies','pvp','battle_royale'].includes(this.room.game_mode) ? this.room.game_mode : 'explore';
  }

  _players() {
    const values=this.room.members instanceof Map ? [...this.room.members.values()] : Object.values(this.room.members||{});
    return values.filter(player=>player && Number.isSafeInteger(player.id) && player.id>0 && player.alive!==false && !player.downed && finitePoint(player.position));
  }

  // corrupted: undefined conta todos; true/false conta só a horda ou só os comuns.
  aliveCount(corrupted) {
    let result=0;
    for(const enemy of this.enemies.values()) if(enemy.alive && (corrupted===undefined || !!enemy.corrupted===corrupted)) result++;
    return result;
  }

  step(delta,now) {
    if(!Number.isFinite(delta) || delta<0 || !Number.isFinite(now)) return [];
    const requested=this._requestedMode();
    if(requested!==this.mode) {this.mode=requested;this.reset();}
    if(this.mode==='battle_royale') return this._stepCorrupted(Math.min(delta,0.25),now);
    if(this.mode==='pvp'||this.phase==='finished'||this.phase==='defeat') return [];
    delta=Math.min(delta,0.25);
    this.lastNow=now;
    this.sequence++;
    for(const [id,enemy] of this.enemies) if(!enemy.alive && now>=enemy.removeAt) this.enemies.delete(id);
    const players=this._players();
    if(!players.length) return [];
    if(!this.started) {
      this.started=true;
      if(this.mode==='explore') {
        for(let index=0;index<AMBIENT_ZOMBIES_009;index++) this._spawn(this._ambientSpawn(index),now,index,players);
        // 0.2.1: a horda corrompida também mora na floresta no modo livre.
        for(let index=0;index<CORRUPTED_ALIVE_020;index++) this._spawnCorrupted(index,now,players);
      }
    }
    if(this.mode==='zombies') this._tickWave(delta,now,players);
    else {
      this.ambientClock+=delta;
      if(this.ambientClock>=20 && this.aliveCount(false)<AMBIENT_ZOMBIES_009) {
        this.ambientClock=0;
        this._spawn(this._ambientSpawn(this.nextId),now,this.nextId,players);
      }
    }
    const attacks=[];
    for(const enemy of this.enemies.values()) {
      if(!enemy.alive || enemy.corrupted) continue;
      const target=players.reduce((best,p)=>!best || distanceXZ(enemy.position,p.position)<distanceXZ(enemy.position,best.position) ? p : best,null);
      if(!target) continue;
      const offset=[target.position[0]-enemy.position[0],0,target.position[2]-enemy.position[2]];
      const distance=Math.hypot(offset[0],offset[2]);
      if(this.mode==='explore' && distance>26) {enemy.state=0;continue;}
      if(distance>0.001) enemy.yaw=Math.atan2(-offset[0],-offset[2]);
      if(distance<=ATTACK_RANGE) {
        enemy.state=2;
        const from=[enemy.position[0],enemy.position[1]+0.8,enemy.position[2]];
        const to=[target.position[0],target.position[1]+0.8,target.position[2]];
        if(now>=enemy.nextAttack && this._clear(from,to)) {
          enemy.nextAttack=now+ATTACK_INTERVAL;
          attacks.push({target:target.id,damage:enemy.damage,zombie_id:enemy.id,origin:[...enemy.position]});
        }
      } else {
        enemy.state=1;
        this._move(enemy,[offset[0]/distance,0,offset[2]/distance],enemy.speed*delta);
      }
    }
    if(this.mode==='explore') this._tickHorde(delta,now,players,attacks);
    return attacks;
  }

  // Battle Royale: uma horda pequena e fixa vive na Floresta Corrompida. Ela só
  // persegue quem entra perto (e não sai da floresta), e volta para casa depois.
  _stepCorrupted(delta,now) {
    this.lastNow=now;
    this.sequence++;
    for(const [id,enemy] of this.enemies) if(!enemy.alive && now>=enemy.removeAt) this.enemies.delete(id);
    const players=this._players();
    if(!players.length) return [];
    if(!this.started) {
      this.started=true;
      for(let index=0;index<CORRUPTED_ALIVE_020;index++) this._spawnCorrupted(index,now,players);
    }
    return this._tickHorde(delta,now,players,[]);
  }

  // A horda da floresta (Battle Royale e modo livre): reposição e perseguição.
  _tickHorde(delta,now,players,attacks) {
    this.corruptedClock+=delta;
    if(this.corruptedClock>=CORRUPTED_RESPAWN_020 && this.aliveCount(true)<CORRUPTED_ALIVE_020 && this.corruptedSpawned<CORRUPTED_TOTAL_020) {
      this.corruptedClock=0;
      this._spawnCorrupted(this.corruptedSpawned,now,players);
    }
    for(const enemy of this.enemies.values()) {
      if(!enemy.alive || !enemy.corrupted) continue;
      let target=null,best=Infinity;
      for(const player of players) {
        const distance=distanceXZ(enemy.position,player.position);
        // Quem está no avião/planando (bem acima) ou fora da floresta não é alvo.
        if(distance>CORRUPTED_AGGRO_020 || Math.abs(player.position[1]-enemy.position[1])>6) continue;
        if(distanceXZ(player.position,CORRUPTED_CENTER_020)>CORRUPTED_LEASH_020) continue;
        if(distance<best){best=distance;target=player;}
      }
      const goal=target ? target.position : enemy.home;
      const offset=[goal[0]-enemy.position[0],0,goal[2]-enemy.position[2]];
      const distance=Math.hypot(offset[0],offset[2]);
      if(!target && distance<2) {enemy.state=0;continue;}
      if(distance>0.001) enemy.yaw=Math.atan2(-offset[0],-offset[2]);
      if(target && distance<=ATTACK_RANGE) {
        enemy.state=2;
        const from=[enemy.position[0],enemy.position[1]+0.8,enemy.position[2]];
        const to=[target.position[0],target.position[1]+0.8,target.position[2]];
        if(now>=enemy.nextAttack && this._clear(from,to)) {
          enemy.nextAttack=now+ATTACK_INTERVAL;
          attacks.push({target:target.id,damage:enemy.damage,zombie_id:enemy.id,origin:[...enemy.position],corrupted:true});
        }
      } else {
        enemy.state=1;
        this._move(enemy,[offset[0]/distance,0,offset[2]/distance],enemy.speed*(target?1:0.5)*delta);
      }
    }
    return attacks;
  }

  _spawnCorrupted(index,now,players) {
    const angle=index*2.399963;
    const radius=9+(index*11)%27;
    const point=[CORRUPTED_CENTER_020[0]+Math.cos(angle)*radius,0,CORRUPTED_CENTER_020[2]+Math.sin(angle)*radius];
    if(!this._spawn(point,now,index,players)) return false;
    const enemy=this.enemies.get(this.nextId-1);
    Object.assign(enemy,{corrupted:true,health:CORRUPTED_HP_020,hp:CORRUPTED_HP_020,max_hp:CORRUPTED_HP_020,
      speed:CORRUPTED_SPEED_020,damage:CORRUPTED_DAMAGE_020,home:[...enemy.position]});
    this.corruptedSpawned++;
    return true;
  }

  _tickWave(delta,now,players) {
    if(this.pendingSpawn===0 && this.aliveCount()===0) {
      if(this.wave>this.wavesCompleted){this.wavesCompleted=this.wave;this.phase='interval';this.events.push({kind:'wave_completed',wave:this.wave,max_waves:this.maxWaves,now});if(this.wave>=this.maxWaves){this.completed=true;this.phase='finished';this.countdown=0;this.events.push({kind:'match_finished',mode:'zombies',won:true,waves_completed:this.wavesCompleted,now});return;}}
      this.countdown=Math.max(0,this.countdown-delta);
      if(this.countdown<=0) {
        this.wave++;
        this.pendingSpawn=Math.min(48,6+this.wave*2+Math.max(0,players.length-1)*2);
        this.spawnClock=SPAWN_INTERVAL;
        this.countdown=WAVE_PAUSE;this.phase='active';this.events.push({kind:'wave_started',wave:this.wave,max_waves:this.maxWaves,total:this.pendingSpawn,final_wave:this.wave===this.maxWaves,now});
      }
    }
    if(this.pendingSpawn<=0) return;
    this.spawnClock+=delta;
    if(this.spawnClock<SPAWN_INTERVAL || this.enemies.size>=MAX_ZOMBIES_009) return;
    this.spawnClock=0;
    const center=players[(this.nextId-1)%players.length].position;
    this.spawnSerial++;
    const angle=((this.nextId*137+this.wave*47+this.spawnSerial*97)%360)*Math.PI/180;
    const radius=20+this.nextId%8;
    const limit=this.halfExtent-14;
    const point=[clamp(center[0]+Math.cos(angle)*radius,-limit,limit),0,clamp(center[2]+Math.sin(angle)*radius,-limit,limit)];
    if(this._spawn(point,now,this.nextId,players)) this.pendingSpawn--;
  }

  _ambientSpawn(index) {
    const center=this.spawnPoints[(index*137)%this.spawnPoints.length];
    const angle=((index*137)%360)*Math.PI/180;
    return [center[0]+Math.cos(angle)*3,0,center[2]+Math.sin(angle)*3];
  }

  _clear(from,to) {
    if(typeof this.world.block!=='function') return true;
    const offset=to.map((value,index)=>value-from[index]);
    const distance=Math.hypot(...offset);
    if(distance<0.0001) return true;
    const ray=this.world.block(from,offset.map(value=>value/distance),distance);
    if(!ray || ray.hit===false) return true;
    return Number.isFinite(ray.distance) && ray.distance>=distance-0.08;
  }

  _safeSpawn(point,players) {
    const limit=this.halfExtent-12;
    if(Math.abs(point[0])>limit || Math.abs(point[2])>limit) return null;
    const height=this.world.height(point[0],point[2]);
    if(!Number.isFinite(height)) return null;
    const at=[point[0],height+0.02,point[2]];
    if(players.some(player=>distanceXZ(player.position,at)<12)) return null;
    for(const enemy of this.enemies.values()) if(enemy.alive && distanceXZ(enemy.position,at)<1.1) return null;
    if(typeof this.world.spawnValidator==='function' && !this.world.spawnValidator(at[0],at[2])) return null;
    // Um raio para o céu rejeita pisos sob telhados, mesmo no centro de uma sala.
    if(!this._clear([at[0],at[1]+0.25,at[2]],[at[0],at[1]+6.25,at[2]])) return null;
    for(const offset of [[0.75,0],[-0.75,0],[0,0.75],[0,-0.75]]) {
      if(!this._clear([at[0],at[1]+0.65,at[2]],[at[0]+offset[0],at[1]+0.65,at[2]+offset[1]])) return null;
    }
    return at;
  }

  _spawn(point,now,variant=0,players=this._players()) {
    if(this.mode==='pvp' || !finitePoint(point) || !Number.isFinite(now) || this.enemies.size>=MAX_ZOMBIES_009) return false;
    let at=null;
    for(let attempt=0;attempt<33;attempt++) {
      const angle=attempt*2.399963;
      const radius=attempt===0 ? 0 : 2.5+Math.sqrt(attempt)*1.7;
      const candidate=[point[0]+Math.cos(angle)*radius,0,point[2]+Math.sin(angle)*radius];
      at=this._safeSpawn(candidate,players);
      if(at) break;
    }
    if(!at) return false;
    const id=this.nextId++;
    const health=Math.min(180,60+Math.max(0,this.wave-1)*8);
    this.enemies.set(id,{id,zombie:true,position:at,yaw:0,health,hp:health,max_hp:health,alive:true,state:0,
      speed:Math.min(2.9,1.5+this.wave*0.08),damage:Math.min(20,8+this.wave),nextAttack:now+0.7,removeAt:0,
      spawned_at:now,death_at:0,variant:((variant%3)+3)%3});
    return true;
  }

  _move(enemy,direction,distance) {
    if(distance<=0) return;
    const at=enemy.position;
    let stepDirection=direction;
    const origin=[at[0],at[1]+0.65,at[2]];
    let next=[at[0]+direction[0]*distance,at[1],at[2]+direction[2]*distance];
    let end=[next[0]+direction[0]*0.4,next[1]+0.65,next[2]+direction[2]*0.4];
    if(!this._clear(origin,end)) {
      const sign=enemy.id%2===0 ? -1 : 1;
      stepDirection=[-direction[2]*sign,0,direction[0]*sign];
      next=[at[0]+stepDirection[0]*distance,at[1],at[2]+stepDirection[2]*distance];
      end=[next[0]+stepDirection[0]*0.4,next[1]+0.65,next[2]+stepDirection[2]*0.4];
      if(!this._clear(origin,end)) return;
    }
    const height=this.world.height(next[0],next[2]);
    if(!Number.isFinite(height) || height-at[1]>1.1 || at[1]-height>3 || Math.abs(next[0])>this.halfExtent-12 || Math.abs(next[2])>this.halfExtent-12) return;
    enemy.position=[next[0],height+0.02,next[2]];
  }

  damage(id,amount,now,headshot=false) {
    if(!Number.isSafeInteger(id) || !Number.isFinite(amount) || amount<=0 || !Number.isFinite(now)) return null;
    const enemy=this.enemies.get(id);
    if(!enemy?.alive || this.mode==='pvp') return null;
    const actual=Math.min(enemy.health,Math.max(1,Math.round(amount)));
    enemy.health=Math.max(0,enemy.health-actual);
    enemy.hp=enemy.health;
    const killed=enemy.health===0;
    if(killed) {
      enemy.alive=false;
      enemy.state=3;
      enemy.death_at=now;
      enemy.removeAt=now+0.9;
      this.kills++;
    }
    this.sequence++;
    return {id,enemy_id:id,zombie_id:id,damage:actual,health:enemy.health,hp:enemy.health,killed,headshot:!!headshot,corrupted:!!enemy.corrupted,
      position:[enemy.position[0],enemy.position[1]+(headshot?1.45:0.85),enemy.position[2]],normal:[0,1,0]};
  }

  takeEvents(){const result=this.events;this.events=[];return result;}
  finishDefeat(){this.phase='defeat';this.pendingSpawn=0;this.countdown=0;}
  snapshot() {
    const alive=this.aliveCount();
    const enemies=[...this.enemies.values()].map(enemy=>({id:enemy.id,position:enemy.position.map(value=>round(value)),yaw:round(enemy.yaw,1000),
      health:enemy.health,hp:enemy.health,max_hp:enemy.max_hp,alive:enemy.alive,state:enemy.state,variant:enemy.variant,
      spawned_at:enemy.spawned_at,death_at:enemy.death_at,corrupted:!!enemy.corrupted}));
    return {enemies,wave:this.wave,alive,remaining:this.mode==='zombies' ? alive+this.pendingSpawn : this.pendingSpawn,
      pending_spawn:this.pendingSpawn,
      countdown:this.pendingSpawn===0 && alive===0 ? round(this.countdown,10) : 0,
      max_waves:this.maxWaves,waves_completed:this.wavesCompleted,completed:this.completed,phase:this.phase,mode:this.mode,kills:this.kills,sequence:this.sequence};
  }
}
