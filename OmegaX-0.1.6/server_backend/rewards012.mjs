// Match completion rewards are authority-generated and delivered with a stable receipt.
const cap=(n,a,b)=>Math.min(b,Math.max(a,Number.isFinite(Number(n))?Number(n):0));
export function calculateRewards(mode,stats={},won=false){
 const duration=cap(stats.duration,0,14400),waves=Math.floor(cap(stats.waves_completed,0,50)),kills=Math.floor(cap(mode==='zombies'?stats.zombie_kills:stats.kills,0,10000)),place=Math.floor(cap(stats.placement||26,1,100));
 const victory=won?(mode==='zombies'?1200:mode==='battle_royale'?3000:mode==='pvp'?500:0):0;
 const wave=mode==='zombies'?5*waves*(waves+1):0,final=mode==='zombies'&&won?200:0;
 const placement=mode==='battle_royale'?(won?1000:duration>=15?12*Math.max(0,27-Math.min(place,26)):0):0;
 const kill=kills*(mode==='zombies'?25:100),survival=mode==='battle_royale'?(duration>=15?Math.min(450,Math.floor(duration/5)):0):mode==='pvp'?(duration>=15?Math.min(100,Math.floor(duration/10)):0):mode==='zombies'&&duration>=60?Math.min(300,Math.floor(duration/30)*5):0;
 const total=Math.min(50000,victory+wave+final+placement+kill+survival),credited=cap(stats.kill_xp_credited,0,kill);
 return {xp:Math.max(0,total-credited),total_xp:total,already_credited_xp:credited,victory_xp:victory,wave_xp:wave,final_wave_xp:final,placement_xp:placement,kill_xp:kill,survival_xp:survival};
}
export const respawnLimit=mode=>['battle_royale','pvp'].includes(mode)?0:mode==='zombies'?2:-1;
export function makeResult(room,actor,now,won,placement=0){
 const stats={duration:Math.max(0,now-(room.startedAt??now)),kills:actor.profile.kills||0,zombie_kills:actor.profile.zombie_kills||0,waves_completed:room.zombies?.wavesCompleted||0,placement,kill_xp_credited:actor.profile.xp||0};
 const rewards=calculateRewards(room.game_mode,stats,won);
 return {match_id:room.matchId,mode:room.game_mode,won,finished:true,global_finished:true,...stats,stats,xp:rewards.xp,rewards};
}
