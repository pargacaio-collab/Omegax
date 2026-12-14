// Mirrors WeaponCatalog: base damage is per pellet, before a headshot multiplier.
export const WEAPON_BALANCE = Object.freeze({
  melee: Object.freeze({damage:40, range:2.25, interval:.42}),
  rifle: Object.freeze({damage:25, range:100, interval:.35}),
  smg: Object.freeze({damage:14, range:55, interval:.12}),
  shotgun: Object.freeze({damage:14, range:48, interval:.95}),
  sniper: Object.freeze({damage:110, range:280, interval:1.55}),
  heavy: Object.freeze({damage:23, range:120, interval:.16}),
  dmr: Object.freeze({damage:44, range:200, interval:.48}),
  tactical_shotgun: Object.freeze({damage:9, range:40, interval:.52}),
  compact_smg: Object.freeze({damage:11, range:42, interval:.085}),
});
const CURVES = Object.freeze({
  melee:[2.25,2.25,1], rifle:[26,100,.46], smg:[10,55,.24],
  shotgun:[7,34,.16], sniper:[90,280,.68], heavy:[18,120,.30],
  dmr:[45,200,.55], tactical_shotgun:[6,30,.14], compact_smg:[8,42,.22],
});
export const BOT_DIFFICULTIES = Object.freeze({
  easy:Object.freeze({reaction:1.10,spread:.024,range:55,speed:3.7,turn_speed:2.2,fov:110,range_scale:.75}),
  normal:Object.freeze({reaction:.70,spread:.016,range:75,speed:4.6,turn_speed:3.1,fov:120,range_scale:1}),
  hard:Object.freeze({reaction:.42,spread:.010,range:100,speed:5.2,turn_speed:4.2,fov:130,range_scale:1.22}),
});
export const BOT_WEAPON_RANGE = Object.freeze({melee:2.1,rifle:48,smg:26,shotgun:16,sniper:80,heavy:38,dmr:62,tactical_shotgun:15,compact_smg:22});
export function falloffFactor(id, distance) {
  const weapon=WEAPON_BALANCE[id], curve=CURVES[id];
  if(!weapon || !Number.isFinite(distance) || distance<0 || distance>weapon.range) return 0;
  const [start,end,minimum]=curve;
  if(distance<=start) return 1;
  return 1+(minimum-1)*Math.min(1,Math.max(0,(distance-start)/Math.max(.01,end-start)));
}
export function damageAtDistance(id, distance) {
  const factor=falloffFactor(id,distance);
  return factor>0 ? Math.max(1,Math.round(WEAPON_BALANCE[id].damage*factor)) : 0;
}
export function botWeaponRange(id, difficulty='normal') {
  const tuning=BOT_DIFFICULTIES[difficulty]||BOT_DIFFICULTIES.normal;
  return Math.min(tuning.range,(BOT_WEAPON_RANGE[id]??40)*tuning.range_scale);
}
export function zombieDamage(wave=0) {return Math.max(3,Math.min(12,2+Math.max(0,Math.floor(wave)||0)));}
