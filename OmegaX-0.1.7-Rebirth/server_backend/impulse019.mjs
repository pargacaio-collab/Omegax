// 0.1.9: Granada de Impulso; mesma conta de scripts/impulse_grenade_019.gd.
export function impulsePush(center,body,radius=6,impulse=17){
 const offset=body.map((v,i)=>v-center[i]),distance=Math.hypot(...offset);
 if(!offset.every(Number.isFinite)||distance>=radius)return [0,0,0];
 const falloff=1-.5*distance/radius,flat=Math.hypot(offset[0],offset[2]);
 const away=flat>.25?[offset[0]/flat,0,offset[2]/flat]:[0,0,0];
 return [away[0]*impulse*falloff,6.5+4*falloff,away[2]*impulse*falloff];
}
