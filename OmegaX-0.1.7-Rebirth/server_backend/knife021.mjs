// 0.2.1: combate de faca — espelha scripts/knife_combat_021.gd.
export const KNIFE=Object.freeze({lightDamage:40,lightComboDamage:25,lightBackDamage:90,lightInterval:.42,lightRange:2.25,comboWindow:1,
  heavyDamage:65,heavyBackDamage:180,heavyInterval:1,heavyRange:1.9,backDot:.5});
export const knifeInterval=heavy=>heavy?KNIFE.heavyInterval:KNIFE.lightInterval;
export const knifeReach=heavy=>heavy?KNIFE.heavyRange:KNIFE.lightRange;
export function knifeDamage(heavy,backstab,combo){if(heavy)return backstab?KNIFE.heavyBackDamage:KNIFE.heavyDamage;if(backstab)return KNIFE.lightBackDamage;return combo?KNIFE.lightComboDamage:KNIFE.lightDamage;}
// yaw da vítima: 0 olha para -Z. Pelas costas quando ela olha para o mesmo lado do golpe.
export function isBackstab(attacker,victim,yaw){const x=victim[0]-attacker[0],z=victim[2]-attacker[2],n=Math.hypot(x,z);if(n<.01||!Number.isFinite(yaw))return false;return (-Math.sin(yaw)*x-Math.cos(yaw)*z)/n>KNIFE.backDot;}
