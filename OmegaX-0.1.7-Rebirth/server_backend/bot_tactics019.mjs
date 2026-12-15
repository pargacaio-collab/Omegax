// 0.1.9: táticas de combate dos bots, idênticas às do host direto/offline
// (network/battle_royale_rules_012.gd: combat_move_direction e accuracy_scale).
export const BOT_PREFERRED_DISTANCE=Object.freeze({melee:1.6,shotgun:7,smg:12,heavy:20,rifle:28,sniper:55,dmr:38,tactical_shotgun:6,compact_smg:10});

// Direção unitária no plano: esquiva lateral + avançar/recuar até a distância da arma.
export function combatMoveDirection(offset,weapon,personality,sideSign,pushWeak){
 const fx=offset[0],fz=offset[2],distance=Math.hypot(fx,fz);
 if(distance<.01)return [0,0,0];
 const toward=[fx/distance,0,fz/distance],side=[-toward[2]*sideSign,0,toward[0]*sideSign];
 let preferred=BOT_PREFERRED_DISTANCE[weapon]??20;
 if(personality==='aggressive')preferred*=.8;else if(personality==='defensive'||personality==='long_range')preferred*=1.15;
 if(pushWeak)preferred=Math.min(preferred,6);
 let approach=0;
 if(distance>preferred*1.3)approach=.75;else if(distance<preferred*.6&&['rifle','sniper','heavy','dmr'].includes(weapon))approach=-.7;
 const x=side[0]+toward[0]*approach,z=side[2]+toward[2]*approach,length=Math.hypot(x,z)||1;
 return [x/length,0,z/length];
}

// Primeiros tiros num alvo novo erram mais; alvo correndo +25%.
export function accuracyScale(secondsOnTarget,targetRunning){
 const t=Math.min(1,Math.max(0,secondsOnTarget/1.4));
 return (1.5+(1-1.5)*t)*(targetRunning?1.25:1);
}
