import test from 'node:test';
import assert from 'node:assert/strict';
import {combatMoveDirection,accuracyScale,BOT_PREFERRED_DISTANCE} from './bot_tactics019.mjs';

const dot=(a,b)=>a[0]*b[0]+a[2]*b[2];
test('bots fecham distância quando longe e recuam com rifle quando perto demais',()=>{
 const far=combatMoveDirection([0,0,-80],'smg','balanced',1,false);
 assert.ok(dot(far,[0,0,-1])>.5);
 const close=combatMoveDirection([0,0,-5],'rifle','balanced',1,false);
 assert.ok(dot(close,[0,0,-1])<-.3);
 const mid=combatMoveDirection([0,0,-12],'smg','balanced',1,false);
 assert.ok(Math.abs(dot(mid,[0,0,-1]))<.05);
 assert.ok(Math.abs(Math.hypot(mid[0],mid[2])-1)<1e-6);
});
test('esquiva lateral troca de lado e inimigo fraco é pressionado',()=>{
 const left=combatMoveDirection([0,0,-12],'smg','balanced',1,false),right=combatMoveDirection([0,0,-12],'smg','balanced',-1,false);
 assert.ok(left[0]*right[0]<0);
 const push=combatMoveDirection([0,0,-12],'rifle','balanced',1,true);
 assert.ok(dot(push,[0,0,-1])>.5);
 assert.equal(BOT_PREFERRED_DISTANCE.sniper,55);
});
test('mira melhora com o tempo no alvo e piora com alvo correndo',()=>{
 assert.ok(Math.abs(accuracyScale(0,false)-1.5)<1e-9);
 assert.ok(Math.abs(accuracyScale(5,false)-1)<1e-9);
 assert.ok(accuracyScale(.7,false)<1.5&&accuracyScale(.7,false)>1);
 assert.ok(Math.abs(accuracyScale(5,true)-1.25)<1e-9);
});
